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

## Still to decode (phase 4)

- Elf reactions as the ball approaches: `0x412d2c`, `0x413834`, `0x4146b8`, called once
  the left ball's y ≤ 330.
- Hits as the ball passes each close-up row: `0x414e64`.
- Fall animations: `0x414570` and the `0x458b54`/`0x458e24` tables.
- Santa's reactions (`0x4176bc`, `0x4176a0`) and the taunts and voices.
