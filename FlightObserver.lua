--!strict
-- Conservative server-side flight observation helper.
-- Designed to be called periodically by a server Script.
-- Approved flight abilities should set AntiCheatExempt=true from server code.

local FlightObserver = {}

local MIN_AIRBORNE_SECONDS = 3.5
local MAX_VERTICAL_SPEED = 2.0
local MIN_GROUND_DISTANCE = 10
local FLAG_COOLDOWN = 8

type FlightSample = {
    airborneSince: number?,
    lastFlagAt: number,
}

local samples: {[number]: FlightSample} = {}

function FlightObserver.Check(player: Player, character: Model, root: BasePart, humanoid: Humanoid): (boolean, string?)
    if character:GetAttribute("AntiCheatExempt") == true then
        samples[player.UserId] = nil
        return false, nil
    end

    local now = os.clock()
    local sample = samples[player.UserId] or { airborneSince = nil, lastFlagAt = 0 }
    samples[player.UserId] = sample

    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances = { character }
    params.IgnoreWater = true

    local groundHit = workspace:Raycast(root.Position, Vector3.new(0, -MIN_GROUND_DISTANCE, 0), params)
    local isAirborne = humanoid.FloorMaterial == Enum.Material.Air
        and groundHit == nil
        and math.abs(root.AssemblyLinearVelocity.Y) <= MAX_VERTICAL_SPEED

    if not isAirborne then
        sample.airborneSince = nil
        return false, nil
    end

    if not sample.airborneSince then
        sample.airborneSince = now
        return false, nil
    end

    local duration = now - sample.airborneSince
    if duration >= MIN_AIRBORNE_SECONDS and now - sample.lastFlagAt >= FLAG_COOLDOWN then
        sample.lastFlagAt = now
        return true, string.format("stable airborne state for %.2f seconds", duration)
    end

    return false, nil
end

function FlightObserver.ClearPlayer(player: Player)
    samples[player.UserId] = nil
end

return FlightObserver
