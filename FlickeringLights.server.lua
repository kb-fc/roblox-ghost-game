--[[
	FlickeringLights  (Script → ServerScriptService)

	Lights flicker now and then on their own, and go crazy
	when the ghost gets close, so players get a warning.

	Workspace setup:
	  workspace.FlickerLights – Folder of Parts, each with a PointLight /
	                            SpotLight / SurfaceLight inside
]]

local lightsFolder = workspace:WaitForChild("FlickerLights")
local ghostRoot = workspace:WaitForChild("Ghost"):WaitForChild("HumanoidRootPart")

local NEAR_DISTANCE = 35      -- studs: ghost this close = heavy flicker
local AMBIENT_CHANCE = 0.03   -- chance per check of a random flicker

local function getPosition(light)
	local parent = light.Parent
	if parent:IsA("BasePart") then
		return parent.Position
	elseif parent:IsA("Attachment") then
		return parent.WorldPosition
	end
	return nil
end

local function runFlicker(light)
	local baseBrightness = light.Brightness
	local bulb = light.Parent:IsA("BasePart") and light.Parent or nil
	local baseMaterial = bulb and bulb.Material

	local function setOn(on)
		light.Enabled = on
		if bulb then
			-- Neon looks like a glowing bulb, SmoothPlastic looks switched off
			bulb.Material = on and baseMaterial or Enum.Material.SmoothPlastic
		end
	end

	while light.Parent do
		local pos = getPosition(light)
		local ghostNear = pos and (pos - ghostRoot.Position).Magnitude < NEAR_DISTANCE

		if ghostNear then
			setOn(math.random() > 0.5)
			light.Brightness = baseBrightness * (0.3 + math.random() * 0.7)
			task.wait(math.random(3, 12) / 100)
		else
			light.Brightness = baseBrightness
			setOn(true)
			if math.random() < AMBIENT_CHANCE then
				-- quick double flicker
				for _ = 1, 2 do
					setOn(false)
					task.wait(0.06)
					setOn(true)
					task.wait(0.08)
				end
			end
			task.wait(0.3)
		end
	end
end

for _, obj in lightsFolder:GetDescendants() do
	if obj:IsA("Light") then
		task.spawn(runFlicker, obj)
	end
end

-- Lights added later (e.g. new rooms) also flicker
lightsFolder.DescendantAdded:Connect(function(obj)
	if obj:IsA("Light") then
		task.spawn(runFlicker, obj)
	end
end)
