--!strict
-- VALORANT-style Server-Authoritative Spike/Bomb Plant & Defuse Validator
-- 專為類《特戰英豪》爆破模式設計的伺服器端裝包、拆包、讀條與防穿牆驗證模組

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local ServerScriptService = game:GetService("ServerScriptService")

local ViolationTracker = require(ServerScriptService:WaitForChild("ViolationTracker"))

local BombPlacementValidator = {}

-- 《特戰英豪》標準爆破數值設定
local PLANT_DURATION = 4.0          -- 裝包所需時間（4 秒）
local DEFUSE_DURATION = 7.0         -- 完整拆包所需時間（7 秒）
local HALF_DEFUSE_RATIO = 0.5       -- 半拆進度比例（3.5 秒鎖定一半進度）
local MAX_PLANT_DISTANCE = 10       -- 玩家與放包點最大距離（防止遠端偷放）
local MAX_DEFUSE_DISTANCE = 12      -- 玩家與炸彈最大拆包距離
local MAX_MOVE_DURING_ACTION = 4.5  -- 讀條期間允許的最大位移（防止邊跑邊裝/邊跑邊拆）
local ATTEMPT_COOLDOWN = 0.4        -- 操作冷卻時間

type ActiveAction = {
	actionType: "Plant" | "Defuse",
	startedAt: number,
	startPlayerPos: Vector3,
	targetPos: Vector3,
	progressOffset: number, -- 用於記錄半拆進度（0 或 3.5 秒）
}

local lastAttemptAt: {[number]: number} = {}
local activeActions: {[number]: ActiveAction} = {}
local bombHalfDefused = false -- 記錄當前回合炸彈是否已被拆過一半（3.5秒）

local sharedRayParams = RaycastParams.new()
sharedRayParams.FilterType = Enum.RaycastFilterType.Exclude
sharedRayParams.IgnoreWater = true

local function isFiniteNumber(value: number): boolean
	return value == value and value > -math.huge and value < math.huge
end

local function isValidVector3(value: any): boolean
	return typeof(value) == "Vector3"
		and isFiniteNumber(value.X)
		and isFiniteNumber(value.Y)
		and isFiniteNumber(value.Z)
end

export type PlacementContext = {
	roundActive: boolean,
	teamAllowed: boolean,
	hasBombInInventory: boolean?, -- 確認玩家身上真的持有炸彈（防無包強裝外掛）
	isInsideAllowedZone: (Vector3) -> boolean,
}

export type DefuseContext = {
	roundActive: boolean,
	bombPlanted: boolean,
	teamAllowed: boolean,
	bombPosition: Vector3,
}

-- 內部輔助：檢查玩家與目標點之間是否有牆壁阻擋，且目標點下方有實體地面（防穿牆放包、防懸空放包）
local function checkPhysicalPlacementValid(character: Model, rootPos: Vector3, targetPos: Vector3): (boolean, string?)
	sharedRayParams.FilterDescendantsInstances = { character }

	-- 1. 視線遮擋檢查：防止隔牆把炸彈塞進包點
	local toTarget = targetPos - rootPos
	if toTarget.Magnitude > 0.1 then
		local wallHit = Workspace:Raycast(rootPos, toTarget, sharedRayParams)
		if wallHit and wallHit.Instance:IsA("BasePart") and wallHit.Instance.CanCollide then
			return false, "Line of sight to placement spot blocked by wall: " .. wallHit.Instance.Name
		end
	end

	-- 2. 地面支撐檢查：從放置點往下射線 4 studs，確保不是浮空放包
	local groundHit = Workspace:Raycast(targetPos + Vector3.new(0, 1, 0), Vector3.new(0, -5, 0), sharedRayParams)
	if not groundHit or not groundHit.Instance:IsA("BasePart") or not groundHit.Instance.CanCollide then
		return false, "Bomb must be placed on solid ground (Anti-Float)."
	end

	return true, nil
end

-- ==========================================
-- 一、裝包驗證（開始讀條 + 4秒後結算）
-- ==========================================

-- 步驟 1：玩家按下裝包鍵（StartPlant）
function BombPlacementValidator.StartPlant(
	player: Player,
	requestedPosition: any,
	context: PlacementContext
): (boolean, string?)
	local now = os.clock()
	local userId = player.UserId

	if now - (lastAttemptAt[userId] or 0) < ATTEMPT_COOLDOWN then
		return false, "Action rate limit exceeded."
	end
	lastAttemptAt[userId] = now

	if not isValidVector3(requestedPosition) then
		ViolationTracker.Record(player, "AC-02 INVALID BOMB POSITION", "Non-finite Vector3 in StartPlant")
		return false, "Invalid placement position."
	end

	if not context.roundActive or not context.teamAllowed then
		ViolationTracker.Record(player, "AC-02 UNAUTHORIZED PLANT", "Invalid round state or team")
		return false, "Cannot plant right now."
	end

	if context.hasBombInInventory == false then
		ViolationTracker.Record(player, "AC-02 PLANT WITHOUT BOMB", "Attempted to plant without carrying bomb")
		return false, "You do not have the bomb."
	end

	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not character or not humanoid or humanoid.Health <= 0 or not root then
		return false, "Living character required."
	end

	-- 《特戰英豪》規則：玩家本人與放包座標都必須在包點內
	if not context.isInsideAllowedZone(root.Position) or not context.isInsideAllowedZone(requestedPosition) then
		ViolationTracker.Record(player, "AC-02 PLANT OUTSIDE ZONE", "Player or target outside bomb site")
		return false, "Must stand inside the bomb site to plant."
	end

	local distance = (root.Position - requestedPosition).Magnitude
	if distance > MAX_PLANT_DISTANCE then
		ViolationTracker.Record(player, "AC-02 PLANT OUT OF RANGE", string.format("dist=%.2f", distance))
		return false, "Placement spot too far."
	end

	local physOk, physReason = checkPhysicalPlacementValid(character, root.Position, requestedPosition)
	if not physOk then
		ViolationTracker.Record(player, "AC-02 INVALID PHYSICAL PLANT", physReason or "Wall/Float plant blocked")
		return false, physReason
	end

	-- 記錄開始讀條狀態
	activeActions[userId] = {
		actionType = "Plant",
		startedAt = now,
		startPlayerPos = root.Position,
		targetPos = requestedPosition,
		progressOffset = 0,
	}

	return true, nil
end

-- 步驟 2：讀條滿 4 秒後呼叫（CompletePlant），防止秒裝包外掛
function BombPlacementValidator.CompletePlant(player: Player, context: PlacementContext): (boolean, string?)
	local userId = player.UserId
	local action = activeActions[userId]
	if not action or action.actionType ~= "Plant" then
		ViolationTracker.Record(player, "AC-02 FAKE COMPLETE PLANT", "CompletePlant called without StartPlant")
		return false, "No active plant action."
	end

	local now = os.clock()
	local elapsed = now - action.startedAt
	-- 允許 0.1 秒的網路延遲容錯，防止正常玩家剛好 4.0 秒完成時被卡住
	if elapsed < (PLANT_DURATION - 0.1) then
		ViolationTracker.Record(player, "AC-02 INSTANT PLANT EXPLOIT", string.format("elapsed=%.2fs / %.2fs", elapsed, PLANT_DURATION))
		activeActions[userId] = nil
		return false, "Plant duration not met."
	end

	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not character or not humanoid or humanoid.Health <= 0 or not root or not context.roundActive then
		activeActions[userId] = nil
		return false, "Player died or round ended during plant."
	end

	-- 檢查裝包期間是否跑離原地（防邊跑邊裝外掛）
	if (root.Position - action.startPlayerPos).Magnitude > MAX_MOVE_DURING_ACTION then
		ViolationTracker.Record(player, "AC-02 MOVING WHILE PLANTING", "Moved too far during plant channel")
		activeActions[userId] = nil
		return false, "Moved too far while planting."
	end

	activeActions[userId] = nil
	return true, nil
end

-- ==========================================
-- 二、守備方拆包驗證（支援《特戰英豪》3.5秒半拆進度鎖定）
-- ==========================================

function BombPlacementValidator.StartDefuse(player: Player, context: DefuseContext): (boolean, string?)
	local now = os.clock()
	local userId = player.UserId

	if now - (lastAttemptAt[userId] or 0) < ATTEMPT_COOLDOWN then
		return false, "Action rate limit exceeded."
	end
	lastAttemptAt[userId] = now

	if not context.roundActive or not context.bombPlanted or not context.teamAllowed then
		ViolationTracker.Record(player, "AC-02 UNAUTHORIZED DEFUSE", "Invalid round/bomb state for defuse")
		return false, "Cannot defuse right now."
	end

	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not character or not humanoid or humanoid.Health <= 0 or not root then
		return false, "Living character required."
	end

	-- 檢查與炸彈距離及視線遮擋（防隔牆拆包外掛）
	local distance = (root.Position - context.bombPosition).Magnitude
	if distance > MAX_DEFUSE_DISTANCE then
		ViolationTracker.Record(player, "AC-02 REMOTE DEFUSE EXPLOIT", string.format("dist=%.2f", distance))
		return false, "Too far from bomb."
	end

	sharedRayParams.FilterDescendantsInstances = { character }
	local wallHit = Workspace:Raycast(root.Position, context.bombPosition - root.Position, sharedRayParams)
	if wallHit and wallHit.Instance:IsA("BasePart") and wallHit.Instance.CanCollide then
		ViolationTracker.Record(player, "AC-02 WALL DEFUSE EXPLOIT", "Defusing through wall: " .. wallHit.Instance.Name)
		return false, "Cannot defuse through walls."
	end

	-- 若本回合已達成半拆，直接從 3.5 秒進度繼續
	local initialOffset = if bombHalfDefused then (DEFUSE_DURATION * HALF_DEFUSE_RATIO) else 0

	activeActions[userId] = {
		actionType = "Defuse",
		startedAt = now,
		startPlayerPos = root.Position,
		targetPos = context.bombPosition,
		progressOffset = initialOffset,
	}

	return true, nil
end

-- 玩家中途放開拆包鍵時呼叫（檢查是否已滿 3.5 秒鎖定半拆進度）
function BombPlacementValidator.CancelAction(player: Player)
	local userId = player.UserId
	local action = activeActions[userId]
	if action and action.actionType == "Defuse" then
		local totalElapsed = (os.clock() - action.startedAt) + action.progressOffset
		if totalElapsed >= (DEFUSE_DURATION * HALF_DEFUSE_RATIO) then
			bombHalfDefused = true
		end
	end
	activeActions[userId] = nil
end

-- 拆包讀條完成時呼叫（CompleteDefuse）
function BombPlacementValidator.CompleteDefuse(player: Player, context: DefuseContext): (boolean, string?)
	local userId = player.UserId
	local action = activeActions[userId]
	if not action or action.actionType ~= "Defuse" then
		ViolationTracker.Record(player, "AC-02 FAKE COMPLETE DEFUSE", "CompleteDefuse called without StartDefuse")
		return false, "No active defuse action."
	end

	local totalElapsed = (os.clock() - action.startedAt) + action.progressOffset
	if totalElapsed < (DEFUSE_DURATION - 0.1) then
		ViolationTracker.Record(player, "AC-02 INSTANT DEFUSE EXPLOIT", string.format("elapsed=%.2fs / %.2fs", totalElapsed, DEFUSE_DURATION))
		activeActions[userId] = nil
		return false, "Defuse duration not met."
	end

