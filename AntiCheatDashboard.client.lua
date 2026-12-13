--!strict
-- Admin-only, read-only Anti-Cheat dashboard.
-- Place this LocalScript in StarterPlayer > StarterPlayerScripts.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local remoteFolder = ReplicatedStorage:WaitForChild("AntiCheatRemotes")
local snapshotRemote = remoteFolder:WaitForChild("GetViolationSnapshot") :: RemoteFunction

local ok, initialSnapshot = pcall(function()
    return snapshotRemote:InvokeServer()
end)

if not ok or typeof(initialSnapshot) ~= "table" then
    warn("[AntiCheat] Dashboard access denied or server is unavailable.")
    return
end

local screenGui = Instance.new("ScreenGui")
screenGui.Name = "AntiCheatDashboard"
screenGui.ResetOnSpawn = false
screenGui.Parent = playerGui

local main = Instance.new("Frame")
main.Name = "Main"
main.Size = UDim2.fromOffset(680, 460)
main.Position = UDim2.new(0.5, -340, 0.5, -230)
main.BackgroundColor3 = Color3.fromRGB(18, 20, 26)
main.BorderSizePixel = 0
main.Parent = screenGui

local corner = Instance.new("UICorner")
corner.CornerRadius = UDim.new(0, 10)
corner.Parent = main

local title = Instance.new("TextLabel")
title.Size = UDim2.new(1, -24, 0, 42)
title.Position = UDim2.fromOffset(12, 8)
title.BackgroundTransparency = 1
title.Text = "ANTI-CHEAT DASHBOARD"
title.TextColor3 = Color3.fromRGB(245, 245, 245)
title.Font = Enum.Font.GothamBold
title.TextSize = 20
title.TextXAlignment = Enum.TextXAlignment.Left
title.Parent = main

local status = Instance.new("TextLabel")
status.Size = UDim2.new(1, -150, 0, 26)
status.Position = UDim2.fromOffset(14, 50)
status.BackgroundTransparency = 1
status.Text = "Observation mode | No automatic punishment"
status.TextColor3 = Color3.fromRGB(160, 190, 170)
status.Font = Enum.Font.Gotham
status.TextSize = 12
status.TextXAlignment = Enum.TextXAlignment.Left
status.Parent = main

local refreshButton = Instance.new("TextButton")
refreshButton.Size = UDim2.fromOffset(112, 30)
refreshButton.Position = UDim2.new(1, -126, 0, 48)
refreshButton.BackgroundColor3 = Color3.fromRGB(150, 45, 52)
refreshButton.Text = "REFRESH"
refreshButton.TextColor3 = Color3.new(1, 1, 1)
refreshButton.Font = Enum.Font.GothamBold
refreshButton.TextSize = 12
refreshButton.Parent = main

local searchBox = Instance.new("TextBox")
searchBox.Name = "Search"
searchBox.Size = UDim2.new(1, -24, 0, 30)
searchBox.Position = UDim2.fromOffset(12, 84)
searchBox.BackgroundColor3 = Color3.fromRGB(34, 38, 47)
searchBox.BorderSizePixel = 0
searchBox.PlaceholderText = "Search by player name, UserId, or violation..."
searchBox.PlaceholderColor3 = Color3.fromRGB(145, 150, 160)
searchBox.Text = ""
searchBox.TextColor3 = Color3.fromRGB(240, 240, 245)
searchBox.Font = Enum.Font.Gotham
searchBox.TextSize = 12
searchBox.ClearTextOnFocus = false
searchBox.Parent = main

local searchCorner = Instance.new("UICorner")
searchCorner.CornerRadius = UDim.new(0, 6)
searchCorner.Parent = searchBox

local list = Instance.new("ScrollingFrame")
list.Name = "ViolationList"
list.Size = UDim2.new(1, -24, 1, -132)
list.Position = UDim2.fromOffset(12, 122)
list.BackgroundColor3 = Color3.fromRGB(27, 30, 38)
list.BorderSizePixel = 0
list.ScrollBarThickness = 6
list.CanvasSize = UDim2.fromOffset(0, 0)
list.Parent = main

local listCorner = Instance.new("UICorner")
listCorner.CornerRadius = UDim.new(0, 6)
listCorner.Parent = list

local layout = Instance.new("UIListLayout")
layout.Padding = UDim.new(0, 6)
layout.SortOrder = Enum.SortOrder.LayoutOrder
layout.Parent = list

local currentRecords = {}

local function clearRows()
    for _, child in ipairs(list:GetChildren()) do
        if child:IsA("TextLabel") then
            child:Destroy()
        end
    end
end

local function render()
    clearRows()

    local query = string.lower(searchBox.Text)
    local visibleCount = 0

    for _, record in ipairs(currentRecords) do
        local searchable = string.lower(table.concat({
            tostring(record.playerName),
            tostring(record.userId),
            tostring(record.reason),
            tostring(record.details),
        }, " "))

        if query == "" or string.find(searchable, query, 1, true) then
            visibleCount += 1
            local row = Instance.new("TextLabel")
            row.Name = "Violation_" .. tostring(visibleCount)
            row.Size = UDim2.new(1, -12, 0, 62)
            row.BackgroundColor3 = Color3.fromRGB(39, 43, 53)
            row.BorderSizePixel = 0
            row.TextColor3 = Color3.fromRGB(235, 235, 240)
            row.Font = Enum.Font.Gotham
            row.TextSize = 12
            row.TextWrapped = true
            row.TextXAlignment = Enum.TextXAlignment.Left
            row.TextYAlignment = Enum.TextYAlignment.Center

            local age = tonumber(record.ageSeconds) or 0
            row.Text = string.format(
                "  %s  |  UserId: %s  |  %.1fs ago\n  %s\n  %s",
                tostring(record.playerName),
                tostring(record.userId),
                age,
                tostring(record.reason),
                tostring(record.details)
            )
            row.Parent = list
        end
    end

    if visibleCount == 0 then
        local empty = Instance.new("TextLabel")
        empty.Size = UDim2.new(1, -12, 0, 42)
        empty.BackgroundTransparency = 1
        empty.Text = "No matching observations."
        empty.TextColor3 = Color3.fromRGB(185, 190, 200)
        empty.Font = Enum.Font.Gotham
        empty.TextSize = 13
        empty.Parent = list
    end

    task.wait()
    list.CanvasSize = UDim2.fromOffset(0, layout.AbsoluteContentSize.Y + 8)
    status.Text = string.format(
        "Observation mode | %d shown / %d total | No automatic punishment",
        visibleCount,
        #currentRecords
    )
end

local function refresh()
    refreshButton.Text = "LOADING..."
    refreshButton.Active = false

    local success, records = pcall(function()
        return snapshotRemote:InvokeServer()
    end)

    if success and typeof(records) == "table" then
        currentRecords = records
        render()
    else
        status.Text = "Unable to load records. Check server configuration."
    end

    refreshButton.Text = "REFRESH"
    refreshButton.Active = true
end

refreshButton.Activated:Connect(refresh)
searchBox:GetPropertyChangedSignal("Text"):Connect(render)

currentRecords = initialSnapshot
render()
