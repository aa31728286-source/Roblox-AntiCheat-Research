# Roblox 戰術射擊防作弊研究專案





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
