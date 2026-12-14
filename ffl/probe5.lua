-- ffl/probe5.lua - authority test: PlaceChest forgery + PadClick flood | FIGHT FOR LOOT!
-- MUTATES SAVE. Stand on your own plot before running.
-- loadstring(game:HttpGet("https://raw.githubusercontent.com/TheScripter101/roblox-scripts/main/ffl/probe5.lua"))()

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local WS = game:GetService("Workspace")
local LP = Players.LocalPlayer

local function say(...)
	local parts = {}
	for i = 1, select("#", ...) do
		parts[i] = tostring(select(i, ...))
	end
	print("[p5] " .. table.concat(parts, " "))
end

local R = RS:FindFirstChild("Remotes")
if not R then
	say("Remotes missing - wrong game?")
	return
end
if not R:FindFirstChild("PlaceChest") then
	say("PlaceChest remote missing")
	return
end

local function snap()
	return {
		Chests = LP:GetAttribute("Chests"),
		PlacedChests = LP:GetAttribute("PlacedChests"),
		Money = LP:GetAttribute("Money"),
		Power = LP:GetAttribute("Power"),
		XP = LP:GetAttribute("XP"),
		TotalXP = LP:GetAttribute("TotalXP"),
		Training = LP:GetAttribute("Training"),
		Level = LP:GetAttribute("Level"),
	}
end

local function show(tag)
	local s = snap()
	say(string.format(
		"%s | Chests=%s Placed=%s Money=%s Power=%s XP=%s TotalXP=%s Training=%s Lvl=%s",
		tag,
		tostring(s.Chests), tostring(s.PlacedChests), tostring(s.Money),
		tostring(s.Power), tostring(s.XP), tostring(s.TotalXP),
		tostring(s.Training), tostring(s.Level)
	))
end

-- ══ 0: baseline ══
say("=== 0: baseline ===")
show("now")

-- ══ 1: ChestData tier map ══
say("=== 1: ChestData tier map ===")
local mods = RS:FindFirstChild("Modules")
local CD = mods and mods:FindFirstChild("ChestData")
local chest
if CD then
	local ok, m = pcall(require, CD)
	if ok and type(m) == "table" then
		chest = m
		local keys = {}
		for k, v in pairs(m) do
			keys[#keys + 1] = tostring(k) .. ":" .. type(v)
		end
		table.sort(keys)
		say("keys: " .. table.concat(keys, ", "))
	else
		say("ChestData require failed: " .. tostring(m))
	end
else
	say("ChestData missing")
end

if chest then
	for id = 1, 14 do
		local row = {}
		for _, fn in ipairs({ "GetName", "GetRarity", "Exists", "IsTicket", "IsAuraRoll" }) do
			if type(chest[fn]) == "function" then
				local ok, v = pcall(chest[fn], id)
				row[#row + 1] = fn .. "=" .. (ok and tostring(v) or "err")
			end
		end
		if type(chest.GetTiers) == "function" then
			local ok, t = pcall(chest.GetTiers, id)
			if ok and type(t) == "table" then
				local parts = {}
				for _, v in ipairs(t) do
					parts[#parts + 1] = tostring(v)
				end
				row[#row + 1] = "tiers={" .. table.concat(parts, ",") .. "}"
			end
		end
		say(string.format("tier %2d | %s", id, table.concat(row, " ")))
	end
end

-- ══ 2: locate own plot ══
say("=== 2: plot ===")
local plotAttr = LP:GetAttribute("Plot")
say("Plot attr = " .. tostring(plotAttr) .. " type=" .. type(plotAttr))

local function find_own_plot()
	local plots = WS:FindFirstChild("Plots")
	if not plots then
		return nil
	end
	local name = plotAttr
	if type(name) == "number" then
		name = "Plot" .. name
	end
	if type(name) == "string" then
		local p = plots:FindFirstChild(name)
		if p then
			return p
		end
	end
	for _, p in ipairs(plots:GetChildren()) do
		local pc = p:FindFirstChild("PlacedChests")
		if pc then
			for _, c in ipairs(pc:GetChildren()) do
				if c:GetAttribute("Owner") == LP.UserId then
					return p
				end
			end
		end
	end
	return nil
end

local plot = find_own_plot()
if not plot then
	say("own plot not found - aborting placement tests")
else
	say("plot = " .. plot:GetFullName())
end

local pc = plot and plot:FindFirstChild("PlacedChests")

local function existing_points()
	local pts = {}
	if not pc then
		return pts
	end
	for _, c in ipairs(pc:GetChildren()) do
		local ok, p = pcall(function()
			return c:GetPivot().Position
		end)
		if ok and typeof(p) == "Vector3" then
			pts[#pts + 1] = p
		end
	end
	return pts
end

local OFFSETS = {
	Vector3.new(6.5, 0, 0),
	Vector3.new(0, 0, 6.5),
	Vector3.new(-6.5, 0, 0),
	Vector3.new(0, 0, -6.5),
	Vector3.new(4.6, 0, 4.6),
	Vector3.new(-4.6, 0, 4.6),
	Vector3.new(4.6, 0, -4.6),
	Vector3.new(-4.6, 0, -4.6),
	Vector3.new(9.1, 0, 0),
	Vector3.new(0, 0, 9.1),
}

local function free_spot()
	if not (plot and pc) then
		return nil
	end
	local pts = existing_points()
	local base
	if #pts > 0 then
		base = pts[1]
	else
		local ok, p = pcall(function()
			return plot:GetPivot().Position
		end)
		if not ok then
			return nil
		end
		base = p + Vector3.new(0, 1.85, 0)
	end
	for _, off in ipairs(OFFSETS) do
		local cand = base + off
		local clear = true
		for _, p in ipairs(pts) do
			local a = Vector3.new(cand.X, 0, cand.Z)
			local b = Vector3.new(p.X, 0, p.Z)
			if (a - b).Magnitude < 3.2 then
				clear = false
				break
			end
		end
		if clear then
			return cand
		end
	end
	return base + OFFSETS[1]
end

local function pc_snapshot()
	local out = {}
	if not pc then
		return "no pc"
	end
	for _, c in ipairs(pc:GetChildren()) do
		out[#out + 1] = string.format("%s{%s}", c.Name, tostring(c:GetAttribute("ChestTier")))
	end
	return string.format("n=%d [%s]", #out, table.concat(out, " "))
end

local function try_place(tag, tier_string)
	if not (plot and pc) then
		say(tag .. ": skipped, no plot")
		return false
	end
	local pos = free_spot()
	if not pos then
		say(tag .. ": no free spot")
		return false
	end
	local before = #pc:GetChildren()
	say(string.format("%s: firing PlaceChest(%s, %q)", tag, tostring(pos), tier_string))
	local ok, err = pcall(function()
		R.PlaceChest:FireServer(pos, tier_string)
	end)
	say(string.format("%s: fire ok=%s err=%s", tag, tostring(ok), tostring(err)))
	task.wait(2.4)
	local after = #pc:GetChildren()
	say(string.format("%s: children %d -> %d", tag, before, after))
	local hit
	for _, c in ipairs(pc:GetChildren()) do
		if tostring(c:GetAttribute("ChestTier")) == tier_string then
			hit = c.Name
		end
	end
	say(string.format("%s: chest with ChestTier==%q -> %s", tag, tier_string, tostring(hit)))
	say(tag .. ": plot now " .. pc_snapshot())
	show(tag .. " attrs")
	return hit ~= nil
end

-- ══ 3: control placement (legal tier) ══
say("=== 3: control - legal tier 1:1.1 ===")
local control_ok = try_place("A control", "1:1.1")

-- ══ 4: inflated multiplier ══
say("=== 4: inflated multiplier 1:9.9 ===")
if control_ok then
	try_place("B inflated", "1:9.9")
else
	say("B inflated: skipped, control failed")
end

-- ══ 5: bogus tier id ══
say("=== 5: bogus tier 99:9.9 ===")
try_place("C bogus", "99:9.9")

-- ══ 6: PadClick flood ══
say("=== 6: PadClick flood ===")
local TD = mods and mods:FindFirstChild("TrainingData")
if TD then
	local ok, m = pcall(require, TD)
	if ok and type(m) == "table" then
		local pc2 = m.PadClick
		if type(pc2) == "table" then
			say(string.format(
				"PadClick cfg: MinGap=%s MaxGap=%s MinMult=%s MaxMult=%s Latency=%s Window=%s",
				tostring(pc2.MinGap), tostring(pc2.MaxGap),
				tostring(pc2.MinMultiplier), tostring(pc2.MaxMultiplier),
				tostring(pc2.Latency), tostring(pc2.Window)
			))
		end
		say("XPPerSwing=" .. tostring(m.XPPerSwing) .. " XPMultiplier=" .. tostring(m.XPMultiplier))
	end
end

local padRemote = R:FindFirstChild("PadClick")
if not padRemote then
	say("PadClick remote missing")
else
	local padIndex = LP:GetAttribute("TrainingPad")
	say("TrainingPad attr = " .. tostring(padIndex))
	local b = snap()
	say("flooding PadClick(2) x10 at 0.05s - watch for kick")
	local sent, failed = 0, 0
	for i = 1, 10 do
		local ok = pcall(function()
			padRemote:FireServer(2)
		end)
		if ok then
			sent = sent + 1
		else
			failed = failed + 1
		end
		task.wait(0.05)
	end
	say(string.format("sent=%d failed=%d", sent, failed))
	task.wait(3.0)
	local a = snap()

	local function d(key)
		local x, y = tonumber(b[key]), tonumber(a[key])
		if x and y then
			return string.format("%s %s->%s (delta %s)", key, tostring(x), tostring(y), tostring(y - x))
		end
		return string.format("%s %s->%s", key, tostring(b[key]), tostring(a[key]))
	end

	say(d("XP"))
	say(d("TotalXP"))
	say(d("Training"))
	say(d("Power"))
	say(d("Money"))
	say(d("Level"))
end

-- ══ 7: final ══
say("=== 7: final ===")
show("final")
say("done - paste everything")
