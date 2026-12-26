<div align="center">

<img src="thumbnail.png" alt="Rows of belts with a minus and a plus button" width="144">

# Belt Rows

**Build transport belts in rows, up to 32 belts wide.**

![Factorio 2.1](https://img.shields.io/badge/Factorio-2.1-orange)
![Version 0.0.2](https://img.shields.io/badge/version-0.0.2-blue)
[![License: MIT](https://img.shields.io/badge/license-MIT-green)](LICENSE.txt)

</div>

Concrete can be placed in large areas, belts only one at a time. With this mod you change the width of a belt with the same keys as for concrete.

## Usage

1. Take a transport belt in your hand.
2. Press **+** or **-** to change the width, from 1 to 32 belts. The complete row is shown at the cursor, with the width and the number of belts you have left.
3. Build and drag as usual.

The keys are those of *Larger / Smaller tile building area* in the control settings.

- **Turns:** press R at the end of a row and go on from there. All belts are led around the corner without crossing each other.
- **Upgrades:** build over existing belts. **Ghosts:** hold Shift, as usual.
- **Undo** removes everything built in one drag.
- If you run out of belts, the row is built as far as they last.
- Works with the belts of Space Age and of other mods.

## Installation

Install it from the mod browser in the game, or by hand:

1. Download `belt_rows_0.0.2.zip` from the [latest release](https://github.com/LordMauldascha/Factorio-Belt-Rows/releases/latest).
2. Move the zip file into your Factorio `mods` folder. Do not extract it.
   - Windows: `%APPDATA%\Factorio\mods`
   - Linux: `~/.factorio/mods`
   - macOS: `~/Library/Application Support/factorio/mods`
3. Restart Factorio.

Requires Factorio 2.1. Works with and without Space Age.

## Good to know

- With a width of more than 1, the belts stay in your inventory and you hold a preview of the row. While a window is open you hold the belts themselves, so that you can still move them to a chest.
- With an even width, the additional belt is on the right.
- A belt of the row that is blocked is shown in red. A click then builds nothing, but when you drag across an obstacle, the free belts continue and the blocked ones leave a gap. Rows do not go underground.
- Dragging never replaces belts that run in another direction, undergrounds or splitters. A single click can rotate belts.
- After a turn, go at least the width of the row before the next one.

## Feedback

Found a bug or have an idea? [Open an issue](https://github.com/LordMauldascha/Factorio-Belt-Rows/issues).

## License

[MIT](LICENSE.txt). Factorio artwork is not covered, see [NOTICE.txt](NOTICE.txt).
