--!strict
-- Reusable server-side RemoteEvent guard.
-- Call Check() at the beginning of each server RemoteEvent handler.
-- This module does not automatically intercept or secure unrelated remotes.

local RemoteEventGuard = {}

local DEFAULT_WINDOW = 5
local DEFAULT_MAX_REQUESTS = 20
local buckets: {[string]: {startedAt: number, count: number}} = {}

export type Rule = {
    maxRequests: number?,
    windowSeconds: number?,
    argumentCount: number?,
    argumentTypes: {string}?,
}

local function typeMatches(value: any, expected: string): boolean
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
    return typeof(value) == expected
end

function RemoteEventGuard.Check(player: Player, remoteKey: string, args: {any}, rule: Rule?): (boolean, string?)
    rule = rule or {}
    local windowSeconds = rule.windowSeconds or DEFAULT_WINDOW
    local maxRequests = rule.maxRequests or DEFAULT_MAX_REQUESTS
    local key = tostring(player.UserId) .. ":" .. remoteKey
    local now = os.clock()
    local bucket = buckets[key]

    if not bucket or now - bucket.startedAt >= windowSeconds then
        bucket = { startedAt = now, count = 0 }
        buckets[key] = bucket
    end

    bucket.count += 1
    if bucket.count > maxRequests then
        return false, "Request rate limit exceeded."
    end

    if rule.argumentCount ~= nil and #args ~= rule.argumentCount then
        return false, "Unexpected argument count."
    end

    if rule.argumentTypes then
        if #args ~= #rule.argumentTypes then
            return false, "Unexpected argument count."
        end
        for index, expectedType in ipairs(rule.argumentTypes) do
            if not typeMatches(args[index], expectedType) then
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

return RemoteEventGuard
