--!strict
-- Server-side in-memory observation tracker. No player punishment is performed.

local Players = game:GetService("Players")
local ViolationTracker = {}

local WINDOW_SECONDS = 60
local MAX_EVENTS_PER_PLAYER = 30

type EventRecord = {
    timestamp: number,
    reason: string,
    details: string,
    playerName: string,
}

local eventsByUserId: {[number]: {EventRecord}} = {}

function ViolationTracker.Record(player: Player, reason: string, details: string?)
    local now = os.clock()
    local userId = player.UserId
    local records = eventsByUserId[userId] or {}

    table.insert(records, {
        timestamp = now,
        reason = reason,
        details = details or "",
        playerName = player.Name,
    })

    local kept: {EventRecord} = {}
    for _, record in ipairs(records) do
        if now - record.timestamp <= WINDOW_SECONDS then
            table.insert(kept, record)
        end
    end

    while #kept > MAX_EVENTS_PER_PLAYER do
        table.remove(kept, 1)
    end

    eventsByUserId[userId] = kept
    print(string.format(
        "[AntiCheat][OBSERVATION] userId=%d name=%s reason=%s details=%s recent=%d",
        userId,
        player.Name,
        reason,
        details or "",
        #kept
    ))

    return #kept
end

function ViolationTracker.GetSnapshot()
    local now = os.clock()
    local snapshot = {}

    for userId, records in pairs(eventsByUserId) do
        for _, record in ipairs(records) do
            table.insert(snapshot, {
                userId = userId,
                playerName = record.playerName,
                reason = record.reason,
                details = record.details,
                ageSeconds = math.max(0, now - record.timestamp),
            })
        end
    end

    table.sort(snapshot, function(a, b)
        return a.ageSeconds < b.ageSeconds
    end)

    return snapshot
end

function ViolationTracker.Clear(player: Player)
    eventsByUserId[player.UserId] = nil
end

return ViolationTracker
