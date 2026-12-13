# roblox-scripts

Executor scripts, hosted so each one loads with a single `loadstring`.

## Load

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/TheScripter101/roblox-scripts/main/equ-priv/equ-priv.lua"))()
```

Or through the loader, which reports download, compile and runtime errors instead of failing silently:

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/TheScripter101/roblox-scripts/main/equ-priv/loader.lua"))()
```

## Scripts

| Script | Path | What it is |
| --- | --- | --- |
| equ-priv | `equ-priv/equ-priv.lua` | Pilgrammed hub. WindUI shell, Auto Parry, Aim Assist, WalkSpeed |
| jank-hub | `jank-hub/loader.lua` | redirect stub to external delivery |

## Adding a new script

1. New folder, script inside it: `my-hub/my-hub.lua`.
2. Commit and push.
3. Load it with the raw URL shape below.

```
https://raw.githubusercontent.com/TheScripter101/roblox-scripts/main/<path>
```

Keep the repo public. `raw.githubusercontent.com` serves nothing from a private repo without a token, and executors do not send one.

## Notes

- Re-running a loader is safe: each hub kills its previous instance before building UI.
- Branch is `main`; the raw URL above follows it, so a push is live immediately.
