# Roblox Anti-Cheat Research

A server-first defensive framework for Roblox experiences. The default response mode is **observe and reject invalid requests**. It does not automatically kick, ban, or teleport players.

> **Important:** This repository is a set of integration modules and examples, not a drop-in anti-cheat product. Each module must be connected to the experience's real server-owned game systems and tested in Roblox Studio before release.

## Security principles

- Treat every client-provided value as untrusted.
- Keep permissions, progression, action timing, and authoritative state on the server.
- Validate remote argument types, structure, numeric bounds, permissions, distance, and action context.
- Rate-limit all client-triggerable server operations.
- Record suspicious behavior as evidence, not proof.
- Prefer reversible mitigation and manual review over automatic punishment.
- Keep admin-only tools behind server-side UserId allowlists.

## Included modules

| File | Purpose | Status / limitation |
|---|---|---|
| `AntiCheatConfig.lua` | Admin UserId allowlist | Configure with trusted account IDs only |
| `AntiNoclipServer.server.lua` | Server-observed movement, teleport, speed and flight observations | Heuristic; tune for the actual map and movement abilities |
| `FlightObserver.lua` | Sustained airborne-state observation | Requires exemptions for legitimate movement and map mechanics |
| `RemoteEventGuard.lua` | Token-bucket rate limiting and basic argument checks | Call from every relevant server remote handler |
| `ViolationTracker.lua` | Bounded in-memory observation records | Records are not persistent and are cleared when a player leaves |
| `VisibilityCuller.lua` | Server-side line-of-sight visibility state | Sends presentation updates; does not stop replication of character data |
| `VisibilityCuller.client.lua` | Local visual hiding/restoration | Cosmetic only; not a security boundary |
| `AntiCheatDashboard.client.lua` | Admin observation dashboard | Requires server-side allowlist and remotes |
| `BombPlacementValidator.lua` | Example objective-action validation helper | Requires game-specific integration and review before use |
| `WeaponValidator.lua`, `AimObserver.lua` | Example combat validation/observation modules | Not enabled automatically; integrate only with trusted server-owned game state |

## Critical limitation: visibility is not confidentiality

The visibility modules change what a normal client renders. They do **not** prevent a modified client from inspecting character instances or replicated positions. Do not describe this as guaranteed anti-wallhack protection. For sensitive information, design replication and server-side state so clients do not receive data they should not know.

## Installation layout

Place server-only ModuleScripts and Scripts in `ServerScriptService`:

- `AntiCheatConfig`
- `ViolationTracker`
- `RemoteEventGuard`
- `FlightObserver`
- `VisibilityCuller`
- `AntiNoclipServer`

Place the LocalScripts in `StarterPlayer > StarterPlayerScripts`:

- `AntiCheatDashboard.client.lua`
- `VisibilityCuller.client.lua`

The server creates the `AntiCheatRemotes` folder and its required remotes at runtime. Do not create duplicate remotes manually.

## Configuration

1. Open `AntiCheatConfig.lua`.
2. Replace the sample admin UserId with your own trusted Roblox UserId.
3. Keep the allowlist server-side. Never accept admin status from a LocalScript or RemoteEvent argument.
4. Keep observation-only behavior while testing.
5. Set legitimate movement exemptions from trusted server code only.

## Before publishing

- Read `INTEGRATION-GUIDE.md`.
- Complete `STUDIO-TEST-CHECKLIST.md`.
- Connect every client-triggered action to server-side validation.
- Test with multiple Studio clients and simulated latency.
- Confirm that legitimate movement, respawns, vehicles, ladders, knockback, and map geometry do not create repeated false positives.
- Review all game-specific modules. This repository cannot infer your actual round, team, objective, inventory, or character systems.

## Evidence and reports

- `AC-01-noclip.md` and related reports distinguish suspected behavior from confirmed findings.
- Screenshots alone are not sufficient to establish a cheat or identify its cause.
- Keep original evidence and authorized server logs when investigating incidents.

## References

- [Roblox: Securing the client-server boundary](https://create.roblox.com/docs/scripting/security/client-server-boundary)
- [Roblox: Security and cheat mitigation tactics](https://create.roblox.com/docs/scripting/security/security-tactics)
- [Roblox: Server-side detection and consequencing](https://create.roblox.com/docs/scripting/security/server-side-detection)
