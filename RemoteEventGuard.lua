--!strict
-- Enhanced server-side RemoteEvent guard with Token Bucket rate limiting & strict schema checks.
-- 增強版伺服器端通訊防護：具備令牌桶防突發頻率限制、精確參數長度檢查與防超長字串攻擊。

local Players = game:GetService("Players")
local ServerScriptService = game:GetService("ServerScriptService")
local ViolationTracker = require(ServerScriptService:WaitForChild("ViolationTracker"))

local RemoteEventGuard = {}

local DEFAULT_WINDOW = 5
local DEFAULT_MAX_REQUESTS = 20
local MAX_STRING_LENGTH = 256 -- 防止外掛傳送數十萬字元的超長字串癱瘓伺服器記憶體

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
	logViolations: boolean?, -- 若設為 true，被攔截時自動寫入 ViolationTracker
}

local function typeMatches(value: any, expected: string, maxStrLen: number): boolean
	if expected == "finiteNumber" then
		return typeof(value) == "number"
			and value == value
			and value > -math.huge
			and value < math.huge
	end
	if expected == "Vector3" then
		return typeof(value) == "Vector3"
			and value.X == value.X and value.Y == value.Y and value.Z == value.Z
			and math.abs(value.X) < math.huge
			and math.abs(value.Y) < math.huge
			and math.abs(value.Z) < math.huge
	end
	if expected == "CFrame" then
		if typeof(value) ~= "CFrame" then
			return false
		end
		local pos = value.Position
		return pos.X == pos.X and pos.Y == pos.Y and pos.Z == pos.Z
			and math.abs(pos.X) < math.huge
			and math.abs(pos.Y) < math.huge
			and math.abs(pos.Z) < math.huge
	end
	if expected == "string" then
		return typeof(value) == "string" and #value <= maxStrLen
	end
	return typeof(value) == expected
end

-- 注意：呼叫端請使用 table.pack(...) 傳入 args，以防止外掛利用 nil 製造稀疏陣列繞過長度檢查
function RemoteEventGuard.Check(player: Player, remoteKey: string, args: {[any]: any}, rule: Rule?): (boolean, string?)
	local activeRule: Rule = rule or {}
	local windowSeconds = math.max(activeRule.windowSeconds or DEFAULT_WINDOW, 0.1)
	local maxRequests = math.max(activeRule.maxRequests or DEFAULT_MAX_REQUESTS, 1)
	local maxStrLen = activeRule.maxStringLength or MAX_STRING_LENGTH
	local shouldLog = activeRule.logViolations == true

	local key = tostring(player.UserId) .. ":" .. remoteKey
	local now = os.clock()
	local bucket = buckets[key]

	-- 令牌桶演算法：依時間平滑補充額度，徹底消除時間窗交界處的雙倍突發攻擊漏洞
	local refillRate = maxRequests / windowSeconds
	if not bucket then
		bucket = { tokens = maxRequests, lastRefill = now }
		buckets[key] = bucket
	else
		local elapsed = math.max(now - bucket.lastRefill, 0)
		bucket.tokens = math.min(maxRequests, bucket.tokens + elapsed * refillRate)
		bucket.lastRefill = now
	end

	if bucket.tokens < 1 then
		if shouldLog then
			ViolationTracker.Record(player, "AC-REMOTE-RATELIMIT", "Rate limit exceeded on " .. remoteKey)
		end
		return false, "Request rate limit exceeded."
	end
	bucket.tokens -= 1

	-- 優先讀取 table.pack 產生的真實參數數量 (args.n)，防 nil 截斷繞過
	local actualArgCount = if typeof(args.n) == "number" then args.n else #args

	if activeRule.argumentCount ~= nil and actualArgCount ~= activeRule.argumentCount then
		if shouldLog then
			ViolationTracker.Record(player, "AC-REMOTE-SCHEMA", "Unexpected arg count on " .. remoteKey)
		end
		return false, "Unexpected argument count."
	end

	if activeRule.argumentTypes then
		if actualArgCount ~= #activeRule.argumentTypes then
			if shouldLog then
				ViolationTracker.Record(player, "AC-REMOTE-SCHEMA", "Arg count mismatch on " .. remoteKey)
			end
			return false, "Unexpected argument count."
		end
		for index = 1, #activeRule.argumentTypes do
			local expectedType = activeRule.argumentTypes[index]
			if not typeMatches(args[index], expectedType, maxStrLen) then
				if shouldLog then
					ViolationTracker.Record(
						player,
						"AC-REMOTE-TYPE",
						string.format("Invalid arg #%d on %s (expected %s)", index, remoteKey, expectedType)
					)
				end
				return false, "Invalid argument type at index " .. tostring(index) .. "."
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

-- 自動綁定玩家離線清理，確保不會發生記憶體洩漏
Players.PlayerRemoving:Connect(RemoteEventGuard.ClearPlayer)

return RemoteEventGuard
