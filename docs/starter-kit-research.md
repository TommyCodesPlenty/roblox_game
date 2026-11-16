# Open-source Roblox kits: research (16 Nov 2026)

What we looked for: free, permissively licensed (MIT, Apache-2.0, or CC0) code we can drop
into any new game, so we stop rebuilding saving, remotes, shops and UI every time.

**Sources checked:** GitHub search (stars, licence, last push, archived flag, all pulled from
the GitHub API today), the Wally package index (exact package names and latest versions),
and the curated [awesome-roblox](https://github.com/awesome-roblox/awesome-roblox) list,
which is also the DevForum's "Awesome Roblox" community-resources thread. The DevForum and
Discord sites themselves block our automated access, so popularity on those comes from
the list above, not from reading threads.

Legend: ★ = GitHub stars · "last push" = last commit · **IN KIT** = installed by
`starter-kit/wally.toml` · *optional* = commented line in that file, ready to switch on.

## Data saving

| Library | Licence | ★ | Last push | Verdict |
|---|---|---|---|---|
| [ProfileStore](https://github.com/MadStudioRoblox/ProfileStore) (`lm-loleris/profilestore`) | Apache-2.0 | 354 | Jul 2025 | **IN KIT.** Session lock, auto-save, mock mode for Studio, GDPR user ids. The successor of ProfileService and the community default. Small and finished, so few commits is fine. |
| [ProfileService](https://github.com/MadStudioRoblox/ProfileService) | Apache-2.0 | 330 | Oct 2024 | Replaced by ProfileStore; don't start new games on it. |
| [Lyra](https://github.com/paradoxum-games/lyra) | MIT | 158 | Mar 2026 | Good alternative with transactions and migrations. Pick it if we ever trade items between players. |
| [Lapis](https://github.com/nezuo/lapis) | MIT | 82 | Feb 2025 | Solid, schema-checked, smaller community. |
| [DocumentService](https://github.com/anthony0br/DocumentService) | MIT | 55 | Sep 2026 | Schema-first, active. |
| [DataKeep](https://github.com/noahrepublic/DataKeep) | MIT | 20 | Sep 2025 | Small user base. |
| [DataStore2](https://github.com/Kampfkarren/Roblox) | no clear licence | 406 | Jun 2023 | Old and unmaintained. Avoid. |

## Networking (remotes)

| Library | Licence | ★ | Last push | Verdict |
|---|---|---|---|---|
| Our `Kit/Net` + [t](https://github.com/osyrisrblx/t) (`osyrisrblx/t`) | MIT | 336 | Mar 2025 | **IN KIT.** Plain RemoteEvents declared in one file, every client call type-checked with `t` and rate-limited. Enough for most simulators. |
| [Blink](https://github.com/1Axen/blink) | MIT | 194 | Nov 2026 | Best for heavy traffic: compiles a schema into fast buffer code. It's a separate command-line tool, so add it when a game is bandwidth-bound (lots of projectiles). |
| [Zap](https://github.com/red-blox/zap) | MIT | 191 | Jun 2026 | Same idea as Blink. |
| [ByteNet](https://github.com/ffrostfall/ByteNet) (`ffrostflame/bytenet`) | MIT | 185 | Aug 2025 | *optional.* Buffer networking as a normal package (no codegen). |
| [Comm](https://github.com/Sleitnick/RbxUtil) (`sleitnick/comm`) | MIT | 477 (RbxUtil) | Aug 2026 | Simple, slower. Fine, but Net + t does the same with less. |
| [Warp](https://github.com/imezx/Warp) | MIT | 35 | Oct 2026 | Small. |
| [Red](https://github.com/red-blox/Red) | MIT | 56 | archived | Avoid. |

## UI frameworks

| Library | Licence | ★ | Last push | Verdict |
|---|---|---|---|---|
| Our `UIKit` (from Ball Arena) | ours | | | **IN KIT.** Chunky cartoon buttons, windows, coin icon, confetti, coin fly, sounds, phone scaling. No framework to learn. |
| [Fusion](https://github.com/dphfox/Fusion) (`elttob/fusion`) | MIT | 819 | Feb 2026 | *optional.* Most popular reactive UI, most tutorials. |
| [React Luau](https://github.com/Roblox/react-luau) / [react-lua](https://github.com/jsdotlua/react-lua) (`jsdotlua/react`) | MIT | 591 / 582 | Oct 2026 | *optional.* Roblox's own React port; best for big menus, heavier to learn. |
| [Vide](https://github.com/centau/vide) (`centau/vide`) | MIT | 359 | Oct 2026 | *optional.* Small, fast, active. |
| [Iris](https://github.com/Michael-48/Iris) (`michael-48/iris`) | MIT | — | — | **IN KIT** for debug panels (sliders to tune speed or odds live), not player UI. |
| [TopbarPlus](https://github.com/1ForeverHD/TopbarPlus) (`1foreverhd/topbarplus`) | MPL-2.0 | 249 | Nov 2026 | Great topbar icons. MPL-2.0 is fine if we don't edit its files, but it isn't MIT, so it's left out of the kit by default. |
| [OnyxUI](https://github.com/loneka/onyx-ui), [Lydie](https://github.com/7kayoh/Lydie) | MIT | 58 | Feb 2026 | Ready-made Fusion components. |
| [Satchel](https://github.com/ryanlua/satchel) | MPL-2.0 | 137 | Nov 2026 | Nicer backpack/hotbar. Same MPL note. |

## State

| Library | Licence | ★ | Last push | Verdict |
|---|---|---|---|---|
| [Charm](https://github.com/littensy/charm) + Charm-sync (`littensy/charm`, `littensy/charm-sync`) | MIT | 275 | Oct 2026 | **IN KIT.** Atoms for shared state, plus server-to-client sync. Use when Player attributes get too messy. |
| [Reflex](https://github.com/littensy/reflex) | MIT | 109 | Dec 2025 | Same author, older; Charm replaces it. |
| [Rodux](https://github.com/Roblox/rodux) | Apache-2.0 | 338 | Jun 2026 | Redux style; verbose for small teams. |

## Utilities

| Library | Licence | ★ | Last push | Verdict |
|---|---|---|---|---|
| [Signal, Trove, Timer, Component…](https://github.com/Sleitnick/RbxUtil) (`sleitnick/*`) | MIT | 477 | Aug 2026 | **IN KIT** (Signal, Trove). Component and Timer *optional*. |
| [Promise](https://github.com/evaera/roblox-lua-promise) (`evaera/promise`) | MIT | 357 | Aug 2024 | **IN KIT.** Finished and stable. |
| [Janitor](https://github.com/howmanysmall/Janitor) | MIT | 155 | Jul 2026 | Same job as Trove; we use one, not both. |
| [Nevermore](https://github.com/Quenty/NevermoreEngine) | MIT | 637 | Nov 2026 | Huge, high quality, but it's its own world (own loader). Good to read and borrow from, too big to adopt. |
| [Knit](https://github.com/Sleitnick/Knit) | MIT | 632 | archived | Its author archived it. Our own Init/Start loader does the useful part. |
| [Cmdr](https://github.com/evaera/Cmdr) (`evaera/cmdr`) | MIT | 548 | Oct 2026 | **IN KIT.** Admin/dev console for testing (give coins, skip round). |
| [Adonis](https://github.com/Epix-Incorporated/Adonis), [Kohl's Admin](https://github.com/kohls-admin/kohls-admin) | MIT | 517 / 51 | Nov 2026 | Full admin systems for moderators, for after launch. |

## Physics, projectiles, zones, camera, tweening, VFX

| Library | Licence | ★ | Last push | Verdict |
|---|---|---|---|---|
| [ZonePlus](https://github.com/1ForeverHD/ZonePlus) | MIT | 102 | Jul 2024 | "Player entered this area" (shops, pads, safe zones). Not on Wally; take it from the Creator Store or GitHub when needed. |
| FastCast (projectiles) | — | — | — | The original GitHub repo is gone. Forks ([FastCast2](https://github.com/weenachuangkud/FastCast2)) have no clear licence. **Avoid** until one has a proper licence; for simple shots, a raycast per frame is enough. |
| [Secure-Cast](https://github.com/1Axen/Secure-Cast) | MIT | 32 | archived | Server-checked projectiles; archived, read for ideas only. |
| [SimplePath](https://github.com/ahmicy/simplepath) | MIT | 70 | Jun 2026 | Easy NPC pathfinding. |
| [Jecs](https://github.com/Ukendio/jecs) (`ukendio/jecs`) | MIT | 486 | Oct 2026 | *optional.* Entity Component System for hundreds of NPCs or projectiles. Active; Matter is archived. |
| [RbxCameraShaker](https://github.com/Sleitnick/RbxCameraShaker) | MIT | 128 | Jul 2023 | Camera shake on hits and explosions. Old but it works. Not on Wally; copy the file with its licence if needed. |
| [Ripple](https://github.com/littensy/ripple) (`littensy/ripple`) | MIT | 139 | Jul 2026 | **IN KIT.** Springs and tweens for UI motion. |
| [spr](https://github.com/Fraktality/spr) | MIT | 146 | Jul 2024 | One-line springs. Not on Wally. |
| [Flipper](https://github.com/Reselim/Flipper) | MIT | 144 | 2021 | Unmaintained; use Ripple. |
| [WindShake](https://github.com/boatbomber/WindShake) (`boatbomber/windshake`) | MIT | 88 | Jul 2026 | *optional.* Cheap wind on grass and trees. |
| VFX packs | — | — | — | No good open-source VFX library exists. GitHub "VFX" results today are mostly spam (see below). Use Roblox's free Creator Store particle emitters and our UIKit celebrations. |

## Testing and tooling (all free)

| Tool | Licence | ★ | Verdict |
|---|---|---|---|
| [Rojo](https://github.com/rojo-rbx/rojo) 7.4.4 | MPL-2.0 | 1880 | Already used. |
| [Wally](https://github.com/UpliftGames/wally) 0.3.2 | MPL-2.0 | 514 | Already used. |
| [Rokit](https://github.com/rojo-rbx/rokit) | MIT | 516 | Already used; pins tool versions. |
| [Lune](https://github.com/lune-org/lune) | MPL-2.0 | 982 | **IN KIT** (`rokit.toml`). Runs our pure-logic tests outside Studio in under a second. Ball Arena already does this. |
| [Jest Lua](https://github.com/jsdotlua/jest-lua) (`jsdotlua/jest`) | MIT | — | Tests that need real Roblox objects, run in Studio. Add later if needed. |
| [TestEZ](https://github.com/Roblox/testez) | Apache-2.0 | 210 | Archived by Roblox; use Jest Lua instead. |
| [selene](https://github.com/Kampfkarren/selene), [StyLua](https://github.com/JohnnyMorganz/StyLua), [luau-lsp](https://github.com/JohnnyMorganz/luau-lsp) | MPL / MPL / MIT | 842 / 2340 / 567 | Linter, formatter, editor autocomplete. Already pinned. |

## Game templates

There is no well-maintained, permissively licensed full game template worth adopting. The
best-known ones are [roblox-project-template](https://github.com/BrookenRecord/roblox-project-template)
(MIT, 64★, last push Mar 2024) and [MonzterDev/Roblox-TS-Template](https://github.com/MonzterDev/Roblox-TS-Template)
(TypeScript, no licence). Round-system repos on GitHub all have 0 stars and mostly no licence.
That's why the kit's round loop, shop, daily goals and bag come from our own Ball Arena code.

## Creator Store free systems

Free models on the Creator Store can be used in our games under Roblox's terms, but they
don't come with an open-source licence and they often contain hidden scripts (backdoors).
Rules: only take models from known creators (TopbarPlus, ZonePlus, HD Admin are all on the
Store from their authors), open every Script inside before publishing, and delete any
`require(<number>)` or `getfenv` you didn't write. Meshes, sounds and particles are fine;
treat scripts as untrusted.

## Warning: fake "2026" repos

Several GitHub repos created this week have dozens of stars, no licence, and names like
"Best Open Source Roblox Tycoon Template 2026" or "FastCast2 2026 Parallel Engine". Real
projects don't get 70 stars on day one; these are star-farmed and are a known way of
spreading malware. Don't download them. Everything in the kit came through Wally from the
real authors' packages.

## What went into the kit

Core (installed): ProfileStore, Signal, Trove, t, Promise, Charm, Charm-sync, Ripple, Cmdr,
Iris, plus Lune for tests. Optional (one line to switch on): Fusion, Vide, React, Jecs,
ByteNet, Component, Timer, WindShake. Our own modules: data, shop, bag, daily goals, rarity
rolls, round loop, match scoring, rate limiting, remotes, and the cartoon UI kit.
