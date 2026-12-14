-- ffl/probe9b.lua - PlaceChest at true plot floor Y (fixed floor pick + no Player:GetPivot)
-- costs 1-3 inventory chests if it works.

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local LP = Players.LocalPlayer
local Remotes = RS:WaitForChild("Remotes")
local PlaceChest = Remotes:WaitForChild("PlaceChest")

local function log(...) print("[p9b]", ...) end

local ok, err = pcall(function()
	local plotName = LP:GetAttribute("Plot")
	local plot = workspace:WaitForChild("Plots"):FindFirstChild(plotName)
	if not plot then log("no plot", plotName) return end

	-- A: floor = lowest topY among flat parts, largest area within 0.5 of it
	local parts = {}
	local minTop = math.huge
	for _, d in ipairs(plot:GetDescendants()) do
		if d:IsA("BasePart") and d.Size.Y < 4 then
			local t = d.Position.Y + d.Size.Y / 2
			parts[#parts + 1] = { p = d, top = t, area = d.Size.X * d.Size.Z }
			if t < minTop then minTop = t end
		end
	end
	local floorPart, bestArea = nil, 0
	for _, c in ipairs(parts) do
		if c.top <= minTop + 0.5 and c.area > bestArea then
			bestArea, floorPart = c.area, c.p
		end
	end
	if not floorPart then log("no floor part") return end

	local floorY = floorPart.Position.Y + floorPart.Size.Y / 2
	local cx, cz = floorPart.Position.X, floorPart.Position.Z
	local half = floorPart.Size.X / 2 - 3
	log("floor", floorPart.Name, "Y", floorY, "center", cx, cz, "half", half, "minTop", minTop)

	-- B: existing placements as local (dz, mx), mx = -dx
	local placed = {}
	for entry in (LP:GetAttribute("PlacedChests") or ""):gmatch("[^,]+") do
		local f = {}
		for x in entry:gmatch("[^;]+") do f[#f + 1] = x end
		if #f >= 4 then
			placed[#placed + 1] = { dz = tonumber(f[3]) or 0, mx = tonumber(f[4]) or 0 }
		end
	end

	local SPACING = 5.5
	local function freeAt(dz, mx)
		if math.abs(dz) > half or math.abs(mx) > half then return false end
		for _, c in ipairs(placed) do
			if math.sqrt((dz - c.dz) ^ 2 + (mx - c.mx) ^ 2) < SPACING then return false end
		end
		return true
	end

	local free = {}
	for dz = -half, half, 5.5 do
		for mx = -half, half, 5.5 do
			if freeAt(dz, mx) then free[#free + 1] = { dz = dz, mx = mx } end
		end
	end
	log("free points", #free)

	local owned = {}
	for e in (LP:GetAttribute("Chests") or ""):gmatch("[^,]+") do owned[#owned + 1] = e end
	log("owned", #owned, "first", owned[1], "second", owned[2])
	if #owned < 1 or #free < 1 then log("nothing to do") return end

	local function children() return #plot.PlacedChests:GetChildren() end
	local function invCount()
		local n = 0
		for _ in (LP:GetAttribute("Chests") or ""):gmatch("[^,]+") do n += 1 end
		return n
	end
	local function fire(vec, str) PlaceChest:FireServer(vec, str) end
	local function report(tag, c0, i0)
		task.wait(2.5)
		local c1, i1 = children(), invCount()
		log(tag, "children", c0, "->", c1, "inv", i0, "->", i1, "placed", c1 > c0)
		return c1
	end

	local cpos = "none"
	if LP.Character then
		local okp, p = pcall(function() return LP.Character:GetPivot().Position end)
		if okp then cpos = tostring(p) end
	end
	log("char", cpos, "not moving you")

	local o0 = #owned

	-- C: legal point, correct Y, character untouched
	local c0 = children()
	local t1 = free[1]
	local v1 = Vector3.new(cx - t1.mx, floorY, cz + t1.dz)
	log("C", "world", v1, "dz", t1.dz, "mx", t1.mx, "str", owned[1])
	fire(v1, owned[1])
	local c1 = report("C", c0, o0)
	local okC = c1 > c0
	log("C ok", okC)

	-- D: race, same string twice. only if C landed.
	if okC and #owned >= 2 and free[2] then
		local t2 = free[2]
		local v2 = Vector3.new(cx - t2.mx, floorY, cz + t2.dz)
		local before = children()
		log("D", "double-fire", v2, owned[2])
		fire(v2, owned[2])
		fire(v2, owned[2])
		report("D", before, o0)
	end

	-- E: formatting variant. only if C landed.
	if okC and #owned >= 3 and free[3] then
		local t3 = free[3]
		local v3 = Vector3.new(cx - t3.mx, floorY, cz + t3.dz)
		local variant = owned[3]
		if not variant:find(".", 1, true) then variant = variant .. ".0" end
		log("E", "variant", variant, "base", owned[3], "at", v3)
		fire(v3, variant)
		report("E", children(), o0)
	end

	log("=== state ===")
	log("children", children())
	log("Chests", LP:GetAttribute("Chests"))
	log("PlacedChests", LP:GetAttribute("PlacedChests"))
	log("Money", LP:GetAttribute("Money"))
end)

if not ok then
	log("ERROR", err)
end
log("done")
