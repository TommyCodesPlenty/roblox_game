# Ball Arena (1v1)

A sunny island lobby with 10 numbered arenas. Two players stand on an arena's pads, and a
1v1 starts: each round both secretly pick a ball from their loadout, secretly aim, and the
balls launch and fight on their own. First to 2 round wins takes the match.

Around the fights: 18 toy balls in five rarities, a coin counter (a win pays 100 coins,
a loss or a draw 20), daily goals, two capsule-machine dispensers (Normal and Brainrot)
with a scrolling prize strip, and a Ball Bag where you pick the three balls you take
into an arena. Every ball comes from a dispenser; there is no store.

This is a separate Rojo project from Cast Into The Sky. It lives in `ballarena/` and
`ballarena.project.json`, and it doesn't touch `src/` or `default.project.json`.

> **Rojo overwrites Studio.** When Rojo connects, the `BallArena` folders in Studio are
> replaced by the files in this repository. Anything built by hand in those folders is
> lost. So: change the game in these files, or copy Studio-only work here first
> (`_studio_export/` holds earlier copies).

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
| Damage | Default vs Heavy: a bump costs each ball the other's body damage (see `Config/Balls.luau`). The ball that drives straight in hits harder than one caught from the side. |
| Gun Ball | Fires straight shots on a timer, aimed a little ahead of where the opponent is heading. Shots never turn in flight. |
| Camera | From the first second of a match the screen shows the playfield, not your character. |
| Dispensers | Walk to a capsule machine (Normal on the right, Brainrot on the left), press Dispense. The prize strip scrolls and stops on your ball, and it is in your bag. |
| Reduced motion | In a dispenser window, switch "Reduced motion" on. The prize fades in instead of scrolling. |
| Match coins | Finish a match: the result screen shows +100 coins for a win and +20 for a loss or draw. |
| Bag | Press BAG. Pick a ball to see its model, stats and ability, and equip three. |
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
- `Combat.luau`: ball radius (4), start speed (24) and how fast it ramps up (to 40), field size (50 × 36), how well shooters aim ahead (`ShotLead`), how much harder a straight-on ram hits than a glancing one (`ImpactDirect`, `ImpactGlance`), hit cooldown, snapshot rates.
- `Sides.luau`: the blue (left) and red (right) player colours.
- `Theme.luau`: the cartoon colour palette used by the world, the arenas and every menu.
- `Sounds.luau`: which sound plays for each event, with volume and pitch.
- `Practice.luau`: the practice bot (on/off, wait time, how well it aims).
- `Timing.luau`: countdown, selection, aiming, launch, combat, result durations.
- `Rules.luau`: wins needed (2), max rounds (5), cards offered (3).
- `Inventory.luau`: which balls new players own.
- `Layout.luau`: number of arenas and where they are placed.

Coins and rarities are in `shared/Economy.luau` (coins per win, loss and draw, the two
dispensers with their balls and prices, the chance of each rarity) and
`shared/Daily.luau` (the daily goals and their rewards). The prize strip's speed, card
count, colours and sounds are in `shared/DispenserRevealConfig.luau`.

After changing ball stats or combat numbers, check the balance (see "Automated checks"):
`lune run ballarena/tests/balance.luau` makes every ball fight every other ball and
prints each ball's win share. Aim for everything between about 40% and 60%.

## Add a new ball

1. Copy a block in `Config/Balls.luau` and give it a new `id` (for example `Spiky`), a name,
   a description, stats, a `rarity` and a `visual.color`. Keep `material = "SmoothPlastic"`.
2. Give it a face: add `function LOOKS.Spiky(pen) ... end` in `shared/BallVisuals.luau`.
   Without one it gets the plain friendly face. Rarity effects (shine, sparkles, aura,
   orbiting stars) are added automatically from its `rarity`.
3. It is in the Normal dispenser automatically. To put it in the Brainrot dispenser
   instead, add its id to `Pools.Brainrot.ids` in `shared/Economy.luau`. For a starter
   ball add it to `Config/Inventory.luau`.
4. If it needs a special power, copy `Sim/Abilities/Gun.luau` to a new file, keep the
   `Init` / `Step` / `Snapshot` functions, add one line to `Sim/Abilities/init.luau`, and
   set `ability = { type = "...", ... }` on the ball. Abilities run inside the shared 2D
   simulation, so the server stays in charge.

## How the code is organised

| Where | What |
|---|---|
| `shared/Sim/CombatSim.luau` | Fixed-step 2D fight in arena-local X/Y. Handles bounces, overlap separation, anti-tunnelling, once-per-encounter damage, and simultaneous KO = draw |
| `shared/Sim/Abilities/` | Ability modules (Gun, CR6, Verity, Zone, Bat) |
| `shared/BallVisuals.luau` | What each ball looks like: face, accessory and rarity effects (looks only) |
| `shared/Economy.luau`, `Daily.luau`, `Loadout.luau` | Coins, dispenser pools, rarities and odds, daily goals, loadout rules |
| `shared/DispenserRevealConfig.luau`, `DispenserRevealLayout.luau`, `CurrencyIcon.luau` | The prize strip's settings and maths, and the golden-ball coin icon |
| `server/Match.luau` | One match's state machine (selection → aiming → launch → combat → results) |
| `server/Lobby.luau` | Pad reservations and ready countdowns for all arenas |
| `server/ArenaService.luau` | Builds arenas, checks pads by position, validates remotes, handles respawn and disconnect |
| `server/SimScheduler.luau` | The single Heartbeat loop that steps every active match |
| `server/DataService.luau` | Saves balls, loadout, coins, daily goals and W/L/D. Each match result has a receipt so it is paid once. A failed load gives temporary mode with no overwrites |
| `server/DispenserService.luau` | One prize per numbered request, so a retry or double click never rolls twice |
| `server/ExpansionTests/` | Tests that run inside Studio (loadout, reveal, lobby and economy) |
| `server/Build.luau` | Helpers for the cartoon world: islands, trees, fences, clouds, signs |
| `server/ArenaBuilder.luau` | Builds the sky, the islands, bridges and the arenas out of parts (no uploaded assets) |
| `server/LobbyExtension.luau`, `Dispenser.luau` | The hub: plaza, ball showcase, and the two capsule machines |
| `client/Controllers/Kit.luau` | The menu style in one place: chunky text, buttons, windows, confetti, flying coins, sounds |
| `client/Controllers/BallCard.luau` | How a ball is shown in menus (small card and the detailed card) |
| `client/Controllers/` | State, Camera, Aim, Render (balls, pops, showcase), UI (match screens), EconomyUI (coins, goals, dispensers), RewardReveal (prize strip), Inventory (bag) |

## Automated checks (optional, free)

These run outside Roblox with [Lune](https://github.com/lune-org/lune):

```powershell
lune run ballarena/tests/run.luau            # simulation, match rules, lobby (pure logic)
lune run ballarena/tests/balance.luau        # every ball vs every ball: win share, round length, shot accuracy
rojo build ballarena.project.json -o BallArena.rbxl
lune run ballarena/tests/smoke_server.luau   # real server scripts with fake players
lune run ballarena/tests/smoke_client.luau   # real client scripts with fake server messages
```

The smoke tests use a fake engine (`tests/harness.luau`). They catch script errors and
check the game flow. They don't replace playing it in Studio: they have no physics,
rendering, real networking or touch input.
