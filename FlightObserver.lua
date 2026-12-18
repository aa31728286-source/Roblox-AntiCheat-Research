--!strict
-- Server-side observation helper for sustained airborne states.
-- This module records review signals only; it does not punish players.

local FlightObserver = {}

local MIN_AIRBORNE_SECONDS = 3.2
local MIN_GROUND_DISTANCE = 9.0
local FOOT_SPHERE_RADIUS = 1.2
local FLAG_COOLDOWN = 8

type FlightSample = {
	airborneSince: number?,
	lastFlagAt: number,
}

local samples: {[number]: FlightSample} = {}

-- Reuse raycast parameters to reduce per-sample allocations.
local sharedRayParams = RaycastParams.new()
sharedRayParams.FilterType = Enum.RaycastFilterType.Exclude
sharedRayParams.IgnoreWater = false

local function isLegitimateAirborneState(humanoid: Humanoid): boolean
	if humanoid.Sit then
		return true
	end

	local state = humanoid:GetState()
	return state == Enum.HumanoidStateType.Climbing
		or state == Enum.HumanoidStateType.Swimming
		or state == Enum.HumanoidStateType.Seated
end

function FlightObserver.Check(player: Player, character: Model, root: BasePart, humanoid: Humanoid): (boolean, string?)
	if character:GetAttribute("AntiCheatExempt") == true or isLegitimateAirborneState(humanoid) then
		samples[player.UserId] = nil
		return false, nil
	end

	local now = os.clock()
	local sample = samples[player.UserId]
	if not sample then
		sample = { airborneSince = nil, lastFlagAt = 0 }
		samples[player.UserId] = sample
	end

	sharedRayParams.FilterDescendantsInstances = { character }

	-- A sphere probe is less sensitive to small support-surface edges than a single ray.
	local groundHit = workspace:Spherecast(
		root.Position,
		FOOT_SPHERE_RADIUS,
		Vector3.new(0, -MIN_GROUND_DISTANCE, 0),
		sharedRayParams
	)

	local isAirborne = humanoid.FloorMaterial == Enum.Material.Air and groundHit == nil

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
		return true, string.format(
			"sustained airborne state for %.2fs (velY=%.1f)",
			duration,
			root.AssemblyLinearVelocity.Y
		)
	end

	return false, nil
end

function FlightObserver.ClearPlayer(player: Player)
	samples[player.UserId] = nil
end

return FlightObserver
