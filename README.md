# Rocket Incremental

A Roblox incremental game: upgrade a little rocket and fly it higher through the sky layers.

- Design doc: https://claude.ai/artifact/L4jtHtKR6Pue7wfQijFwPP
- Code lives here in Git and is synced into Roblox Studio with **Rojo**.
- The map, models and UI art are built in Studio and saved by **Team Create**.

Everything used here is free.

---

## 1. One-time setup on Windows

You already have VS Code, the Rojo extension (by evaera), Git and GitHub Desktop.

### 1.1 Install Rokit (installs our other tools for you)

Rokit downloads the exact versions of Rojo, Wally, Selene and StyLua listed in `rokit.toml`, so you and your friend always use the same versions.

1. Go to https://github.com/rojo-rbx/rokit/releases and download the newest file ending in `windows-x86_64.zip`.
2. Unzip it. You get `rokit.exe`.
3. In the unzipped folder, click the address bar, type `powershell` and press Enter.
4. Run:
   ```powershell
   .\rokit.exe self-install
   ```
5. Close every terminal and VS Code window, so they see the new tool.

### 1.2 Get the code

1. Open **GitHub Desktop** → **File → Clone repository** → pick `roblox_game` → **Clone**.
2. Click **Open in Visual Studio Code**.
3. When VS Code asks "install recommended extensions?", click **Install**. That adds Luau language support, Selene (finds mistakes) and StyLua (formats code on save).

### 1.3 Install tools and packages

In VS Code open **Terminal → New Terminal** and run:

```powershell
rokit install
wally install
```

- `rokit install` asks whether to trust each tool. Answer `y`.
- `wally install` downloads the free code packages into `Packages/` and `ServerPackages/`. These folders are not saved in Git; run `wally install` again whenever `wally.toml` changes.

Packages used (all free, from https://wally.run):

| Package | Why |
|---|---|
| ProfileStore (loleris) | Saves player data safely with session locking (DataService) |
| Signal (sleitnick) | Simple events between our own modules |
| Trove (sleitnick) | Cleans up connections and effects so nothing leaks |

### 1.4 Install the Rojo plugin in Studio

1. In VS Code press `Ctrl+Shift+P`, type **Rojo: Open menu**, press Enter.
2. Click **Install Roblox Studio plugin**. Restart Studio if it was open.

---

## 2. Syncing code into Studio

Do this every time you work on code.

1. In VS Code: `Ctrl+Shift+P` → **Rojo: Open menu** → click `default.project.json`. Rojo now runs and watches the files.
2. In Roblox Studio open the game (from **My Games**, or the Team Create place).
3. Go to the **Plugins** tab → **Rojo** → **Connect**.
4. Press **Play**. The Output window should show:
   ```
   [Server] Rocket Incremental server started with 2 modules
   [Client] Rocket Incremental client started with 1 modules
   ```
   If you see that, the setup works.

Every time you save a file in VS Code, it appears in Studio within a second.

### Where the code goes in Studio

| Folder in this repo | Shows up in Studio as |
|---|---|
| `src/shared/` | `ReplicatedStorage.Shared` (Config, Remotes, Types) |
| `src/server/` | `ServerScriptService.Server` (Main + Services) |
| `src/client/` | `StarterPlayer.StarterPlayerScripts.Client` (Main + Controllers) |
| `Packages/` | `ReplicatedStorage.Packages` |
| `ServerPackages/` | `ServerScriptService.ServerPackages` |

Anything outside those folders (Workspace, models you make, Lighting, StarterGui) is **not** touched by Rojo. Build those in Studio.

---

## 3. Rojo + Team Create together

Team Create lets you and your friend build the map in the same place at the same time. Rojo handles the scripts. They work together if you follow four rules:

1. **Scripts: edit only in VS Code.** Never edit a script inside the Rojo folders above in Studio. The next sync overwrites it and your change is lost.
2. **Map, models and UI art: build only in Studio.** Team Create saves them automatically. Put models in a `ReplicatedStorage.Models` folder (outside `Shared`), so Rojo leaves them alone.
3. **Pull before you connect.** In GitHub Desktop click **Fetch origin** → **Pull** before connecting Rojo. When you connect, your local files are pushed into the shared place for both of you, so you want the latest code.
4. **One Rojo connection at a time.** If both of you connect with different code, you overwrite each other. Say "I'm syncing" in your chat, and disconnect when you're done.

When the code is ready for players: sync, test with **Play**, then **File → Publish to Roblox**.

---

## 4. Adding your friend

### On GitHub (code)

1. Open the repo on github.com → **Settings** → **Collaborators** → **Add people**.
2. Type your friend's GitHub username and send the invite. They accept it from their email or GitHub notifications.
3. Your friend then follows section 1 on their own PC.

### On Roblox (the game is owned by a Group)

The game lives in a Roblox **Group**, so access comes from group roles, not personal friend lists.

1. **Opening it:** in Studio go to **My Games** → **Group Games** (or the group's name) and open the game. Team Create is on for group games, so you both edit the same place. Connect Rojo in *that* window.
2. **Giving your friend access:** the group owner opens https://create.roblox.com → switch to the group → the game → **Collaboration**, or the group's **Roles** settings, and gives your friend's role **Edit** access. Your friend must be in the group.
3. **Publishing:** **File → Publish to Roblox** updates the group's game. Robux the game earns go to the group's funds.

---

## 5. Day-to-day Git workflow (GitHub Desktop)

1. **Fetch origin** → **Pull** to get your friend's changes.
2. **Current branch → New branch** for each feature, e.g. `flight-minigame`.
3. Edit in VS Code, test in Studio.
4. In GitHub Desktop, write a short summary and click **Commit**, then **Push origin**.
5. Click **Create Pull Request**, have a look, and merge it on GitHub.

---

## 6. How the code is organised

- `src/shared/Config/` holds **every number** in the game (layers, odds, prices, events). Tuning after a playtest means editing only these files.
- `src/server/Services/` holds one module per server system (lobby, pads, saving, economy and so on). The server decides every result; the client only sends what the player pressed.
- `src/client/Controllers/` holds input, UI and visual effects.
- `Main.server.luau` and `Main.client.luau` load every module in their folder, call `Init()` on all of them, then `Start()`. To add a system, add a new module with `Init` and `Start`; nothing else to register.

| Server service | Does |
|---|---|
| LobbyBuilder | Builds the gameplay layer of the lobby from `Config/Lobby.luau`: pad triggers and glowing rims, station prompts and titles, sign screens, spawn, the Fog Wall overhead and sky lighting |
| PadService | Gives each player their own pad, puts them next to it on spawn, handles the Launch and station prompts |
| ShowcaseService | Launches the giant rocket in the middle every 150 s with a countdown board and T-10 toasts |

| DataService | Loads and saves each player's progress (session-locked), autosaves, sends changes to the client |
| FlightService | Starts flights (sends a seed), checks the finished run by replaying it, pays out; runs auto-launch |
| BarrierService | One shared HP pool per barrier per server; breaking it moves everyone whose next barrier it was |
| UpgradeService | Buys upgrades (Cash, Stardust and Core trees) and handles rebirth |
| RelicService | Museum scans, relic rolls and announcements |
| ExtrasService | Gamepasses, offline and online income, daily streak, codes, sky events, global leaderboard |

| Client controller | Does |
|---|---|
| LobbyUI | Shows short server messages as a toast at the top of the screen |
| DataClient | Local copy of the player's data and stats |
| HUD | Wallet, layer and barrier bar, launch and auto buttons, banners, results card |
| Menus | Workshop, Museum, Reactor (rebirth) and Store screens |
| FlightController | The 3D side-on flight run: your avatar riding the rocket, hazards, pickups, boss barriers |
| PadVisuals | The pad rocket in the lobby lifts off and lands when a player flies |

### How a run works

The server sends only a random seed. `Shared/Game/Flight.luau` turns the seed into the same run on both sides, the client plays it and reports which objects it touched, and the server replays it with `Flight.Simulate` to decide the pay-out. `lune run tools/test-flight` checks that client and server always agree, and `lune run tools/sim-economy [hours] [players]` simulates a player to check the pacing (about 1 h to the first rebirth, about 17 h to break the last Earth barrier solo).

### The lobby art (Blender)

All models (terrain, mountains, ocean, city, launch complex, rockets, station buildings) are made by `tools/blender/build_lobby.py`. It exports one `RocketLobby.glb` with a small colour-palette texture, plus preview renders.

```powershell
# with Blender installed:
blender -b -P tools/blender/build_lobby.py -- out --render
```

Getting it into the place (once per new version of the art):

1. In Studio: **File → Import 3D** and pick `RocketLobby.glb`. Keep the default settings and click **Import**.
2. Open **View → Command Bar**, paste this and press Enter:
   ```lua
   require(game.ServerStorage.SetupLobbyArt)()
   ```
   It renames the model to `LobbyArt`, lines it up with the pads (using three marker cubes), anchors it and sets up collisions.
3. Save the place.

The gameplay layer (`Workspace.Lobby`) is already in the place file. If you change pad or station positions, change them in both `Config/Lobby.luau` and the top of `build_lobby.py`.

### The flight models (Blender)

`tools/blender/build_flight.py` makes the 5 rocket tiers, pickups, 18 hazards, 8 barrier bosses, a cloud and the landing parachute in one `FlightAssets.glb`.

```powershell
blender -b -P tools/blender/build_flight.py -- out --render
```

1. In Studio: **File → Import 3D**, pick `FlightAssets.glb`, click **Import**.
2. In the Command Bar run:
   ```lua
   require(game.ServerStorage.SetupFlightAssets)()
   ```
   It fixes the rotation with the marker cubes and moves every model into `ReplicatedStorage.FlightAssets`. Without that folder the run still works, with plain blocks.
3. Save the place.

### Building the place file

```powershell
rojo build default.project.json -o RocketIncremental.rbxl
lune run tools/bake-lobby RocketIncremental.rbxl
```

`bake-lobby` saves `Workspace.Lobby` into the file so it shows in Studio without pressing Play.

### Checking code

```powershell
selene src      # finds mistakes
stylua src      # formats everything (VS Code also does this on save)
```

---

## Troubleshooting

- **`rokit` / `wally` is not recognised:** close and reopen VS Code after installing Rokit.
- **Rojo plugin says version mismatch:** run **Rojo: Open menu → Install Roblox Studio plugin** again, then restart Studio.
- **`wally install` cannot find a package:** check the name and version on https://wally.run and fix `wally.toml`.
- **Changes don't appear in Studio:** check the Rojo plugin says *Connected*, and that you saved the file.
