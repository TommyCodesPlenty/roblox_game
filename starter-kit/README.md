# Starter kit

A ready-to-copy base for new Roblox games: saving, remotes, shop, bag, daily goals,
rarity rolls, a round loop and a cartoon UI kit, plus the best free open-source packages.
It's a separate Rojo project; it doesn't touch Cast Into The Sky (`src/`) or Ball Arena
(`ballarena/`). The research behind the package choices is in
[`docs/starter-kit-research.md`](../docs/starter-kit-research.md).

## Start a new game

1. Copy the `starter-kit` folder to a new folder (or a new repository) and open it in VS Code.
2. In a terminal in that folder:
   ```powershell
   rokit install
   wally install
   rojo build -o Game.rbxl
   rojo serve
   ```
3. In Studio, open `Game.rbxl`, then **Plugins → Rojo → Connect**, then **Play**.
   You get a coin counter, SHOP and GOALS buttons and a round timer. Each round pays coins,
   and the shop and daily goals work. Data is throwaway in Studio
   (`Config/Data.luau → MockInStudio`); it saves for real in the published game.
4. Run the logic tests any time: `lune run tests/run.luau`.

## What each piece does

### Our modules (`src/shared/Kit/`, pure Luau, tested with Lune)

| Module | What it does |
|---|---|
| `Net` | Declares every remote in `Config/Remotes.luau`. `Net.On(name, check, handler)` type-checks the arguments with `t` and rate-limits each player. |
| `Shop` | Buy rules: price, one-only items, stack limits. The server buys, the client only greys out buttons. |
| `Bag` | Equip slots (Ball Arena's loadout, any size): validate, auto-fill, change one slot. |
| `Daily` | Daily goals that reset each UTC day and pay once. |
| `Rarity` | Weighted rolls from rarity tiers, a luck multiplier, and "1 in 250" text. |
| `Score` | Best-of-N match scoring with draws, for any number of sides. |
| `RateLimit` | Token bucket per player. |
| `Sampling` | Picks N distinct random items (e.g. cards offered each round). |

### Server services (`src/server/Services/`)

| Service | What it does |
|---|---|
| `DataService` | ProfileStore saving with session lock. Shares fields as Player attributes and leaderstats. Change data through `DataService.Update`. |
| `ShopService` | Handles the `Buy` remote. |
| `BagService` | Handles the `Equip` remote; fills empty slots when a player joins. |
| `DailyService` | `DailyService.Record(player, { played = 1 })` from your game code. |
| `RoundService` | Intermission → Round → Results loop. Pays coins, counts wins, feeds daily goals. Set `OnRoundStart` / `OnRoundEnd` to plug in your game. Turn it off in `Config/Rounds.luau`. |

`Main.server.luau` loads every file in `Services/` and calls `Init()` then `Start()`.
Add a service by adding a file. The client does the same with `Controllers/`.

### Client (`src/client/`)

| File | What it does |
|---|---|
| `UIKit` | Ball Arena's cartoon UI: outlined labels, bouncy buttons, pop-in windows, coin icon, confetti, star bursts, coins flying to the counter, sounds, phone/4K scaling. Colours from `Config/Theme.luau`. |
| `Controllers/HudController` | Example HUD built with UIKit: coins, round timer, toasts, shop and goals windows. Change it or delete it. |

### Packages (`wally.toml`)

| Package | Use it for |
|---|---|
| ProfileStore | Saving (already used by DataService). |
| Signal | Events between modules (`DataService.Loaded`). |
| Trove | Cleaning up connections and parts when something ends. |
| t | Checking what clients send (already used by Net). |
| Promise | Waiting on things without callback chains. |
| Charm + CharmSync | Shared game state, synced to clients, when attributes aren't enough. |
| Ripple | Smooth springs and tweens for UI. |
| Cmdr | Dev console (F2) for testing: give coins, skip rounds. |
| Iris | Quick debug sliders and panels while tuning. |

More options (Fusion, Vide, React, Jecs, ByteNet…) are commented in `wally.toml`; remove
the `#` and run `wally install`. Licences are in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).

## Tuning

Everything you'd change per game is in `src/shared/Config/`: saved fields (`Data`),
shop items (`Shop`), daily goals (`Daily`), bag size (`Bag`), round times and rewards
(`Rounds`), rarity tiers (`Rarities`), colours (`Theme`), sounds (`Sounds`) and remotes
(`Remotes`).

## Not checked yet

The packages couldn't be downloaded in the cloud machine this was built on, so the kit
was checked with `rojo build` and the Lune tests, but not yet played in Studio with the
real packages. The first `wally install` + Play on your laptop is that check.
