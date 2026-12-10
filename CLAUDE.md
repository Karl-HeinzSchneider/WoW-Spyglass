# CLAUDE.md

Guidance for Claude Code when working in this repository. This file holds the map and the rules
that apply everywhere; each part of the repo has its own `CLAUDE.md` with its rules and file map,
and the detailed descriptions live in `docs/`.

## General working rules

- Keep responses concise.
- Prefer simple solutions; avoid unnecessary complexity.
- Make small, focused changes limited to what was asked.
- Read each request carefully and account for its details and constraints.

## Worktrees, pull requests, and GitHub Desktop

- Start new work in a detached linked worktree from the latest remote base
  (`git worktree add --detach <path> <remote>/<base>`). Keep the original checkout available
  for review and testing in GitHub Desktop. Run `npm ci --prefer-offline` once in the new
  worktree to install locked dependencies. The tooling reads existing game tables and the XML
  schema from the original checkout’s local data, so the worktree needs no cache copy or junction.
- Commit while detached and publish directly to a descriptive remote `codex/` branch with
  `git push <remote> HEAD:refs/heads/<pr-head>`. Create the branch on GitHub only. Creating a
  local branch with the same name can block GitHub Desktop's first PR checkout.
- Run the repository checks and open a draft PR. Share its link. Before handing it off, verify
  the published commit, confirm the worktree remains detached at that commit, and confirm
  publication created no matching local branch. The user can check out the PR in their
  existing GitHub Desktop repository.
- For follow-up work, start detached from the PR's current remote head and push to the same
  PR branch. Preserve the user's local branch and checkout so they can pull the update in
  GitHub Desktop.

## What this is

Spyglass is a World of Warcraft addon for the _WoW Forever_ Classic client
(`## Interface: 16001`), written in Lua 5.1 on top of Ace3, plus the TypeScript tooling that
builds its item database. It is a monorepo of four addon distribution units and one toolchain:

| Part                 | What it is                                                                                                                                                                                 | Details                                                    |
| -------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ | ---------------------------------------------------------- |
| `Spyglass/`          | The core addon: public `Spyglass` API, item database API and queries (no item rows), built-in content modules, the browser window, user settings and (planned) loot history. `SpyglassDB`. | [Spyglass/CLAUDE.md](Spyglass/CLAUDE.md)                   |
| `Spyglass_Database/` | Companion: every scanned item row with its English name, and the `items` module (the searchable, filterable item browser). No SavedVariables.                                              | [Spyglass_Database/CLAUDE.md](Spyglass_Database/CLAUDE.md) |
| `Spyglass_Locale/`   | Companion: generated non-English item, instance, boss and crafting names, plus the item names a non-English client looks up in-game. `SpyglassLocaleDB`.                                   | [Spyglass_Locale/CLAUDE.md](Spyglass_Locale/CLAUDE.md)     |
| `Spyglass_Scraper/`  | Optional contributor companion: `/sg scan` item scanning, loot observation, `/sg export`, the `/sg portrait` studio. Also depends on `Spyglass_Database`. `SpyglassScraperDB`.             | [Spyglass_Scraper/CLAUDE.md](Spyglass_Scraper/CLAUDE.md)   |
| `.contribute/`       | Everything the database is built from: in-game item scans, curated drops and item lists, the pinned client build. `inbox/` is the gitignored drop folder for `npm run import`.             | [.contribute/CLAUDE.md](.contribute/CLAUDE.md)             |
| `src/`               | Root Node/TypeScript tooling: validate and fix the curated data, import in-game recordings, generate the addon data, check the addons, link them into a client, package releases.          | [src/CLAUDE.md](src/CLAUDE.md)                             |
| `tests/`             | `tests/tooling/*.test.ts` (node:test, run by `npm run test:tooling`).                                                                                                                      | see `src/CLAUDE.md`                                        |
| `tools/portrait/`    | Python + Pillow: a screenshot of the scraper's `/sg portrait` window -> a boss picture in `Spyglass/assets/bosses/`.                                                                       | [tools/portrait/README.md](tools/portrait/README.md)       |
| `docs/`              | Human-facing documentation, see below.                                                                                                                                                     | —                                                          |

A direct child directory with a same-named `.toc` is an addon; the tooling discovers addons that
way, so adding one needs no registration anywhere.

## Documentation (`docs/`)

| File                                      | Covers                                                                                         |
| ----------------------------------------- | ---------------------------------------------------------------------------------------------- |
| [API.md](docs/API.md)                     | The public `Spyglass` contract: modules, nodes, `Data`, `Filters`, `Query`, events.            |
| [architecture.md](docs/architecture.md)   | Which addon owns what, and the integration rules between them.                                 |
| [contributing.md](docs/contributing.md)   | Setup, scanning and importing, and the format of every file under `.contribute/data/`.         |
| [data-pipeline.md](docs/data-pipeline.md) | Where the data comes from and what validation, generation and import do (`src/`).              |
| [ui.md](docs/ui.md)                       | How the core's browser window is built (`Spyglass/src/ui/`).                                   |
| [scraper.md](docs/scraper.md)             | How the scraper scans, records loot, exports, and the portrait studio.                         |
| [localization.md](docs/localization.md)   | Where every name comes from in each language, and the locale addon's in-game item name lookup. |

Read the matching file before changing what it describes, and update it in the same change when
behavior it describes changes. Every change to the public API updates `docs/API.md`.

## Working on the code

WoW addons are plain Lua/XML files loaded by the game; there is no build step for code. To try a
change: `npm run dev:link -- "<WoW>/Interface/AddOns"` (once; symlinks every addon directory,
also honors `WOW_ADDONS_DIR`) and `/reload` in-game. `/sg` toggles the window.

The one generated part is the item database (`Spyglass/db/generated/`,
`Spyglass_Database/db/generated/`, `Spyglass_Locale/db/generated/`). **Never edit a
generated tree by hand**; change the inputs under `.contribute/data/` and run `npm run gen`.

WoW Forever's items are server-side: wago.tools' item tables are incomplete and wrong for this
client, and item ids from Classic/wowhead do **not** match. The in-game scan (`/sg scan`) is the
only item source, so only scanned items exist in the database. Instances, encounters, profession
recipes and factions _do_ come from wago.tools, for the build pinned in
`.contribute/data/config.json`; `ItemSparse` is read only for recipe skill requirements and
non-English names, never as an item source. Details: `docs/data-pipeline.md`.

## Commands (Node 20+, run from the root after `npm install` once)

| Command                              | Does                                                                                                                                                                                                                                               |
| ------------------------------------ | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `npm run check`                      | Typecheck, tooling tests, addon boundaries, data validation and generated staleness (together via `generate:check`), Lua syntax, XML schema. Run it before finishing a change.                                                                     |
| `npm run check:data`                 | Validates the curated JSON against the game tables and the scans.                                                                                                                                                                                  |
| `npm run fix`                        | Same, and rewrites names, resolves name-only rows to ids, adds missing encounters.                                                                                                                                                                 |
| `npm run format`                     | Prettier (`.prettierrc.json`, `.prettierignore`) on TS/JSON/Markdown, then StyLua (`stylua.toml`, `.styluaignore`) on Lua. Includes `.contribute/data/`, which `fix`/`import` already write in the same Prettier layout; leaves XML to the editor. |
| `npm run gen` (`generate`)           | Writes the three generated trees. `npm run generate:check` fails when they are stale (part of `check`).                                                                                                                                            |
| `npm run import`                     | Merges what the scraper recorded (every `.lua` and `.json` in `.contribute/inbox/`, or one file given as `-- <path>`) into the scans and curated files, including `/sg levels` dungeon ranges; then `npm run gen`.                                 |
| `npm run check:addons`               | TOC entries exist, companions depend on `Spyglass`, no dependency cycles, and **no `.lua`/`.xml`/`.toc` under `Spyglass/` contains a companion's name** (`Spyglass_Database`, `_Locale`, `_Scraper`; comments included).                           |
| `npm run check:lua`                  | `luac -p` on every addon Lua file (needs a Lua 5.1 `luac` on PATH).                                                                                                                                                                                |
| `npm run check:xml`                  | Validates addon XML against the WoW Forever client schema using Python 3 and lxml. Skips if the schema file is missing.                                                                                                                            |
| `npm run test:tooling` / `typecheck` | The node:test suite, `tsc --noEmit`.                                                                                                                                                                                                               |
| `npm run dev:link -- <AddOns dir>`   | Symlink every addon into a client.                                                                                                                                                                                                                 |
| `npm run package:addons`             | Deterministic `dist/Spyglass-<version>.zip` of all addons (gitignored).                                                                                                                                                                            |
| `npm run package:local`              | The BigWigs packager the release workflows use (`.pkgmeta`), run locally without uploading: addon folders and zip in `.release/` (gitignored). Extra `release.sh` options go after `--`. On Windows it needs Git for Windows.                      |

Releases: `.github/workflows/` runs the BigWigs packager on a pushed `v*` tag (`release-tag.yml`)
and from Actions > Run workflow (`release.yml`, `beta.yml`, `alpha.yml`, which tag the head of
`main` first); all four call `package.yml`. What goes into the zip is set by `.pkgmeta` — a new
root file or folder that is not an addon must be added to its `ignore` list, or it ships inside
the core's folder.

Static checks also used ad hoc: `lua-language-server --check` (config in `.luarc.json`;
`lib/`, the generated trees and `.contribute` are excluded from LuaLS and StyLua).

## Addon boundaries (the contract, in one paragraph)

Companions depend on the core (`## Dependencies: Spyglass`) and use **only** the documented
public global `Spyglass` (`docs/API.md`); the scraper also depends on `Spyglass_Database`.
The core must work with every companion absent. Its only companion reference is the optional,
load-on-demand `Spyglass_Locale`, which it asks the client to load outside `enUS` and `enGB`; it
never reads that addon's private state. No addon reads another addon's private table (the `...` table each
file receives) or adds a cross-addon global. Built-in content modules use the same public API a
third-party addon would; never give them private hooks. Late data goes in through the
`Spyglass.Data:Add*` calls, which invalidate caches and fire `OnDataChanged`. A breaking API
change bumps `Spyglass.API_VERSION` and updates `docs/API.md`. Full rules:
`docs/architecture.md`.

## WoW addon constraints

- Lua 5.1 with Blizzard's restricted API. No `require`, `io`, `os`, or `loadstring` of external
  files; every code file must be listed in its addon's TOC, in dependency order, or it will not
  load.
- Addons share one global namespace. Keep state in the private table passed to each file. A file
  that uses it starts with

  ```lua
  ---@type string, Spyglass
  local appName, app = ...
  ```

  (`local _, app = ...` when the name is unused, or LuaLS flags it; the class is
  `SpyglassScraper` / `SpyglassLocale` in the companions). The `---@type` line gives the
  language server completion on `app.*`. When a file adds a member to `app`, add a matching
  `---@field` where the class is declared: the core's `src/types.lua`, or the companion's
  bootstrap file (`Spyglass_Scraper.lua`, `Spyglass_Locale.lua`). The built-in modules
  and `Spyglass_Database.lua` don't touch the private table at all: they use only the global
  `Spyglass`, as a third-party addon would.

- The only sanctioned globals are the public `Spyglass` table, the SavedVariables tables, and
  XML-required mixins/frames prefixed `Spyglass…` (`SpyglassScraper…` in the scraper).
- Persistent state lives only in tables declared via `## SavedVariables`; they are populated after
  `ADDON_LOADED`, not at file-load time (AceDB `OnInitialize` is the first safe place).
- Ace3 types (`AceAddon`, `AceDBObject-3.0`, `AceDB.Schema`, …) come from the `ketho.wow-api`
  VS Code extension (`.vscode/settings.json` → `Lua.workspace.library`), not from `lib/`;
  inherit from them rather than redeclaring the API.

## XML files

Start project-owned addon XML with `<Ui xmlns="http://www.blizzard.com/wow/ui/">`. Omit
`xsi:schemaLocation`. The schema is
`../_data/wow_forever/Interface/AddOns/Blizzard_SharedXML/UI.xsd`. VS Code's
`xml.fileAssociations` resolves it from the workspace folder when you open the original checkout.
`npm run check:xml` resolves it from the original checkout even when run in a linked worktree
and prints the schema path. Lua mixin files must be listed in the TOC before the XML that
references them.

## Files with backslashes

Lua strings for texture paths need `\\` (`"Interface\\Icons\\INV_Misc_Bag_10"`), and so do the
JSON files under `.contribute/data/`. Shell heredocs and inline Python strip the doubled
backslash; write such files with the Write/Edit tools (or a script file with raw strings).

## WoW Forever client data

The client exports live in `../_data/` next to the original checkout at
`E:\Projects\WoW-Spyglass`.

- `../_data/wow_forever/` (`E:\Projects\_data\wow_forever`) contains the UI schema and
  client Lua/XML under `Interface/`. Use it to verify API signatures, event payloads, frame
  templates, global strings and atlas names.
- `../_data/wow_forever_art/` (`E:\Projects\_data\wow_forever_art`) contains the client's BLP
  textures under `Interface/`. Use it to verify texture paths case-insensitively and find
  existing icons and textures.

Treat these exports as read-only. Keep them outside the repo and out of addon TOCs.

## Textures and Blizzard frames: reuse art, remake code

- **Don't create new textures unless there is no other way.** Prefer the game's own textures
  and atlases (they scale with the frame and need no shipping; the client does not load `.png`).
  If something really must be drawn, ask first.
- **Don't hard-reference a frame from retail or Classic WoW.** Don't inherit its templates, call
  its mixins, anchor to its frames or name it as the thing being copied in comments or docs.
  Learn how it is built, then remake the look with our own template and mixin; naming it as "an
  example" in a comment is fine. Its _art_ (atlases, textures) may be reused freely.
- Code the Forever/"Camelot" client itself ships (`Blizzard_*/Camelot/` and shared templates it
  loads such as `Blizzard_SharedXML`) may be leaned on directly: inheriting from e.g.
  `PortraitFrameBaseTemplate`, `LargeSideTabButtonTemplate` or `PagingControlsTemplate` is fine.
  Verify the file is loaded by this client (Camelot/Mainline TOC) before depending on it.
- A screenshot the user shares is a look reference, not a template to reproduce pixel by pixel.
