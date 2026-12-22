# Elf Bowling for Roku 🎅🎳

A personal, non-commercial Roku port of **Elf Bowling** (1999, NStorm / NVision Design),
written in BrightScript + SceneGraph and built around the game's original art and sound.

> **No game assets are included in this repository.**
> The original graphics, sounds and executable are © 1999 NVision Design, Inc. This repo
> contains only code. To build the app, you need your own copy of `elfbowl.exe`, and the
> build script pulls the assets out of it on your machine. The extracted files are
> git-ignored. Please don't commit them, and please don't publish builds.

## Status

| Phase | What | State |
|---|---|---|
| 1 | Asset extraction + build/sideload pipeline + asset browser | ✅ |
| 2 | Lane screen laid out from the original layout data + multiplayer-ready scoring | ✅ |
| 3 | Aim sweep, throw, ball roll, knock-down, pinsetter and sweeper, all taken from the original's code | ✅ |
| 4a | Elves fly and get knocked out, scared reactions, the dodge, smoking, fidgeting, rake wipes them into the pit | ✅ |
| 4b | The 10 per-frame gag scenarios with voices (Hey Santa, the fart gag, the rear slap, the head-pop…) | ✅ |
| 4c | Santa's walk, hop and HoHoHo, the elf taunts, the critters (frog, bunny, bird, deer) | ✅ |
| 5 | Scoring, title screen, menus | ⏳ |
| 6 | Multiplayer (see below) | ⏳ |

## Planned: multiplayer (1–8 players)

Kept deliberately simple; no names, no new artwork.

- **Players are told apart by Santa's coat colour.** Recoloured at build time by swapping
  the coat's palette entries in the original sprites. Colours: red (original), blue, green,
  yellow, purple, orange, white/silver, black. Similar shades are kept apart, and red/green
  aren't used next to each other.
- **"How many players?" screen** before the game starts.
- **Standard rotation:** each player bowls a full frame, then the next player is up.
- **One scorecard** in the original position. It shows the current player's scores, with a
  small swatch in their coat colour.
- **Turn handover:** the scorecard switches and the next player's Santa appears. No extra
  screen, sound or animation, to stay faithful to the original.
- **Final standings screen:** ranked list of coat swatches and total scores.

Scoring code tracks a list of players from phase 2 onward, so multiplayer is an addition,
not a rewrite.

## Future ideas

- Short game option (5 frames), useful for 8-player games.

## Build

Requires Python 3.8+.

```bash
pip install -r requirements.txt

# first time: extract assets from your copy of the game, then package
python tools/build.py --exe path/to/elfbowl.exe

# later builds (assets already extracted)
python tools/build.py
```

The output is `dist/elf-bowling.zip`.

## Install on your Roku

1. **Turn on Developer Mode.** On the Roku remote, press **Home ×3, Up ×2, Right, Left,
   Right, Left, Right**. Accept the agreement, set a password, and note the IP address.
2. **Sideload.** Either:
   - open `http://<roku-ip>` in a browser, sign in as `rokudev` with your password, and upload
     `dist/elf-bowling.zip`, or
   - `python tools/build.py --deploy --host <roku-ip> --password <your-password>`
     (you can also set `ROKU_HOST` / `ROKU_PASSWORD` as environment variables).

The app shows up as **Elf Bowling** under your streaming channels.

### Controls

| Remote | Action |
|---|---|
| OK | stop the aim light and throw (after the last frame: new game) |
| ✱ | new game |

How a throw works (taken from the original's code): a light sweeps back and forth across
the 15 red arrows on the lane. It moves half an arrow per step, so it alternates between an
arrow lit yellow and the two arrows either side of a gap lit half (orange). Press OK to
throw from wherever it is. The ball rolls over the lit spot, so the centre sends it straight
at the head elf and the outer arrows send it into the gutter.

### Asset browser (from phase 1)

The app now opens on the lane screen. To open the asset browser instead, run this from a
computer on the same network:

```bash
curl -d "" "http://<roku-ip>:8060/launch/dev?scene=assets"
```

| Remote | Action |
|---|---|
| ◀ / ▶ | previous / next image |
| ▲ / ▼ | previous / next sound |
| OK | play sound |
| ✱ | switch the backdrop between dark and white, to check transparency |

## How the original stores its data

The game is a Borland C++Builder program. Everything is embedded as custom Win32 resources:

| Resource | Magic string | Contents |
|---|---|---|
| `NVDPACKFILE/PACKEDFILE` | `NVD Rules!` | 173 zlib-compressed files: 141 8-bit BMPs, 32 WAVs |
| `NVDCASTFILE/CASTS` | `The NStorm Cannon Rules!` | frame cache: size and crop box of each bitmap and its runtime copies |
| `NVDPARMFILE/PARMS` | `NV us, you strange little monkey!` | sprite layout: name, centre x/y on the 640×480 screen, flags. Exported to `roku/layout.json` |

Notes:
- Palette index 255 (pure white) is the transparency key. Some details, such as the elves'
  hat trim, use that same white, so the build only makes white that's connected to the
  sprite's edge transparent. White that's fully enclosed stays white. Snowflakes are the
  exception, because their gaps really are see-through.
- Scenery and animation frames the original draws flipped are listed as `…RX` in CASTS.
  The build pre-renders those flipped copies (`LeftSceneBottomRX.png` and so on), because the
  Roku doesn't flip images given a negative scale.
- The 640×480 game is scaled 1.35× into Roku's 90% "action safe" area, so TVs that crop
  the edges (overscan) don't cut it off. To change this, edit `StageFit()` in `GameScene.brs`.
- Name prefix `#4` means the engine also makes a ¼-size copy at runtime (140×260 elf
  frames → 35×65 for elves far down the lane). `…RX` cast entries are mirrored copies.
- The game screen is split in two. The left half is the long view down the icy lane from
  behind Santa, and the right half is a close-up of the elves at the far end. All the
  tweakable placement numbers are in `ElfPlacement()` and `SantaStand()` at the top of
  `GameScene.brs`.
- Positions the original computes in code were measured from a screenshot of the original:
  the 15 aim arrows (12 px apart, just under the centre arrow), both elf formations, and
  Santa's aiming spot, where only his hat and head show at the bottom of the lane. He rises
  to throw and sinks again while the rake resets the elves.
- Sprites are drawn in the layout data's order. That's how the original hides both parked
  rakes: the top scenery and the back wall are drawn over them. The layout data also marks
  the top scenery as transparent, which is why the tunnel opening is black.
- The gameplay is reproduced from the original's code, which was disassembled with
  `tools/reverse/rx.py`; [`tools/reverse/NOTES.md`](tools/reverse/NOTES.md) has the
  details and addresses.
  - **Which elves fall:** comes from the original's own table, decided at the moment of
    the throw.
  - **The ball:** moves step by step exactly as the original's does.
  - **After each ball:** the rods lift the elves still standing, the rake sweeps away the
    fallen ones (in both views), and the rods set the elves back down.
- The original's sounds are mostly 8-bit 11 kHz mono. The build converts them to 16-bit
  44.1 kHz PCM WAV for Roku's `SoundEffect` node.

## Layout

```
roku/                 the Roku app (zipped as-is)
  manifest
  source/main.brs
  components/game/    lane screen (GameScene), scoring (Scoring.brs), throw maths (Throw.brs),
                      gag logic (Gags.brs), elf layers and actions (Elves.brs)
  components/         asset browser
  images/game/        (generated) PNGs
  sounds/             (generated) WAVs
  assets.json         (generated) index of every asset
  layout.json         (generated) original sprite positions per screen
tests/
  run_tests.py        runs the tests
  sim/                whole-game simulations (the real game code, a fake clock)
  rules/              detailed rule checks, run only when asked for:
    scoring_test.brs    scoring rules
    throw_test.brs      aim sweep, knock-down tables, ball roll
    gags_test.brs       gag roles, who gets scared, how elves fall
tools/
  reverse/            disassembly helper + notes on the original's logic
  extract_assets.py   exe -> PNG/WAV
  build.py            extract, zip, sideload
build/extracted/      (generated) untouched originals + raw CASTS/PARMS
```

## Tests

Everything runs off-device with the [`brs`](https://github.com/sjbarag/brs)
BrightScript interpreter:

```bash
npm install -g brs
python3 tests/run_tests.py           # whole-game simulations
python3 tests/run_tests.py --rules   # the detailed rule checks, when asked for
```

The simulations are the everyday check that the game works. They need the
assets built first (`tools/build.py --exe elfbowl.exe`) and take a few minutes. They play full games with the real game code: every
gag scenario, a perfect game, an all-gutter game, the dodge, the frog squash
and the deer, checking that each game finishes with a sane score, every
knocked-down elf ends up lying down, and the expected sounds play.

The rule checks (`tests/rules/`) go through the scoring rules, the knock-down
tables and the ball's path in detail. They take seconds and need no assets, but
they're a separate suite, only run when you ask for it.
