--!strict
-- Enhanced server-side flight & hover observation helper for tactical shooters.
-- 增強版伺服器端飛行與異常滯空偵測：支援球體腳底檢測（防卡箱邊誤判）、防上下波動飛行繞過、並自動排除爬繩/爬梯狀態。

local FlightObserver = {}

local MIN_AIRBORNE_SECONDS = 3.2  -- 連續離地超過 3.2 秒觸發警報（正常跳躍約 0.8~1.2 秒）
local MIN_GROUND_DISTANCE = 9.0   -- 腳底距離地面超過 9 studs 視為高空懸浮
local FOOT_SPHERE_RADIUS = 1.2    -- 腳底球體檢測半徑（防止玩家踩在箱子邊緣架槍時被單點射線誤判）
local FLAG_COOLDOWN = 8

type FlightSample = {
	airborneSince: number?,
	lastFlagAt: number,
}

local samples: {[number]: FlightSample} = {}

-- 共用 RaycastParams，減少伺服器垃圾回收負擔
local sharedRayParams = RaycastParams.new()
sharedRayParams.FilterType = Enum.RaycastFilterType.Exclude
sharedRayParams.IgnoreWater = false -- 偵測到水面也視為有支撐，避免游泳誤判

-- 判斷玩家是否處於合法的特殊物理狀態（如爬梯子、攀爬繩索、游泳或坐在載具上）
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

	-- 使用 Spherecast 代替單點 Raycast，確保玩家踩在箱子邊緣架槍時不會誤判為懸空
	local groundHit = workspace:Spherecast(
		root.Position,
		FOOT_SPHERE_RADIUS,
		Vector3.new(0, -MIN_GROUND_DISTANCE, 0),
		sharedRayParams
	)

	-- 不再因為垂直速度上下波動就重置計時（防止外掛用「波浪式飛行」繞過偵測）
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
