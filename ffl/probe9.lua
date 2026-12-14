-- ffl/probe9.lua - PlaceChest at true plot floor Y, world coords, from a distance
-- costs 1-3 inventory chests if it works. everything logged.

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local LP = Players.LocalPlayer
local Remotes = RS:WaitForChild("Remotes")
local PlaceChest = Remotes:WaitForChild("PlaceChest")

local function log(...) print("[p9]", ...) end

local plotName = LP:GetAttribute("Plot")
local plot = workspace:WaitForChild("Plots"):FindFirstChild(plotName)
if not plot then log("no plot", plotName) return end

-- A: base floor = biggest flat part, low Y
local floorPart, bestArea = nil, 0
for _, d in ipairs(plot:GetDescendants()) do
	if d:IsA("BasePart") and d.Size.Y < 4 then
		local a = d.Size.X * d.Size.Z
		if a > bestArea then bestArea, floorPart = a, d end
	end
end
if not floorPart then log("no floor part") return end

local floorY = floorPart.Position.Y + floorPart.Size.Y / 2
local cx, cz = floorPart.Position.X, floorPart.Position.Z
local half = floorPart.Size.X / 2 - 3
log("floor", floorPart.Name, "Y", floorY, "center", cx, cz, "half", half)

-- B: existing placements as local (dz, mx) where mx = -dx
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

-- collect free local points, world = (cx - mx, floorY, cz + dz)
local free = {}
for dz = -half, half, 5.5 do
	for mx = -half, half, 5.5 do
		if freeAt(dz, mx) then free[#free + 1] = { dz = dz, mx = mx } end
	end
end
log("free points", #free)

-- owned inventory
local owned = {}
for e in (LP:GetAttribute("Chests") or ""):gmatch("[^,]+") do owned[#owned + 1] = e end
log("owned", #owned, "first", owned[1], "second", owned[2])
if #owned < 1 or #free < 1 then log("nothing to do") return end

local function children() return #plot.PlacedChests:GetChildren() end
local function snapshot()
	return children(), #owned, LP:GetAttribute("PlacedChests") or ""
end

local function fire(vec, str)
	PlaceChest:FireServer(vec, str)
end

local function report(tag, c0, o0)
	task.wait(2.5)
	local now = {}
	for e in (LP:GetAttribute("Chests") or ""):gmatch("[^,]+") do now[#now + 1] = e end
	local c1 = children()
	local inv = (LP:GetAttribute("PlacedChests") or "")
	local ownedLeft = 0
	for _ in now do ownedLeft += 1 end
	log(tag, "children", c0, "->", c1, "inv", o0, "->", ownedLeft,
		"placed", c1 > c0, "attrLen", #inv)
	return c1
end

log("char", LP.Character and "present" or "none", LP:GetPivot().Position)

local o0 = #owned

-- C: legal point, correct Y, character not moved
local c0 = children()
local target = free[1]
local v = Vector3.new(cx - target.mx, floorY, cz + target.dz)
log("C", "world", v, "local dz", target.dz, "mx", target.mx, "str", owned[1])
fire(v, owned[1])
local c1 = report("C", c0, o0)
local okC = c1 > c0
log("C ok", okC)

-- D: race - same owned string twice, back to back. only if C worked.
if okC and #owned >= 2 and free[2] then
	local t2 = free[2]
	local v2 = Vector3.new(cx - t2.mx, floorY, cz + t2.dz)
	local before = children()
	log("D", "double-fire", v2, owned[2])
	fire(v2, owned[2])
	fire(v2, owned[2])
	report("D", before, o0)
end

-- E: formatting variant on an owned entry. only if C worked.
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
log("done")
