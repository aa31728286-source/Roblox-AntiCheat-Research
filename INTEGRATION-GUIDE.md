# 伺服器端模組整合串接指南

本指南說明如何將本專案的防作弊模組，正確串接到《特戰英豪》類戰術射擊遊戲的伺服器端腳本中。所有驗證皆須在 `ServerScriptService` 內執行。

---

## 1. 通訊頻率與參數防護（RemoteEventGuard）

在任何 `RemoteEvent` 的接收端最上方呼叫 `Check`，並務必使用 `table.pack(...)` 包裝參數，以防外掛利用 `nil` 製造稀疏陣列繞過檢查。

```lua
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local RemoteEventGuard = require(ServerScriptService:WaitForChild("RemoteEventGuard"))

local plantRemote = ReplicatedStorage:WaitForChild("StartPlantEvent")

plantRemote.OnServerEvent:Connect(function(player: Player, ...)
	local ok, reason = RemoteEventGuard.Check(player, "StartPlant", table.pack(...), {
		maxRequests = 5,
		windowSeconds = 3,
		argumentCount = 1,
		argumentTypes = { "Vector3" },
		logViolations = true,
	})

	if not ok then
		return
	end

	-- 通過頻率與型別檢查後，再執行後續遊戲邏輯
end)
```

---

## 2. 槍械開火、穿牆暴頭與自瞄分析（WeaponValidator + AimObserver）

收到開火請求時，依序執行：記錄準心方向 ➔ 檢查彈藥與射速 ➔ 延遲回溯穿牆與部位傷害計算 ➔ 更新自瞄統計。

```lua
local ServerScriptService = game:GetService("ServerScriptService")
local WeaponValidator = require(ServerScriptService:WaitForChild("WeaponValidator"))
local AimObserver = require(ServerScriptService:WaitForChild("AimObserver"))

-- 遊戲啟動時註冊武器（以暴徒 Vandal 為例）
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

-- 處理單次開火請求
local function onPlayerFire(player: Player, weaponId: string, origin: Vector3, aimDirection: Vector3, targetChar: Model?)
	AimObserver.RecordAimVector(player, aimDirection)

	local canFire = WeaponValidator.CanFire(player, weaponId)
	if not canFire then
		return
	end

	if not targetChar then
		return
	end

	local isHit, damage, hitInfo = WeaponValidator.ValidateAndCalculateHit(
		player,
		weaponId,
		origin,
		aimDirection,
		targetChar
	)

	if isHit then
		local isHeadshot = string.find(hitInfo, "Headshot") ~= nil
		AimObserver.OnValidHit(player, targetChar, isHeadshot)

		local humanoid = targetChar:FindFirstChildOfClass("Humanoid")
		if humanoid and humanoid.Health > 0 then
			humanoid:TakeDamage(damage)
		end
	end
end
```

---

## 3. 爆破模式裝包與拆包驗證（BombPlacementValidator）

裝包與拆包皆分為「開始讀條」與「時間到結算」兩階段驗證，防止秒裝、秒拆與隔牆操作。

```lua
local ServerScriptService = game:GetService("ServerScriptService")
local BombPlacementValidator = require(ServerScriptService:WaitForChild("BombPlacementValidator"))

-- 檢查座標是否在合法包點區域內的輔助函式
local function isInsideBombSite(pos: Vector3): boolean
	-- 請替換為你地圖實際的 A / B 包點區域判定邏輯
	return true
end

-- 玩家按下裝包鍵（開始 4 秒讀條）
local function onStartPlant(player: Player, targetPos: Vector3)
	local ok, err = BombPlacementValidator.StartPlant(player, targetPos, {
		roundActive = true,
		teamAllowed = true,
		hasBombInInventory = true,
		isInsideAllowedZone = isInsideBombSite,
	})
	if ok then
		-- 通知客戶端顯示 4 秒裝包讀條動畫
	end
end

-- 4 秒後結算裝包
local function onCompletePlant(player: Player)
	local ok, err = BombPlacementValidator.CompletePlant(player, {
		roundActive = true,
		teamAllowed = true,
		hasBombInInventory = true,
		isInsideAllowedZone = isInsideBombSite,
	})
	if ok then
		-- 在伺服器端正式生成炸彈模型並啟動倒數計時
	end
end
```

---

## 4. 技能位移豁免設定（AntiCheatExempt）

當角色施放高速衝刺、瞬移或起飛技能時，請由受信任的伺服器腳本暫時開啟豁免屬性，避免觸發移動或飛行誤判：

```lua
-- 技能開始前
character:SetAttribute("AntiCheatExempt", true)

-- 技能結束後（建議延遲 0.2 秒等物理慣性減緩再關閉）
task.delay(0.2, function()
	if character and character.Parent then
		character:SetAttribute("AntiCheatExempt", false)
	end
end)
```
