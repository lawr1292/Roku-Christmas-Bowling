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
| 2 | Lane scene laid out from the original `PARMS` / `CASTS` data | ⏳ |
| 3 | Aim / power / throw with the Roku remote | ⏳ |
| 4 | Ball physics, elf collisions & reactions | ⏳ |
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

### Phase 1 controls (asset browser)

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
| `NVDCASTFILE/CASTS` | `The NStorm Cannon Rules!` | sprite/cast table (202 × 116-byte records) |
| `NVDPARMFILE/PARMS` | `NV us, you strange little monkey!` | scene layout: per-scene sprite positions |

Notes:
- Palette index 255 (pure white) is the transparency key. Off-white detail such as Santa's
  beard uses a different index, so keying it out is safe.
- Name prefix `#4` means the engine also makes a ¼-size copy at runtime (140×260 elf
  frames → 35×65 for elves far down the lane). `…RX` cast entries are mirrored copies.
- The original's sounds are mostly 8-bit 11 kHz mono. The build converts them to 16-bit
  44.1 kHz PCM WAV for Roku's `SoundEffect` node.

## Layout

```
roku/                 the Roku app (zipped as-is)
  manifest
  source/main.brs
  components/         SceneGraph components
  images/game/        (generated) PNGs
  sounds/             (generated) WAVs
  assets.json         (generated) index of every asset
tools/
  extract_assets.py   exe -> PNG/WAV
  build.py            extract, zip, sideload
build/extracted/      (generated) untouched originals + raw CASTS/PARMS
```
