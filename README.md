# Roblox Anti-Cheat Research

A server-authoritative, observation-only anti-cheat prototype for Roblox experiences.

## Implemented

- **AC-01 Noclip observation:** records possible movement-through-geometry anomalies.
- **AC-02 Bomb placement validator helper:** checks round state, team eligibility, player life state, placement distance, allowed zones, and attempt cooldown. It still needs to be connected to the experience's actual server-side bomb handler.
- **AC-03 Abnormal teleport observation:** records unusually large server-observed position changes.
- **AC-04 Abnormal movement-speed observation:** records movement above a conservative configurable threshold.
- **Violation tracking:** stores a bounded set of recent observations in server memory.
- **Admin dashboard:** English GUI with refresh and search by player name, UserId, or violation.
- **Admin access control:** the server checks an explicit UserId allowlist before returning records.
- **Warn-only policy:** no automatic kicks, bans, or character repositioning.

## Project Files

| File | Roblox location | Purpose |
| --- | --- | --- |
| `ViolationTracker.lua` | ServerScriptService / ModuleScript | Stores and returns recent observations |
| `AntiCheatConfig.lua` | ServerScriptService / ModuleScript | Admin UserId allowlist |
| `AntiNoclipServer.server.lua` | ServerScriptService / Script | AC-01, AC-03, AC-04 movement observations and protected dashboard endpoint |
| `BombPlacementValidator.lua` | ServerScriptService / ModuleScript | Reusable server-side bomb placement checks |
| `AntiCheatDashboard.client.lua` | StarterPlayer / StarterPlayerScripts / LocalScript | Admin monitoring GUI |

## Installation

1. In **ServerScriptService**, create a ModuleScript named `ViolationTracker` and paste `ViolationTracker.lua`.
2. Create a ModuleScript named `AntiCheatConfig` and paste `AntiCheatConfig.lua`.
3. Create a Script named `AntiNoclipServer` and paste `AntiNoclipServer.server.lua`.
4. Create a ModuleScript named `BombPlacementValidator` and paste `BombPlacementValidator.lua`.
5. In **StarterPlayer > StarterPlayerScripts**, create a LocalScript named `AntiCheatDashboard` and paste `AntiCheatDashboard.client.lua`.
6. Your administrator UserId is configured in `AntiCheatConfig.lua`.
7. Test in a private Studio session using **Start Server** with at least one client.

## Admin Security

The dashboard is read-only. Non-admin clients receive no violation data because the server checks `AdminUserIds` before returning the snapshot. Client-side visibility is not a security boundary; server-side authorization is.

## Bomb Placement Integration

`BombPlacementValidator.lua` is a helper, not a drop-in replacement for an unknown bomb system. Call it from the existing **server-side** placement handler immediately before the server creates the objective. The server must supply trusted round/team state and a server-owned allowed-zone check. Never trust client-supplied round state, team permission, or zone approval.

See `AC-02-bomb-placement-validation.md` for an integration outline. The placeholder service names in that example must be replaced with the actual services in the experience.

## Movement Exemptions and False Positives

Set the character attribute `AntiCheatExempt` to `true` from trusted server code during approved teleports, dashes, knockbacks, vehicles, scripted movement, or other legitimate movement abilities. Reset it to `false` when the exemption ends.

Movement thresholds are starting points, not universal values. Tune `SUSPECTED_TELEPORT_DISTANCE`, `SUSPECTED_SPEED`, and `SAMPLE_INTERVAL` for the game's movement abilities and map. Latency, moving platforms, vehicles, physics impulses, custom rigs, and map geometry may cause false positives. Review records before taking action.

## Not Yet Implemented / Requires Game Integration

- **Flight detection:** requires the game's movement abilities, physics states, and map rules to avoid flagging legitimate flight or jumps.
- **Weapon validation:** ammo, fire rate, reload state, hit validation, and damage must be checked inside the actual server-owned weapon system.
- **RemoteEvent validation:** each gameplay RemoteEvent needs its own expected argument schema, permission checks, and rate limits. A generic blanket handler cannot safely validate unknown game events.
- **AC-02 live integration:** the actual bomb placement server handler and round/team/zone modules are not present in this repository.
- **Live dashboard streaming:** the dashboard currently refreshes on demand.
- **Persistence:** observations are in memory and reset when the server session ends or the player leaves.

## Safety Defaults

- Logging and dashboard display only.
- No automatic kicks or bans.
- No automatic position restoration.
- Validate gameplay-critical actions on the server.
- Test in a private place before deploying to a live experience.
