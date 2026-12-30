# Changelog

## 0.1.4

- Use `/dui unlock` to move or scale the boss loot card. DaylightUI saves the position in your active profile and supplies the card’s colors and font.
- The header stays in place when you collapse the loot rows. EllesmereUI and standalone controls remain available.

## 0.1.3

- The boss loot card now uses icons for previous boss, next boss, collapse and expand when running without EllesmereUI.

## 0.1.2

- UI polish & EllesmereUI Skinning API integration:
  - Registered with `EllesmereUI.RegisterSkin("Raccoon", ...)` and `OnLooksChanged` so the boss loot card, Settings window, buttons, close button, accent color, and UI font track your live EllesmereUI theme automatically.
  - Replaced `BackdropTemplate` with crisp 1-physical-pixel 4-strip borders and neutral dark surfaces across the card, boss portraits, and Settings dialog, added item-rarity borders on boss drop icons, and switched to a slim 4px trackless scrollbar.

## 0.1.1

- Track boss kills reliably for rares and mini-bosses via `LOOT_OPENED` (`GetLootSourceInfo` + unique boss drop fallback) and `UnitIsDead` on target, mouseover, and nameplates.
- Automatically clear defeated boss crosses on instance reset (`INSTANCE_RESET_SUCCESS`).

## 0.1.0

- Initial WoW Forever (`16001`) release.
- Ultra-minimal boss loot card on target (icon, quality-colored item name, slot/type, drop %) with collapsible header bar, boss portrait picker, and Settings window (`/rac settings` and Blizzard Options → AddOns → Raccoon).
- Pluggable provider registry (`Providers.lua`) + runtime `_G.RaccoonAPI` with 7 built-in adapters under `Providers/`:
  - `ForeverDungeonJournal` (bosses, shared drops, encounter IDs, baked portraits)
  - `DungeonQuestAtlas` (Forever & Classic dungeons/raids, rare bosses, drop %)
  - `Lootified` / `LootifiedContinued` (bosses, drop %, packed item/slot hints)
  - `AtlasLootClassic` & multi-expansion `AtlasLoot` (LoadOnDemand modules + drop rates)
  - Blizzard native `EncounterJournal` fallback (zero EJ taint when another loot addon is loaded)
  - `AllTheThings` (`GetDatabaseRoot` / `GetDataCache`)
  - `LoonBestInSlot` (`LBIS.ItemSources`)
- Rare boss portrait indicators (silver border, silver dragon corner badge, tooltip tag, plus live `UnitClassification` fallback).
- Defeated boss portrait tracking (`BOSS_KILL`, `ENCOUNTER_END`, `UNIT_DIED`, `PARTY_KILL`, and `/rac kill`) with diagonal red kill cross overlay and portrait dimming.
- Multi-wing dungeon tab switcher (Scarlet Monastery, Dire Maul, Blackrock Spire) with auto-detection and one-click manual wing switching.
- Dedicated **Trash Drops** tile at the end of the portrait bar, aggregating trash loot from `ForeverDungeonJournal`, `AtlasLoot`, `DungeonQuestAtlas`, and `Lootified`.
- Secret Values safe target/encounter handling and EllesmereUI theme + unlock mode (move & resize) integration.
