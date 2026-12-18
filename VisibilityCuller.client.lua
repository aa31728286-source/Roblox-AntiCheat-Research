--!strict
-- Client-side visual visibility handler.
-- IMPORTANT: This is a presentation feature only. It does not prevent replicated
-- character data from being inspected by a modified client.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local localPlayer = Players.LocalPlayer
local remotes = ReplicatedStorage:WaitForChild("AntiCheatRemotes")
local visibilityRemote = remotes:WaitForChild("VisibilityUpdate") :: RemoteEvent

local hiddenUserIds: {[number]: boolean} = {}
local originalModifiers: {[BasePart]: number} = {}
local characterConnections: {[number]: RBXScriptConnection} = {}

local function setCharacterHidden(character: Model, hidden: boolean)
	for _, descendant in ipairs(character:GetDescendants()) do
		if descendant:IsA("BasePart") then
			if hidden then
				if originalModifiers[descendant] == nil then
					originalModifiers[descendant] = descendant.LocalTransparencyModifier
				end
				descendant.LocalTransparencyModifier = 1
			else
				local original = originalModifiers[descendant]
				if original ~= nil then
					descendant.LocalTransparencyModifier = original
					originalModifiers[descendant] = nil
				end
			end
		end
	end
end

local function watchPlayer(target: Player)
	local oldConnection = characterConnections[target.UserId]
	if oldConnection then
		oldConnection:Disconnect()
		characterConnections[target.UserId] = nil
	end

	characterConnections[target.UserId] = target.CharacterAdded:Connect(function(character)
		if hiddenUserIds[target.UserId] then
			task.defer(setCharacterHidden, character, true)
		end
	end)

	if target.Character and hiddenUserIds[target.UserId] then
		setCharacterHidden(target.Character, true)
	end
end

visibilityRemote.OnClientEvent:Connect(function(userId: number, isVisible: boolean)
	if typeof(userId) ~= "number" or userId % 1 ~= 0 or typeof(isVisible) ~= "boolean" then
		return
	end

	local target = Players:GetPlayerByUserId(userId)
	if not target or target == localPlayer then
		return
	end

	hiddenUserIds[userId] = not isVisible
	if target.Character then
		setCharacterHidden(target.Character, not isVisible)
	end
end)

Players.PlayerAdded:Connect(watchPlayer)
for _, target in ipairs(Players:GetPlayers()) do
	if target ~= localPlayer then
		watchPlayer(target)
	end
end

Players.PlayerRemoving:Connect(function(target)
	hiddenUserIds[target.UserId] = nil
	local connection = characterConnections[target.UserId]
	if connection then
		connection:Disconnect()
		characterConnections[target.UserId] = nil
	end
	for part in pairs(originalModifiers) do
		if not part.Parent then
			originalModifiers[part] = nil
		end
	end
end)

print("[AntiCheat] Client visibility presentation handler started.")
