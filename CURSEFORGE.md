<!--
Paste-ready CurseForge listing for Raccoon.
Copy the Summary line into CurseForge's "Summary" field, and everything under
"Description" into the main project description box (Markdown).
-->

## Summary (1-line)

Ultra-minimal boss loot card for WoW Forever — shows boss & trash drops right on screen using your installed loot addons.

---

## Description

**Raccoon** is an ultra-minimal, flat-dark boss loot card for **World of Warcraft: Forever** (`16001`).

Walk into a dungeon or target a world boss and Raccoon automatically shows a compact drop list — icon, quality-colored item name, slot/type, and drop % — pulled directly from whichever loot addon(s) you already have installed. No duplicate database to maintain.

### Features

- **Dungeon & Raid Companion:** Automatically opens inside any indexed dungeon or raid with a clickable **boss portrait picker bar** right under the header.
  - **Multi-Wing Switcher:** Dungeons with shared instance IDs (**Scarlet Monastery**, **Dire Maul**, **Blackrock Spire**) display compact wing tabs (`Graveyard` · `Library` · `Armory` · `Cathedral`, etc.) so you only see the bosses for your wing — auto-detected as you move or target, or switchable in one click.
  - **Rare & Defeated Indicators:** Rare bosses stand out with a crisp silver border and silver dragon corner badge. Defeated bosses dim and get a clean red cross (`×`) automatically on kill (`BOSS_KILL`, `ENCOUNTER_END`, `UNIT_DIED`, `PARTY_KILL`).
  - **Trash Drops:** Dungeons and wings with trash loot include a dedicated loot-bag tile at the end of the portrait bar.
  - **Upward Collapse:** Click `-` / `+` (or the header portrait, or `/rac min`) to fold the card cleanly upwards into a compact `34px` bar with `<` / `>` and mousewheel boss stepping.
- **Open-World Bosses:** Targeting any indexed world boss automatically pops up its loot card.
- **Full Item Interaction:** Hover for tooltips, **Shift-click** to link in chat, **Ctrl-click** to preview in the Dressing Room, scroll with mousewheel on long lists.
- **EllesmereUI & Native Settings:** Automatically adopts **EllesmereUI** colors/fonts and supports moving & resizing (width + max height) inside **EllesmereUI Unlock Mode**, plus **Options → AddOns → Raccoon**, `/rac settings`, or right-click drag resizing directly on the card.
- **Secret Values Safe:** All unit and encounter reads are guarded for WoW Forever `16001` Secret Values so combat targets and boss kills never error.

### Supported Loot Addons

Raccoon reads live from whichever of these you have installed (and merges + deduplicates them automatically, enriching items across sources with drop percentages):

- **ForeverDungeonJournal** — Forever & Classic dungeons, shared drops, encounter IDs, rare flags, trash drops, and baked portraits
- **DungeonQuestAtlas** — Forever & Classic dungeons/raids, rare bosses, trash drops, and drop %
- **Lootified / LootifiedContinued** — Forever & Classic dungeons, rare bosses, trash drops, drop %, and slot hints
- **AtlasLootClassic & AtlasLoot** — Classic/Forever/expansion dungeon & raid modules (auto-loaded out of combat), rare bosses, trash drops, and `Droprate` %
- **AllTheThings** — Instance & boss loot trees (`GetDatabaseRoot`)
- **LoonBestInSlot** — Boss drops from `LBIS.ItemSources`
- **Blizzard Encounter Journal** — Automatic zero-addon fallback whenever populated

*(Addon authors can also register custom data sources at runtime via `RaccoonAPI.RegisterProvider(spec)`.)*

### Slash Commands

- `/rac` (or `/raccoon`) — status and command list
- `/rac settings` — open Settings (max height, width, toggles)
- `/rac show` / `/rac hide` — show or hide the dungeon card
- `/rac min` — toggle minimized header bar
- `/rac test [boss|npcID]` — preview any indexed boss with its wing tabs, portrait bar, and trash drops (`/rac test` again to close)
- `/rac kill` — toggle defeated cross on the current boss
- `/rac lock` / `/rac reset` — lock dragging or reset position & size
- `/rac shared` — toggle shared dungeon drops
- `/rac combat` — toggle hiding the card in combat
- `/rac toggle` — enable/disable auto-show
- `/rac probe` — print loaded providers, indexed counts, and target diagnostics

### Source & Issues

Open source (MIT) on GitHub: https://github.com/yenst/raccoon
