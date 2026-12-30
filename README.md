<p align="center"><img src="assets/raccoon-curseforge.png" width="128" alt="Raccoon logo"></p>

# Raccoon

Ultra-minimal target boss loot card for **World of Warcraft: Forever** (`Interface: 16001`).

Target any dungeon or raid boss before the pull and Raccoon automatically renders a compact, flat-dark drop list (icon, quality-colored item name, slot/type, and drop %) pulled directly from your installed loot addons — no separate database to maintain.

## Supported Data Sources

Raccoon uses a pluggable provider registry ([Providers.lua](Providers.lua)) with built-in adapters under `Providers/`:

- **ForeverDungeonJournal** — All WoW Forever custom dungeons and classic dungeons, with instant slot/quality metadata, encounter IDs, baked portraits, and multi-alias boss matching.
- **DungeonQuestAtlas** — WoW Forever & Classic dungeons and raids (`_G.DungeonQuestAtlas`), including rare bosses, multi-member encounters, creature displayIDs, and drop percentages.
- **Lootified / LootifiedContinued** — WoW Forever & Classic dungeons (`_G.LootifiedAddon`), with npcIDs, displayIDs, drop percentages, and instant name/slot hints.
- **AtlasLootClassic & AtlasLoot** — Classic, Forever, and expansion dungeon/raid modules (`AtlasLootClassic_DungeonsAndRaids`, `AtlasLoot_Classic`, `AtlasLoot_BurningCrusade`, etc.) plus drop percentages (`AtlasLoot.Data.Droprate`). Automatically loads LoadOnDemand modules out of combat.
- **Blizzard Encounter Journal** — Native `EJ_*` / `C_EncounterJournal` boss loot, creature portraits, and encounter IDs whenever populated by the client (no third-party addon required).
- **AllTheThings** — Traverses ATT's instance/boss database (`GetDatabaseRoot` / `GetDataCache`) for boss drops, `npcID`/`crs`, and `encounterID` links.
- **LoonBestInSlot** — Groups `LBIS.ItemSources` boss drops by instance and boss name.

When multiple sources are installed, Raccoon merges their boss tables in priority order (deduplicated by `itemID`) and enriches items across all sources with drop rates and encounter IDs. External addons can also register custom providers at runtime via `RaccoonAPI.RegisterProvider(spec)`.

## In-Game Usage

- **Dungeon & raid companion:** Automatically opens when you enter any indexed dungeon or raid with a **boss portrait picker bar** under the header (click any boss portrait to view its drops; hover a portrait for its name and drop count; rare bosses display a silver border and dragon badge; defeated bosses dim with a red cross on kill; pulling any boss snaps straight to it on `ENCOUNTER_START`). Multi-wing dungeons (**Scarlet Monastery**, **Dire Maul**, **Blackrock Spire**) show a compact **wing tab switcher** right under the header, and dungeons with trash loot include a dedicated **Trash Drops** bag tile at the end of the portrait bar. Click `-` / `+` (or the header boss portrait, or `/rac min`) to collapse it cleanly **upwards** into a `34px` header bar with `<` / `>` boss stepping and mousewheel cycling.
- **Open-world bosses:** Targeting any open-world boss automatically pops up its drop card with portrait. Hover any item row for its tooltip; **Shift-click** to link in chat; **Ctrl-click** to preview in the Dressing Room; scroll with mousewheel on long lists.
- With **DaylightUI**, use `/dui unlock` to move or scale Raccoon’s full card area. Daylight saves the spot in the active profile. The header stays put when the rows collapse. Raccoon follows Daylight’s font, colors and window skins when enabled.
- **EllesmereUI Unlock Mode** still supports moving and resizing. Daylight takes precedence if both UIs are active.
- Use `/rac settings` or **Options → AddOns → Raccoon** to adjust width and maximum height with any setup. Left-drag to move, right-click to lock or unlock, or hold right-click and drag to resize.
- **Secret Values safe:** All unit/encounter reads are guarded against WoW Forever 16001 Secret Values so combat and instanced targets never error.

## Slash Commands

- `/rac` (or `/raccoon`) — show status and commands
- `/rac settings` (or `/rac options`) — open Raccoon settings (max height, width, toggles)
- `/rac show` / `/rac hide` — show or hide the dungeon card
- `/rac min` — toggle minimized header bar
- `/rac test [boss|npcID]` — preview any indexed boss with its dungeon portrait bar (run `/rac test` again to close)
- `/rac lock` — lock/unlock dragging
- `/rac reset` — reset card position
- `/rac shared` — toggle ForeverDungeonJournal shared dungeon drops (off by default)
- `/rac combat` — toggle hiding the card on entering combat (off by default)
- `/rac toggle` — enable/disable auto-show on target
- `/rac probe` — print loaded providers, indexed counts, and live target GUID/secret status

## Development

```bash
lua5.1 tests/run.lua       # Pure Lua 5.1 unit tests
lua5.1 tests/smoke.lua     # Mocked WoW Forever 16001 smoke tests
tools/install.sh           # Symlink into WoW Forever Interface/AddOns/Raccoon
tools/package.sh           # Run tests and build dist/Raccoon-<version>.zip
```
