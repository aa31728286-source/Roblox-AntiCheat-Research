--!strict
-- Server-side movement observations. Logs only; never kicks, bans, or teleports players.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local ServerScriptService = game:GetService("ServerScriptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ViolationTracker = require(ServerScriptService:WaitForChild("ViolationTracker"))
local AntiCheatConfig = require(ServerScriptService:WaitForChild("AntiCheatConfig"))
local FlightObserver = require(ServerScriptService:WaitForChild("FlightObserver"))

local SAMPLE_INTERVAL = 0.20
local MAX_SAMPLE_GAP = 1.5 -- Ignore long scheduling/network gaps instead of treating them as movement evidence.
local MIN_MOVE_DISTANCE = 1.2
local SUSPECTED_TELEPORT_DISTANCE = 80
local SUSPECTED_SPEED = 40
local FLAG_COOLDOWN = 3

type PlayerSample = {
	position: Vector3,
	timestamp: number,
}

local previousSamples: {[Player]: PlayerSample} = {}
local lastFlagAt: {[Player]: {[string]: number}} = {}
local characterConnections: {[Player]: RBXScriptConnection} = {}
local humanoidDeathConnections: {[Player]: RBXScriptConnection} = {}
local elapsed = 0

local sharedRayParams = RaycastParams.new()
sharedRayParams.FilterType = Enum.RaycastFilterType.Exclude
sharedRayParams.IgnoreWater = true

local remotes = ReplicatedStorage:FindFirstChild("AntiCheatRemotes")
if not remotes then
	remotes = Instance.new("Folder")
	remotes.Name = "AntiCheatRemotes"
	remotes.Parent = ReplicatedStorage
end

local snapshotFunction = remotes:FindFirstChild("GetViolationSnapshot")
if not snapshotFunction then
	snapshotFunction = Instance.new("RemoteFunction")
	snapshotFunction.Name = "GetViolationSnapshot"
	snapshotFunction.Parent = remotes
end

(snapshotFunction :: RemoteFunction).OnServerInvoke = function(player: Player)
	if AntiCheatConfig.AdminUserIds[player.UserId] ~= true then
		return nil
	end
	return ViolationTracker.GetSnapshot()
end

local clearFunction = remotes:FindFirstChild("ClearViolationRecords")
if not clearFunction then
	clearFunction = Instance.new("RemoteFunction")
	clearFunction.Name = "ClearViolationRecords"
	clearFunction.Parent = remotes
end

(clearFunction :: RemoteFunction).OnServerInvoke = function(player: Player)
	if AntiCheatConfig.AdminUserIds[player.UserId] ~= true then
		return false
	end
	ViolationTracker.ClearAll()
	return true
end

local function isExempt(character: Model): boolean
	-- Only trusted server-side game code may set this attribute.
	return character:GetAttribute("AntiCheatExempt") == true
end

local function recordWithCooldown(player: Player, key: string, reason: string, details: string)
	local now = os.clock()
	local flags = lastFlagAt[player] or {}
	if now - (flags[key] or 0) < FLAG_COOLDOWN then
		return
	end
	flags[key] = now
	lastFlagAt[player] = flags
	ViolationTracker.Record(player, reason, details)
end

local function resetPlayerSamples(player: Player)
	previousSamples[player] = nil
	FlightObserver.ClearPlayer(player)
end

local function bindCharacter(player: Player, character: Model)
	resetPlayerSamples(player)

	local humanoid = character:WaitForChild("Humanoid", 10)
	if not humanoid or not humanoid:IsA("Humanoid") or not player.Parent or player.Character ~= character then
		return
	end

	local oldDeathConnection = humanoidDeathConnections[player]
	if oldDeathConnection then
		oldDeathConnection:Disconnect()
	end

	humanoidDeathConnections[player] = humanoid.Died:Connect(function()
		resetPlayerSamples(player)
	end)
end

local function bindPlayer(player: Player)
	if characterConnections[player] then
		characterConnections[player]:Disconnect()
	end

	characterConnections[player] = player.CharacterAdded:Connect(function(character)
		task.spawn(bindCharacter, player, character)
	end)

	if player.Character then
		task.spawn(bindCharacter, player, player.Character)
	end
end

local function checkPlayer(player: Player)
	local character = player.Character
	if not character or isExempt(character) then
		-- Clear both movement and airborne history during respawns/exemptions.
		-- Otherwise a stale airborne timer could trigger immediately after an exemption ends.
		resetPlayerSamples(player)
		return
	end

	local root = character:FindFirstChild("HumanoidRootPart")
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not root or not root:IsA("BasePart") or not humanoid or humanoid.Health <= 0 then
		resetPlayerSamples(player)
		return
	end

	local flightFlagged, flightDetails = FlightObserver.Check(player, character, root, humanoid)
	if flightFlagged then
		recordWithCooldown(
			player,
			"AC-05",
			"AC-05 SUSPECTED FLIGHT",
			flightDetails or "Suspicious sustained airborne state"
		)
	end

	local now = os.clock()
	local currentPosition = root.Position
	local previous = previousSamples[player]
	previousSamples[player] = { position = currentPosition, timestamp = now }

	if not previous then
		return
	end

	local deltaTime = now - previous.timestamp
	if deltaTime <= 0 or deltaTime > MAX_SAMPLE_GAP then
		return
	end

	local displacement = currentPosition - previous.position
	local distance = displacement.Magnitude
	local horizontalDistance = Vector3.new(displacement.X, 0, displacement.Z).Magnitude
	local horizontalSpeed = horizontalDistance / deltaTime

	if distance >= SUSPECTED_TELEPORT_DISTANCE then
		recordWithCooldown(
			player,
			"AC-03",
			"AC-03 SUSPECTED ABNORMAL TELEPORTATION",
			string.format("distance=%.2f interval=%.3f", distance, deltaTime)
		)
		return
	end

	if horizontalSpeed >= SUSPECTED_SPEED then
		recordWithCooldown(
			player,
			"AC-04",
			"AC-04 SUSPECTED ABNORMAL MOVEMENT SPEED",
			string.format("hSpeed=%.2f studs/s distance=%.2f interval=%.3f", horizontalSpeed, distance, deltaTime)
		)
	end

	if distance < MIN_MOVE_DISTANCE then
		return
	end

	sharedRayParams.FilterDescendantsInstances = { character }
	local result = Workspace:Raycast(previous.position, displacement, sharedRayParams)

	if result and result.Instance:IsA("BasePart") and result.Instance.CanCollide and result.Instance.CanQuery then
		recordWithCooldown(
			player,
			"AC-01",
			"AC-01 NOCLIP - POSSIBLE COLLISION PATH",
			string.format("distance=%.2f hit=%s material=%s", distance, result.Instance:GetFullName(), tostring(result.Material))
		)
	end
end

Players.PlayerAdded:Connect(bindPlayer)
for _, player in ipairs(Players:GetPlayers()) do
	bindPlayer(player)
end

RunService.Heartbeat:Connect(function(deltaTime)
	elapsed += deltaTime
	if elapsed < SAMPLE_INTERVAL then
		return
	end
	elapsed = 0

	for _, player in ipairs(Players:GetPlayers()) do
		checkPlayer(player)
	end
end)

Players.PlayerRemoving:Connect(function(player)
	resetPlayerSamples(player)
	previousSamples[player] = nil
	lastFlagAt[player] = nil
	local connection = characterConnections[player]
	if connection then
		connection:Disconnect()
		characterConnections[player] = nil
	end
	local deathConnection = humanoidDeathConnections[player]
	if deathConnection then
		deathConnection:Disconnect()
		humanoidDeathConnections[player] = nil
	end
	-- Violation records intentionally remain available for the rest of this server session.
end)

print("[AntiCheat] AC-01, AC-03, AC-04, AC-05 movement observations and admin endpoints started.")
