# Scripts

## Files
- `ViolationTracker.lua` — ModuleScript that tracks recent server-side observations in memory.
- `AntiNoclipServer.server.lua` — server Script that samples character movement and logs possible collision-path anomalies.

## Setup
1. In `ServerScriptService`, create a ModuleScript named `ViolationTracker` and paste the contents of `ViolationTracker.lua`.
2. In `ServerScriptService`, create a Script named `AntiNoclipServer` and paste the contents of `AntiNoclipServer.server.lua`.
3. Keep the game in a private test environment while evaluating results.

## Safety defaults
- Logging only.
- No automatic bans or kicks.
- No automatic position restoration.
- Tune `SAMPLE_INTERVAL` and `MIN_MOVE_DISTANCE` for the game's movement system.
- Legitimate teleports, dashes, knockbacks, vehicles, moving platforms, and abilities need explicit game-specific handling.

This is a prototype. Review and test it with the game's current Roblox APIs and architecture before use.
