# Studio Package Manifest

This manifest describes the repository files included in the general observation setup. It is a placement map, not an automatic installer.

## ServerScriptService

Create these objects with the exact Roblox class and name:

| Source file | Roblox class | Instance name |
|---|---|---|
| `AntiCheatConfig.lua` | ModuleScript | `AntiCheatConfig` |
| `ViolationTracker.lua` | ModuleScript | `ViolationTracker` |
| `RemoteEventGuard.lua` | ModuleScript | `RemoteEventGuard` |
| `FlightObserver.lua` | ModuleScript | `FlightObserver` |
| `AntiNoclipServer.server.lua` | Script | `AntiNoclipServer` |

## StarterPlayer > StarterPlayerScripts

| Source file | Roblox class | Instance name |
|---|---|---|
| `AntiCheatDashboard.client.lua` | LocalScript | `AntiCheatDashboard` |

## Do not import as part of this core package

- `VisibilityCuller.lua` and `VisibilityCuller.client.lua`: optional visual experiment, not a security boundary.
- Game-specific example handlers: not part of this general movement-observation package and require separate review.
- Any combat or attack-operation sample: not part of this installation package.

## Dependency order

1. Create the five ServerScriptService objects.
2. Paste the matching source into each object.
3. Create the dashboard LocalScript in StarterPlayerScripts.
4. Verify all names and classes in Explorer.
5. Run a private Studio test and inspect Output.

Roblox does not guarantee that sibling scripts start in a particular order. The server script uses `WaitForChild` and `require` to wait for its dependencies.

## Runtime-created objects

The server script creates `ReplicatedStorage.AntiCheatRemotes`, including the administrator snapshot and clear-record RemoteFunctions. Do not create duplicates manually.

## Configuration and privacy

Review `AntiCheatConfig.lua` before testing. Keep only trusted numeric UserIds in the administrator allowlist. Do not share screenshots containing private account information.

## Important limits

- This package is observation-oriented and does not automatically kick, ban, or teleport players.
- Movement checks are heuristics and can produce false positives.
- `RemoteEventGuard` is not a global interceptor and is not automatically attached to all game remotes.
- This package does not validate game-specific inventory, shop, round, team, or other action rules.
- Violation records are bounded, in-memory, and session-only.
- Complete the [Studio Test Checklist](STUDIO-TEST-CHECKLIST.md) before considering deployment.
