# What we've decoded from elfbowl.exe

Notes on the original game's logic, recovered by disassembling `elfbowl.exe` (Borland
C++Builder, 1999) with `rx.py`. Addresses are virtual addresses in that exe. The Roku code
that reproduces each piece is named alongside it.

Coordinates are the original 640×480 screen, and sprite positions are centres. The engine
moves sprites by a velocity every *tick*. A tick is requested as 20 ms (sometimes 30 ms) as
a `GetTickCount()` deadline, and Windows' coarse clock stretches that in practice. The Roku
version uses 40 ms (`Timing().step`), which was tuned by playing the aim sweep side by side
with the original.

## Data in the exe

| Resource | Contents | Decoded by |
|---|---|---|
| `NVDPACKFILE/PACKEDFILE` | zlib-packed BMPs and WAVs | `tools/extract_assets.py` |
| `NVDPARMFILE/PARMS` | sprite layout per screen | `extract_assets.py` → `roku/layout.json` |
| `NVDCASTFILE/CASTS` | frame cache, including which bitmaps get flipped (`RX`) copies | `extract_assets.py` |
| `RCDATA/TFORM1` | the Borland form: 640×480, key handlers; no timers | — |

## Sprite globals (set up in `0x418274`)

| Global | Sprites |
|---|---|
| `0x460538` / `0x46053c` / `0x460540` | right-view elf heads / bodies / arms (`Elf00`…`Elf09`) |
| `0x460544` / `0x460548` / `0x46054c` | left-view elves (`#Elf00`…, quarter size) |
| `0x460550` | pin-map dots `ElfMarker00`…`09` |
| `0x460554` | aim arrows `Marker00`…`14`: built at (76, 385) + 12 px each; frames Off / Half / On |
| `0x460568` / `0x46056c` | ball sprites `RightBall00`…`04` / `LeftBall00`…`04` |
| `0x460570` / `0x460574` | pinsetter rods `Racker00`…`09` (`OneRacker.bmp`) / quarter-size `#Racker` |

Elf numbering (also the pin map): 0–3 back row right→left, 4–6 right→left, 7–8, 9 front.

Draw order is creation order:
- **Right view:** lane, then (ball, row of elves with rods) × 4, then ball 4, the big
  `Rake`, and the back wall.
- **Left view:** lane, arrows, `LeftBall00`–`03`, elves with rods, `LeftRake` (`#Rake.bmp`,
  the big rake at quarter size), the top scenery, then `LeftBall04`.

## Aim sweep: `0x412260` (draw), `0x4122e0` (tick), `0x41237c` (read on throw)

- The position `[0x460688]` runs 0..1400 and moves 50 per tick, bouncing at the ends. It
  starts at 0, moving right.
- Arrow *i* sits at 100·*i*. It shows On at distance 0, Half at ≤ 50, and Off at ≤ 100.
- On a throw, the stop is position / 50 (0–28) and the aim is position / 14 − 50
  (−50…+50).
- Four debug flags (`0x4605a1`–`a4`) can force the stop: random 13/15, 0, 14 or 9/19, or
  random.

→ `Aim_*` in `Throw.brs`, `aimStateAt` in `GameScene.brs`.

## Throw: `0x41753c`

- Stores the aim at `[0x460754]` and resolves the knock-down (below).
- Starts `LeftBall04` at (160, 500), frame 0, velocity (0, −16), tick 20 ms.
- Per-step callback: `0x417074`. Out-of-bounds callback: `0x416b00` (fires at y < 212).

## Which elves fall: `0x41665c` (before the ball rolls)

- Only stops 9..19 touch an elf. Stops above 14 use row `19 − stop`, mirrored with
  `[0x458840] = 3,2,1,0,6,5,4,8,7,9`.
- The variant is `rand() % 3`.
- Rules: `0x458884[6][3][10]` dwords:
  - `0x400`: hit by the ball.
  - bits 0–9: falls if that elf fell on this ball…
  - bits 16–25: …unless that elf is still standing.
- Elves are applied 9 → 0, for up to 3 passes, until nothing changes.
- `0x458b54` and `0x458e24` are parallel per-elf tables: a value of 1–3 (probably fall
  style) and 0/500 (probably a delay in ms). Not used yet; they're for the elf reactions.
- Observed:
  - Stops 13 and 15 (the pocket) are always a strike.
  - Dead centre (14) always leaves at least the back corners (a 7–10 split).

→ `Knock_*` in `Throw.brs` (the table is copied verbatim).

## Ball: `0x417074` (left, per tick), `0x416bd8` (close-up placement)

- **Left ball:**
  - Depth d = (500 − y)·100/288.
  - Frame f = number of thresholds ≤ d, from `0x4590f4 = 25,40,51,60,68,75,80,84,87,90,93`.
    Frames run `Ball100` … `Ball-10`.
  - Velocity is (0, −(16 − f)).
  - x = 160 + aim·d/60.
- **Gutters:** while d ≤ 96, the ball drops into a gutter if x crosses a lane edge:
  - left edge line (24,480)–(130,220); right edge (296,480)–(190,220).
  - It then rides the gutter line, (0,480)–(126,220) or (320,480)–(194,220), and plays
    `BowlDrop.wav`.
  - Line maths (`0x401d0c`): pct = (y − y1)·100/(y2 − y1), x = x1 + (x2 − x1)·pct/100,
    using integer division.
- **Close-up ball, placed every tick once the left y ≤ 266:**
  - p = (y − 266)·100/−54.
  - Y = 530 − 3.62·p.
  - X is mapped across the lane edges (232,480)–(384,195) and (728,480)–(576,195), or
    the gutter lines (170,480)–(356,195) and (790,480)–(604,195).
  - Frame from p (25/50/75): `Ball120`, `Ball110`, `Ball100`, `Ball90`.
  - Its draw layer is the first elf row whose y threshold `[0x46075c]` ≥ Y. The left ball
    uses the same layer index.
- **End of roll (`0x416b00`):** `Pins.wav` if anything fell, else `GutterBall.wav`. Then
  Santa reacts, and the next step comes after a delay + 500 ms.

→ `Ball_Simulate` in `Throw.brs`.

## Pinsetter and sweeper

1. `0x4128d4`: Santa reacts (`0x4176bc`, with `HoHoHo.wav` in one branch). 1000 ms later →
   `0x415600`.
2. `0x415600`: for each elf still standing, a rod comes down 336 px at 8 px per tick
   (30 ms), with the left rods at 2 px. Plays `Rackpins.wav`. If none is standing, skips to
   step 5.
3. `0x41553c`: the rods grab their elves; 400 ms later → `0x41545c`.
4. `0x41545c`: the rods and elves rise 336 px at 8 px per tick (`Rackpins.wav`), then →
   `0x415328`.
5. `0x415328`: 100 ms later → `0x417ed4`. If any elf is lying down (`0x46058c[]`), go to
   `0x417d98`; otherwise skip to step 8.
6. `0x417d98`: the `Rake` comes down 8 px per tick (20 ms) until its centre passes y=152,
   while `LeftRake` moves 2 px per tick. Then `0x417d10` waits 300 ms.
7. `0x417c74`: the rake goes back up 8 px per tick (per-tick callback `0x417a00`), pushing
   the fallen elves into the pit. At the top, `0x4179d8` waits 100 ms.
8. `0x412850`: on game over, plays `gameovr.wav`. Otherwise:
   - `0x417fc4`: on a new frame, set a full rack; restart the aim sweep.
   - `0x418008` → `0x415d7c`: 300 ms later, `0x415b80` raises the elves 336 px and lowers
     them with the rods, 8 px per tick (`Rackpins2.wav`).

→ `startLift`, `moveRods`, `liftElves`, `moveRake`, `startSetDown` in `GameScene.brs`.

## Animation scripts (setup, `0x418274`)

- `0x406724(sprite, "bitmap")` adds a frame.
- `0x407ad8(sprite, repeats, size)` starts a new numbered animation that plays `repeats`
  times (0 = for ever; `0x407e74`). Almost all are 1; the exceptions are Kalvin's escape
  hops (anims 5 and 11: 6 times), Santa's hop (4 times) and walk back (6 times).
- `0x407fdc(sprite, anim, callback)` plays it (a queue of up to 12 at `+0x118`; the
  callback runs when it has played its repeats, then the next queued one starts).
- `0x407b74(sprite, startFrame, repeats, frames, dx, dy, ms)` appends steps: `frames`
  consecutive frames from `startFrame`, `repeats` times, each held `ms` and moving the
  sprite by (dx, dy).

Frame lists (every image is 140×260 and they share one origin):

- **Head:** 0 `Elf0`, 1 `ElfSmoke2`, 2 `Elf2` (scared), 3 `ElfHeadBack`, 4–5
  `BloodyNeck1`/`2`, 6 `ElfHeadBlush`, 7 `ElfFart`, 8–10 `Elf0 Talk`.
- **Arms:** 0 nothing, 1 flail, 2–3 smoke, 4–5 dance, 6–7 scared, 8–13 three signs (×2),
  14 slap rear, 15 hold nose.
- **Body:**
  - 0 normal, 1 kick, 2 back, 3 rear, 4–5 side-step.
  - 6 fly, 7 fall back (RX), 8–9 dead.
  - 10 fly RX, 11 fall back, 12–13 dead RX.

Body animations:
- **0–3:** knocked down (arc, then dead pose).
- **4:** side-step dodge: 3 × +30 px, then 3 × −30 px.
- **5:** dance.
- **6:** hop.

Other animations: the head blinks; the arms dance; `OneRackerHead` makes the rod fly off with
a head; Santa has a celebration hop and a walk-away.

Helpers: `0x413490`, `0x412e70` and `0x4134d4` set the head, arms and body frames (both
views); `0x412f18` cycles arm frames; `0x407820` shows or hides a sprite.

## Elf behaviour

**Scenarios (`0x414890`, `0x41490c`):** at game start the 10 scenarios are shuffled, one
per frame (`[0x460704]`): the table is filled with -1, then for s = 0..9 a slot is picked
with `rand() % 10` until a free one turns up, and s goes there. So every game has each
scenario exactly once. Game start (`0x4181a8`) goes straight to `0x417fc4` (rack roles via
`0x415d7c`) with no set-down, so frame 1 never sees the rods let go: scenario 9 on frame 1
gives no head-pop in the original either. Every time the rack is set (`0x415d7c`), the frame's scenario hands
out roles:

| Scenario | Roles |
|---|---|
| 0 | the fart gag (front elf, plus elf 7 or 8) |
| 1 | everyone says "Hey Santa!" |
| 2 | critter scene 0 (`0x4163d4`) |
| 3 | the front elf is the dodger; elf 7 or 8 does solo gag 0 or 1 |
| 4 | elf 7 or 8 does solo gag 0 |
| 5 | elf 7 or 8 does solo gag 1 |
| 6 | everyone does the baby voice |
| 7 | everyone says "fewer"; elf 7 or 8 does solo gag 2 |
| 8 | critter scene 1 (`0x4163d4`) |
| 9 | one of elves 7–9 is "special" |

**Activities:** each elf's activity byte is `[0x460240 + 8·elf]`, assigned by `0x414240`
in this order:

| Activity | Meaning |
|---|---|
| 2 | solo gag |
| 3 | Hey Santa |
| 4 | baby |
| 5 | fewer |
| 6 | special |
| 8 | dodger |
| 7 | fart scenario (everyone else) |
| 1 | smoking: always the front elf, others 30% |
| 0 | idle |

**Starting activities:** on a frame's first ball, `0x414024` starts each activity:
- **1 (smoking):** arms frame 2; then repeatedly: wait 1–3 s, hand to mouth (arms 3) for
  1.5 s, puff (head 1) for 250 ms.
- **2:** the solo gag, after 400 ms (`0x4137d0`).
- **3:** "Hey Santa!" (`0x413b4c`).
- **4:** baby voice (`0x413e40`).
- **5:** "fewer" (`0x413f20`).
- **7:** the fart gag (`0x413d64`).
- Activities 3, 4, 5 and 7 start after 600 ms.

Every elf also fidgets: x ± 2 px every 1.5–4.5 s (`0x41433c`).

**As the ball comes (left y ≤ 330):**
- **Dodge (`0x413834`):** if a dodger is set, it's the first ball, and that elf was going to
  fall, there's a 50% chance it doesn't. The fall count drops by one, the elf plays body
  animation 4, then `ElvesLaugh.wav`.
- **Scared (`0x4145a4`):** every standing elf except (first ball and activity 3 or 8),
  activity 6, or when the ball is in the gutter, first stops what it was doing
  (`0x4141d0`: body, head and arms animations and timers stopped, arms frame 0, talking
  off), then gets head 2 and arms cycling 6/7 every 100 ms, plus `ElfScream.wav`. (The
  test also ORs in `rand() % 2 < 0`, which is never true.) 200 ms after the roll ends, survivors go back to normal
  (`0x414510`).

**Knock-down (`0x414e64`, per close-up row the ball passes):**
- Each elf in that row that falls goes down immediately, or after the delay table's 500 ms.
- **The fall (`0x414d30`):** head and arms are hidden. The pose is random from body frames
  6, 7, 10 or 11. Velocity is (style × direction, −18) px per 30 ms tick with gravity +2
  (left view ÷ 4). Style is 1 → 0, 2 → 3, 3 → 8 px. The direction is −1 when mirrored.
- **Landing (`0x414cb4`):** back at its start height; dead pose 8/9, or 12/13 if it flew
  mirrored.

**Rake back (`0x417a00`):**
- Lying elves are cropped at the rake bottom + 10.
- Once the rake bottom is ≤ 210, they're clipped at y=194 and sink by (210 − bottom) / 3.
- In the left view: crop at the left rake bottom + 2; hide once it's ≤ 224.

The taunt sounds (`Taunt1b`, `Taunt2b`, `Taunt3b`, `GutterBall2b`) are played through tables;
see "Taunts" below.

→ `Gags.brs`, `Elves.brs`.

## Gags (phase 4b)

On a frame's first ball (`[0x4605bc]` = ball in frame, 0 or 1; advanced by `0x417f74`),
`0x414024` starts each elf's activity after a delay: smoking 1000–3000 ms, sign 400 ms,
everything else 600 ms. Every step below is a sprite timer (`0x4077c4(sprite, 0, ms, next)`).

Helpers:
- `0x412e70(elf, f)` arms frame; `0x413490(elf, f)` head frame; `0x4134d4` body frame
  (each sets the right and the left view).
- `0x407858(sprite, ms, first, count)` cycles `count` frames from `first` every `ms`
  (`0x412f18` for arms, `0x412ec8` for heads).
- `0x41353c(elf, anim, cb)` body animation; `0x4135ac(elf, anim, cb)` arms animation.
- Talking (the `Elf0 Talk` cast is a small open mouth drawn over the face, not a whole
  head): `0x407774(head, ms)` / `0x40d100` (play a voice then talk) set `[+0x1cc]` = ms
  (0 → 160) and start `0x4076e8`, which flips `[+0x3c]` between 0 and 1 every ms, using
  the frame's talking twin (`Elf0` ↔ `Elf0 Talk`). `0x40779c` stops it.

| Activity | Chain | What happens |
| --- | --- | --- |
| 2 sign | `0x4137d0` | arms cycle `Sign1a/1b`, `2a/2b` or `3/3b` (8 + 2·gagType) every 400 ms |
| 3 Hey Santa | `0x413b4c` → `0x413af4` → `0x413a8c` → `0x413a48` → `0x413a04` → `0x4138f8` → `0x4138a0` → back to `0x413a48` | elf 9 says HeySanta; after 1000 ms all turn round (head 3, body 2); 700 ms later a shared deadline is set 3000–4500 ms ahead, slap counter = 0, arms 14; 700 ms: body 3; then slaps (arms 14 / 0, 150 ms each) every 1000–1600 ms. Each slap plays SlapAss, or WhosyrDaddy once the deadline has passed (deadline then reset). Elf 9 plays ElvesLaugh on the first slap |
| 4 baby | `0x413e40` ↔ `0x413de4` | elf 9 sings ElfBaby every second dance (every 4 s); the others mouth along for 1000 ms (`0x413e18` stops it). All dance: body anim 5 + arms anim 0 (2000 ms), then again |
| 5 fewer | `0x413f20` / `0x413ee4` | elf 9 says Fewer every 2300 ms; elves 0–8 not holding a sign mouth along for 1850 ms, stop, again 100 ms later |
| 7 fart | `0x413d64` → `0x413d20` → `0x413d08`; others `0x413dca` → `0x413ca0` → `0x413c1c` → `0x413bd8` → `0x413bac` | fart elf (`0x4606dc` = 9): fart.wav, head 7; 450 ms: head 2 + body anim 6 (hop); 1000 ms: head 6 (blush). Others: 1200 ms; the partner (`0x4606e0`) says ElliotFarted; 1000 ms: partner laughs (ElvesLaugh), the rest talk at 100 ms; 560 ms: stop; 250–1450 ms: arms 15 (hold nose) |
| 6 special | `0x415a68` → 450 ms → `0x415a40` → 400 ms → `0x4158d8` | see below |

**The special elf (head-pop).** `0x4158d8` is the rods letting go after a set-down. For
each standing elf with activity 6:
- first ball (fresh rack): `0x413ffc` (arms 0, head cycles `BloodyNeck1/2` every 170 ms),
  its rod switches to `OneRackerHead` and runs anim 0 (up 8, down 8, hold 200 ms) with
  Bounce.wav; `0x415848` repeats that twice more, then runs anim 1 (up 8, hold 200 ms,
  then 24 × 12 px up every 30 ms) with HeadPop.wav. Its left-view rod is left out of the
  normal rise (`0x4157d8`). Rackpins.wav is skipped that time.
- second ball: `0x41523c(i, 1)` shows `OneRackerHead` straight away and the rod rises
  normally, still holding the head; the neck keeps bleeding.
The lift (`0x415b80`) puts every rod back to frame 0.

→ `ElfGags.brs`.

## Santa (phase 4c)

Santa's frames: 0 `Santa1`, 1 `Santa2`, 2 `SantaJoy`, 3 `SantaWalkBack`. Home spot (layout):
(100, 610), mostly below the screen. `0x406c00` puts a sprite back on its home spot.

- **Next ball (`0x418008` → `0x4178c4`):** home, frame 0, then moves (0, −6) per 60 ms tick,
  72 px up (the aiming spot).
- **Throw (`0x4177f0`, from OK):** moves (0, −10) per 30 ms tick, 100 px up. Per step
  (`0x417770`): once 60 px up, frame 1 and the ball is thrown (`0x41753c`). At the top
  (`0x417748`), 800 ms later frame 0 (`0x417734`).
- **After the roll (`0x416b00`):** `[delay + 500 ms]` → `0x4128d4`: `0x4176bc`, then 1000 ms
  later the pinsetter (`0x415600`). `0x4176bc`: if no elf is standing (`0x412c30`, a strike or
  spare), anim 0 (hop, frame 2: 4 × −5 px, 4 × +5 px, 30 ms each, then 30 ms; 4 times) with
  `HoHoHo.wav`, then `0x4176a0`; otherwise straight to `0x4176a0`. `0x4176a0`: 300 ms →
  `0x41768c`: anim 1 (walk back, frame 3: 4 × +8 px at 30 ms, then 140 ms; 6 times).

→ `Santa.brs`.

## Taunts (phase 4c)

The taunt sounds are used after all, through tables: `0x458874` = [`Taunt1b`,
`GutterBall2b`], `0x45887c` = [`Taunt2b`, `Taunt3b`]. The speaker is the first standing elf
counting down from 9 that isn't the special elf (activity 6). `[0x460690]` = taunted this
ball (cleared at each aim start, `0x412768`).

- **After the second ball (`0x4124f8`, gives the delay above):** k = 1 if the ball was in
  the gutter (`[0x460597]`), else 0. k = 0 only once a game (`[0x460698]`); k = 1 every
  time. The elf says table[k] 1200 − 400·k ms later (talk 100 ms for k = 0, 160 for k = 1),
  and the delay is that + 1500 ms.
- **While aiming the second ball (`0x412768`):** a 1 s timer (`0x4126f8`); if still aiming
  (`[0x45886d]`, cleared on the throw) and 5000 ms have passed, `0x412618`: at most twice a
  game (`[0x4606a4]`), a random line not yet used, talk 100 ms.

Every elf voice line in the original (`0x40d100` callers) talks at 100 ms; only the
mouthing-along (`0x407774(head, 0)`) uses the default 160 ms.

→ `ElfGags.brs` (`taunt*`).

## Critters (phase 4c)

All in the left view, created after `LeftSceneTop` and before `LeftBall04` (the front ball)
and `Santa`: `Deer`, `DeerHead` (linked to the deer at `+0xcc`, so it moves with it),
`DeerBall`, `Turd00`–`02`, `Kalvin`, `Bird`. Home spots (layout, all off the left edge):
Kalvin (−32, 310), Bird (−40, 140), Deer/DeerHead (−45, 240), DeerBall (−50, 240),
turds (−50/−50/−70, 240).

Sprite engine helpers: `0x406c00` home spot; `0x408908`/`0x408924` show/hide;
`0x40806c`+`0x407834` stop the animation and its timers; `0x406868` hit test (opaque
areas overlap); `0x406970` straight flight, ticked by `0x406ac4`: progress 0–10000 grows by
10000/a per tick of t ms, from b% on it slows to ×2/3 per tick (not under 100), the callback
runs once at d%.

**Kalvin** (`[0x460748]` kind: scenario 2 → 0 frog, 8 → 1 bunny; first ball only):
- Frames: 0–2 `Kalvin Hop A/B/C`, 3–5 their RX, 6 `KalvinDead`, 7–9 `Bunny1–3`, 10–12 their
  RX. Animations 0–5 (frog) and 6–11 (bunny): hops of 7 steps (dy −10 −5 −2 0 +2 +5 +10,
  30 ms each, the landing held 800 or 1600 ms), 10 px per step (9 / 8 in anims 1 and 2):
  0 = R R L R, 1 = R R(9), 2 = R R(8), 3 = L L R L, 4 = L L, 5 = a quick hop left 12 px a
  step, 6 times (the escape, off the lane).
- `0x4163d4`: bird home and hidden, Kalvin home and hidden, "passed" = 1, bird-done = 0;
  check line y = Kalvin's y (310), "passed" line 10 px above; 2400–3400 ms later the first
  hop (`0x415ddc`); "passed" = 0.
- `0x415ddc`: shown; x < 160 → anim base + rand 0–2, else base + 3 + rand 0–1; the frog
  croaks (`FrogCroak.wav`). When it ends, 100 ms → `0x415eb0`: the bunny drops the next turd
  (random frame 0–2) at its spot if |x − 160| < 60 and fewer than 3 are out; next hop.
  Turds stay for the rest of the game.
- Each left ball step (`0x416288`), while not passed and bird-done = 0: once the ball's
  y ≤ 310, if it overlaps Kalvin: the frog with |Δx| < 10 is squashed (frame 6,
  `FrogUh.wav`); anything else → `0x4160f4` at once. Ball y ≤ 300 → passed.
- `0x4160f4` (end of the roll, or that hit): if Kalvin is out and bird-done = 0: not dead →
  anim base + 5, frog croak; dead → the bird from home, frames 0–2 every 200 ms, flies to
  (Kalvin x, y − 10) (tick 20 ms, a 30, slows from 80%, callback at 100%) with
  `BirdDie.wav`. Then bird-done = 1. On landing (`0x4160c0`): frame 2, 200 ms, frame 2, 200
  ms, then (`0x415fc8`) Kalvin is hidden and the bird flies home with it (frames 3–5
  `BirdFrog1–3`, tick 50 ms, a 30, no slowing) with `BirdDie.wav` again.

**Deer:**
- Game start (`0x412e08`): home, head frame 0, `[0x4606ac]` = 1–5 (random), out/hit = 0.
- Each set-down (`0x418008`), if the frame index ≥ `[0x4606ac]` and it isn't out
  (`0x412d90`): home, shown, anim 0 (frames 0–2 × 8, +4 px, 100 ms each: 96 px in 2.4 s),
  head frame 0; 400 ms later (`0x412d5c`) out = 1 and the head looks (frame 1,
  `DeerHeadLook`).
- The head turns away (frame 0) when the ball passes y 330 and when the rods grab; it looks
  again at Santa's reaction and after the lift.
- Hit (`0x417074` → `0x412cc8`): the ball enters the left gutter, the deer is out and not
  yet hit, and the aim stop was 0 (far left). `0x416fac`: the balls are hidden, `DeerBall`
  (frames `Ball50`, `Ball40`, `Ball30`, `Ball30Snow`) appears at the ball, `BowlDrop.wav`,
  anim 0 (8 steps of 40 ms up and back, −72 px) → `0x416f5c`: elves unscared, head hidden,
  deer anim 1 (`DeerFall` 1000 ms, `DeerDead`), `hit.wav`, ball anim 1 (10 steps down into
  the snow, +80 px) → 1500 ms → `0x416f10`: the ball is scored (0 pins) and `0x4160f4`; 500
  ms → Santa's reaction. No pins/gutter sound and no taunt that ball. The dead deer stays for
  the rest of the game.

→ `Critters.brs`.

## Still to decode

Nothing for phase 4.

