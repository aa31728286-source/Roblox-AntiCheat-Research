# Integration Guide

This guide covers the general anti-cheat infrastructure. It does not replace integration with the experience's real server-owned systems.

## 1. Studio placement

**ServerScriptService** (server-only):
- `AntiCheatConfig` (ModuleScript)
- `ViolationTracker` (ModuleScript)
- `RemoteEventGuard` (ModuleScript)
- `FlightObserver` (ModuleScript)
- `AntiNoclipServer` (Script)

**StarterPlayer > StarterPlayerScripts** (client):
- `AntiCheatDashboard.client.lua` (LocalScript)

The movement script creates `ReplicatedStorage.AntiCheatRemotes` and the dashboard remotes. Do not add duplicate instances.

The optional visibility experiment is not started by the core movement script. Do not install it as a security control.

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

    -- Independently validate permission, player state, ownership,
    -- distance, and game context using server-owned state.
end)
```

The guard checks request frequency and basic argument shape. Numeric rules accept `finiteNumber` or the backward-compatible `number` alias; both reject NaN and infinities. Supported argument rules are `finiteNumber`, `number`, `Vector3`, `CFrame`, `string`, `table`, `boolean`, and `Instance`; unsupported rule names are rejected as configuration errors. It does not decide whether an action is allowed in your game. Table arguments are only size-limited and shallow-checked; define and validate each application's actual schema in its server handler.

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

## 5. Observation dashboard and records

The server creates:
- `GetViolationSnapshot`
- `ClearViolationRecords`

Both endpoints check `AntiCheatConfig.AdminUserIds` on the server.

The tracker retains a bounded recent history for the rest of the current server session, including after a player leaves. Records expire after five minutes, and all records are lost when the server shuts down. This is not a persistent evidence archive.

## 6. Game-specific integration

Any inventory, shop, round, team, or other gameplay system must derive permissions and state from server-owned services. Never pass trusted booleans from the client.

The example modules are helpers, not complete replacements for existing handlers. Do not copy placeholder callbacks that always return true.

## 7. Bomb validator integration (AC-02)

Place `BombPlacementValidator.lua` as a ModuleScript in `ServerScriptService`. Call it only from the existing server-owned bomb handlers.

Important:
- Build `PlacementContext` and `DefuseContext` on the server from the authoritative round, team, inventory, and objective-zone services. Never accept these fields from the client.
- On successful `CompletePlant`, the existing server handler must create/activate the bomb itself. A successful validator return does not create the objective.
- On successful `CompleteDefuse`, the existing server handler must resolve the planted objective and end the round itself.
- Call `BombPlacementValidator.ResetRound()` from the server round controller at every round start and end. This is required because half-defuse progress is scoped to the single active bomb round.
- Call `CancelAction(player)` when the player releases/cancels the interaction. The module also clears a player's state when they leave.

Example round-controller reset:

```lua
local Validator = require(ServerScriptService:WaitForChild("BombPlacementValidator"))

local function onRoundStarting()
    Validator.ResetRound()
    -- Continue the existing server-owned round setup.
end

local function onRoundEnding()
    Validator.ResetRound()
    -- Continue the existing server-owned round cleanup.
end
```

## 8. Required testing

Follow `STUDIO-TEST-CHECKLIST.md` before publishing. Keep the response mode observation-only until false-positive rates are understood.
