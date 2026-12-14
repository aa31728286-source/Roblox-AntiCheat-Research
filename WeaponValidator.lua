--!strict
-- VALORANT-style Server-Authoritative Weapon, Lag Compensation & Wallbang Validator
-- 專為類《特戰英豪》戰術爆破射擊遊戲設計的伺服器端武器與防作弊核心

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local WeaponValidator = {}

export type WeaponConfig = {
	magazineSize: number,
	fireInterval: number,
	reloadSeconds: number,
	maxRange: number?,
	-- 《特戰英豪》專屬部位傷害設定
	headDamage: number,
	bodyDamage: number,
	legDamage: number,
	-- 穿透力設定（0 = 不可穿牆, 1 = 可穿薄木/薄牆, 2 = 高穿透）
	penetrationPower: number,
	-- 移動擴散容許度（若為 false，跑動或跳躍時開火將被判定為不精準，防 No-Spread 外掛）
	allowRunAndGun: boolean?,
}

type WeaponState = {
	ammo: number,
	lastShotAt: number,
	reloadingUntil: number,
}

type PositionSnapshot = {
	timestamp: number,
	cframe: CFrame,
}

local configs: {[string]: WeaponConfig} = {}
local states: {[number]: {[string]: WeaponState}} = {}
local positionHistory: {[Player]: {PositionSnapshot}} = {}

local FIRE_RATE_TOLERANCE = 0.015
local MAX_REWIND_SECONDS = 0.40 -- 最大延遲補償回溯時間（400ms，防高延遲外掛濫用）

-- 材質穿透阻力表（模擬《特戰英豪》的牆壁厚度與材質阻力）
local MATERIAL_RESISTANCE: {[Enum.Material]: number} = {
	[Enum.Material.Wood] = 0.4,
	[Enum.Material.WoodPlanks] = 0.4,
	[Enum.Material.Glass] = 0.2,
	[Enum.Material.Fabric] = 0.2,
	[Enum.Material.Plastic] = 0.5,
	[Enum.Material.Metal] = 1.2,
	[Enum.Material.Concrete] = 1.5,
	[Enum.Material.Brick] = 1.5,
}

local hitRayParams = RaycastParams.new()
hitRayParams.FilterType = Enum.RaycastFilterType.Exclude
hitRayParams.IgnoreWater = true

-- 1. 背景持續記錄所有玩家座標快照（用於《特戰英豪》級時間回溯判定）
RunService.Heartbeat:Connect(function()
	local now = os.clock()
	for _, player in ipairs(Players:GetPlayers()) do
		local char = player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root then
			local history = positionHistory[player]
			if not history then
				history = {}
				positionHistory[player] = history
			end
			table.insert(history, { timestamp = now, cframe = root.CFrame })
			-- 清除超過 0.5 秒的舊快照
			while #history > 0 and (now - history[1].timestamp) > 0.5 do
				table.remove(history, 1)
			end
		end
	end
end)

function WeaponValidator.RegisterWeapon(weaponId: string, config: WeaponConfig)
	assert(config.magazineSize > 0, "magazineSize must be positive")
	assert(config.fireInterval > 0, "fireInterval must be positive")
	assert(config.reloadSeconds >= 0, "reloadSeconds cannot be negative")
	configs[weaponId] = {
		magazineSize = config.magazineSize,
		fireInterval = config.fireInterval,
		reloadSeconds = config.reloadSeconds,
		maxRange = config.maxRange or 1000,
		headDamage = config.headDamage,
		bodyDamage = config.bodyDamage,
		legDamage = config.legDamage,
		penetrationPower = config.penetrationPower or 0,
		allowRunAndGun = config.allowRunAndGun or false,
	}
end

local function getState(player: Player, weaponId: string): (WeaponState?, WeaponConfig?)
	local config = configs[weaponId]
	if not config then
		return nil, nil
	end

	local playerStates = states[player.UserId]
	if not playerStates then
		playerStates = {}
		states[player.UserId] = playerStates
	end

	local state = playerStates[weaponId]
	if not state then
		state = {
			ammo = config.magazineSize,
			lastShotAt = 0,
			reloadingUntil = 0,
		}
		playerStates[weaponId] = state
	end

	return state, config
end

local function syncReloadState(state: WeaponState, config: WeaponConfig, currentTime: number)
	if state.reloadingUntil > 0 and currentTime >= state.reloadingUntil then
		state.ammo = config.magazineSize
		state.reloadingUntil = 0
	end
end

function WeaponValidator.CanFire(player: Player, weaponId: string, now: number?): (boolean, string?)
	local state, config = getState(player, weaponId)
	if not state or not config then
		return false, "Unknown weapon."
	end

	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return false, "Player is dead."
	end

	local currentTime = now or os.clock()
	syncReloadState(state, config, currentTime)

	if state.reloadingUntil > 0 then
		return false, "Weapon is reloading."
	end
	if state.ammo <= 0 then
		return false, "Magazine is empty."
	end

	local minAllowedInterval = math.max(config.fireInterval - FIRE_RATE_TOLERANCE, 0.01)
	if currentTime - state.lastShotAt < minAllowedInterval then
		return false, "Fire rate limit exceeded."
	end

	state.lastShotAt = math.max(currentTime, state.lastShotAt + config.fireInterval)
	state.ammo -= 1
	return true, nil
end

-- 內部輔助：取得玩家在特定過去時間點的歷史座標（延遲補償）
local function getRewoundPosition(targetPlayer: Player, targetTime: number): Vector3?
	local history = positionHistory[targetPlayer]
	if not history or #history == 0 then
		return nil
	end
	local closest = history[#history]
	local minDiff = math.abs(closest.timestamp - targetTime)
	for i = #history - 1, 1, -1 do
		local diff = math.abs(history[i].timestamp - targetTime)
		if diff < minDiff then
			minDiff = diff
			closest = history[i]
		else
			break
		end
	end
	return closest.cframe.Position
end

-- 內部輔助：根據伺服器實際擊中的零件名稱，計算《特戰英豪》部位傷害（防止暴頭外掛篡改）
local function calculatePartDamage(config: WeaponConfig, hitPart: BasePart): (number, string)
	local name = hitPart.Name
	if name == "Head" then
		return config.headDamage, "Headshot"
	elseif name == "LeftUpperLeg" or name == "LeftLowerLeg" or name == "LeftFoot"
		or name == "RightUpperLeg" or name == "RightLowerLeg" or name == "RightFoot"
		or name == "Left Leg" or name == "Right Leg" then
		return config.legDamage, "Legshot"
	else
		return config.bodyDamage, "Bodyshot"
	end
end

-- 核心功能：《特戰英豪》級伺服器端命中、暴頭、穿牆與移動精準度驗證
-- 回傳值: (是否合法命中, 伺服器計算出的最終傷害, 命中資訊或違規原因)
function WeaponValidator.ValidateAndCalculateHit(
	attacker: Player,
	weaponId: string,
	origin: Vector3,
	aimDirection: Vector3,
	targetCharacter: Model
): (boolean, number, string)
	local config = configs[weaponId]
	if not config then
		return false, 0, "Unknown weapon."
	end

	-- 1. 防 NaN 惡意封包注入
	if origin ~= origin or aimDirection ~= aimDirection or aimDirection.Magnitude == 0 then
		return false, 0, "Invalid vector parameters."
	end

	local attackerChar = attacker.Character
	local attackerRoot = attackerChar and attackerChar:FindFirstChild("HumanoidRootPart") :: BasePart?
	local attackerHumanoid = attackerChar and attackerChar:FindFirstChildOfClass("Humanoid")
	if not attackerChar or not attackerRoot or not attackerHumanoid then
		return false, 0, "Attacker character invalid."
	end

	-- 2. 驗證開火起點（防遠端開火外掛）
	if (origin - attackerRoot.Position).Magnitude > 10 then
		return false, 0, "Origin spoofing detected."
	end

	-- 3. 《特戰英豪》跑打與跳射檢查（防 No-Spread 無擴散外掛）
	if not config.allowRunAndGun then
		local horizontalSpeed = Vector3.new(attackerRoot.AssemblyLinearVelocity.X, 0, attackerRoot.AssemblyLinearVelocity.Z).Magnitude
		local isAirborne = attackerHumanoid.FloorMaterial == Enum.Material.Air
		-- 若玩家在高速奔跑（> 10 studs/s）或空中跳躍時，準心極度遠距離卻精準命中頭部，直接判定為異常
		if (horizontalSpeed > 10 or isAirborne) and (targetCharacter:GetPivot().Position - origin).Magnitude > 25 then
			return false, 0, "Suspicious mid-air or full-sprint accuracy (Possible No-Spread)."
		end
	end

	-- 4. 延遲補償檢查（確認目標在玩家開火瞬間的大致位置合理）
	local targetPlayer = Players:GetPlayerFromCharacter(targetCharacter)
	if targetPlayer then
		local ping = math.clamp(attacker:GetNetworkPing(), 0, MAX_REWIND_SECONDS)
		local rewoundPos = getRewoundPosition(targetPlayer, os.clock() - ping)
		local currentTargetPos = targetCharacter:GetPivot().Position
		if rewoundPos and (currentTargetPos - rewoundPos).Magnitude > 18 then
			return false, 0, "Target position desync beyond lag compensation limit."
		end
	end

	-- 5. 伺服器端多段穿透射線檢測（支援《特戰英豪》穿牆衰減機制）
	local maxRange = config.maxRange or 1000
	local unitDir = aimDirection.Unit
	local currentOrigin = origin
	local remainingRange = maxRange
	local remainingPenetration = config.penetrationPower
	local damageMultiplier = 1.0
	local ignoreList: {Instance} = { attackerChar }

	-- 最多允許連續穿透 2 層薄掩體
	for _ = 1, 3 do
		hitRayParams.FilterDescendantsInstances = ignoreList
		local result = Workspace:Raycast(currentOrigin, unitDir * remainingRange, hitRayParams)
		if not result then
			return false, 0, "Shot missed."
		end

		local hitPart = result.Instance
		-- 命中目標角色！由伺服器親自決定暴頭或身體傷害
		if hitPart:IsDescendantOf(targetCharacter) then
			local baseDamage, hitZone = calculatePartDamage(config, hitPart)
			local finalDamage = math.floor(baseDamage * damageMultiplier)
			return true, finalDamage, string.format("%s (Multiplier: %.2f)", hitZone, damageMultiplier)
		end

		-- 如果打到牆壁或掩體，檢查武器穿透力是否足夠
		if hitPart:IsA("BasePart") and hitPart.CanCollide then
			local resistance = MATERIAL_RESISTANCE[hitPart.Material] or 1.0
			-- 計算牆壁大約厚度（利用零件最小邊長估算）
			local thicknessFactor = math.min(hitPart.Size.X, hitPart.Size.Y, hitPart.Size.Z) * 0.25
			local totalCost = resistance * math.max(thicknessFactor, 0.5)

			if remainingPenetration >= totalCost then
				-- 穿牆成功！扣除穿透力並衰減傷害（模擬《特戰英豪》穿牆減傷）
				remainingPenetration -= totalCost
				damageMultiplier *= 0.65
				table.insert(ignoreList, hitPart)
				remainingRange -= (result.Position - currentOrigin).Magnitude
				currentOrigin = result.Position + unitDir * 0.1
			else
				-- 牆壁太厚或武器穿透力不足（例如手槍打厚混凝土牆），直接擋下
				return false, 0, "Wallbang blocked by thick obstacle: " .. hitPart.Name
			end
		else
			-- 打到無碰撞的裝飾品，忽略並繼續往前射
			table.insert(ignoreList, hitPart)
		end
	end

	return false, 0, "Shot blocked after max penetrations."
end

function WeaponValidator.StartReload(player: Player, weaponId: string, now: number?): (boolean, string?)
	local state, config = getState(player, weaponId)
	if not state or not config then
		return false, "Unknown weapon."
	end

	local currentTime = now or os.clock()
	syncReloadState(state, config, currentTime)

	if state.reloadingUntil > 0 then
		return false, "Reload is already in progress."
	end
	if state.ammo >= config.magazineSize then
		return false, "Magazine is already full."
	end

    
