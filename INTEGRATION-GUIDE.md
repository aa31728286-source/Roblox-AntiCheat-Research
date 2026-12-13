# Integration Guide

This repository provides reusable defensive helpers. Roblox does not expose a safe global hook that automatically validates every RemoteEvent or weapon action. Each existing server handler must call the relevant helper.

## RemoteEventGuard

Place `RemoteEventGuard` in ServerScriptService as a ModuleScript. In each server-side RemoteEvent handler, validate arguments and request rate before changing game state:

```lua
local ServerScriptService = game:GetService("ServerScriptService")
local RemoteEventGuard = require(ServerScriptService:WaitForChild("RemoteEventGuard"))

SomeRemote.OnServerEvent:Connect(function(player, requestedPosition)
    local allowed, reason = RemoteEventGuard.Check(
        player,
        "SomeRemote",
        { requestedPosition },
        {
            maxRequests = 8,
            windowSeconds = 2,
            argumentCount = 1,
            argumentTypes = { "Vector3" },
        }
    )

    if not allowed then
        warn("[AntiCheat] Rejected remote request:", player.UserId, reason)
        return
    end

    -- Continue with server-owned permission, distance, round and state checks.
end)
```

The example is an adapter pattern, not an automatic remote interceptor. Use a unique key per action and define a schema for every event. Never let a client choose its own permissions, rewards, damage, cooldowns, or authoritative positions.

## WeaponValidator

Place `WeaponValidator` in ServerScriptService as a ModuleScript. Register each weapon from server configuration during server startup:

```lua
local WeaponValidator = require(game.ServerScriptService.WeaponValidator)

WeaponValidator.RegisterWeapon("Rifle", {
    magazineSize = 30,
    fireInterval = 0.12,
    reloadSeconds = 2.1,
})
```

In the server's fire handler, call `CanFire(player, "Rifle")` before processing a shot. Only after it succeeds should the server validate the shot direction/range/obstruction and apply damage. Use `StartReload` when a reload is accepted, then call `CompleteReload` from a server-controlled timer or reload completion path. Do not call reload completion merely because a client says reloading finished.

This helper stores ammo in server memory. Adapt it to the experience's own weapon ownership, inventory, respawn, and persistence systems before production use. It does not validate hit claims or calculate damage.

## FlightObserver

Place `FlightObserver` in ServerScriptService as a ModuleScript. Require it from the server movement monitoring Script and call it for each living character:

```lua
local FlightObserver = require(game.ServerScriptService.FlightObserver)

local flagged, details = FlightObserver.Check(player, character, root, humanoid)
if flagged then
    ViolationTracker.Record(player, "AC-05 SUSPECTED FLIGHT", details)
end
```

This is a conservative heuristic and can still flag legitimate custom movement. Approved flight, launch pads, vehicles, or scripted movement must be exempted by trusted server code using the `AntiCheatExempt` character attribute. Tune thresholds in the module for the experience.

## Required production review

- Connect each helper to the actual server-owned gameplay handler.
- Confirm all client requests are checked for player state, team, round, distance, and allowed game phase.
- Ensure damage and hit results are calculated or verified by the server.
- Test normal movement, jumps, knockback, vehicles, latency, respawns, and abilities in a private Studio server.
- This project is observation/rejection only. It does not kick, ban, or move players automatically.
