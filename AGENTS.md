# AGENTS.md

Raccoon is a minimal target boss-loot card plugin for World of Warcraft: Forever (`Interface: 16001`, Lua 5.1) reading directly from `AtlasLootClassic` and `ForeverDungeonJournal`.

## Commands

Run from the repository root:

- Unit tests (pure Lua, no UI): `lua5.1 tests/run.lua`
- Smoke tests (mocked WoW API): `lua5.1 tests/smoke.lua`
- Install symlink into WoW Forever: `tools/install.sh`
- Package release zip (runs tests first): `tools/package.sh`

## Architecture & Boundaries

- **Namespace & load order:** Every file receives `local ADDON, ns = ...` and loads in the order listed in `Raccoon.toc`. Keep everything `local` unless intentionally exposed on `ns` or required by WoW (`RaccoonDB`, `SLASH_*`, `SlashCmdList`).
- **UI separation:** Keep `Init.lua`, `Index.lua`, and `Providers.lua` free of WoW frame/UI dependencies so they stay testable under plain `lua5.1`.
- **Secret Values safety:** Always guard `UnitGUID`, `UnitName`, and `UnitIsPlayer` with `ns.IsSecret()` / `ns.SafeString()` so restricted combat targets never error.
- **Lua 5.1 target:** Do not use Lua 5.2+ features (`goto`, `//`, bitwise operators, `_ENV`).

## Code Style

- 4-space indentation, shallow nesting (max 3 levels), small single-purpose functions (< ~40 lines).
- `PascalCase` for public module functions, `camelCase` for local helpers/variables, `UPPER_SNAKE_CASE` for file-level constants.
- Always run `lua5.1 tests/run.lua` and `lua5.1 tests/smoke.lua` before finishing.
