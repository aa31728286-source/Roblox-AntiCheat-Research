--!strict
-- Server-side RemoteEvent request guard.
-- This validates request shape and rate only; each handler must validate game rules and authority.

local Players = game:GetService("Players")
local ServerScriptService = game:GetService("ServerScriptService")
local ViolationTracker = require(ServerScriptService:WaitForChild("ViolationTracker"))

local RemoteEventGuard = {}

local DEFAULT_WINDOW = 5
local DEFAULT_MAX_REQUESTS = 20
local MAX_ARGUMENTS = 16
local MAX_STRING_LENGTH = 256
local MAX_TABLE_ENTRIES = 32
local MAX_REMOTE_KEY_LENGTH = 80

type TokenBucket = {
	tokens: number,
	lastRefill: number,
}

local buckets: {[string]: TokenBucket} = {}

export type Rule = {
	maxRequests: number?,
	windowSeconds: number?,
	argumentCount: number?,
	argumentTypes: {string}?,
	maxStringLength: number?,
	maxTableEntries: number?,
	logViolations: boolean?,
}

local function isFiniteNumber(value: any): boolean
	return typeof(value) == "number"
		and value == value
		and value > -math.huge
		and value < math.huge
end

local function isFiniteVector3(value: any): boolean
	return typeof(value) == "Vector3"
		and isFiniteNumber(value.X)
		and isFiniteNumber(value.Y)
		and isFiniteNumber(value.Z)
end

local function isFiniteCFrame(value: any): boolean
	if typeof(value) ~= "CFrame" then
		return false
	end
	for _, component in ipairs({ value:GetComponents() }) do
		if not isFiniteNumber(component) then
			return false
		end
	end
	return true
end

local VALID_EXPECTED_TYPES: {[string]: boolean} = {
	finiteNumber = true,
	number = true, -- Backward-compatible alias; still rejects NaN and infinities.
	Vector3 = true,
	CFrame = true,
	string = true,
	table = true,
	boolean = true,
	Instance = true,
}

local function typeMatches(value: any, expected: string, maxStringLength: number, maxTableEntries: number): boolean
	if expected == "finiteNumber" or expected == "number" then
		return isFiniteNumber(value)
	elseif expected == "Vector3" then
		return isFiniteVector3(value)
	elseif expected == "CFrame" then
		return isFiniteCFrame(value)
	elseif expected == "string" then
		return typeof(value) == "string" and #value <= maxStringLength
	elseif expected == "table" then
		if typeof(value) ~= "table" then
			return false
		end
		local count = 0
		for key, item in pairs(value) do
			count += 1
			if count > maxTableEntries then
				return false
			end
			if typeof(key) ~= "string" and typeof(key) ~= "number" then
				return false
			end
			local itemType = typeof(item)
			if itemType == "table" or itemType == "function" or itemType == "thread" then
				return false
			end
		end
		return true
	end
	return typeof(value) == expected
end

local function reject(player: Player, shouldLog: boolean, code: string, message: string, remoteKey: string): (boolean, string)
	if shouldLog then
		ViolationTracker.Record(player, code, string.sub(remoteKey .. ": " .. message, 1, 300))
	end
	return false, message
end

function RemoteEventGuard.Check(player: Player, remoteKey: string, args: {[any]: any}, rule: Rule?): (boolean, string?)
	if rule ~= nil and typeof(rule) ~= "table" then
		return false, "Invalid rule configuration."
	end

	local activeRule: Rule = rule or {}
	local shouldLog = activeRule.logViolations == true

	if typeof(remoteKey) ~= "string" or #remoteKey == 0 or #remoteKey > MAX_REMOTE_KEY_LENGTH then
		return reject(player, shouldLog, "AC-REMOTE-SCHEMA", "Invalid remote key.", "unknown")
	end
	if typeof(args) ~= "table" then
		return reject(player, shouldLog, "AC-REMOTE-SCHEMA", "Arguments must be a packed table.", remoteKey)
	end

	local actualArgCount = args.n
	if not isFiniteNumber(actualArgCount) or actualArgCount % 1 ~= 0
		or actualArgCount < 0 or actualArgCount > MAX_ARGUMENTS then
		return reject(player, shouldLog, "AC-REMOTE-SCHEMA", "Use table.pack(...) with at most 16 arguments.", remoteKey)
	end

	local windowSeconds = activeRule.windowSeconds or DEFAULT_WINDOW
	local maxRequests = activeRule.maxRequests or DEFAULT_MAX_REQUESTS
	if not isFiniteNumber(windowSeconds) or windowSeconds <= 0
		or not isFiniteNumber(maxRequests) or maxRequests < 1 or maxRequests % 1 ~= 0 then
		return reject(player, shouldLog, "AC-REMOTE-CONFIG", "Invalid rate-limit configuration.", remoteKey)
	end

	local maxStringLength = activeRule.maxStringLength or MAX_STRING_LENGTH
	local maxTableEntries = activeRule.maxTableEntries or MAX_TABLE_ENTRIES
	if not isFiniteNumber(maxStringLength) or maxStringLength % 1 ~= 0
		or maxStringLength < 1 or maxStringLength > MAX_STRING_LENGTH
		or not isFiniteNumber(maxTableEntries) or maxTableEntries % 1 ~= 0
		or maxTableEntries < 1 or maxTableEntries > MAX_TABLE_ENTRIES then
		return reject(player, shouldLog, "AC-REMOTE-CONFIG", "Invalid argument size limits.", remoteKey)
	end
	if activeRule.argumentCount ~= nil and (
		not isFiniteNumber(activeRule.argumentCount)
		or activeRule.argumentCount % 1 ~= 0
		or activeRule.argumentCount < 0
		or activeRule.argumentCount > MAX_ARGUMENTS
	) then
		return reject(player, shouldLog, "AC-REMOTE-CONFIG", "Invalid expected argument count.", remoteKey)
	end
	if activeRule.argumentTypes ~= nil and typeof(activeRule.argumentTypes) ~= "table" then
		return reject(player, shouldLog, "AC-REMOTE-CONFIG", "Invalid argument type rules.", remoteKey)
	end
	if activeRule.argumentTypes then
		if #activeRule.argumentTypes > MAX_ARGUMENTS then
			return reject(player, shouldLog, "AC-REMOTE-CONFIG", "Too many argument type rules.", remoteKey)
		end
		for index, expectedType in ipairs(activeRule.argumentTypes) do
			if typeof(expectedType) ~= "string" or not VALID_EXPECTED_TYPES[expectedType] then
				return reject(
					player,
					shouldLog,
					"AC-REMOTE-CONFIG",
					string.format("Unsupported argument type rule at index %d.", index),
					remoteKey
				)
			end
		end
	end

	local key = tostring(player.UserId) .. ":" .. remoteKey
	local now = os.clock()
	local bucket = buckets[key]
	local refillRate = maxRequests / math.max(windowSeconds, 0.1)

	if not bucket then
		bucket = { tokens = maxRequests, lastRefill = now }
		buckets[key] = bucket
	else
		local elapsed = math.max(now - bucket.lastRefill, 0)
		bucket.tokens = math.min(maxRequests, bucket.tokens + elapsed * refillRate)
		bucket.lastRefill = now
	end

	if bucket.tokens < 1 then
		return reject(player, shouldLog, "AC-REMOTE-RATELIMIT", "Request rate limit exceeded.", remoteKey)
	end
	bucket.tokens -= 1

	if activeRule.argumentCount ~= nil and actualArgCount ~= activeRule.argumentCount then
		return reject(player, shouldLog, "AC-REMOTE-SCHEMA", "Unexpected argument count.", remoteKey)
	end

	if activeRule.argumentTypes then
		if actualArgCount ~= #activeRule.argumentTypes then
			return reject(player, shouldLog, "AC-REMOTE-SCHEMA", "Argument type rule count mismatch.", remoteKey)
		end
		for index = 1, #activeRule.argumentTypes do
			local expectedType = activeRule.argumentTypes[index]
			if not typeMatches(args[index], expectedType, maxStringLength, maxTableEntries) then
				return reject(
					player,
					shouldLog,
					"AC-REMOTE-TYPE",
					string.format("Invalid argument #%d (expected %s).", index, expectedType),
					remoteKey
				)
			end
		end
	end

	return true, nil
end

function RemoteEventGuard.ClearPlayer(player: Player)
	local prefix = tostring(player.UserId) .. ":"
	for key in pairs(buckets) do
		if string.sub(key, 1, #prefix) == prefix then
			buckets[key] = nil
		end
	end
end

Players.PlayerRemoving:Connect(RemoteEventGuard.ClearPlayer)

return RemoteEventGuard
