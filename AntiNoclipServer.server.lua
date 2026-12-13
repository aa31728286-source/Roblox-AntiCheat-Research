--!strict
-- Defensive movement observation prototype. Logs only; never kicks, bans, or teleports players.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local ServerScriptService = game:GetService("ServerScriptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ViolationTracker = require(ServerScriptService:WaitForChild("ViolationTracker"))
local AntiCheatConfig = require(ServerScriptService:WaitForChild("AntiCheatConfig"))

local SAMPLE_INTERVAL = 0.20
local MIN_MOVE_DISTANCE = 2.5
local RAY_PADDING = 0.5

type PlayerSample = {
    position: Vector3,
    timestamp: number,
}

local previousSamples: {[Player]: PlayerSample} = {}
local elapsed = 0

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

local function isExempt(character: Model): boolean
    -- Set this attribute only from trusted server-side game code during approved movement.
    return character:GetAttribute("AntiCheatExempt") == true
end

local function checkPlayer(player: Player)
    local character = player.Character
    if not character or isExempt(character) then
        previousSamples[player] = nil
        return
    end

    local root = character:FindFirstChild("HumanoidRootPart")
    local humanoid = character:FindFirstChildOfClass("Humanoid")
    if not root or not root:IsA("BasePart") or not humanoid or humanoid.Health <= 0 then
        previousSamples[player] = nil
        return
    end

    local currentPosition = root.Position
    local previous = previousSamples[player]
    previousSamples[player] = {
        position = currentPosition,
        timestamp = os.clock(),
    }

    if not previous then
        return
    end

    local displacement = currentPosition - previous.position
    local distance = displacement.Magnitude
    if distance < MIN_MOVE_DISTANCE then
        return
    end

    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances = { character }
    params.IgnoreWater = true

    local result = Workspace:Raycast(
        previous.position,
        displacement + displacement.Unit * RAY_PADDING,
        params
    )

    if result and result.Instance:IsA("BasePart") and result.Instance.CanCollide then
        ViolationTracker.Record(
            player,
            "AC-01 NOCLIP - POSSIBLE COLLISION PATH",
            string.format(
                "distance=%.2f hit=%s material=%s",
                distance,
                result.Instance:GetFullName(),
                tostring(result.Material)
            )
        )
    end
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
    previousSamples[player] = nil
    ViolationTracker.Clear(player)
end)

print("[AntiCheat] Noclip observation and admin dashboard endpoint started.")
