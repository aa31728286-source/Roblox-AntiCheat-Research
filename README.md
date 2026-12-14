# Roblox 戰術射擊防作弊研究專案# 系統整合與部署指南（Integration Guide）

本指南說明如何將本儲存庫的所有模組正確配置至 Roblox Studio 專案中，並與現有的武器、技能與回合系統串接。

## 一、目錄結構配置

請在 Roblox Studio 的 Explorer 中依序建立以下腳本：

### 1. ServerScriptService（放置 8 個 ModuleScript 與 2 個 Script）
* **ModuleScript**：
  * `AntiCheatConfig`（管理員白名單與偵測門檻設定）
  * `ViolationTracker`（違規紀錄儲存與查詢）
  * `FlightObserver`（滯空與異常飛行判定）
  * `BombPlacementValidator`（爆破模式裝拆包驗證）
  * `RemoteEventGuard`（遠端事件令牌桶限流與型別過濾）
  * `WeaponValidator`（伺服器端彈道、射速與延遲補償）
  * `AimObserver`（自瞄角速度與爆頭率統計）
  * `VisibilityCuller`（伺服器端防透視視線計算）
* **Script**：
  * `AntiNoclipServer`（主迴圈監控與管理員介面通訊）
  * `WeaponHandlerExample`（槍械射擊事件串接範例）

### 2. StarterPlayer -> StarterPlayerScripts（放置 2 個 LocalScript）
* `AntiCheatDashboard`（管理員即時觀察面板）
* `VisibilityCuller`（對應 `VisibilityCuller.client.lua`，負責客戶端目標隱藏與還原）

---

## 二、關鍵系統串接步驟

### 1. 管理員權限設定
開啟 `AntiCheatConfig`，在白名單陣列中加入測試人員與管理員的 `UserId`（請勿使用 UserName，避免改名後失效）。

### 2. 合法技能豁免（重要）
當遊戲內角色使用衝刺、傳送、擊退或高空位移技能時，請在**伺服器端技能腳本**中設定豁免屬性，避免觸發 AC-01 至 AC-05 誤判：

```lua
-- 技能發動前開啟豁免
character:SetAttribute("AC_MovementExempt", true)

-- 技能結束並落地後關閉豁免
task.delay(1.5, function()
    if character then
        character:SetAttribute("AC_MovementExempt", false)
    end
end)
```

### 3. 防透視系統（VisibilityCuller）串接
* **隊伍與回合狀態同步**：在回合開始或玩家切換陣營時，通知 `VisibilityCuller` 更新敵我陣營清單（同隊隊友不應被剔除）。
* **排除半透明掩體**：若有玻璃、鐵絲網等可穿透視線的物件，請將其加入 `VisibilityCuller` 的射線過濾清單（`FilterDescendantsInstances`）或設定統一的 CollectionService 標籤（如 `TransparentWall`），避免隔著玻璃看不到敵人。
* **效能調校**：建議將伺服器端視線更新頻率控制在 `10Hz ~ 20Hz`（每 `0.05 ~ 0.1` 秒更新一次），以平衡防透視精準度與伺服器運算負載。

### 4. 武器與爆破事件驗證
* 所有開火、換彈、裝包、拆包請求皆須先經過 `RemoteEventGuard` 檢查頻率與參數合法性，再交由 `WeaponValidator` 與 `BombPlacementValidator` 進行最終判定。



專為戰術爆破玩法設計的**伺服器權威防作弊架構**，預設採用純觀察與攔截無效請求機制，避免誤判正常玩家。

## 核心防護與技術模組

* **移動與物理驗證（AC-01 ~ AC-05）**：包含穿牆射線偵測、瞬移與水平移速檢查，以及排除爬梯與架槍的滯空飛行分析。
* **爆破模式與武器驗證**：還原 4 秒裝包、7 秒拆包與 3.5 秒半拆進度鎖定；伺服器獨立管理彈藥、射速、換彈、延遲補償與穿牆傷害。
* **統計學自瞄與防透視系統**：追蹤拉槍角速度、爆頭率與反應時間；透過新增的 `VisibilityCuller` 剔除牆後非可見目標，降低 ESP 透視效益。
* **通訊限流與管理面板**：以令牌桶演算法防範封包洪水與惡意參數，並提供受白名單保護的即時唯讀監控介面。

## 檔案配置結構

* **ServerScriptService（ModuleScript，共 8 個）**：依序放入 `AntiCheatConfig`、`ViolationTracker`、`FlightObserver`、`BombPlacementValidator`、`RemoteEventGuard`、`WeaponValidator`、`AimObserver` 與 `VisibilityCuller`。
* **ServerScriptService（Script，共 2 個）**：放入核心主控 `AntiNoclipServer.server.lua` 與槍械串接範例 `WeaponHandlerExample.server.lua`。
* **StarterPlayerScripts（LocalScript，共 2 個）**：放入管理員介面 `AntiCheatDashboard.client.lua` 與客戶端剔除渲染 `VisibilityCuller.client.lua`。
* **說明文件（Markdown，共 5 份）**：包含 `INTEGRATION-GUIDE.md` 與 `AC-01` 至 `AC-03` 漏洞分析報告。

## 快速部署與安全原則

1. 依上述目錄將對應的模組、伺服器腳本與本地腳本匯入 Roblox Studio。
2. 於 `AntiCheatConfig` 填入管理員 UserId 白名單，並利用 Studio 多開測試調整門檻。
3. 角色施放合法位移技能或受擊退時，務必由伺服器腳本暫時開啟屬性豁免，避免觸發誤判。
