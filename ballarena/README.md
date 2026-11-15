# Ball Arena (1v1 prototype)

A lobby with 10 numbered arenas. Two players stand on an arena's pads, and a 1v1 starts:
each round both secretly pick a ball, secretly aim, and the balls launch and fight on
their own. First to 2 round wins takes the match.

This is a separate Rojo project from Cast Into The Sky. It lives in `ballarena/` and
`ballarena.project.json`, and it doesn't touch `src/` or `default.project.json`.

## Play it in Studio

1. In VS Code, open a **new** terminal and run:
   ```powershell
   rojo build ballarena.project.json -o BallArena.rbxl
   rojo serve ballarena.project.json
   ```
2. In Roblox Studio, go to **File → Open from File** and pick `BallArena.rbxl`.
   Don't use the group game for this.
3. Go to **Plugins → Rojo → Connect**. Every file you save now syncs live.
4. **Test → Clients and Servers → 2 Players → Start**. Studio opens a server and two
   player windows.
5. In each player window, walk onto one of the two green pads in front of the same arena.
   The match starts after 3 seconds.

The game builds the lobby and arenas itself when the server starts, so the place needs
no map.

### What to try

| Test | How |
|---|---|
| Pad cancel | Step off a pad during the 3 s countdown. It should cancel. |
| Selection timeout | Don't click a card. After 12 s a random offered ball is picked. |
| Aim timeout | Don't confirm. After 8 s you launch towards the opponent's start. |
| Damage | Default vs Heavy: one bump takes Default 100→90 and Heavy 150→135. |
| Gun Ball | First shot at 3 s, then one every 3 s, 5 damage each. Shots fly straight. |
| Respawn | Press Esc → Reset Character mid-match. You stay in the match, and the camera comes back. |
| Disconnect | Close one player window mid-match. The other wins by forfeit. |
| Practice bot | Press Play alone and stand on a pad for 6 s. A bot joins. |
| Simultaneous matches | Use 4 players (**Test → 4 Players**) on two arenas. |
| Saving | Needs **Game Settings → Security → Enable Studio Access to API Services** on a *published* place. Without it, the lobby says "not saving this session" and the game still plays. |

Controls: on desktop the arrow follows the mouse; click the arena, press Space, or press
CONFIRM. On mobile, drag the round "DRAG TO AIM" pad, then press CONFIRM.

## Change stats and timings

Change only the files in `ballarena/src/shared/Config/`:

- `Balls.luau`: health, impact damage, Gun Ball shot timing, damage, speed and lifetime, colours.
- `Combat.luau`: ball radius (4), start speed (32) and how fast it ramps up, field size (50 × 36), hit cooldown, snapshot rates.
- `Sides.luau`: the blue (left) and red (right) player colours.
- `Theme.luau`: the Neon Arcade colour palette used by the lobby, the arenas and the menus.
- `Rarity.luau`: the rarity tiers (looks only: card colour, trail length, orbiting sparks).
- `Sounds.luau`: which sound plays for each event, with volume and pitch.
- `Practice.luau`: the practice bot (on/off, wait time, how well it aims).
- `Timing.luau`: countdown, selection, aiming, launch, combat, result durations.
- `Rules.luau`: wins needed (2), max rounds (5), cards offered (3).
- `Inventory.luau`: which balls new players own.
- `Layout.luau`: number of arenas and where they are placed.

## Add a new ball

1. Copy a block in `Config/Balls.luau` and give it a new `id` (for example `Spiky`), a name,
   stats, a `rarity`, and its looks: `style` (which model), `color` (shell) and `accent` (glow).
   For a new shape, add one function to `STYLES` in `client/Visuals/BallModels.luau`.
2. Give it to players by adding the id to `Config/Inventory.luau` (`StarterBalls`). You can
   also grant it later with `DataService.GrantBall(player, "Spiky")`, which saves it.
3. If it needs a special power, copy `Sim/Abilities/Gun.luau` to a new file (for example
   `Spikes.luau`), keep the `Init` / `Step` / `Snapshot` functions, add one line to
   `Sim/Abilities/init.luau`, and set `ability = { type = "Spikes", ... }` on the ball.
   Abilities run inside the shared 2D simulation, so the server stays in charge.

Cards are sampled from each player's owned list, so a bigger collection just works.
Each round offers 3 random distinct balls.

## How the code is organised

| Where | What |
|---|---|
| `shared/Sim/CombatSim.luau` | Fixed-step 2D fight in arena-local X/Y. Handles bounces, overlap separation, anti-tunnelling, once-per-encounter damage, and simultaneous KO = draw |
| `shared/Sim/Abilities/` | Ability modules (Gun) |
| `server/Match.luau` | One match's state machine (selection → aiming → launch → combat → results) |
| `server/Lobby.luau` | Pad reservations and ready countdowns for all arenas |
| `server/ArenaService.luau` | Builds arenas, checks pads by position, validates remotes, handles respawn and disconnect |
| `server/SimScheduler.luau` | The single Heartbeat loop that steps every active match |
| `server/DataService.luau` | Saves owned balls and W/L/D. A failed load gives temporary mode with no overwrites |
| `server/ArenaBuilder.luau` | Builds the Neon Arcade lobby and arenas out of parts (no uploaded assets) |
| `client/Controllers/` | State, Camera, Sound, Aim, Render (interpolated visuals) and UI |
| `client/Visuals/BallModels.luau` | What each ball looks like (looks only, the collision circle is the same for all) |
| `client/Visuals/Effects.luau` | Hit bursts, shock rings, knockouts and win effects |

## Automated checks (optional, free)

These run outside Roblox with [Lune](https://github.com/lune-org/lune):

```powershell
lune run ballarena/tests/run.luau            # simulation, match rules, lobby (pure logic)
rojo build ballarena.project.json -o BallArena.rbxl
lune run ballarena/tests/smoke_server.luau   # real server scripts with fake players
lune run ballarena/tests/smoke_client.luau   # real client scripts with fake server messages
```

The smoke tests use a fake engine (`tests/harness.luau`). They catch script errors and
check the game flow. They don't replace playing it in Studio: they have no physics,
rendering, real networking or touch input.
