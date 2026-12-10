# Spyglass repository guide

Spyglass targets the WoW Forever client (interface `16001`) and uses Lua 5.1 and Ace3. Read the scoped `CLAUDE.md` before working in an addon, [the TypeScript tools](src/CLAUDE.md), or [the contributor data](.contribute/CLAUDE.md).

## Worktrees and checks

- Start new work detached from the latest remote base. Keep the original checkout available for GitHub Desktop. For PR follow-ups, start detached from the PR's current remote head.
- Use Node 20+ and run `npm ci --prefer-offline` in the worktree. Checks reuse game tables and the XML schema from the original checkout.
- Format changed files and run `npm run check` before handoff. Lua syntax checks use Lua 5.1's `luac`. XML validation uses Python 3 and `lxml` when the schema is present.
- Commit while detached and push with `git push <remote> HEAD:refs/heads/<pr-head>`. Use a remote-only `codex/` head and open or update a draft PR. Share the link and verify the published commit, detached HEAD, and absence of a matching local branch.

## Docs

Read the relevant guide before editing and update it when its behavior changes. Update the [public API reference](docs/API.md) with any public API change and bump `Spyglass.API_VERSION` for breaking changes.

| Working on                                       | Reference                                 |
| ------------------------------------------------ | ----------------------------------------- |
| Addon ownership and integration                  | [Architecture](docs/architecture.md)      |
| Setup and data formats                           | [Contributing](docs/contributing.md)      |
| Data sources, import, validation, and generation | [Data pipeline](docs/data-pipeline.md)    |
| Browser UI                                       | [UI guide](docs/ui.md)                    |
| Scanning, loot capture, and exports              | [Scraper guide](docs/scraper.md)          |
| Name resolution and lookup                       | [Localization](docs/localization.md)      |
| Boss art                                         | [Portrait tool](tools/portrait/README.md) |

## Addon rules

- The game loads Lua and XML directly. Link an addon checkout with `npm run dev:link -- "<WoW>/Interface/AddOns"` or set `WOW_ADDONS_DIR`, then use `/reload` and `/sg` in-game.
- The core must work without companions. Companions and built-in content modules use the documented `Spyglass` API. The optional locale load for clients outside `enUS` and `enGB` is the core's only companion reference. Register late data via `Spyglass.Data:Add*` to invalidate caches and fire `OnDataChanged`.
- List Lua and XML files in the addon TOC or an included XML loader in dependency order. Load mixins before the XML that uses them. WoW Lua has no external file loading or standard `require`, `io`, or `os`.
- Keep addon state in the private table passed through `...`. Annotate it with `---@type string, Spyglass` (or the companion class), use `local _, app = ...` when the name is unused, and add `---@field` entries for new members in the core's `src/types.lua` or the companion bootstrap. Use Ace3 types from `ketho.wow-api`.
- Reserve globals for `Spyglass`, declared SavedVariables, and XML-required frames or mixins with the addon prefix. Access SavedVariables after `ADDON_LOADED` (AceDB `OnInitialize`).
- Start project XML with `<Ui xmlns="http://www.blizzard.com/wow/ui/">` and omit `xsi:schemaLocation`. The schema is `../_data/wow_forever/Interface/AddOns/Blizzard_SharedXML/UI.xsd`, relative to the original checkout.

## Game data and art

- Edit inputs under `.contribute/data/` and regenerate with `npm run gen`. Never hand-edit `db/generated/`. In-game scans define the item database. Use the pinned game tables for supported metadata and keep Classic or Wowhead item IDs out of the database.
- Use the read-only `../_data/wow_forever/` client export to verify APIs, events, templates, strings, and atlases. Use `../_data/wow_forever_art/` to verify BLP textures. Both paths are relative to the original checkout.
- Prefer game textures and atlases. Ask before creating art that the client does not supply. The client cannot load PNGs. Escape texture paths with doubled backslashes in Lua and JSON strings.
- Verify that Forever loads a Blizzard template or mixin before using it. For retail or other Classic UI references, use project-owned templates and mixins and reuse compatible game art. Treat screenshots as visual references.

## Packaging

The tooling discovers direct child directories with same-named TOCs. Add non-addon root entries to [`.pkgmeta`](.pkgmeta)'s ignore list to keep them out of the release zip. Use `npm run package:local` to run the release packager locally without uploading.
