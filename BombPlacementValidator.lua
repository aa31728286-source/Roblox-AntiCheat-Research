--!strict
-- Server-side bomb placement validation helper.
-- Integrate this module into the existing server-owned bomb placement handler.
-- Never call this from a LocalScript and never trust client-supplied game state.

local Players = game:GetService("Players")
local ServerScriptService = game:GetService("ServerScriptService")
local ViolationTracker = require(ServerScriptService:WaitForChild("ViolationTracker"))

local BombPlacementValidator = {}

local MAX_PLACEMENT_DISTANCE = 18
local ATTEMPT_COOLDOWN = 1.0

local lastAttemptAt: {[number]: number} = {}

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
    isInsideAllowedZone: (Vector3) -> boolean,
}

function BombPlacementValidator.Validate(
    player: Player,
    requestedPosition: any,
    context: PlacementContext
): (boolean, string?)
    local now = os.clock()
    local userId = player.UserId
    local previousAttempt = lastAttemptAt[userId] or 0

    if now - previousAttempt < ATTEMPT_COOLDOWN then
        ViolationTracker.Record(player, "AC-02 BOMB PLACEMENT RATE LIMIT", "Placement attempt cooldown exceeded")
        return false, "Placement attempts are too frequent."
    end
    lastAttemptAt[userId] = now

    if not isValidVector3(requestedPosition) then
        ViolationTracker.Record(player, "AC-02 INVALID BOMB POSITION", "Requested position is not a finite Vector3")
        return false, "Invalid placement position."
    end

    if not context.roundActive then
        ViolationTracker.Record(player, "AC-02 BOMB PLACEMENT OUTSIDE ROUND", "Round is not active")
        return false, "Bomb placement is unavailable."
    end

    if not context.teamAllowed then
        ViolationTracker.Record(player, "AC-02 UNAUTHORIZED BOMB PLACEMENT", "Player team is not allowed to place")
        return false, "Your team cannot place the objective."
    end

    local character = player.Character
    local humanoid = character and character:FindFirstChildOfClass("Humanoid")
    local root = character and character:FindFirstChild("HumanoidRootPart")

    if not character or not humanoid or humanoid.Health <= 0 or not root or not root:IsA("BasePart") then
        ViolationTracker.Record(player, "AC-02 BOMB PLACEMENT WHILE INVALID", "Character is missing or not alive")
        return false, "A living character is required."
    end

    local distance = (root.Position - requestedPosition).Magnitude
    if distance > MAX_PLACEMENT_DISTANCE then
        ViolationTracker.Record(
            player,
            "AC-02 BOMB PLACEMENT OUT OF RANGE",
            string.format("distance=%.2f max=%.2f", distance, MAX_PLACEMENT_DISTANCE)
        )
        return false, "Placement position is too far away."
    end

    if not context.isInsideAllowedZone(requestedPosition) then
        ViolationTracker.Record(player, "AC-02 BOMB PLACEMENT OUTSIDE ZONE", "Position is not in a server-approved zone")
        return false, "Bombs can only be placed in an allowed zone."
    end

    return true, nil
end

function BombPlacementValidator.ClearPlayer(player: Player)
    lastAttemptAt[player.UserId] = nil
end

Players.PlayerRemoving:Connect(BombPlacementValidator.ClearPlayer)

return BombPlacementValidator
