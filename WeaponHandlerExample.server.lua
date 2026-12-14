--!strict
-- 範例腳本：示範如何在《特戰英豪》類槍戰遊戲的伺服器端開火腳本中，同時串接 WeaponValidator 與 AimObserver
-- 未來在 Roblox Studio 中，請將此 Script 放入 ServerScriptService

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local WeaponValidator = require(ServerScriptService:WaitForChild("WeaponValidator"))
local AimObserver = require(ServerScriptService:WaitForChild("AimObserver"))
local ViolationTracker = require(ServerScriptService:WaitForChild("ViolationTracker"))

-- 1. 遊戲啟動時，先向防外掛系統註冊武器數值（以《特戰英豪》暴徒 Vandal 為例）
WeaponValidator.RegisterWeapon("Vandal", {
	magazineSize = 25,
	fireInterval = 0.102,
	reloadSeconds = 2.5,
	maxRange = 1000,
	headDamage = 160,
	bodyDamage = 40,
	legDamage = 34,
	penetrationPower = 1.2,
	allowRunAndGun = false,
})

-- 建立開火與換彈通訊事件（實際遊戲中可搭配你的 RemoteEventGuard 進行頻率保護）
local weaponRemotes = ReplicatedStorage:FindFirstChild("WeaponRemotes") or Instance.new("Folder")
weaponRemotes.Name = "WeaponRemotes"
weaponRemotes.Parent = ReplicatedStorage

local fireRemote = weaponRemotes:FindFirstChild("FireWeapon") :: RemoteEvent? or Instance.new("RemoteEvent")
fireRemote.Name = "FireWeapon"
fireRemote.Parent = weaponRemotes

-- 2. 當玩家在客戶端按下左鍵開火時，伺服器端執行以下防外掛閉環驗證：
fireRemote.OnServerEvent:Connect(function(player: Player, weaponId: unknown, origin: unknown, aimDirection: unknown, targetCharacter: unknown)
	-- 基本型別檢查（防垃圾封包）
	if typeof(weaponId) ~= "string" or typeof(origin) ~= "Vector3" or typeof(aimDirection) ~= "Vector3" then
		return
	end

	-- 【步驟 A】記錄玩家開火瞬間的準心方向（偵測瞬間鎖頭拉槍）
	AimObserver.RecordAimVector(player, aimDirection)

	-- 【步驟 B】驗證彈藥、射速冷卻與換彈狀態
	local canFire, fireReason = WeaponValidator.CanFire(player, weaponId)
	if not canFire then
		-- 若是射速超標，記錄違規行為
		if fireReason == "Fire rate limit exceeded." then
			ViolationTracker.Record(player, "AC-WEAPON-FIRERATE", "Fire rate exceeded for " .. weaponId)
		end
		return
	end

	-- 如果這發子彈只是對空鳴槍（沒有打中任何角色），扣完子彈到這裡就結束了
	if typeof(targetCharacter) ~= "Instance" or not targetCharacter:IsA("Model") then
		return
	end

	-- 【步驟 C】伺服器端延遲回溯 ＋ 防穿牆射線檢測 ＋ 部位傷害計算
	local isValidHit, finalDamage, hitDetails = WeaponValidator.ValidateAndCalculateHit(
		player,
		weaponId,
		origin,
		aimDirection,
		targetCharacter
	)

	if not isValidHit then
		-- 若觸發跑打無擴散或遠端開火等異常，記錄進違規追蹤器
		if string.find(hitDetails, "Suspicious") or string.find(hitDetails, "spoofing") then
			ViolationTracker.Record(player, "AC-WEAPON-HIT", hitDetails)
		end
		return
	end

	-- 【步驟 D】確認合法命中！將結果傳給 AimObserver 累積爆頭率與反應時間統計
	local isHeadshot = string.find(hitDetails, "Headshot") ~= nil
	AimObserver.OnValidHit(player, targetCharacter, isHeadshot)

	-- 【步驟 E】安全地對敵人扣除伺服器計算出的傷害
	local targetHumanoid = targetCharacter:FindFirstChildOfClass("Humanoid")
	if targetHumanoid and targetHumanoid.Health > 0 then
		targetHumanoid:TakeDamage(finalDamage)
	end
end)

-- 玩家重生或離線時清理狀態
Players.PlayerAdded:Connect(function(player)
	player.CharacterAdded:Connect(function()
		WeaponValidator.ResetPlayerWeapons(player)
	end)
end)

Players.PlayerRemoving:Connect(function(player)
	WeaponValidator.ClearPlayer(player)
	AimObserver.ClearPlayer(player)
end)
