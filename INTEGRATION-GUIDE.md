# Integration Guide

This guide covers the general server-side anti-cheat modules. It does not replace integration with your experience's real server-owned systems.

## 1. Studio placement

**ServerScriptService** (server-only):
- `AntiCheatConfig` (ModuleScript)
- `ViolationTracker` (ModuleScript)
- `RemoteEventGuard` (ModuleScript)
- `FlightObserver` (ModuleScript)
- `VisibilityCuller` (ModuleScript)
- `AntiNoclipServer` (Script)

**StarterPlayer > StarterPlayerScripts** (client):
- `AntiCheatDashboard.client.lua` (LocalScript)
- `VisibilityCuller.client.lua` (LocalScript)

The server movement script creates `ReplicatedStorage.AntiCheatRemotes` and the dashboard/visibility remotes. Do not add duplicate instances.

## 2. Admin allowlist

Edit `AntiCheatConfig.lua` and keep only trusted numeric Roblox UserIds. Authorization is checked on the server. A client-side UI check is never sufficient.

## 3. Remote input validation

Call `RemoteEventGuard.Check` at the beginning of every relevant `OnServerEvent` handler. Use `table.pack(...)` so the argument count remains correct when nil values are present.

```lua
local ServerScriptService = game:GetService("ServerScriptService")
local Guard = require(ServerScriptService:WaitForChild("RemoteEventGuard"))

remote.OnServerEvent:Connect(function(player: Player, ...)
    local args = table.pack(...)
    local allowed, reason = Guard.Check(player, "ActionName", args, {
        maxRequests = 8,
        windowSeconds = 2,
        argumentCount = 1,
        argumentTypes = { "string" },
        maxStringLength = 48,
        logViolations = true,
    })

    if not allowed then
        warn("[AntiCheat] Rejected request:", reason)
        return
    end

    -- Validate permission, player state, distance, ownership, and game context
    -- against server-owned state before changing anything.
end)
```

The guard checks request frequency and basic argument shape. It does not decide whether an action is allowed in your game.

## 4. Movement exemptions

Only trusted server scripts should set `AntiCheatExempt`. Never let a client request or set this attribute directly.

```lua
character:SetAttribute("AntiCheatExempt", true)

task.delay(0.5, function()
    if character and character.Parent then
        character:SetAttribute("AntiCheatExempt", false)
    end
end)
```

Use the shortest exemption window that matches the legitimate server-authorized movement. Ensure cleanup also occurs if the character dies or the action is cancelled.

## 5. Visibility presentation

The server-side `VisibilityCuller` sends visibility changes to each client. The LocalScript changes `LocalTransparencyModifier` for presentation.

**This is not a secure anti-wallhack boundary.** Character instances and replicated data may still be inspected by modified clients. Do not rely on client hiding to protect hidden information.

## 6. Observation dashboard

The server creates:
- `GetViolationSnapshot`
- `ClearViolationRecords`

Both endpoints check `AntiCheatConfig.AdminUserIds` on the server. The tracker is in-memory only: records disappear when the server shuts down, and player records are cleared when that player leaves. Do not treat it as a persistent evidence archive.

## 7. Game-specific integration

Any objective, inventory, shop, round, team, or combat system must derive permissions and state from server-owned services. Never pass trusted booleans such as `teamAllowed`, `roundActive`, or `hasItem` from the client.

The example modules are helpers, not complete replacements for your game's existing handlers. In particular, do not copy placeholder callbacks that always return true.

## 8. Required testing

Follow `STUDIO-TEST-CHECKLIST.md` before publishing. Keep the response mode observation-only until false-positive rates are understood.
