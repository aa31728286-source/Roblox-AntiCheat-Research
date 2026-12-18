# Roblox Anti-Cheat Research

A server-first defensive framework for Roblox experiences. The default response mode is **observe and reject malformed requests**. It does not automatically kick, ban, or teleport players.

> **Important:** This repository contains integration modules and examples, not a drop-in anti-cheat product. Each module must be connected to the experience's real server-owned systems and tested in Roblox Studio before release.

## Security principles

- Treat every client-provided value as untrusted.
- Keep permissions and authoritative game state on the server.
- Validate remote argument types, sizes, numeric values, permissions, and action context.
- Rate-limit client-triggerable server operations.
- Treat suspicious behavior as a review signal, not proof.
- Prefer manual review over automatic punishment.
- Keep admin-only tools behind a server-side UserId allowlist.

## General infrastructure modules

| File | Purpose | Limitation |
|---|---|---|
| `AntiCheatConfig.lua` | Admin UserId allowlist | Only trusted account IDs belong here |
| `AntiNoclipServer.server.lua` | Server-observed movement anomalies | Heuristic; map and movement-specific false positives are possible |
| `FlightObserver.lua` | Sustained airborne-state observation | Legitimate movement and map mechanics need testing |
| `RemoteEventGuard.lua` | Token-bucket rate limiting and basic argument validation | Each event handler must still validate game rules and permissions |
| `ViolationTracker.lua` | Bounded in-memory observation history | Session-only; records expire after five minutes and are lost at server shutdown |
| `AntiCheatDashboard.client.lua` | Admin observation dashboard | Server-side allowlist remains authoritative |

## Anomaly detection coverage

See [`ANOMALY-CATALOG.md`](ANOMALY-CATALOG.md) for the active observation codes, known limitations, review workflow, and report template. The catalog also lists features that are not part of the active core.

## Optional visual experiment

`VisibilityCuller.lua` and `VisibilityCuller.client.lua` are separate presentation experiments and are **not started by the core movement script**. They only change what a normal client renders; they do not prevent a modified client from inspecting replicated character data. Do not treat them as a secure confidentiality or anti-wallhack boundary.

## Other game-specific examples

The repository may also contain objective or combat-related sample modules. They are not enabled by the general infrastructure and are not validated for your particular experience. They require separate review against the real server-owned game state before any use.

## Installation layout

Place these server-only scripts in `ServerScriptService`:

- `AntiCheatConfig` (ModuleScript)
- `ViolationTracker` (ModuleScript)
- `RemoteEventGuard` (ModuleScript)
- `FlightObserver` (ModuleScript)
- `AntiNoclipServer` (Script)

Place `AntiCheatDashboard.client.lua` in `StarterPlayer > StarterPlayerScripts` as a LocalScript.

The server creates `ReplicatedStorage.AntiCheatRemotes` and the dashboard remotes at runtime. Do not create duplicates manually.

## Configuration

1. Open `AntiCheatConfig.lua`.
2. Keep only trusted numeric Roblox UserIds in the admin allowlist.
3. Never accept admin status from a LocalScript or remote argument.
4. Keep observation-only behavior while testing.
5. Set movement exemptions only from trusted server code.

## Before publishing

- Read `INTEGRATION-GUIDE.md`.
- Complete `STUDIO-TEST-CHECKLIST.md`.
- Connect every relevant client-triggered operation to server-side validation.
- Test with multiple Studio clients and simulated latency.
- Test respawns, approved movement, vehicles, ladders, knockback, and map geometry.
- Review all game-specific modules separately. This repository cannot infer your round, team, inventory, or character systems.

## Evidence and reports

- Treat screenshots as leads, not conclusive proof.
- Keep original evidence and authorized server logs when investigating incidents.
- Do not automatically punish players based on one heuristic flag.

## References

- [Roblox: Securing the client-server boundary](https://create.roblox.com/docs/scripting/security/client-server-boundary)
- [Roblox: Security and cheat mitigation tactics](https://create.roblox.com/docs/scripting/security/security-tactics)
- [Roblox: Server-side detection and consequencing](https://create.roblox.com/docs/scripting/security/server-side-detection)
