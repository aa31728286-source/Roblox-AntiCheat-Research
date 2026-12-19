--!strict
-- Server-side bomb plant/defuse validation.
-- Call these functions only from trusted server handlers. The client must never
-- provide round state, team permission, inventory state, or the zone callback.

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local ServerScriptService = game:GetService("ServerScriptService")

local ViolationTracker = require(ServerScriptService:WaitForChild("ViolationTracker"))

local BombPlacementValidator = {}

local PLANT_DURATION = 4.0
local DEFUSE_DURATION = 7.0
local HALF_DEFUSE_DURATION = DEFUSE_DURATION / 2
local MAX_PLANT_DISTANCE = 10
local MAX_DEFUSE_DISTANCE = 12
local MAX_MOVE_DURING_ACTION = 4.5
local ATTEMPT_COOLDOWN = 0.4
local COMPLETION_TOLERANCE = 0.1

type ActiveAction = {
	actionType: "Plant" | "Defuse",
	startedAt: number,
	startPlayerPos: Vector3,
	targetPos: Vector3,
	progressOffset: number,
}

export type PlacementContext = {
	roundActive: boolean,
	teamAllowed: boolean,
	hasBombInInventory: boolean?,
	isInsideAllowedZone: (Vector3) -> boolean,
}

export type DefuseContext = {
	roundActive: boolean,
	bombPlanted: boolean,
	teamAllowed: boolean,
	bombPosition: Vector3,
}

local lastAttemptAt: {[number]: number} = {}
local activeActions: {[number]: ActiveAction} = {}

-- This module assumes one bomb objective per round. The half-defuse flag is
-- round-scoped and MUST be reset by the server's round controller.
local bombHalfDefused = false

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
rayParams.IgnoreWater = true

local function isFiniteNumber(value: number): boolean
	return value == value and value > -math.huge and value < math.huge
end

local function isValidVector3(value: any): boolean
	return typeof(value) == "Vector3"
		and isFiniteNumber(value.X)
		and isFiniteNumber(value.Y)
		and isFiniteNumber(value.Z)
end

local function getLivingCharacter(player: Player): (Model?, Humanoid?, BasePart?)
	local character = player.Character
	if not character then
		return nil, nil, nil
	end

	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")

	if not humanoid or humanoid.Health <= 0 or not root or not root:IsA("BasePart") then
		return nil, nil, nil
	end

	return character, humanoid, root
end

local function canStart(player: Player, now: number): (boolean, string?)
	if not player.Parent then
		return false, "Player is not connected."
	end

	if activeActions[player.UserId] then
		return false, "An action is already in progress."
	end

	if now - (lastAttemptAt[player.UserId] or 0) < ATTEMPT_COOLDOWN then
		return false, "Action rate limit exceeded."
	end

	lastAttemptAt[player.UserId] = now
	return true, nil
end

local function checkPhysicalPlacementValid(
	character: Model,
	rootPosition: Vector3,
	targetPosition: Vector3
): (boolean, string?)
	rayParams.FilterDescendantsInstances = { character }

	local direction = targetPosition - rootPosition
	if direction.Magnitude > 0.1 then
		local wallHit = Workspace:Raycast(rootPosition, direction, rayParams)
		if wallHit and wallHit.Instance:IsA("BasePart") and wallHit.Instance.CanCollide then
			return false, "Line of sight to placement spot is blocked."
		end
	end

	local groundHit = Workspace:Raycast(
		targetPosition + Vector3.new(0, 1, 0),
		Vector3.new(0, -5, 0),
		rayParams
	)

	if not groundHit or not groundHit.Instance:IsA("BasePart") or not groundHit.Instance.CanCollide then
		return false, "Bomb must be placed on solid ground."
	end

	return true, nil
end

local function hasClearLineOfSight(character: Model, origin: Vector3, target: Vector3): boolean
	rayParams.FilterDescendantsInstances = { character }
	local result = Workspace:Raycast(origin, target - origin, rayParams)
	return result == nil
end

function BombPlacementValidator.StartPlant(
	player: Player,
	requestedPosition: any,
	context: PlacementContext
): (boolean, string?)
	local now = os.clock()
	local allowed, reason = canStart(player, now)
	if not allowed then
		return false, reason
	end

	if not isValidVector3(requestedPosition) then
		ViolationTracker.Record(player, "AC-02 INVALID BOMB POSITION", "Invalid or non-finite placement Vector3")
		return false, "Invalid placement position."
	end

	if not context.roundActive or not context.teamAllowed then
		ViolationTracker.Record(player, "AC-02 UNAUTHORIZED PLANT", "Invalid round state or team")
		return false, "Cannot plant right now."
	end

	if context.hasBombInInventory == false then
		ViolationTracker.Record(player, "AC-02 PLANT WITHOUT BOMB", "Player does not carry the bomb")
		return false, "You do not have the bomb."
	end

	local character, _, root = getLivingCharacter(player)
	if not character or not root then
		return false, "Living character required."
	end

	if not context.isInsideAllowedZone(root.Position)
		or not context.isInsideAllowedZone(requestedPosition) then
		ViolationTracker.Record(player, "AC-02 PLANT OUTSIDE ZONE", "Player or target outside bomb site")
		return false, "Must stand inside the bomb site to plant."
	end

	local distance = (root.Position - requestedPosition).Magnitude
	if distance > MAX_PLANT_DISTANCE then
		ViolationTracker.Record(player, "AC-02 PLANT OUT OF RANGE", string.format("distance=%.2f", distance))
		return false, "Placement spot too far."
	end

	local physicalOk, physicalReason = checkPhysicalPlacementValid(character, root.Position, requestedPosition)
	if not physicalOk then
		ViolationTracker.Record(player, "AC-02 INVALID PHYSICAL PLANT", physicalReason or "Physical placement check failed")
		return false, physicalReason
	end

	activeActions[player.UserId] = {
		actionType = "Plant",
		startedAt = now,
		startPlayerPos = root.Position,
		targetPos = requestedPosition,
		progressOffset = 0,
	}

	return true, nil
end

function BombPlacementValidator.CompletePlant(
	player: Player,
	context: PlacementContext
): (boolean, string?)
	local userId = player.UserId
	local action = activeActions[userId]

	if not action or action.actionType ~= "Plant" then
		ViolationTracker.Record(player, "AC-02 FAKE COMPLETE PLANT", "CompletePlant called without StartPlant")
		return false, "No active plant action."
	end

	local function reject(message: string, violation: string?)
		activeActions[userId] = nil
		if violation then
			ViolationTracker.Record(player, violation, message)
		end
		return false, message
	end

	local elapsed = os.clock() - action.startedAt
	if elapsed < (PLANT_DURATION - COMPLETION_TOLERANCE) then
		return reject(
			string.format("Plant duration not met (%.2fs / %.2fs).", elapsed, PLANT_DURATION),
			"AC-02 INSTANT PLANT EXPLOIT"
		)
	end

	if not context.roundActive or not context.teamAllowed or context.hasBombInInventory == false then
		return reject("Plant permission or round state changed.", "AC-02 PLANT STATE CHANGED")
	end

	local character, _, root = getLivingCharacter(player)
	if not character or not root then
		return reject("Living character required.")
	end

	if (root.Position - action.startPlayerPos).Magnitude > MAX_MOVE_DURING_ACTION then
		return reject("Moved too far while planting.", "AC-02 MOVING WHILE PLANTING")
	end

	if not context.isInsideAllowedZone(root.Position)
		or not context.isInsideAllowedZone(action.targetPos)
		or (root.Position - action.targetPos).Magnitude > MAX_PLANT_DISTANCE then
		return reject("Plant location is no longer valid.", "AC-02 INVALID PLANT COMPLETION")
	end

	local physicalOk, physicalReason = checkPhysicalPlacementValid(character, root.Position, action.targetPos)
	if not physicalOk then
		return reject(physicalReason or "Physical placement check failed.", "AC-02 INVALID PLANT COMPLETION")
	end

	activeActions[userId] = nil
	return true, nil
end

function BombPlacementValidator.StartDefuse(
	player: Player,
	context: DefuseContext
): (boolean, string?)
	local now = os.clock()
	local allowed, reason = canStart(player, now)
	if not allowed then
		return false, reason
	end

	if not context.roundActive or not context.bombPlanted or not context.teamAllowed then
		ViolationTracker.Record(player, "AC-02 UNAUTHORIZED DEFUSE", "Invalid round, bomb, or team state")
		return false, "Cannot defuse right now."
	end

	if not isValidVector3(context.bombPosition) then
		ViolationTracker.Record(player, "AC-02 INVALID BOMB STATE", "Invalid bomb position")
		return false, "Invalid bomb state."
	end

	local character, _, root = getLivingCharacter(player)
	if not character or not root then
		return false, "Living character required."
	end

	local distance = (root.Position - context.bombPosition).Magnitude
	if distance > MAX_DEFUSE_DISTANCE then
		ViolationTracker.Record(player, "AC-02 REMOTE DEFUSE EXPLOIT", string.format("distance=%.2f", distance))
		return false, "Too far from bomb."
	end

	if not hasClearLineOfSight(character, root.Position, context.bombPosition) then
		ViolationTracker.Record(player, "AC-02 WALL DEFUSE EXPLOIT", "Line of sight to bomb is blocked")
		return false, "Cannot defuse through walls."
	end

	activeActions[player.UserId] = {
		actionType = "Defuse",
		startedAt = now,
		startPlayerPos = root.Position,
		targetPos = context.bombPosition,
		progressOffset = if bombHalfDefused then HALF_DEFUSE_DURATION else 0,
	}

	return true, nil
end

function BombPlacementValidator.CancelAction(player: Player)
	local userId = player.UserId
	local action = activeActions[userId]

	if action and action.actionType == "Defuse" then
		local elapsed = (os.clock() - action.startedAt) + action.progressOffset
		if elapsed >= HALF_DEFUSE_DURATION then
			bombHalfDefused = true
		end
	end

	activeActions[userId] = nil
end

function BombPlacementValidator.CompleteDefuse(
	player: Player,
	context: DefuseContext
): (boolean, string?)
	local userId = player.UserId
	local action = activeActions[userId]

	if not action or action.actionType ~= "Defuse" then
		ViolationTracker.Record(player, "AC-02 FAKE COMPLETE DEFUSE", "CompleteDefuse called without StartDefuse")
		return false, "No active defuse action."
	end

	local function reject(message: string, violation: string?)
		activeActions[userId] = nil
		if violation then
			ViolationTracker.Record(player, violation, message)
		end
		return false, message
	end

	local elapsed = (os.clock() - action.startedAt) + action.progressOffset
	if elapsed < (DEFUSE_DURATION - COMPLETION_TOLERANCE) then
		return reject(
			string.format("Defuse duration not met (%.2fs / %.2fs).", elapsed, DEFUSE_DURATION),
			"AC-02 INSTANT DEFUSE EXPLOIT"
		)
	end

	if not context.roundActive or not context.bombPlanted or not context.teamAllowed then
		return reject("Defuse permission or round state changed.", "AC-02 DEFUSE STATE CHANGED")
	end

	if not isValidVector3(context.bombPosition) then
		return reject("Invalid bomb state.", "AC-02 INVALID BOMB STATE")
	end

	local character, _, root = getLivingCharacter(player)
	if not character or not root then
		return reject("Living character required.")
	end

	if (root.Position - action.startPlayerPos).Magnitude > MAX_MOVE_DURING_ACTION then
		return reject("Moved too far while defusing.", "AC-02 MOVING WHILE DEFUSING")
	end

	if (root.Position - context.bombPosition).Magnitude > MAX_DEFUSE_DISTANCE
		or (context.bombPosition - action.targetPos).Magnitude > 3 then
		return reject("Bomb is no longer within valid defuse range.", "AC-02 INVALID DEFUSE POSITION")
	end

	if not hasClearLineOfSight(character, root.Position, context.bombPosition) then
		return reject("Cannot defuse through walls.", "AC-02 WALL DEFUSE EXPLOIT")
	end

	activeActions[userId] = nil
	bombHalfDefused = false
	return true, nil
end

-- Must be called by the server round controller at every round start/end.
-- This clears round-scoped half-defuse progress and any stale player actions.
function BombPlacementValidator.ResetRound()
	table.clear(activeActions)
	table.clear(lastAttemptAt)
	bombHalfDefused = false
end

function BombPlacementValidator.ClearPlayer(player: Player)
	activeActions[player.UserId] = nil
	lastAttemptAt[player.UserId] = nil
end

Players.PlayerRemoving:Connect(function(player)
	BombPlacementValidator.ClearPlayer(player)
end)

return BombPlacementValidator
