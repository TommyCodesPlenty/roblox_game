# Third-party packages

The kit doesn't copy anyone's code into this repository. Wally downloads each package
from its author into `Packages/` and `ServerPackages/` (git-ignored), and every package
keeps its own LICENSE file there. All of them are free for commercial games.

| Package (Wally) | Version | Licence | Author / source |
|---|---|---|---|
| lm-loleris/profilestore | 1.0.3 | Apache-2.0 | loleris, https://github.com/MadStudioRoblox/ProfileStore |
| sleitnick/signal | 2.0.3 | MIT | Stephen Leitnick, https://github.com/Sleitnick/RbxUtil |
| sleitnick/trove | 1.8.0 | MIT | Stephen Leitnick, https://github.com/Sleitnick/RbxUtil |
| osyrisrblx/t | 3.1.1 | MIT | osyrisrblx, https://github.com/osyrisrblx/t |
| evaera/promise | 4.0.0 | MIT | evaera, https://github.com/evaera/roblox-lua-promise |
| littensy/charm | 0.11.1 | MIT | littensy, https://github.com/littensy/charm |
| littensy/charm-sync | 0.4.1 | MIT | littensy, https://github.com/littensy/charm |
| littensy/ripple | 0.10.2 | MIT | littensy, https://github.com/littensy/ripple |
| evaera/cmdr | 1.13.1 | MIT | evaera, https://github.com/evaera/Cmdr |
| michael-48/iris | 2.3.1 | MIT | Michael-48, https://github.com/Michael-48/Iris |

Tools (not shipped inside the game): Rojo, Wally, selene, StyLua and Lune are MPL-2.0,
Rokit is MIT.

`src/client/UIKit.luau`, `src/shared/Config/Theme.luau`, `Sounds.luau` and
`src/shared/Kit/Sampling.luau` come from our own Ball Arena code. The sounds are Roblox's
built-in `rbxasset://` sounds.

If you switch on an optional package in `wally.toml`, add a row here.
