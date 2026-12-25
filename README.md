# Mog Tent

Pitch a furnished tent in the starter fields of all three nations, bring your squad inside and settle in around the fire. Choose from seven styles each time you make camp.

**Mods → Add from GitHub → `35MillInteractive/mog-tent`** · [Release notes and checksum](https://github.com/35MillInteractive/mog-tent/releases/tag/v0.3.0)

![Windurst tent with the fire and seating area](previews/Windurst.jpg)

## Version 0.3.0

- **New: camp in six starter fields.** West and East Ronfaure, North and South Gustaberg, West and East Sarutabaruta.
- **The old test tent in South Gustaberg is gone.** A permanent tent from our first tests was still standing there. The update takes it away, and the mod no longer changes any zone or path file.
- **Pack from anywhere.** Walked off to another field? `!mogtent pack` still works. Pack before you pitch a new tent.
- **Clearer spots.** The tent refuses a place where a rock or cliff would stick through the floor or the ramp, and says so.
- **Smaller download:** about 9 MB instead of 21.

From 0.2.17:

- **New: the fire flares up when you feed it** and lights up everyone around it for a few seconds.
- **New: solid furniture.** You walk around the hearth and the stations instead of through them. If anything ever pushes you into the furniture, the tent puts you back on the rug.
- **The camera stays inside the tent.** It could slip out through the cloth before.
- **Fixed:** a mage backing away from a fight at the ramp could stop under the edge of the floor to cast.

From 0.2.15:

- **Upgrade your gear to +1 with Camp Points.** Trade one piece to a station, or click the station and pick one from your bag. Your squad mate names the price and asks first. It always works, and no crafting levels are needed.
  - **Blacksmith:** weapons, metal armor and shields
  - **Tanner:** leather, cloth and bone armor, capes and belts
  - **Geologist:** rings, earrings and necklaces
- 1,415 pieces up to level 75, from 3 to 199 points. A crafter's name stays on the gear. Augmented, Rare and Exclusive items can't be upgraded.
- **Supplies:** bolts and bullets at the Blacksmith, arrow quivers at the Tanner.
- **No more gaps in the firelight.** The light is now one closed layer right on the surface.
- **More to say at the stations.** The tent has more lines of its own. With [Squad Chatter 4.3.3](https://github.com/35MillInteractive/squad-chatter/releases/tag/v4.3.3) and its AI on, your mates use their own words.
- **Fixed on v0.5:** a healer could back up under the edge of the floor during a fight at the ramp.

From 0.2.14:

- **Fixed: a giant see-through tent around the camp.** The firelight on the tent walls was drawn five times too big. It now sits on the tent itself.

From 0.2.13:

- **Fixed: the game froze right after pitching the tent.** 0.2.12's new flickering light on the tent walls made the game loop forever. If you have 0.2.12, please update.

New since 0.2.11:

- **New: the tent reacts to the campfire.** Walls, roof, rugs and furniture glow and flicker with the fire, softer by day and stronger at night.
- **New ramp.** Planks, rails and carpet run all the way up to the tent. This should also remove the dark band at the foot of the ramp.
- **81 more kinds of junk** for the Hungry Hearth: beastman gear, wings, stingers and more.
- **Ore, logs, thread, cloth and seeds burn too, but only when you trade them in.** Clicking the fire never offers to burn them. Cheap ones go in bundles, like 6 Copper Ore for 1 point.
- Trade something that isn't junk along with the rest, and the fire takes the junk and leaves the other items alone.

From 0.2.11:

- **New: the Hungry Hearth.** Click the campfire to burn junk drops such as hides, horns and shells for Camp Points. It shows what it would take and asks first. You can also trade it just a few.
- **New: camp stations.** Click the Cook for food, the Brewer for potions and medicine, or the Geologist for crystals. You pay with Camp Points. No crafting levels needed.
- **New: the Camp Desk.** Choose which squad mate works which station. The tent remembers it.
- **Station workers answer in party chat, in gold.**
- Use Squad Chatter 4.3.2 or newer with this version.

From 0.2.10:

- **Fixed: squad mates under the floor.** With Forever's own squad **Camp** set inside the tent, mates ran back to that spot at ground level and stood under the deck. The camp spot now moves to the foot of the ramp and tells you so. Your squad, its puller and the monsters it brings all stay on open ground.
- **New: camp and cushions together.** With that camp on, squad mates that are characters come in and sit by the fire while you are in the tent. They get up again to pull or fight. Classic mates on v0.4.28 wait at the ramp.
- **Fixed: bottle glows.** They were hidden inside the glass. Each one now shines on the front of its bottle, in that bottle's colour.

From 0.2.9:

- **New: the campfire gives off light.** It warms you, your squad and anyone else standing in the tent, flickers, and is stronger at night. It goes out when you pack. Too dark or too bright? See `/mogcamp light` below.
- **Fixed: the lights.** Lantern, crystal, brazier, pot and bottle glows were floating on or outside the tent walls. Each one now sits on its own object inside, in all seven styles.

From 0.2.8:

- **Fixed: updating Forever with a tent installed.** After Forever updated to v0.5.7, 0.2.7 could stop with "External edit" on South_Gustaberg.nav. 0.2.8 handles that.

From 0.2.7:

- **Forever v0.5.7.** Mog Tent now works with both v0.4.28 and v0.5.7.
- **Every squad mate gets a seat.** On v0.5.7 your mates are full characters. They now walk up the ramp, take their cushions and sit by the fire. The same goes for New mates on v0.4.28, who used to stand around.
- **They stay themselves.** Mates rest when you `/heal`, get up for a fight and follow you when you leave. A mage low on MP takes its cushion first, then kneels there to rest.

Tent size, floor, styles and [Squad Chatter](https://github.com/35MillInteractive/squad-chatter) camp talk are unchanged from 0.2.6. Use Squad Chatter 4.3.3 or newer with this version. **This version passed our tests and still needs in-game confirmation.**

**To update:** pack your tent (skip this on 0.2.12, which can freeze near the tent), close the game and servers, then use **Mods > Check for mod updates**. If the list looks the same, click **Refresh**. Moving from Forever v0.4.28 to v0.5.7? Update Mog Tent to 0.3.0 first, then update Forever.

## First camp

1. Use XI Forever Offline v0.4.28 or v0.5.7 on Windows with the server and Ashita client on the same machine and Pivot configured. This experimental mod is for offline play only. Back up your kit before testing.
2. Stop the game and servers. In Forever's **Mods** page, add the GitHub repository `35MillInteractive/mog-tent`. Confirm Mog Tent is on. The launcher sets up the overlay, server module and MogCamp startup automatically. Keep the standard sibling Ashita and server folders. Other tent prototypes must be off.
3. Start the server and game normally and enter one of the six fields: West or East Ronfaure, North or South Gustaberg, West or East Sarutabaruta. The MogCamp startup message says 0.3.0.
4. Stand on open, fairly level ground, idle and dismounted. Type a command below. When the mark appears, walk clear with your whole party within 45 seconds. If the approach fails, turn toward higher ground or move to flatter terrain away from enemies, rocks and cliffs.
5. Walk up the ramp and enter. Eligible squadmates take the five cushions: first those with a station from the Camp Desk, then the rest. Leaving or drawing aggro releases them. They can settle again when the fight ends if you're still inside.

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
- `!mogtent points` shows your Camp Points. `!mogtent desk` opens the Camp Desk.
- `/mogcamp light 150` sets the campfire's brightness, from 0 to 400. Normal is 100.
- `!mogtent status` checks the active camp and requests a sync.
- `!mogtent pack` removes the current tent once everyone is clear. It also works from another zone. Pack before switching styles, quitting or disabling the mod.

## Nation interiors

The three nation tents use 2048 × 2048 texture sheets for sharper rugs and banners. These previews are development renders. In-game lighting and texture filtering can differ.

| Bastok | San d'Oria |
|---|---|
| ![Bastok interior](previews/Bastok.jpg) | ![San d'Oria interior](previews/Sandoria.jpg) |

## What to test

Check the ramp seam at different pitches, rotate the camera on the way down, and check the rug patterns up close. Try moving and packing each style. Leave the zone, come back and check that the floor, tent and ramp line up. **The ramp can still leave a gap on some terrain.** If you see it, use `/mogcamp` at the ramp edge and again at the deck lip. Include the style, coordinates, facing and a screenshot in [a report](https://github.com/35MillInteractive/mog-tent/issues). Remove personal details from logs before sharing.

## Compatibility and removal

The release includes the native **MogCamp.dll** Ashita plugin, a server Lua module, original art and patches. Startup adds a marked `/load MogCamp` line to the primary Forever script and removes it on disable. The plugin coordinates runtime collision changes with your local server, and burns the campfire by filling one of the game's own light slots. If it doesn't recognise those slots, the tent works as before without the light. The installer checks the original model files and mappings and builds a Pivot overlay locally. Since 0.3.0 it changes no zone or navigation file; updating from an older version puts the original South Gustaberg navigation file back. No complete client DAT files are supplied. It also adds two small text files with campfire scenes for Squad Chatter. The installer uses 14 model slots, so other mods using those slots can conflict. A baseline or overlay mismatch means you should stop and check compatibility before proceeding.

To remove, pack the tent, shut down the game and servers, then disable Mog Tent in Mods. Keep the launcher's backups for rollback. If the client refuses a sync, check MogCamp output before trying again.

Every light of all seven tents and ramps was run with the game's own code in a test program. The release passed terrain and squad replays, camp scenes with real squad mates on a Forever v0.5.7 test server, and clean install, upgrade, reapply, disable and rollback checks on disposable kit copies. For version 0.3.0 the server picked 240 spots across the six fields, and each was tried on the real ground with the game's own movement code in a test program. It also went through a full update and PLAY on a copy of a played world. Live client verification of version 0.3.0 is pending. This is an unofficial community playtest. Use a normal character. Forever warns that playing with mods can permanently remove the shield on Hardcore or Randomized characters.
