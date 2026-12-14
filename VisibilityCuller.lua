--!strict
-- VALORANT-style Server-Authoritative Anti-Wallhack Visibility Culler (Fog of War)
-- 專為《特戰英豪》類戰術射擊遊戲設計的伺服器端「戰爭迷霧」反透視遮蔽模組。

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local AimObserver = require(ServerScriptService:WaitForChild("AimObserver"))

local VisibilityCuller = {}

-- 偵測參數設定（針對《特戰英豪》探頭對槍節奏微調）
local CHECK_INTERVAL = 0.15          -- 每 0.15 秒更新一次全場視野狀態（兼顧精準度與伺服器效能）
local OCCLUSION_GRACE_SECONDS = 0.35 -- 敵人完全躲入牆後 0.35 秒才隱藏（防止探頭對槍 Jiggle Peek 閃爍）
local MAX_SIGHT_DISTANCE = 600       -- 最大可視距離（超過此距離直接視為不可見）

-- 記錄 [觀察者UserId][目標UserId] 的狀態
type TargetVisState = {
	isVisible: boolean,
	lastSeenAt: number,
}

local visibilityStates: {[number]: {[number]: TargetVisState}} = {}
local isRunning = false
local elapsed = 0

-- 建立專屬的視野狀態同步 RemoteEvent
local remotes = ReplicatedStorage:FindFirstChild("AntiCheatRemotes")
if not remotes then
	remotes = Instance.new("Folder")
	remotes.Name = "AntiCheatRemotes"
	remotes.Parent = ReplicatedStorage
end

local visibilityRemote = remotes:FindFirstChild("VisibilityUpdate") :: RemoteEvent?
if not visibilityRemote then
	local newRemote = Instance.new("RemoteEvent")
	newRemote.Name = "VisibilityUpdate"
	newRemote.Parent = remotes
	visibilityRemote = newRemote
end

local sharedRayParams = RaycastParams.new()
sharedRayParams.FilterType = Enum.RaycastFilterType.Exclude
sharedRayParams.IgnoreWater = true

-- 內部輔助：檢查觀察者是否能看到目標的任一關鍵部位（頭、胸、腳），避免卡牆角時誤隱藏敵人
local function canSeeTarget(observerChar: Model, observerEyePos: Vector3, targetChar: Model): boolean
	local targetRoot = targetChar:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not targetRoot then
		return false
	end

	local distance = (targetRoot.Position - observerEyePos).Magnitude
	if distance > MAX_SIGHT_DISTANCE then
		return false
	end

	-- 蒐集目標身上最多 3 個關鍵檢測點（頭部、胸口中心、腳底）
	local checkPoints: {Vector3} = { targetRoot.Position }
	local head = targetChar:FindFirstChild("Head") :: BasePart?
	if head then
		table.insert(checkPoints, head.Position)
	end
	table.insert(checkPoints, targetRoot.Position - Vector3.new(0, 2.2, 0))

	sharedRayParams.FilterDescendantsInstances = { observerChar }

	for _, point in ipairs(checkPoints) do
		local direction = point - observerEyePos
		local result = Workspace:Raycast(observerEyePos, direction, sharedRayParams)
		-- 如果射線沒有撞到任何東西，或是第一個撞到的零件屬於目標角色（且不是透明玻璃），代表視線暢通
		if not result or result.Instance:IsDescendantOf(targetChar) then
			return true
		end
	end

	return false
end

-- 判斷兩位玩家是否為同一隊伍（同隊隊友永遠保持可見，不隱藏）
local function areTeammates(p1: Player, p2: Player): boolean
	if p1.Neutral or p2.Neutral then
		return false
	end
	return p1.Team ~= nil and p1.Team == p2.Team
end

local function updateAllVisibility()
	local now = os.clock()
	local allPlayers = Players:GetPlayers()

	for _, observer in ipairs(allPlayers) do
		local obsChar = observer.Character
		local obsHead = obsChar and obsChar:FindFirstChild("Head") :: BasePart?
		local obsHumanoid = obsChar and obsChar:FindFirstChildOfClass("Humanoid")

		-- 若觀察者已死亡（觀戰狀態），解除所有遮蔽讓他能正常觀看全場
		local isObserverAlive = obsChar ~= nil and obsHead ~= nil and obsHumanoid ~= nil and obsHumanoid.Health > 0

		local obsStates = visibilityStates[observer.UserId]
		if not obsStates then
			obsStates = {}
			visibilityStates[observer.UserId] = obsStates
		end

		for _, target in ipairs(allPlayers) do
			if observer == target then
				continue
			end

			local targetChar = target.Character
			local targetHumanoid = targetChar and targetChar:FindFirstChildOfClass("Humanoid")
			local isTargetAlive = targetChar ~= nil and targetHumanoid ~= nil and targetHumanoid.Health > 0

			local state = obsStates[target.UserId]
			if not state then
				state = { isVisible = true, lastSeenAt = now }
				obsStates[target.UserId] = state
			end

			-- 決定目標目前「理論上」是否應該被看見
			local shouldBeVisible = true
			if isObserverAlive and isTargetAlive and not areTeammates(observer, target) and obsHead and obsChar and targetChar then
				local hasLOS = canSeeTarget(obsChar, obsHead.Position, targetChar)
				if hasLOS then
					state.lastSeenAt = now
					shouldBeVisible = true
				else
					-- 只有當敵人完全躲在牆後超過 OCCLUSION_GRACE_SECONDS（0.35秒）才執行遮蔽隱藏
					if (now - state.lastSeenAt) >= OCCLUSION_GRACE_SECONDS then
						shouldBeVisible = false
					else
						shouldBeVisible = state.isVisible
					end
				end
			else
				state.lastSeenAt = now
				shouldBeVisible = true
			end

			-- 僅在「可見狀態發生改變」時才發送封包通知客戶端，節省網路頻寬
			if state.isVisible ~= shouldBeVisible then
				state.isVisible = shouldBeVisible
				if visibilityRemote then
					visibilityRemote:FireClient(observer, target.UserId, shouldBeVisible)
				end
				-- 同步更新 AimObserver 的遇敵視野時間（用於偵測 Triggerbot 自動扳機）
				AimObserver.UpdateTargetVisibility(observer, target, shouldBeVisible)
			end
		end
	end
end

-- 啟動反透視戰爭迷霧系統
function VisibilityCuller.Start()
	if isRunning then
		return
	end
	isRunning = true

	RunService.Heartbeat:Connect(function(dt)
		elapsed += dt
		if elapsed < CHECK_INTERVAL then
			return
		end
		elapsed = 0
		updateAllVisibility()
	end)
end

-- 強制顯示所有敵人（例如回合結束結算畫面時呼叫）
function VisibilityCuller.RevealAllForPlayer(observer: Player)
	local obsStates = visibilityStates[observer.UserId]
	if not obsStates then
		return
	end
	for targetUserId, state in pairs(obsStates) do
		if not state.isVisible then
			state.isVisible = true
			if visibilityRemote then
				visibilityRemote:FireClient(observer, targetUserId, true)
			end
		end
	end
end

function VisibilityCuller.ClearPlayer(player: Player)
	visibilityStates[player.UserId] = nil
	for _, obsStates in pairs(visibilityStates) do
		obsStates[player.UserId] = nil
	end
end

Players.PlayerRemoving:Connect(VisibilityCuller.ClearPlayer)

return VisibilityCuller
