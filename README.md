# Roblox Anti-Cheat Research

A server-authoritative, observation-only anti-cheat framework for Roblox experiences.

## Implemented

- **AC-01 Noclip observation:** records possible movement-through-geometry anomalies.
- **AC-02 Bomb placement validator:** reusable checks for round state, team eligibility, player life state, placement distance, allowed zones, and attempt cooldown. Requires a call from the actual server-side bomb handler.
- **AC-03 Abnormal teleport observation:** records unusually large server-observed position changes.
- **AC-04 Abnormal movement-speed observation:** records movement above a configurable threshold.
- **AC-05 Flight observation:** conservative sustained-airborne heuristic integrated into the movement monitor. Approved flight abilities must be exempted by trusted server code.
- **RemoteEventGuard:** reusable request-rate and argument-schema validation helper. Each actual RemoteEvent handler must call it.
- **WeaponValidator:** reusable server-owned magazine, fire interval, and reload-state helper. The actual weapon server handler must call it.
- **Violation tracking:** bounded in-memory observation history with a 60-second window and per-player record cap.
- **Admin dashboard:** English read-only GUI, search, 5-second automatic refresh, manual refresh, and two-step clear of current server records.
- **Admin access control:** server checks the UserId allowlist before returning or clearing records.
- **Warn-only policy:** no automatic kicks, bans, or character repositioning.

## Project Files

| File | Roblox location | Purpose |
| --- | --- | --- |
| `ViolationTracker.lua` | ServerScriptService / ModuleScript | Stores and returns recent observations |
| `AntiCheatConfig.lua` | ServerScriptService / ModuleScript | Admin UserId allowlist |
| `AntiNoclipServer.server.lua` | ServerScriptService / Script | AC-01, AC-03, AC-04, AC-05 and protected admin endpoints |
| `FlightObserver.lua` | ServerScriptService / ModuleScript | Sustained-airborne observation helper |
| `BombPlacementValidator.lua` | ServerScriptService / ModuleScript | Bomb placement validation helper |
| `RemoteEventGuard.lua` | ServerScriptService / ModuleScript | Remote request rate/schema helper |
| `WeaponValidator.lua` | ServerScriptService / ModuleScript | Server-side ammo/fire/reload state helper |
| `AntiCheatDashboard.client.lua` | StarterPlayer / StarterPlayerScripts / LocalScript | Admin monitoring GUI |
| `INTEGRATION-GUIDE.md` | Documentation | Examples for connecting reusable helpers |

## Installation

1. In **ServerScriptService**, create ModuleScripts named `ViolationTracker`, `AntiCheatConfig`, `FlightObserver`, `BombPlacementValidator`, `RemoteEventGuard`, and `WeaponValidator`, then paste the matching files.
2. Create a Script named `AntiNoclipServer` in **ServerScriptService** and paste `AntiNoclipServer.server.lua`.
3. Create a LocalScript named `AntiCheatDashboard` in **StarterPlayer > StarterPlayerScripts** and paste `AntiCheatDashboard.client.lua`.
4. The administrator UserId is configured in `AntiCheatConfig.lua`.
5. Test in a private Studio session using **Start Server** with at least one client.

## Admin Security

The server validates the administrator UserId for both snapshot retrieval and clear-log requests. The dashboard is read-only apart from clearing the current in-memory observation list. Non-admin clients receive no records and cannot clear them.

## Important Integration Notes

The RemoteEvent and weapon helpers are reusable modules, not automatic hooks. Roblox does not provide a safe universal way to intercept every gameplay RemoteEvent or replace an unknown weapon system. Follow `INTEGRATION-GUIDE.md` and call the relevant helper from each actual server-owned handler.

The bomb validator likewise needs the actual bomb placement handler and trusted round/team/zone services. Do not trust client-provided permissions, ammo, damage, cooldowns, round state, or zone approval.

## Movement Exemptions and False Positives

Set the character attribute `AntiCheatExempt` to `true` from trusted server code during approved teleports, dashes, flight abilities, knockbacks, vehicles, or scripted movement. Reset it to `false` when the exemption ends.

Movement thresholds are starting points, not universal values. Tune them for the experience's movement abilities and map. Latency, moving platforms, vehicles, physics impulses, custom rigs, jumps, and map geometry may cause false positives. Review observations before taking action.

## Current Limitations

- Weapon helper tracks server-owned ammo/fire/reload state but does not validate hit claims or calculate damage.
- RemoteEvent helper validates only events where the game handler explicitly calls it.
- AC-02 bomb placement helper still needs the actual bomb system connected.
- Observation records are in memory, limited to a rolling 60-second window, and reset when the server session ends or the player leaves.
- The dashboard polls every 5 seconds; it is not a push-based live stream.
- This code has not yet been run through a Roblox Studio runtime test.

## Safety Defaults

- Observation and request rejection only; no automatic player punishment.
- No automatic kicks or bans.
- No automatic position restoration.
- Validate gameplay-critical actions on the server.
- Test in a private place before deploying to a live experience.
