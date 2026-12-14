-- ffl/probe6.lua - capacity oracle + CanPlace schema + training pad map | FIGHT FOR LOOT!
-- Read-only except the PadClick burst in section F.
-- loadstring(game:HttpGet("https://raw.githubusercontent.com/TheScripter101/roblox-scripts/main/ffl/probe6.lua"))()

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
	print("[p6] " .. table.concat(t, " "))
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
	say("require " .. name .. " failed: " .. tostring(v))
	return nil
end

local function call1(f, ...)
	if type(f) ~= "function" then
		return "<none>"
	end
	local ok, v = pcall(f, ...)
	if not ok then
		return "ERR:" .. tostring(v)
	end
	if type(v) == "table" then
		return "table"
	end
	return tostring(v)
end

local R = RS:FindFirstChild("Remotes")
if not R then
	say("Remotes missing")
	return
end

-- ══ A: remote inventory ══
say("=== A: remotes ===")
local names = {}
for _, r in ipairs(R:GetChildren()) do
	local kind = r.ClassName == "RemoteFunction" and "F" or "E"
	names[#names + 1] = r.Name .. "(" .. kind .. ")"
end
table.sort(names)
say(#names .. " remotes: " .. table.concat(names, " "))

-- ══ B: ChestData ══
say("=== B: ChestData ===")
local CD = req("ChestData")
if CD then
	local keys = {}
	for k, v in pairs(CD) do
		keys[#keys + 1] = tostring(k) .. ":" .. type(v)
	end
	table.sort(keys)
	say("keys: " .. table.concat(keys, ", "))
	say("CanPlace arity = " .. tostring(select(2, pcall(function()
		return debug.info(CD.CanPlace, "a")
	end))))
	for id = 1, 16 do
		say(string.format(
			"t%02d name=%s rarity=%s exists=%s ticket=%s aura=%s",
			id,
			call1(CD.GetName, id), call1(CD.GetRarity, id), call1(CD.Exists, id),
			call1(CD.IsTicket, id), call1(CD.IsAuraRoll, id)
		))
	end
	for _, s in ipairs({ "1:1.1", "1:9.9", "99:9.9", "9:3.4" }) do
		local ok, a, b, c, d = pcall(CD.Decode, s)
		say(string.format("Decode(%q) ok=%s -> %s | %s | %s | %s", s, tostring(ok),
			tostring(a), tostring(b), tostring(c), tostring(d)))
	end
	say("Encode(1,1.1)   = " .. call1(CD.Encode, 1, 1.1))
	say("Encode(1,9.9)   = " .. call1(CD.Encode, 1, 9.9))
	say("Encode(99,9.9)  = " .. call1(CD.Encode, 99, 9.9))
end

-- ══ C: capacity ══
say("=== C: capacity ===")
say("Rebirths attr = " .. tostring(LP:GetAttribute("Rebirths")))
local RD = req("RebirthData")
if RD then
	local keys = {}
	for k, v in pairs(RD) do
		keys[#keys + 1] = tostring(k) .. ":" .. type(v)
	end
	table.sort(keys)
	say("keys: " .. table.concat(keys, ", "))
	local cap = RD.PlotChestCapacity
	if type(cap) == "table" then
		local parts = {}
		for i = 1, math.min(#cap, 22) do
			parts[#parts + 1] = i .. "=" .. tostring(cap[i])
		end
		say("capacity[" .. #cap .. "]: " .. table.concat(parts, " "))
	elseif type(cap) == "function" then
		for _, n in ipairs({ 1, 5, 8, 15, 16, 20, 30 }) do
			say("cap(" .. n .. ") = " .. call1(cap, n))
		end
	else
		say("PlotChestCapacity = " .. tostring(cap))
	end
end

local placed = tostring(LP:GetAttribute("PlacedChests") or "")
local n = 0
for _ in placed:gmatch("[^,]+") do
	n = n + 1
end
say("PlacedChests entries = " .. n)
say("Chests attr = " .. tostring(LP:GetAttribute("Chests")))

-- ══ D: plot + CanPlace oracle ══
say("=== D: CanPlace ===")
local plotName = LP:GetAttribute("Plot")
say("Plot attr = " .. tostring(plotName) .. " type=" .. type(plotName))
if type(plotName) == "number" then
	plotName = "Plot" .. plotName
end
local plots = WS:FindFirstChild("Plots")
local plot = plots and type(plotName) == "string" and plots:FindFirstChild(plotName) or nil
if plot then
	say("plot = " .. plot:GetFullName())
else
	say("plot not resolved by attr")
end

local pos
if plot then
	local ok, p = pcall(function()
		return plot:GetPivot().Position
	end)
	if ok then
		pos = p + Vector3.new(4, 1.85, 4)
		say("probe pos = " .. tostring(pos))
	end
end

if CD and type(CD.CanPlace) == "function" and pos then
	local function t(tag, ...)
		local ok, a, b, c = pcall(CD.CanPlace, ...)
		say(string.format("%s -> ok=%s | %s | %s | %s", tag, tostring(ok), tostring(a), tostring(b), tostring(c)))
	end
	t("(1,1.1)", 1, 1.1)
	t("(1,1.1,pos)", 1, 1.1, pos)
	t("(pos,1,1.1)", pos, 1, 1.1)
	t("(pos,\"1:1.1\")", pos, "1:1.1")
	t("(\"1:1.1\",pos)", "1:1.1", pos)
	t("(LP,1,1.1)", LP, 1, 1.1)
	t("(1,1.1,pos,LP)", 1, 1.1, pos, LP)
end

-- ══ E: training config ══
say("=== E: TrainingData ===")
local TD = req("TrainingData")
if TD then
	local keys = {}
	for k, v in pairs(TD) do
		keys[#keys + 1] = tostring(k) .. ":" .. type(v)
	end
	table.sort(keys)
	say("keys: " .. table.concat(keys, ", "))
	for k, v in pairs(TD) do
		if type(v) == "table" then
			local parts = {}
			for kk, vv in pairs(v) do
				if type(vv) ~= "table" then
					parts[#parts + 1] = tostring(kk) .. "=" .. tostring(vv)
				else
					parts[#parts + 1] = tostring(kk) .. "=<t>"
				end
			end
			table.sort(parts)
			say("." .. tostring(k) .. " -> " .. table.concat(parts, " "))
		elseif type(v) ~= "function" then
			say("." .. tostring(k) .. " = " .. tostring(v))
		end
	end
end
say("Training attr = " .. tostring(LP:GetAttribute("Training")) ..
	" | TrainingPad = " .. tostring(LP:GetAttribute("TrainingPad")))

-- ══ F: PadClick on own pad ══
say("=== F: PadClick own pad ===")
local PC = R:FindFirstChild("PadClick")
local idx = tonumber(LP:GetAttribute("TrainingPad")) or 1
if not PC then
	say("PadClick missing")
else
	local xp0 = tonumber(LP:GetAttribute("XP")) or 0
	local tr0 = tostring(LP:GetAttribute("Training"))
	say("firing PadClick(" .. idx .. ") x6 at 0.06s")
	for _ = 1, 6 do
		pcall(function()
			PC:FireServer(idx)
		end)
		task.wait(0.06)
	end
	task.wait(2.0)
	say(string.format("XP %s -> %s | Training %s -> %s",
		tostring(xp0), tostring(LP:GetAttribute("XP")), tr0, tostring(LP:GetAttribute("Training"))))
end

say("done - paste everything")
