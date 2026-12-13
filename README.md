# Roblox Anti-Cheat Research

A server-authoritative, observation-only anti-cheat prototype for Roblox experiences.

## Features

- **AC-01 Noclip observation:** records possible movement-through-geometry anomalies.
- **AC-02 Bomb placement validation helper:** checks round state, team eligibility, player life state, placement distance, allowed zones, and attempt cooldown.
- **Violation tracking:** stores a bounded set of recent observations in server memory.
- **Admin dashboard:** English GUI with refresh and search by player name, UserId, or violation.
- **Admin access control:** the server checks an explicit UserId allowlist before returning records.
- **Warn-only policy:** no automatic kicks, bans, or character repositioning.

## Project Files

| File | Roblox location | Purpose |
| --- | --- | --- |
| `ViolationTracker.lua` | ServerScriptService / ModuleScript | Stores and returns recent observations |
| `AntiCheatConfig.lua` | ServerScriptService / ModuleScript | Admin UserId allowlist |
| `AntiNoclipServer.server.lua` | ServerScriptService / Script | Noclip observation and protected dashboard endpoint |
| `BombPlacementValidator.lua` | ServerScriptService / ModuleScript | Reusable server-side bomb placement checks |
| `AntiCheatDashboard.client.lua` | StarterPlayer / StarterPlayerScripts / LocalScript | Admin monitoring GUI |

## Installation

1. In **ServerScriptService**, create a ModuleScript named `ViolationTracker` and paste `ViolationTracker.lua`.
2. Create a ModuleScript named `AntiCheatConfig` and paste `AntiCheatConfig.lua`.
3. Create a Script named `AntiNoclipServer` and paste `AntiNoclipServer.server.lua`.
4. Create a ModuleScript named `BombPlacementValidator` and paste `BombPlacementValidator.lua`.
5. In **StarterPlayer > StarterPlayerScripts**, create a LocalScript named `AntiCheatDashboard` and paste `AntiCheatDashboard.client.lua`.
6. Replace the example UserId `123456789` in `AntiCheatConfig.lua` with your own Roblox UserId.
7. Test in a private Studio session using **Start Server** with at least one client.

## Admin Security

The dashboard is read-only. Non-admin clients receive no violation data because the server checks `AdminUserIds` before returning the snapshot. Client-side visibility is not a security boundary; server-side authorization is.

## Bomb Placement Integration

`BombPlacementValidator.lua` is a helper, not a drop-in replacement for an unknown bomb system. Call it from the existing **server-side** placement handler immediately before the server creates the objective. The server must supply trusted round/team state and a server-owned allowed-zone check. Never trust client-supplied round state, team permission, or zone approval.

See [AC-02-illegal-bomb-placement.md](AC-02-illegal-bomb-placement.md) for an integration outline. The placeholder service names in that example must be replaced with the actual services in the experience.

## Movement Exemptions and False Positives

Set the character attribute `AntiCheatExempt` to `true` from trusted server code during approved teleports, dashes, scripted movement, or other legitimate movement abilities. Reset it to `false` when the exemption ends.

Noclip observations are heuristic, not proof of cheating. Latency, moving platforms, vehicles, physics impulses, custom rigs, and map geometry may cause false positives. Review records before taking action.

## Limitations

- Records are in memory and reset when the server session ends or the player leaves.
- The dashboard refreshes on demand; it does not stream live updates.
- Bomb validation requires integration with the experience's actual round, team, zone, and objective services.
- Weapon, ammo, fire-rate, and damage checks require the game's weapon system and are not enabled by this prototype.

## Safety Defaults

- Logging and dashboard display only.
- No automatic kicks or bans.
- No automatic position restoration.
- Validate gameplay-critical actions on the server.
- Test in a private place before deploying to a live experience.
