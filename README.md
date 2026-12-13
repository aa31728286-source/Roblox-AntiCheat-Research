# Roblox Anti-Cheat Research

A server-authoritative, observation-only anti-cheat prototype for Roblox experiences.

## Current Features

- **AC-01 Noclip observation:** samples character movement and records possible collision-path intersections.
- **Violation tracking:** keeps a bounded in-memory record of recent observations.
- **Admin dashboard:** read-only GUI showing player names, UserIds, violation reasons, details, and record age.
- **Admin access control:** the server validates UserIds before returning dashboard data.
- **Warn-only policy:** no automatic kicks, bans, or character repositioning.

## Project Layout

| File | Roblox location | Purpose |
| --- | --- | --- |
| `ViolationTracker.lua` | ServerScriptService / ModuleScript | Stores and returns recent observations |
| `AntiCheatConfig.lua` | ServerScriptService / ModuleScript | Admin UserId allowlist |
| `AntiNoclipServer.server.lua` | ServerScriptService / Script | Server-side movement observation and protected dashboard endpoint |
| `AntiCheatDashboard.client.lua` | StarterPlayer / StarterPlayerScripts / LocalScript | Admin-only monitoring GUI |

## Installation

1. In **ServerScriptService**, create a ModuleScript named `ViolationTracker` and paste `ViolationTracker.lua`.
2. In **ServerScriptService**, create a ModuleScript named `AntiCheatConfig` and paste `AntiCheatConfig.lua`.
3. In **ServerScriptService**, create a Script named `AntiNoclipServer` and paste `AntiNoclipServer.server.lua`.
4. In **StarterPlayer > StarterPlayerScripts**, create a LocalScript named `AntiCheatDashboard` and paste `AntiCheatDashboard.client.lua`.
5. Open `AntiCheatConfig.lua` and replace the example UserId `123456789` with your own Roblox UserId.
6. Test in a private Roblox Studio session with **Start Server** and at least one client.

## Important Configuration

The dashboard is hidden from non-admin players because the server returns records only to UserIds in `AdminUserIds`. Do not rely on client-side visibility as a security boundary; the server-side allowlist is the actual access check.

Set the character attribute `AntiCheatExempt` to `true` from trusted server code during approved teleports, dashes, scripted movement, or other legitimate movement abilities. Reset it to `false` when the exemption ends.

## Limitations and False Positives

The noclip check is a heuristic, not proof of cheating. Legitimate movement, latency, moving platforms, vehicles, physics impulses, custom character rigs, and map geometry can produce false positives. Tune the sampling thresholds for the experience and review observations before taking action.

Records are stored in memory and are cleared when the server session ends or the player leaves. Persistent storage and weapon-system validation are not included in this prototype.

## Safety Defaults

- Logging and dashboard display only.
- No automatic kicks or bans.
- No automatic position restoration.
- Server-side validation is required for every gameplay-critical action.

Use a private test place before deploying to a live experience.
