-- ffl/probe9c.lua - PlaceChest with plot frame derived from chest pivots + attr entries
-- proven constants: Y = 1.84 (plot surface). teleports you onto the target. 1 chest.

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local LP = Players.LocalPlayer
local Remotes = RS:WaitForChild("Remotes")
local PlaceChest = Remotes:WaitForChild("PlaceChest")

local function log(...) print("[p9c]", ...) end

local ok, err = pcall(function()
	local plotName = LP:GetAttribute("Plot")
	local plot = workspace:WaitForChild("Plots"):FindFirstChild(plotName)
	if not plot then log("no plot", plotName) return end
	local PC = plot:FindFirstChild("PlacedChests")
	if not PC then log("no PlacedChests") return end

	-- A: parse attribute -> list of {tier, mult, dz, mx}
	local entries = {}
	for e in (LP:GetAttribute("PlacedChests") or ""):gmatch("[^,]+") do
		local f = {}
		for x in e:gmatch("[^;]+") do f[#f + 1] = x end
		if #f >= 4 then
			local tier, mult = f[1]:match("^(%d+):([%d%.]+)$")
			entries[#entries + 1] = {
				key = f[1],
				tier = tonumber(tier) or 0,
				mult = tonumber(mult) or 0,
				dz = tonumber(f[3]) or 0,
				mx = tonumber(f[4]) or 0,
			}
		end
	end
	log("attr entries", #entries)

	-- B: derive plot centre from chest models matched by ChestTier attribute or name
	local function chestKey(m)
		local a = m:GetAttribute("ChestTier")
		if type(a) == "string" then return a end
		local t, mu = m.Name:match("(%d+):([%d%.]+)")
		if t then return t .. ":" .. mu end
		return nil
	end

	local cxs, czs = {}, {}
	local used = {}
	for _, m in ipairs(PC:GetChildren()) do
		local k = chestKey(m)
		if k then
			for _, en in ipairs(entries) do
				if not used[en.key] and en.key == k then
					used[en.key] = true
					cxs[#cxs + 1] = m:GetPivot().Position.X + en.mx
					czs[#czs + 1] = m:GetPivot().Position.Z - en.dz
					break
				end
			end
		end
	end

	local function median(t)
		if #t == 0 then return nil end
		table.sort(t)
		return t[math.ceil(#t / 2)]
	end

	local cx, cz = median(cxs), median(czs)
	log("centre samples", #cxs)
	if not cx then
		cx, cz = 30.76, 13.58
		log("FALLBACK centre", cx, cz)
	else
		log("centre", cx, cz, "spreadX", cxs[1] - cxs[#cxs], "spreadZ", czs[1] - czs[#czs])
	end

	local PLOT_Y = 1.84
	local HALF = 16.5
	local SPACING = 5.5

	-- C: free point in plot frame
	local function freeAt(dz, mx)
		if math.abs(dz) > HALF or math.abs(mx) > HALF then return false end
		for _, en in ipairs(entries) do
			if math.sqrt((dz - en.dz) ^ 2 + (mx - en.mx) ^ 2) < SPACING then return false, en.key end
		end
		return true
	end

	local pick, nearest, nearestD
	for dz = -HALF, HALF, 5.5 do
		for mx = -HALF, HALF, 5.5 do
			local free = freeAt(dz, mx)
			if free and not pick then
				local nd = math.huge
				for _, en in ipairs(entries) do
					local d = math.sqrt((dz - en.dz) ^ 2 + (mx - en.mx) ^ 2)
					if d < nd then nd, nearest = d, en.key end
				end
				nearestD = nd
				pick = { dz = dz, mx = mx }
			end
		end
	end
	if not pick then log("no free point") return end

	local wx, wz = cx - pick.mx, cz + pick.dz
	log("point", "dz", pick.dz, "mx", pick.mx, "world", wx, PLOT_Y, wz,
		"nearest", nearest, "dist", nearestD, "free", nearestD >= SPACING)
	if nearestD < SPACING then log("ABORT: point illegal, not firing") return end

	-- D: stand on it
	local char = LP.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if hrp then
		char:PivotTo(CFrame.new(Vector3.new(wx, PLOT_Y + 3, wz)))
		log("teleported to", wx, PLOT_Y + 3, wz)
		task.wait(1.5)
		log("char now", tostring(char:GetPivot().Position))
	else
		log("no HRP, firing from wherever")
	end

	-- E: fire
	local function count()
		local n = 0
		for _ in (LP:GetAttribute("Chests") or ""):gmatch("[^,]+") do n += 1 end
		return n
	end
	local c0, i0 = #PC:GetChildren(), count()
	local owned = {}
	for e in (LP:GetAttribute("Chests") or ""):gmatch("[^,]+") do owned[#owned + 1] = e end
	if #owned < 1 then log("no chests") return end

	log("fire", "5:2" == owned[1] and owned[1] or owned[1], "at", wx, PLOT_Y, wz)
	PlaceChest:FireServer(Vector3.new(wx, PLOT_Y, wz), owned[1])
	task.wait(3)

	local c1, i1 = #PC:GetChildren(), count()
	log("result", "children", c0, "->", c1, "inv", i0, "->", i1, "placed", c1 > c0)

	-- F: if it worked, dump the new entry so the frame is confirmed
	if c1 > c0 then
		log("WORKS")
		log("PlacedChests", LP:GetAttribute("PlacedChests"))
		log("expected attr", string.format("%s;%d;%.1f;%.1f", owned[1], os.time(), pick.dz, pick.mx))
	else
		log("rejected - PlaceChest closed")
	end
end)

if not ok then log("ERROR", err) end
log("done")
