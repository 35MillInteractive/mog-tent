# Mog Tent

Pitch a furnished tent in South Gustaberg, bring your squad inside and settle in around the fire. Choose from seven styles each time you make camp.

**Mods → Add from GitHub → `35MillInteractive/mog-tent`** · [Release notes and checksum](https://github.com/35MillInteractive/mog-tent/releases/tag/v0.2.5-B3)

![Windurst tent with the fire and seating area](previews/Windurst.jpg)

## Version B3 (0.2.5.4 in Forever)

Pack your tent and close the game and servers before using **Mods > Check for mod updates**. B3 restores the animated hearth and seven separate potion lights. The effects use fixed local distances and sizes. Each light follows its bottle's height. A local shadow flag change targets the dark fringe on the tent and ramp. Please check the hearth from outside and the bottles from inside, then rotate the camera around the deck. These visual changes still need in-game confirmation. The previews below show the earlier lighting. The ramp, tent size, seating and collision are unchanged.

## First camp

1. Use XI Forever Offline v0.4.28 on Windows with the server and Ashita client on the same machine and Pivot configured. This experimental mod is for offline play only. Back up your kit before testing.
2. Stop the game and servers. In Forever's **Mods** page, add the GitHub repository `35MillInteractive/mog-tent`. Confirm Mog Tent is on. The launcher sets up the overlay, server module and MogCamp startup automatically. Keep the standard sibling Ashita and server folders. Other tent prototypes must be off.
3. Start the server and game normally and enter **South Gustaberg**. The MogCamp startup message should say 0.2.5 B3. The tent package is 0.2.5.4.
4. Stand on open, fairly level ground, idle and dismounted. Type a command below. When the mark appears, walk clear with your whole party within 45 seconds. If the approach fails, turn toward higher ground or move to flatter terrain away from enemies.
5. Walk up the ramp and enter. Eligible squadmates take the five cushions in party order. Leaving or drawing aggro releases them. They can settle again when the fight ends if you're still inside.

| Style | Command | Also accepts |
|---|---|---|
| Cozy | `!mogtent` | `cozy` |
| Frostveil | `!mogtent frost` | `frostveil` |
| Briarwood | `!mogtent briar` | `briarwood` |
| Rosecourt | `!mogtent rose` | `rosecourt` |
| Bastok | `!mogtent bastok` | `bast` |
| Windurst | `!mogtent windy` | `windurst` |
| San d'Oria | `!mogtent sandy` | `sandoria`, `san` |

**One tent at a time.** Camp lasts one Vana'diel day (57 minutes 36 seconds). Walk clear before expiry. Only the owner can change the camp.

- `!mogtent move` marks a new location for the current style. Stand outside the old camp first.
- `!mogtent cancel` cancels a pending mark.
- `!mogtent status` checks the active camp and requests a sync.
- `!mogtent pack` removes the current tent once everyone is clear. Pack before switching styles, quitting or disabling the mod.

## Nation interiors

The three nation tents use 2048 × 2048 texture sheets for sharper rugs and banners. These previews are development renders. In-game lighting and texture filtering can differ.

| Bastok | San d'Oria |
|---|---|
| ![Bastok interior](previews/Bastok.jpg) | ![San d'Oria interior](previews/Sandoria.jpg) |

## What to test

Check the ramp seam at different pitches, rotate the camera on the way down, and check the rug patterns up close. Try moving and packing each style. **The ramp can still leave a gap on some terrain.** If you see it, use `/mogcamp` at the ramp edge and again at the deck lip. Include the style, coordinates, facing and a screenshot in [a report](https://github.com/35MillInteractive/mog-tent/issues). Remove personal details from logs before sharing.

## Compatibility and removal

The release includes the native **MogCamp.dll** Ashita plugin, a server Lua module, original art and patches. Startup adds a marked `/load MogCamp` line to the primary Forever script and removes it on disable. The plugin coordinates runtime collision changes with your local server. The installer checks the original zone, model files, mappings and navigation data, builds a Pivot overlay locally and backs up the server navigation file. No complete client DAT or navigation files are supplied. The installer uses 14 model slots, so other mods using those slots can conflict. A baseline or overlay mismatch means you should stop and check compatibility before proceeding.

To remove, pack the tent, shut down the game and servers, then disable Mog Tent in Mods. Keep the launcher's backups for rollback. If the client refuses a sync, check MogCamp output before trying again.

The release passed terrain and squad replays plus clean install, upgrade, reapply, disable and rollback checks on disposable kit copies. Live client verification of version B3 is pending. This is an unofficial community playtest. Use a normal character. Forever warns that playing with mods can permanently remove the shield on Hardcore or Randomized characters.
