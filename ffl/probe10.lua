-- ffl/probe10.lua - does PlaceChest validate the string, or only the tier?
-- order: unowned (free if rejected) -> inflated mult -> top tier -> race duplicate

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local LP = Players.LocalPlayer
local Remotes = RS:WaitForChild("Remotes")
local PlaceChest = Remotes:WaitForChild("PlaceChest")

local function log(...) print("[p10]", ...) end

local ok, err = pcall(function()
	local plotName = LP:GetAttribute("Plot")
	local plot = workspace:WaitForChild("Plots"):FindFirstChild(plotName)
	local PC = plot:FindFirstChild("PlacedChests")

	-- ---- frame: derived from chest pivots + attr (proven in p9c) ----
	local function parseAttr()
		local out = {}
		for e in (LP:GetAttribute("PlacedChests") or ""):gmatch("[^,]+") do
			local f = {}
			for x in e:gmatch("[^;]+") do f[#f + 1] = x end
			if #f >= 4 then
				local t, mu = f[1]:match("^(%d+):([%d%.]+)$")
				out[#out + 1] = { key = f[1], tier = tonumber(t) or 0, mult = tonumber(mu) or 0,
					dz = tonumber(f[3]) or 0, mx = tonumber(f[4]) or 0 }
			end
		end
		return out
	end

	local function centre()
		local cxs, czs, used = {}, {}, {}
		for _, m in ipairs(PC:GetChildren()) do
			local a = m:GetAttribute("ChestTier")
			local k = type(a) == "string" and a or nil
			if k then
				for _, en in ipairs(parseAttr()) do
					if not used[en.key] and en.key == k then
						used[en.key] = true
						local p = m:GetPivot().Position
						cxs[#cxs + 1] = p.X + en.mx
						czs[#czs + 1] = p.Z - en.dz
						break
					end
				end
			end
		end
		local function med(t) table.sort(t) return t[math.ceil(#t / 2)] end
		if #cxs < 2 then return 30.7575, 13.5791 end
		return med(cxs), med(czs)
	end

	local CX, CZ = centre()
	local PLOT_Y, HALF, SPACING = 1.84, 16.5, 5.5
	log("centre", CX, CZ)

	local function freePoint()
		local ents = parseAttr()
		for dz = -HALF, HALF, 5.5 do
			for mx = -HALF, HALF, 5.5 do
				local bad = false
				for _, en in ipairs(ents) do
					if math.sqrt((dz - en.dz) ^ 2 + (mx - en.mx) ^ 2) < SPACING then bad = true break end
				end
				if not bad then return { dz = dz, mx = mx, ents = ents } end
			end
		end
	end

	local function inventory()
		local t = {}
		for e in (LP:GetAttribute("Chests") or ""):gmatch("[^,]+") do t[#t + 1] = e end
		return t
	end

	local function state()
		return #PC:GetChildren(), #inventory(), LP:GetAttribute("PlacedChests") or "", LP:GetAttribute("IncomeRate")
	end

	local function place(label, str, count, yOverride)
		local p = freePoint()
		if not p then log(label, "no free point") return false end
		local wx, wz = CX - p.mx, CZ + p.dz
		local y = yOverride or PLOT_Y
		local c0, i0, a0, inc0 = state()
		log(label, "str", str, "at", string.format("%.2f %.2f %.2f", wx, y, wz), "invBefore", i0, "incomeBefore", inc0)
		for _ = 1, (count or 1) do
			PlaceChest:FireServer(Vector3.new(wx, y, wz), str)
		end
		task.wait(3)
		local c1, i1, a1, inc1 = state()
		local added = c1 - c0
		log(label, "children", c0, "->", c1, "inv", i0, "->", i1, "added", added, "income", inc0, "->", inc1)
		if added > 0 then
			local new = {}
			for e in a1:gmatch("[^,]+") do
				local seen = false
				for f in a0:gmatch("[^,]+") do if f == e then seen = true break end end
				if not seen then new[#new + 1] = e end
			end
			log(label, "STORED", table.concat(new, " | "))
		end
		return added > 0, i0 - i1
	end

	local inv0 = inventory()
	log("inv", #inv0, table.concat(inv0, ","))
	if #inv0 < 3 then log("need 3 chests") return end

	-- 1: top chest we do not own. free if rejected.
	place("T1 unowned", "9:7")

	-- 2: same tier as owned[1], multiplier inflated to max
	local t, mu = inv0[1]:match("^(%d+):([%d%.]+)$")
	local inflated = (t or "5") .. ":7"
	place("T2 inflated", inflated)

	-- 3: does the server trust Y? legal string, 6 studs above floor
	local inv3 = inventory()
	if #inv3 >= 1 then
		place("T3 ytest", inv3[#inv3], 1, PLOT_Y + 6)
	end

	-- 4: race on whatever we still own
	local inv = inventory()
	if #inv >= 1 then
		place("T4 race", inv[1], 2)
	end

	log("=== final ===")
	local c, i, a, inc = state()
	log("children", c, "inv", i, "income", inc)
	log("Chests", LP:GetAttribute("Chests"))
	log("PlacedChests", a)
	log("Money", LP:GetAttribute("Money"))
end)

if not ok then log("ERROR", err) end
log("done")
