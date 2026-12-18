--[[
	Jumpscare  (LocalScript → StarterPlayer > StarterPlayerScripts)

	Shows a full-screen shaking image and a scream when the ghost
	catches you. Upload your own image and sound in Roblox Studio
	and paste their asset IDs below.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local player = Players.LocalPlayer
local jumpscareEvent = ReplicatedStorage:WaitForChild("GhostJumpscare")

local JUMPSCARE_IMAGE = "rbxassetid://0" -- replace with your ghost face image ID
local JUMPSCARE_SOUND = "rbxassetid://0" -- replace with your scream sound ID

jumpscareEvent.OnClientEvent:Connect(function()
	local gui = Instance.new("ScreenGui")
	gui.Name = "Jumpscare"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 100

	local image = Instance.new("ImageLabel")
	image.Size = UDim2.fromScale(1.1, 1.1)
	image.AnchorPoint = Vector2.new(0.5, 0.5)
	image.Position = UDim2.fromScale(0.5, 0.5)
	image.BackgroundColor3 = Color3.new(0, 0, 0)
	image.Image = JUMPSCARE_IMAGE
	image.ScaleType = Enum.ScaleType.Crop
	image.Parent = gui

	local sound = Instance.new("Sound")
	sound.SoundId = JUMPSCARE_SOUND
	sound.Volume = 2
	sound.Parent = gui

	gui.Parent = player:WaitForChild("PlayerGui")
	sound:Play()

	-- Screen shake
	for _ = 1, 20 do
		image.Position = UDim2.new(0.5, math.random(-25, 25), 0.5, math.random(-25, 25))
		task.wait(0.03)
	end
	image.Position = UDim2.fromScale(0.5, 0.5)

	task.wait(0.8)
	TweenService:Create(image, TweenInfo.new(0.6), {
		ImageTransparency = 1,
		BackgroundTransparency = 1,
	}):Play()
	task.wait(0.7)
	gui:Destroy()
end)
