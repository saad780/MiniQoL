# Mini QoL authorship and third-party notices

The combined software distribution is GPL-3.0-only. The full GPL version 3 is
included in `LICENSE`. Existing MIT notices and the upstream public-domain
dedication below remain intact. These software licenses do not relicense game
artwork, trademarks, or assets whose rights are separately identified.

## Original Mini QoL work

Copyright (c) 2026 saad780. The MiniQoL shell, runtime, panel, NPC shortcuts,
integration adapters, tests, build/install tools, Gearwise, XP Counter and the
original parts of Wayfinder were developed by saad780. Original work is offered
under GPL-3.0-only for this distribution, except Gearwise, whose existing MIT
license is retained. Contributions below are not claimed as original Mini QoL
work.

The packaging changes made on 2026-11-05 and 2026-11-07 wrap component Lua files
in the MiniQoL runtime, relocate resource paths, consolidate manifests, bridge
component settings, and add a unified panel and NPC shortcuts. Sources under
`src/Modules` are the editable inputs; `MiniQoL/Modules` contains generated
adaptations. Generated Lua adapters are marked in their headers.

## Profession skill thresholds

- `Professions/Thresholds.lua` contains yellow and grey skill thresholds
  adapted from [SkillUp Forever 1.16.0](https://github.com/cjber/skillup-forever/blob/95548cc486499cbc779290654d366399d1664ba6/Data/Thresholds.lua)
  by cjber and contributors, GPL-3.0-or-later. The thresholds come from the
  WoW Forever 1.60.1.71139 client tables via [wago.tools](https://wago.tools).
  Mini QoL retains two thresholds per spell and supplies its own recipe UI.
- The optional Working Overtime estimate follows SkillUp Forever 1.21.1's
  measured rank-five multiplier and extrapolation for the lower ranks.

## Terminal

World Codex adapts the fuzzy scorer from Terminal 1.13.0 by pjeli. The MIT
license and copyright notice are in `WorldCodex/LICENSE-Terminal.txt` in the
source and packaged addon.

## ForeverDB

World Codex imports fact tables from the GPL-3.0
[ForeverDB release export](https://github.com/foreverfraddons/forever-db/releases/latest).
The bundled subset covers recipes and teaching sources, client-listed items,
spells, talents, and maps. `tools/refresh_codex.py` records the client build,
asset date, and SHA-256 in the generated `WorldCodex/Catalog.lua`. The full
upstream data and pfQuest notices are in `WorldCodex/LICENSE-ForeverDB.txt`
and `WorldCodex/LICENSE-ForeverDB-pfQuest.txt`.

## Peddler

- Original author: Cartas @ Bloodfang-Classic, with upstream contributors.
- Upstream: https://www.curseforge.com/wow/addons/peddler
- Upstream license: https://www.curseforge.com/wow/addons/peddler/license
- Upstream dedication, verified 2026-11-07: "This work is dedicated to the public domain."
- Included version: 9.1-forever.3, based on Peddler 9.1; code and `coins.tga`
  are retained from that component.
- Forever adaptations by saad780 update item/container APIs, bag-button hooks,
  item-link handling and compatibility with the Forever client. Those local
  adaptations and MiniQoL integration changes are GPL-3.0-only. The original
  author's public-domain dedication is not replaced or represented as ours.
- Paths: `src/Modules/Peddler` and `MiniQoL/Modules/Peddler`.
- The component's `LICENSE.txt` preserves the dedication and modification notice.

## Gearwise

- Author: saad780.
- Source: https://github.com/saad780/Gearwise
- License: MIT, copyright (c) 2026 saad780.
- Paths: `src/Modules/Gearwise` and `MiniQoL/Modules/Gearwise`.
- Its full `LICENSE.txt` is retained. MiniQoL adds runtime wrapping and resource
  path/integration adapters; the component's MIT grant remains available.

## Wayfinder, XP Counter and Carbonite data

- Wayfinder and XP Counter author: saad780.
- Sources: https://github.com/saad780/Wayfinder and https://github.com/saad780/XPCounter
- Wayfinder includes adapted town-service data in `Data/Seed.lua` and dock
  positions in `Data/Transports.lua` from **Carbonite All-in-One**, credited to
  the Carbonite contributors and maintainer IrcDirk.
- Carbonite source revision: `72b3a19cb88f6fd25ed812d7060f6dcd45ea6aec`.
- Original service data:
  https://github.com/IrcDirk/Carbonite-All-in-One-Retail-Classic/tree/72b3a19cb88f6fd25ed812d7060f6dcd45ea6aec/Carbonite/Data/camelot/Guides
- Original transport data:
  https://github.com/IrcDirk/Carbonite-All-in-One-Retail-Classic/blob/72b3a19cb88f6fd25ed812d7060f6dcd45ea6aec/Carbonite/Data/camelot/ZoneConnections.lua
- License:
  https://github.com/IrcDirk/Carbonite-All-in-One-Retail-Classic/blob/72b3a19cb88f6fd25ed812d7060f6dcd45ea6aec/LICENSE
- MiniQoL/Wayfinder flattens the service records, maps categories and extracts
  transport endpoints; it does not include the Carbonite addon itself.
- GPL version 3 is preserved in `Modules/Wayfinder/LICENSE.txt`. The combined
  distribution uses GPL-3.0-only without assuming an additional grant to use
  future GPL versions for upstream data.
- XP Counter's original code and MiniQoL popup bridge are GPL-3.0-only in this
  distribution; the full license is also included in its module directory.

## Polestar walking router and terrain data

- Source: [Polestar 0.4.5.1](https://github.com/Polestar-Guides/polestar/releases/tag/v0.4.5.1).
- The walking router and data are by the Polestar contributors, with the router
  based on Cillian Berragan's Shortest Path Forever and packed navigation data by
  Leffe and the Polestar contributors. The original GPL-3.0-or-later notices
  are retained in `Modules/Wayfinder/Vendor/PolestarWalking`.
- `tools/import_walking_maps.py` verifies the upstream pack's SHA-256 hashes,
  adapts the Lua namespace for Wayfinder, and generates the load list for the
  bundled files. The walkable terrain, route costs, and road classes come from
  the released pack. Mini QoL provides the client and waypoint integration.
- Mini QoL modifies Path.lua and PathGrid.lua to reduce search work.
  `tools/compile_walking.py` repacks terrain and calculates standard lift
  connections during the build. It checks the decoded grids against the
  original map data retained in `src/Modules/Wayfinder/Vendor/PolestarWalking`.
- Includes the path follower, danger weighting and zone level estimates from
  the same release. The zone level estimates derive from pfQuest's MIT data,
  credited in [Polestar's notices](https://github.com/Polestar-Guides/polestar/blob/v0.4.5.1/THIRD_PARTY.md).

The flight network, inns, docks, portals and average crossing times in
`Modules/Wayfinder/Data/TravelNetwork.lua` are excerpted from Polestar 0.4.2.2.
The file retains the upstream notices and identifies the client tables, pfQuest,
CMaNGOS and Shortest Path Forever sources.
The Powderfuse Port boarding location comes from the observed boat ride
documented by [Next Best Thing 3.4.40](https://www.curseforge.com/wow/addons/next-best-thing/files/10173119).

## OpenMap code and assets

- Authors: OpenMap contributors; copyright (c) 2026 OpenMap contributors.
- Source: https://github.com/openmap-world/openmap
- Project: https://www.curseforge.com/wow/addons/openmap
- Included code is adapted from OpenMap 0.5.0-beta: `Map/WorldMap.lua` in
  Wayfinder's `Vendor/OpenMap/WorldMap.lua`, and coordinate/host-layout routines
  from `Map/Stitch.lua` in Wayfinder's `ContinuousArt.lua`.
- License: MIT. The complete MIT notice is retained in
  `Modules/Wayfinder/Vendor/OpenMap/LICENSE.txt`, alongside the adaptation notes
  in that folder's `README.md`.
- Wayfinder uses its own namespace, rendering, waypoint gesture and zoom limits;
  OpenMap's remaining application modules are not bundled.
- `Modules/Wayfinder/Media/MapMasks/NOTICE.md` identifies the copied masks.
  `MapTerritory` and `MapCityMask` are traced from Blizzard's artwork;
  `MapFeatherRound.tga` is a generated edge mask without game artwork.
- The original asset notice is retained in
  `Modules/Wayfinder/Vendor/OpenMap/UPSTREAM-TEXTURES.md`. Blizzard-derived assets
  remain Blizzard Entertainment's; neither the MIT nor GPL code license grants
  ownership of them. Visible map tiles are loaded from the installed game.
- No artist-drawn OpenMap dungeon maps, gap paintings or baked world-map tiles
  are bundled.

Paths above describe the installable addon. The same notices and module sources
are retained under `src/Modules` in the repository.

## ControllerSafeMenu

- Author: Artisan; copyright (c) 2026 Artisan.
- Source: https://github.com/ArtisanGW/ControllerSafeMenu (commit bb8dfb8,
  2026-11-26), `ControllerSafeMenu.lua` version 1, with the mouse-click fix
  from [f4c6d73](https://github.com/ArtisanGW/ControllerSafeMenu/commit/f4c6d735).
- License: MIT. The complete notice is retained in
  `Vendor/ControllerSafeMenu/LICENSE`.
- Mini QoL opens its right-click menus and dropdowns through it, so that with
  the game's Gamepad UI on they are drawn outside the controller focus system.

## Nearby Upgrades

Mini QoL's Nearby Upgrades gear catalog derives its item and source records from
[ForeverDB](https://github.com/foreverfraddons/forever-db/tree/c988809b4b7ce868e4ea043b01c404825928879d).
The upstream data and attribution notices are in `Explorer/GearData/LICENSE-*.txt`.
`tools/import_explorer_gear.py` selects equippable items with mapped sources,
links dungeon drops to entrances, and converts map coordinates to fractions.

## World search

`tools/import_world_search.py` builds `Explorer/GearData/World.lua` from
[ForeverDB](https://github.com/foreverfraddons/forever-db/tree/3fcfa8b2cea55203c3b7fed174d7c4231f7cef03).
It indexes named items, equipment properties, merchant inventories, bundle
sizes, recipes, reagents, quest starters, rewards, containers and gathering
sources. It packs long creature loot lists into references to shared locations
and drop rates. It also groups NPCs, quest givers,
creatures, gathering nodes and dungeon entrances by location. The upstream
licences and attribution notices are in `Explorer/GearData/LICENSE-*.txt`.

## Next Up dungeon data

`src/MiniQoL/Explorer/LevelingDungeons.lua` adapts the dungeon level ranges,
associated quest IDs and Forever entrance coordinates from OpChow's Next Best
Thing 3.4.12 (`DungeonGuide.lua`, GPL-3.0). The upstream file credits Wowhead's
WoW Forever dungeon overview for the level ranges and QuestieDB's Forever
database for the quest associations. Mini QoL uses the data with its own
recommendation, map and panel code. The turn-in run and active water-walking
support draw on behavior described in releases through 3.4.38. The Uldaman
main entrance coordinates were checked in the local Forever Dungeon Journal
3.0.4.

## Auction house tabs

Mini QoL's auction house tabs use [LibAHTab revision 5](https://github.com/TheMouseNest/LibAHTab/tree/2ddbec58c8be37b2cd911bee7512d597e7dfdfe1)
by plusmouse. The MIT notice is in `Vendor/LibAHTab/LICENSE`. Its public-domain
LibStub loader retains the original credits in `Vendor/LibAHTab/LibStub.lua`.

## Design inspiration

- **Leatrix Plus**, by Leatrix: https://www.curseforge.com/wow/addons/leatrix-plus
  inspired the compact settings layout and navigation from search results.
- **Dialogue UI**, by Peterodox: https://www.curseforge.com/wow/addons/dialogueui
  inspired keyboard access to NPC dialogue and the idea of a replacement
  NPC dialogue window.

MiniQoL implements its own panel, dialogue window and shortcuts. No code or
artwork from either project is included; the dialogue window's parchment and
divider are drawn by `tools/draw_dialogue_media.py`. No Leatrix Maps data is included: Booty Bay/Ratchet dock
coordinates use the Carbonite source above; the two unverified Feathermoon dock
entries were omitted during the publication audit on 2026-11-07.

World of Warcraft and its artwork and trademarks belong to Blizzard
Entertainment. Mini QoL is an independent addon and does not claim endorsement
by Blizzard or the other projects credited here.
