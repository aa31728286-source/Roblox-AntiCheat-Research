# AC-02 — Illegal Bomb Placement

## Goal

Validate objective placement on the server so a client cannot decide whether a bomb placement is legal.

## Required server checks

- A round is currently active.
- The player's team is permitted to place the objective.
- The player has a living character.
- The requested position is a finite Vector3.
- The requested position is within the configured range of the server-observed character position.
- The requested position is inside a server-approved objective zone.
- Placement attempts respect a server-side cooldown.

## Implementation

Use `BombPlacementValidator.lua` as a helper inside the game's existing server-owned bomb placement handler.

The server handler must derive `roundActive`, `teamAllowed`, and the allowed-zone callback from trusted server state. Do not accept these values from a RemoteEvent payload. The client may request a position, but the server must validate it and then create the objective itself.

Example integration outline:

```lua
local ServerScriptService = game:GetService("ServerScriptService")
local Validator = require(ServerScriptService:WaitForChild("BombPlacementValidator"))

-- Inside the existing server-side placement handler:
local allowed, reason = Validator.Validate(player, requestedPosition, {
    roundActive = RoundService:IsRoundActive(),
    teamAllowed = TeamService:CanPlaceObjective(player),
    isInsideAllowedZone = function(position)
        return ObjectiveZoneService:IsAllowedPosition(position)
    end,
})

if not allowed then
    warn("[AntiCheat][AC-02] " .. tostring(player.UserId) .. ": " .. tostring(reason))
    return
end

-- Only now call the game's existing server-side objective creation function.
-- ObjectiveService:CreateBomb(player, requestedPosition)
```

The service names above are illustrative placeholders; replace them with the actual systems in the experience.

## Default behavior

Rejected attempts are recorded through `ViolationTracker`. The helper does not kick, ban, teleport, or automatically block the player. The server handler must stop the invalid placement request.

## Integration required

This helper cannot be fully wired until the experience's current bomb placement RemoteEvent/handler, round state, team rules, and objective-zone system are known. Keep the existing server-side creation path and call this validator immediately before it.
