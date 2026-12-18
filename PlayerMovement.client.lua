--[[
	PlayerMovement  (LocalScript → StarterPlayer > StarterCharacterScripts)

	Shift = sprint (fast but LOUD, the ghost hears you from far away)
	C     = toggle crouch (slow but SILENT)

	Keep WALK in sync with NormalWalkSpeed in GhostAI, and CROUCH
	below its SilentSpeed, or crouching won't be silent.
]]

local UserInputService = game:GetService("UserInputService")

local humanoid = script.Parent:WaitForChild("Humanoid")

local WALK = 12
local SPRINT = 22
local CROUCH = 6

local crouching = false
local sprinting = false

local function updateSpeed()
	if crouching then
		humanoid.WalkSpeed = CROUCH
	elseif sprinting then
		humanoid.WalkSpeed = SPRINT
	else
		humanoid.WalkSpeed = WALK
	end
end

UserInputService.InputBegan:Connect(function(input, gameProcessed)
	if gameProcessed then
		return -- typing in chat etc.
	end
	if input.KeyCode == Enum.KeyCode.LeftShift then
		sprinting = true
		crouching = false
	elseif input.KeyCode == Enum.KeyCode.C then
		crouching = not crouching
	end
	updateSpeed()
end)

UserInputService.InputEnded:Connect(function(input)
	if input.KeyCode == Enum.KeyCode.LeftShift then
		sprinting = false
		updateSpeed()
	end
end)

updateSpeed()
