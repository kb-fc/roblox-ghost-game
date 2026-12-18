--[[
	GhostAI  (Script → ServerScriptService)

	The ghost has three states:
	  Patrol      – wanders between random waypoints
	  Investigate – heard a noise, goes to where it came from
	  Chase       – can see a player, runs straight at them

	Noise = how fast a player is moving. Crouching is silent,
	walking can be heard, sprinting can be heard from far away.

	Workspace setup:
	  workspace.Ghost            – Model with Humanoid + HumanoidRootPart
	                               (optional Sounds in the root: "Whisper", "Scream")
	  workspace.GhostWaypoints   – Folder of anchored, invisible Parts for patrol
]]

local Players = game:GetService("Players")
local PathfindingService = game:GetService("PathfindingService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ghost = workspace:WaitForChild("Ghost")
local humanoid = ghost:WaitForChild("Humanoid")
local root = ghost:WaitForChild("HumanoidRootPart")
local waypoints = workspace:WaitForChild("GhostWaypoints"):GetChildren()
assert(#waypoints > 0, "Put some Parts in workspace.GhostWaypoints for the ghost to patrol")

local CONFIG = {
	TickRate = 0.2,          -- seconds between AI updates
	PatrolSpeed = 8,
	InvestigateSpeed = 12,
	ChaseSpeed = 20,         -- a bit slower than sprinting, so players can escape (but sprinting is loud)

	SightRange = 50,         -- studs
	FieldOfView = 0.3,       -- dot product; 0.3 ≈ 145° cone in front of the ghost
	HearingRange = 60,       -- studs a normally walking player can be heard from
	SilentSpeed = 7,         -- moving slower than this (crouching) makes no noise
	NormalWalkSpeed = 12,    -- should match PlayerMovement's WALK speed
	MaxNoiseMultiplier = 1.8,

	CatchDistance = 4,
	JumpscareDelay = 0.6,    -- time between jumpscare and death
	CatchCooldown = 3,
	LoseInterestTime = 5,    -- seconds after losing sight before giving up the chase
	SearchPause = 2,         -- how long it lingers where it heard something
	RepathDistance = 8,      -- only recompute a path if the goal moved this far
}

-- Remote used to show the jumpscare on the caught player's screen
local jumpscareEvent = ReplicatedStorage:FindFirstChild("GhostJumpscare")
if not jumpscareEvent then
	jumpscareEvent = Instance.new("RemoteEvent")
	jumpscareEvent.Name = "GhostJumpscare"
	jumpscareEvent.Parent = ReplicatedStorage
end

-- Server controls the ghost's physics (stops it stuttering)
root:SetNetworkOwner(nil)

local whisper = root:FindFirstChild("Whisper")
local scream = root:FindFirstChild("Scream")
if whisper then
	whisper.Looped = true
	whisper:Play()
end

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
rayParams.FilterDescendantsInstances = { ghost }

------------------------------------------------------------------
-- Helpers
------------------------------------------------------------------

local function flatDistance(a, b)
	return Vector3.new(a.X - b.X, 0, a.Z - b.Z).Magnitude
end

-- Returns a player's root part and humanoid if they're alive
local function getAliveRoot(player)
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if hum and hrp and hum.Health > 0 then
		return hrp, hum
	end
	return nil
end

-- Can the ghost see this player? (in range, in front of it, nothing blocking)
local function canSee(hrp)
	local offset = hrp.Position - root.Position
	if offset.Magnitude > CONFIG.SightRange then
		return false
	end
	if root.CFrame.LookVector:Dot(offset.Unit) < CONFIG.FieldOfView then
		return false
	end
	local result = workspace:Raycast(root.Position, offset, rayParams)
	return result ~= nil and result.Instance:IsDescendantOf(hrp.Parent)
end

-- Finds the loudest player the ghost can hear, returns their position
local function getLoudestNoise()
	local bestPos, bestScore = nil, 0
	for _, player in Players:GetPlayers() do
		local hrp = getAliveRoot(player)
		if hrp then
			local v = hrp.AssemblyLinearVelocity
			local speed = Vector3.new(v.X, 0, v.Z).Magnitude
			if speed > CONFIG.SilentSpeed then
				local loudness = math.min(speed / CONFIG.NormalWalkSpeed, CONFIG.MaxNoiseMultiplier)
				local hearRange = CONFIG.HearingRange * loudness
				local score = hearRange - (hrp.Position - root.Position).Magnitude
				if score > bestScore then
					bestPos, bestScore = hrp.Position, score
				end
			end
		end
	end
	return bestPos
end

------------------------------------------------------------------
-- Pathfinding (non-blocking, so the ghost can change its mind mid-walk)
------------------------------------------------------------------

local path = PathfindingService:CreatePath({
	AgentRadius = 2,
	AgentHeight = 5,
	AgentCanJump = false,
})
local pathWaypoints, pathIndex, pathGoal = nil, 1, nil

local function clearPath()
	pathWaypoints, pathGoal = nil, nil
end

local function setGoal(goal)
	if pathWaypoints and pathGoal and (pathGoal - goal).Magnitude < CONFIG.RepathDistance then
		return -- current path is still good enough
	end
	local ok = pcall(path.ComputeAsync, path, root.Position, goal)
	if ok and path.Status == Enum.PathStatus.Success then
		pathWaypoints = path:GetWaypoints()
		pathIndex = 2
		pathGoal = goal
	else
		clearPath()
	end
end

-- Moves one step along the path. Returns true when finished (or no path).
local function followPath()
	if not pathWaypoints then
		return true
	end
	local wp = pathWaypoints[pathIndex]
	while wp and flatDistance(root.Position, wp.Position) < 3 do
		pathIndex += 1
		wp = pathWaypoints[pathIndex]
	end
	if not wp then
		clearPath()
		return true
	end
	humanoid:MoveTo(wp.Position)
	return false
end

------------------------------------------------------------------
-- State machine
------------------------------------------------------------------

local state = "Patrol"
local target = nil       -- player being chased
local lastKnownPos = nil
local lastSeen = 0

local SPEEDS = {
	Patrol = CONFIG.PatrolSpeed,
	Investigate = CONFIG.InvestigateSpeed,
	Chase = CONFIG.ChaseSpeed,
}

local function setState(newState)
	if state == newState then
		return
	end
	state = newState
	humanoid.WalkSpeed = SPEEDS[newState]
	clearPath()
	if newState == "Chase" and scream then
		scream:Play()
	end
end

local function catchPlayer(player, hum)
	humanoid:MoveTo(root.Position) -- stop moving
	jumpscareEvent:FireClient(player)
	task.wait(CONFIG.JumpscareDelay)
	if hum.Health > 0 then
		hum.Health = 0
	end
	task.wait(CONFIG.CatchCooldown)
	target = nil
	setState("Patrol")
end

humanoid.WalkSpeed = CONFIG.PatrolSpeed

while true do
	task.wait(CONFIG.TickRate)

	-- 1. Look for players
	local seenPlayer, seenRoot
	local closest = math.huge
	for _, player in Players:GetPlayers() do
		local hrp = getAliveRoot(player)
		if hrp and canSee(hrp) then
			local d = (hrp.Position - root.Position).Magnitude
			if d < closest then
				closest, seenPlayer, seenRoot = d, player, hrp
			end
		end
	end

	-- 2. Decide what to do
	if seenPlayer then
		target = seenPlayer
		lastKnownPos = seenRoot.Position
		lastSeen = os.clock()
		setState("Chase")
	elseif state ~= "Chase" then
		local heardPos = getLoudestNoise()
		if heardPos then
			lastKnownPos = heardPos
			setState("Investigate")
		end
	end

	-- 3. Act
	if state == "Chase" then
		local hrp, hum
		if target then
			hrp, hum = getAliveRoot(target)
		end

		if not hrp then
			setState("Patrol") -- target died or left
		elseif (hrp.Position - root.Position).Magnitude <= CONFIG.CatchDistance then
			catchPlayer(target, hum)
		elseif seenPlayer == target then
			clearPath()
			humanoid:MoveTo(hrp.Position) -- can see them, go straight at them
		elseif os.clock() - lastSeen > CONFIG.LoseInterestTime then
			setState("Investigate") -- lost them, search where they were last seen
		else
			setGoal(lastKnownPos)
			followPath()
		end

	elseif state == "Investigate" then
		setGoal(lastKnownPos)
		if followPath() then
			task.wait(CONFIG.SearchPause) -- linger, listening...
			setState("Patrol")
		end

	else -- Patrol
		if not pathWaypoints then
			setGoal(waypoints[math.random(#waypoints)].Position)
		end
		followPath()
	end
end
