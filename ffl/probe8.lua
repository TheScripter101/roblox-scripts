-- ffl/probe8.lua - CanPlace oracle + floor Y + proximity placement + real call capture | FIGHT FOR LOOT!
-- MUTATES SAVE: teleports your character, may place up to 3 chests on your own plot (9 placed / 18 cap).
-- NEEDS YOU: click "place chest" once by hand during the 25s window in section D.
-- loadstring(game:HttpGet("https://raw.githubusercontent.com/TheScripter101/roblox-scripts/main/ffl/probe8.lua"))()

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local WS = game:GetService("Workspace")
local LP = Players.LocalPlayer
local mods = RS:FindFirstChild("Modules")

local function say(...)
	local t = {}
	for i = 1, select("#", ...) do
		t[i] = tostring(select(i, ...))
	end
	print("[p8] " .. table.concat(t, " "))
end

local function req(name)
	local m = mods and mods:FindFirstChild(name)
	if not m then
		return nil
	end
	local ok, v = pcall(require, m)
	if ok and type(v) == "table" then
		return v
	end
	return nil
end

local function v3(p)
	return string.format("%.2f,%.2f,%.2f", p.X, p.Y, p.Z)
end

local R = RS:FindFirstChild("Remotes")
local CD = req("ChestData")
if not R or not CD then
	say("remotes or ChestData missing - wrong game?")
	return
end

-- ══ A: plot, floor, existing chests ══
say("=== A: plot geometry ===")

local chestsRaw = tostring(LP:GetAttribute("Chests") or "")
local entry
local invCount = 0
for e in chestsRaw:gmatch("[^,]+") do
	invCount = invCount + 1
	if not entry and e:match("^%d+:[%d%.]+$") then
		entry = e
	end
end
say("Chests  = " .. chestsRaw)
say("inv=" .. invCount .. " entry=" .. tostring(entry))
say("PlaceSpacing=" .. tostring(CD.PlaceSpacing) .. " PlaceEdge=" .. tostring(CD.PlaceEdge)
	.. " Size=" .. tostring(CD.Size) .. " PadClearance=" .. tostring(CD.PadClearance))

local plotName = LP:GetAttribute("Plot")
if type(plotName) == "number" then
	plotName = "Plot" .. plotName
end
local plots = WS:FindFirstChild("Plots")
local plot = plots and type(plotName) == "string" and plots:FindFirstChild(plotName) or nil
if not plot then
	say("plot missing (attr=" .. tostring(plotName) .. ")")
	return
end
say("plot = " .. plot:GetFullName() .. " (" .. plot.ClassName .. ")")

-- largest horizontal parts = floor candidate
local parts = {}
for _, d in ipairs(plot:GetDescendants()) do
	if d:IsA("BasePart") then
		local area = d.Size.X * d.Size.Z
		parts[#parts + 1] = { part = d, area = area }
	end
end
table.sort(parts, function(a, b)
	return a.area > b.area
end)
for i = 1, math.min(#parts, 8) do
	local p = parts[i].part
	say(string.format("  part[%d] %s %s pos=%s size=%s topY=%.3f",
		i, p.Name, p.ClassName, v3(p.Position), v3(p.Size), p.Position.Y + p.Size.Y * 0.5))
end

local floor
local floorTop
if parts[1] then
	floor = parts[1].part
	floorTop = floor.Position.Y + floor.Size.Y * 0.5
end
say("floor = " .. tostring(floor and floor.Name) .. " floorTop = " .. tostring(floorTop))

local pc = plot:FindFirstChild("PlacedChests")
local chestPositions = {}
if pc then
	for _, c in ipairs(pc:GetChildren()) do
		local ok, p = pcall(function()
			return c:GetPivot().Position
		end)
		if ok and typeof(p) == "Vector3" then
			chestPositions[#chestPositions + 1] = p
			say(string.format("  chest %s %s pivot=%s", c.Name, c.ClassName, v3(p)))
		end
	end
end
say("placed children = " .. tostring(pc and #pc:GetChildren() or -1))
say("PlacedChests attr = " .. tostring(LP:GetAttribute("PlacedChests")))

local avgChestY
if #chestPositions > 0 then
	local s = 0
	for _, p in ipairs(chestPositions) do
		s = s + p.Y
	end
	avgChestY = s / #chestPositions
end

-- ══ B: CanPlace oracle, two list shapes ══
say("=== B: CanPlace oracle ===")

local step = tonumber(CD.PlaceSpacing) or 5.5
local center = floor and floor.Position or (chestPositions[1] or Vector3.new(0, 0, 0))
local grid = {}
local half = 2
local sub = step * 0.5
for ix = -half, half do
	for iz = -half, half do
		grid[#grid + 1] = Vector3.new(
			center.X + ix * sub,
			floorTop or center.Y,
			center.Z + iz * sub
		)
	end
end
say("grid " .. #grid .. " pts, halfspan " .. (half * sub) .. " around " .. v3(center))

local function tryShape(label, list)
	local nTrue, nFalse, nErr = 0, 0, 0
	local firstTrue, firstErr
	for _, p in ipairs(grid) do
		local ok, a = pcall(CD.CanPlace, plot, p, list)
		if not ok then
			nErr = nErr + 1
			firstErr = firstErr or tostring(a)
		elseif a then
			nTrue = nTrue + 1
			firstTrue = firstTrue or p
		else
			nFalse = nFalse + 1
		end
	end
	say(string.format("  %-14s true=%d false=%d err=%d firstTrue=%s",
		label, nTrue, nFalse, nErr, firstTrue and v3(firstTrue) or "-"))
	if firstErr then
		say("    err: " .. firstErr)
	end
	return firstTrue
end

local shapeVectors = {}
for _, p in ipairs(chestPositions) do
	shapeVectors[#shapeVectors + 1] = p
end

local okEmpty, trueEmpty = tryShape("{}", {})
local okVectors, trueVectors = tryShape("Vector3list", shapeVectors)
if not okVectors and pc then
	-- last resort: the models themselves
	local models = {}
	for _, c in ipairs(pc:GetChildren()) do
		models[#models + 1] = c
	end
	tryShape("Instancelist", models)
end

-- ══ C: place while standing on the spot ══
say("=== C: proximity placement ===")

local function childCount()
	return pc and #pc:GetChildren() or 0
end

local function freeAt(p)
	if not pc then
		return false
	end
	for _, c in ipairs(pc:GetChildren()) do
		local ok, q = pcall(function()
			return c:GetPivot().Position
		end)
		if ok and typeof(q) == "Vector3" then
			local flat = Vector3.new(p.X - q.X, 0, p.Z - q.Z).Magnitude
			if flat < step then
				return false
			end
		end
	end
	return true
end

local target = trueVectors
if not target or not freeAt(target) then
	target = nil
	for _, p in ipairs(grid) do
		if freeAt(p) then
			target = p
			break
		end
	end
end
say("target = " .. tostring(target and v3(target)) .. " freeAt=" .. tostring(target and freeAt(target)))

local function walkTo(p)
	local char = LP.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not hrp then
		return nil
	end
	hrp.CFrame = CFrame.new(p + Vector3.new(0, 3, 0))
	hrp.AssemblyLinearVelocity = Vector3.new(0, 0, 0)
	task.wait(1.3)
	return hrp.Position
end

local function attempt(tag, pos, tierString)
	local n0 = childCount()
	local inv0 = tostring(LP:GetAttribute("Chests") or "")
	say(string.format("%s: FireServer(%s, %q)", tag, v3(pos), tierString))
	local ok, err = pcall(function()
		R.PlaceChest:FireServer(pos, tierString)
	end)
	if not ok then
		say(tag .. " fire error: " .. tostring(err))
		return false
	end
	task.wait(2.5)
	local n1 = childCount()
	local inv1 = tostring(LP:GetAttribute("Chests") or "")
	local gained = n1 > n0
	say(string.format("%s: children %d->%d invlen %d->%d success=%s",
		tag, n0, n1, #inv0, #inv1, tostring(gained)))
	return gained
end

local placed = false
if target and entry then
	local charPos = walkTo(target)
	say("charPos = " .. tostring(charPos and v3(charPos)))

	local yCandidates = {}
	if avgChestY then
		yCandidates[#yCandidates + 1] = { label = "chestPivotY", y = avgChestY }
	end
	if floorTop then
		yCandidates[#yCandidates + 1] = { label = "floorTop+2.5", y = floorTop + 2.5 }
		yCandidates[#yCandidates + 1] = { label = "floorTop", y = floorTop }
	end
	for _, cand in ipairs(yCandidates) do
		local pos = Vector3.new(target.X, cand.y, target.Z)
		if attempt("C/" .. cand.label, pos, entry) then
			placed = true
			break
		end
	end
	if not placed then
		say("all Y candidates rejected at standing position")
	end
else
	say("no target/entry - skipped")
end

-- ══ D: capture the game's own PlaceChest call ══
say("=== D: capture ===")
local captured = {}
local oldNamecall
local hooked = pcall(function()
	oldNamecall = hookmetamethod(game, "__namecall", function(self, ...)
		local method = getnamecallmethod()
		if method == "FireServer" and typeof(self) == "Instance" and self.Name == "PlaceChest" then
			local n = select("#", ...)
			local parts = {}
			for i = 1, n do
				local v = select(i, ...)
				local t = typeof(v)
				if t == "Vector3" then
					parts[#parts + 1] = "V3(" .. v3(v) .. ")"
				elseif t == "Instance" then
					parts[#parts + 1] = v:GetFullName()
				elseif t == "string" then
					parts[#parts + 1] = string.format("%q", v)
				elseif t == "table" then
					parts[#parts + 1] = "table#" .. tostring(#v)
				else
					parts[#parts + 1] = tostring(v)
				end
			end
			captured[#captured + 1] = table.concat(parts, ", ")
		end
		return oldNamecall(self, ...)
	end)
end)

if hooked then
	say("HOOK UP - place one chest by hand in the next 25 seconds")
	for i = 25, 1, -1 do
		if i % 5 == 0 then
			say("  " .. i .. "s")
		end
		task.wait(1)
	end
	pcall(function()
		hookmetamethod(game, "__namecall", oldNamecall)
	end)
	say("hook removed")
else
	say("hook failed")
end
say("captured " .. #captured .. " call(s)")
for i, c in ipairs(captured) do
	say("  #" .. i .. ": " .. c)
end

-- ══ E: state ══
say("=== E: state ===")
say("placed=" .. tostring(placed) .. " children=" .. childCount())
say("PlacedChests = " .. tostring(LP:GetAttribute("PlacedChests")))
say("Chests       = " .. tostring(LP:GetAttribute("Chests")))
say("Money        = " .. tostring(LP:GetAttribute("Money")))
say("done - paste everything")
