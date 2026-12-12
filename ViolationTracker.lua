--!strict
-- In-memory observation tracker. This module does not punish players.

local ViolationTracker = {}

local WINDOW_SECONDS = 60
local MAX_EVENTS_PER_PLAYER = 30

type EventRecord = {
    timestamp: number,
    reason: string,
    details: string,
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

function ViolationTracker.Clear(player: Player)
    eventsByUserId[player.UserId] = nil
end

return ViolationTracker
