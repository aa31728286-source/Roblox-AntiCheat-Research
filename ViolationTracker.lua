--!strict
-- Bounded server-session observation history. No player punishment is performed.
-- Records survive a player's departure but are lost when this server shuts down.

local ViolationTracker = {}

local WINDOW_SECONDS = 300
local MAX_EVENTS_PER_PLAYER = 40
local MAX_TRACKED_USERS = 100
local MAX_REASON_LENGTH = 120
local MAX_DETAILS_LENGTH = 300

type EventRecord = {
	timestamp: number,
	reason: string,
	details: string,
	playerName: string,
}

local eventsByUserId: {[number]: {EventRecord}} = {}
local lastSeenByUserId: {[number]: number} = {}

local function prune(now: number)
	for userId, records in pairs(eventsByUserId) do
		local kept: {EventRecord} = {}
		for _, record in ipairs(records) do
			if now - record.timestamp <= WINDOW_SECONDS then
				table.insert(kept, record)
			end
		end
		if #kept == 0 then
			eventsByUserId[userId] = nil
			lastSeenByUserId[userId] = nil
		else
			eventsByUserId[userId] = kept
		end
	end
end

local function enforceUserLimit()
	local userCount = 0
	local oldestUserId: number? = nil
	local oldestTimestamp = math.huge

	for userId in pairs(eventsByUserId) do
		userCount += 1
		local lastSeen = lastSeenByUserId[userId] or 0
		if lastSeen < oldestTimestamp then
			oldestTimestamp = lastSeen
			oldestUserId = userId
		end
	end

	if userCount > MAX_TRACKED_USERS and oldestUserId then
		eventsByUserId[oldestUserId] = nil
		lastSeenByUserId[oldestUserId] = nil
	end
end

function ViolationTracker.Record(player: Player, reason: string, details: string?)
	local now = os.clock()
	local userId = player.UserId
	prune(now)

	local records = eventsByUserId[userId] or {}
	table.insert(records, {
		timestamp = now,
		reason = string.sub(tostring(reason), 1, MAX_REASON_LENGTH),
		details = string.sub(tostring(details or ""), 1, MAX_DETAILS_LENGTH),
		playerName = player.Name,
	})

	while #records > MAX_EVENTS_PER_PLAYER do
		table.remove(records, 1)
	end

	eventsByUserId[userId] = records
	lastSeenByUserId[userId] = now
	enforceUserLimit()

	print(string.format(
		"[AntiCheat][OBSERVATION] userId=%d name=%s reason=%s details=%s recent=%d",
		userId,
		player.Name,
		records[#records].reason,
		records[#records].details,
		#records
	))

	return #records
end

function ViolationTracker.GetSnapshot()
	local now = os.clock()
	prune(now)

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
	lastSeenByUserId[player.UserId] = nil
end

function ViolationTracker.ClearAll()
	table.clear(eventsByUserId)
	table.clear(lastSeenByUserId)
end

return ViolationTracker
