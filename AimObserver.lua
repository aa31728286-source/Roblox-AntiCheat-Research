--!strict
-- Server-side statistical Aimbot & Triggerbot observer for VALORANT-style tactical shooters.
-- 專為戰術爆破射擊遊戲設計的伺服器端自瞄、鎖頭與自動扳機行為分析模組。

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local ServerScriptService = game:GetService("ServerScriptService")

local ViolationTracker = require(ServerScriptService:WaitForChild("ViolationTracker"))

local AimObserver = {}

-- 偵測閾值設定（已針對戰術射擊遊戲微調，避免誤判高水準職業玩家）
local SNAP_ANGLE_THRESHOLD_DEG = 115    -- 0.15秒內視角瞬間旋轉超過 115 度並命中視為異常拉槍
local SNAP_TIME_WINDOW = 0.15           -- 拉槍時間窗口（秒）
local MIN_HITS_FOR_HS_CHECK = 15        -- 至少累積 15 發命中才開始計算爆頭率（防樣本過少誤判）
local SUSPICIOUS_HS_RATIO = 0.80        -- 80% 以上爆頭率觸發統計學異常警報
local MIN_REACTION_SAMPLES = 5          -- 至少累積 5 次遇敵開火才判定自動扳機
local HUMAN_REACTION_LIMIT = 0.085      -- 85 毫秒（低於人類神經反應極限，高度疑似 Triggerbot）
local FLAG_COOLDOWN = 5                 -- 同類警報冷卻時間（秒）

type AimSample = {
	direction: Vector3,
	timestamp: number,
}

type PlayerAimStats = {
	lastAim: AimSample?,
	totalHits: number,
	headshots: number,
	snapCount: number,
	fastReactionCount: number,
	targetFirstSeenAt: {[Player]: number},
	lastFlagAt: {[string]: number},
}

local playerStats: {[number]: PlayerAimStats} = {}

local losRayParams = RaycastParams.new()
losRayParams.FilterType = Enum.RaycastFilterType.Exclude
losRayParams.IgnoreWater = true

local function getStats(player: Player): PlayerAimStats
	local stats = playerStats[player.UserId]
	if not stats then
		stats = {
			lastAim = nil,
			totalHits = 0,
			headshots = 0,
			snapCount = 0,
			fastReactionCount = 0,
			targetFirstSeenAt = {},
			lastFlagAt = {},
		}
		playerStats[player.UserId] = stats
	end
	return stats
end

local function recordFlag(player: Player, key: string, reason: string, details: string)
	local stats = getStats(player)
	local now = os.clock()
	if now - (stats.lastFlagAt[key] or 0) < FLAG_COOLDOWN then
		return
	end
	stats.lastFlagAt[key] = now
	ViolationTracker.Record(player, reason, details)
end

-- 1. 記錄玩家開火前的準心方向（建議在武器開火請求剛抵達伺服器時呼叫）
function AimObserver.RecordAimVector(player: Player, aimDirection: Vector3)
	if aimDirection ~= aimDirection or aimDirection.Magnitude == 0 then
		return
	end

	local stats = getStats(player)
	local now = os.clock()
	local unitDir = aimDirection.Unit

	if stats.lastAim then
		local dt = now - stats.lastAim.timestamp
		if dt > 0 and dt <= SNAP_TIME_WINDOW then
			local dot = math.clamp(stats.lastAim.direction:Dot(unitDir), -1, 1)
			local angleDeg = math.deg(math.acos(dot))

			-- 暫存此次瞬間轉向角度，若緊接著命中目標則計入異常拉槍
			if angleDeg >= SNAP_ANGLE_THRESHOLD_DEG then
				stats.snapCount += 1
				if stats.snapCount >= 2 then
					recordFlag(
						player,
						"AC-06-SNAP",
						"AC-06 SUSPECTED SNAP AIMBOT",
						string.format("angle=%.1f deg in %.3fs (snaps=%d)", angleDeg, dt, stats.snapCount)
					)
				end
			end
		end
	end

	stats.lastAim = {
		direction = unitDir,
		timestamp = now,
	}
end

-- 2. 記錄敵人進入玩家視野的時間點（用於抓 Triggerbot 自動扳機）
function AimObserver.UpdateTargetVisibility(observer: Player, targetPlayer: Player, isVisible: boolean)
	local stats = getStats(observer)
	if isVisible then
		if not stats.targetFirstSeenAt[targetPlayer] then
			stats.targetFirstSeenAt[targetPlayer] = os.clock()
		end
	else
		stats.targetFirstSeenAt[targetPlayer] = nil
	end
end

-- 3. 當 WeaponValidator 確認子彈合法命中時呼叫此函式進行統計分析
function AimObserver.OnValidHit(attacker: Player, targetCharacter: Model, isHeadshot: boolean)
	local stats = getStats(attacker)
	local now = os.clock()

	stats.totalHits += 1
	if isHeadshot then
		stats.headshots += 1
	end

	-- 檢查 A：極限爆頭率統計（防微自瞄 Soft Aimbot）
	if stats.totalHits >= MIN_HITS_FOR_HS_CHECK then
		local hsRatio = stats.headshots / stats.totalHits
		if hsRatio >= SUSPICIOUS_HS_RATIO then
			recordFlag(
				attacker,
				"AC-06-HS",
				"AC-06 ABNORMAL HEADSHOT RATIO",
				string.format("headshots=%d/%d (%.1f%%)", stats.headshots, stats.totalHits, hsRatio * 100)
			)
		end
	end

	-- 檢查 B：自動扳機反應時間檢查（防 Triggerbot）
	local targetPlayer = Players:GetPlayerFromCharacter(targetCharacter)
	if targetPlayer then
		local firstSeen = stats.targetFirstSeenAt[targetPlayer]
		if firstSeen then
			local reactionTime = now - firstSeen
			-- 扣除網路延遲影響後仍低於 85 毫秒，判定為非人類反應
			local ping = math.clamp(attacker:GetNetworkPing(), 0, 0.25)
			if (reactionTime + ping) < HUMAN_REACTION_LIMIT then
				stats.fastReactionCount += 1
				if stats.fastReactionCount >= MIN_REACTION_SAMPLES then
					recordFlag(
						attacker,
						"AC-06-TRIGGER",
						"AC-06 SUSPECTED TRIGGERBOT",
						string.format("reaction=%.0fms samples=%d", (reactionTime + ping) * 1000, stats.fastReactionCount)
					)
				end
			end
			-- 擊中後重置該次遇敵計時
			stats.targetFirstSeenAt[targetPlayer] = nil
		end
	end
end

-- 取得玩家目前的瞄準統計數據（可供管理員面板查詢）
function AimObserver.GetPlayerAimSummary(player: Player): {totalHits: number, headshots: number, hsRatio: number, snaps: number}?
	local stats = playerStats[player.UserId]
	if not stats then
		return nil
	end
	local ratio = if stats.totalHits > 0 then (stats.headshots / stats.totalHits) else 0
	return {
		totalHits = stats.totalHits,
		headshots = stats.headshots,
		hsRatio = ratio,
		snaps = stats.snapCount,
	}
end

function AimObserver.ClearPlayer(player: Player)
	playerStats[player.UserId] = nil
end

Players.PlayerRemoving:Connect(function(player)
	AimObserver.ClearPlayer(player)
end)

return AimObserver
