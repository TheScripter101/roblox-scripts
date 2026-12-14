-- ffl/probe7.lua - legal vs forged chest placement | FIGHT FOR LOOT!
-- MUTATES SAVE: places at most 2 chests on your own plot. 10 free slots at rebirth 15.
-- loadstring(game:HttpGet("https://raw.githubusercontent.com/TheScripter101/roblox-scripts/main/ffl/probe7.lua"))()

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
	print("[p7] " .. table.concat(t, " "))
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

local R = RS:FindFirstChild("Remotes")
if not R or not R:FindFirstChild("PlaceChest") then
	say("remotes missing")
	return
end

local CD = req("ChestData")
if not CD then
	say("ChestData unavailable")
	return
end

-- ══ A: parse unplaced inventory ══
say("=== A: inventory ===")
local chestsRaw = tostring(LP:GetAttribute("Chests") or "")
say("Chests = " .. chestsRaw)
local entries = {}
for e in chestsRaw:gmatch("[^,]+") do
	local tier, mult = e:match("^(%d+):([%d%.]+)$")
	if tier then
		entries[#entries + 1] = { raw = e, tier = tonumber(tier), mult = tonumber(mult) }
	else
		local bare = e:match("^(%d+)$")
		if bare then
			entries[#entries + 1] = { raw = bare .. ":1", tier = tonumber(bare), mult = 1 }
		end
	end
end
table.sort(entries, function(a, b)
	if a.tier ~= b.tier then
		return a.tier > b.tier
	end
	return a.mult > b.mult
end)
say("parsed = " .. #entries .. " best = " .. tostring(entries[1] and entries[1].raw))

-- ══ B: plot + anchor ══
say("=== B: plot ===")
local plotName = LP:GetAttribute("Plot")
if type(plotName) == "number" then
	plotName = "Plot" .. plotName
end
local plots = WS:FindFirstChild("Plots")
local plot = plots and type(plotName) == "string" and plots:FindFirstChild(plotName) or nil
say("plot = " .. tostring(plot and plot:GetFullName()) .. " class=" .. tostring(plot and plot.ClassName))

local pc = plot and plot:FindFirstChild("PlacedChests") or nil
say("PlacedChests = " .. tostring(pc ~= nil) .. " children=" .. tostring(pc and #pc:GetChildren() or 0))

local anchor
if pc then
	for _, c in ipairs(pc:GetChildren()) do
		local ok, p = pcall(function()
			return c:GetPivot().Position
		end)
		if ok and typeof(p) == "Vector3" then
			anchor = p
			break
		end
	end
end
if not anchor and plot then
	for _, d in ipairs(plot:GetDescendants()) do
		if d:IsA("BasePart") then
			anchor = d.Position
			break
		end
	end
end
say("anchor = " .. tostring(anchor))
if not anchor then
	say("no anchor - abort")
	return
end

-- ══ C: CanPlace arity + error text ══
say("=== C: CanPlace ===")
say("arity = " .. tostring(select(2, pcall(function()
	return debug.info(CD.CanPlace, "a")
end))))
local cand = anchor + Vector3.new(0, 0, 3.6)
local function try(tag, ...)
	local ok, a, b, c = pcall(CD.CanPlace, ...)
	if ok then
		say(string.format("%s -> TRUE | %s | %s | %s", tag, tostring(a), tostring(b), tostring(c)))
	else
		say(string.format("%s -> false | %s", tag, tostring(a)))
	end
end
try("(pos,9,7)", cand, 9, 7)
try("(pos,'9:7')", cand, "9:7")
try("(9,7,pos)", 9, 7, cand)
try("('9:7',pos,plot)", "9:7", cand, plot)
try("(plot,pos,'9:7')", plot, cand, "9:7")
if entries[1] then
	try("(pos,legal,plot)", cand, entries[1].raw, plot)
end

-- ══ D: placement ══
say("=== D: spacing ===")
local spacing = tonumber(CD.PlaceSpacing) or 3.5
say(string.format("PlaceSpacing=%s PlaceEdge=%s Size=%s PadClearance=%s",
	tostring(CD.PlaceSpacing), tostring(CD.PlaceEdge), tostring(CD.Size), tostring(CD.PadClearance)))

local function count()
	return pc and #pc:GetChildren() or 0
end

local function list()
	local parts = {}
	if pc then
		for _, c in ipairs(pc:GetChildren()) do
			parts[#parts + 1] = c.Name .. "{" .. tostring(c:GetAttribute("ChestTier")) .. "}"
		end
	end
	return table.concat(parts, " ")
end

local function free_at(p)
	if not pc then
		return false
	end
	for _, c in ipairs(pc:GetChildren()) do
		local ok, q = pcall(function()
			return c:GetPivot().Position
		end)
		if ok and typeof(q) == "Vector3" then
			local d = (Vector3.new(p.X, 0, p.Z) - Vector3.new(q.X, 0, q.Z)).Magnitude
			if d < spacing then
				return false
			end
		end
	end
	return true
end

local function spots()
	local out = {}
	for ring = 1, 5 do
		for i = 0, 7 do
			local ang = (i / 8) * math.pi * 2
			local r = spacing * ring
			local p = anchor + Vector3.new(math.cos(ang) * r, 0, math.sin(ang) * r)
			if free_at(p) then
				out[#out + 1] = p
			end
		end
	end
	return out
end

local function fire(tag, tierString)
	local list0 = spots()
	if #list0 == 0 then
		say(tag .. ": no free spot")
		return false
	end
	for attempt = 1, math.min(3, #list0) do
		local pos = list0[attempt]
		local n0 = count()
		say(string.format("%s #%d: FireServer(%s, %q) before=%d", tag, attempt, tostring(pos), tierString, n0))
		local ok, err = pcall(function()
			R.PlaceChest:FireServer(pos, tierString)
		end)
		say(tag .. ": fired=" .. tostring(ok) .. " err=" .. tostring(err))
		task.wait(2.2)
		local n1 = count()
		say(string.format("%s: placed %d -> %d", tag, n0, n1))
		if n1 > n0 then
			say(tag .. ": NEW " .. list())
			return true
		end
	end
	say(tag .. ": all attempts rejected | " .. list())
	return false
end

say("=== E: place legal ===")
local controlOk = false
if entries[1] then
	controlOk = fire("LEGAL " .. entries[1].raw, entries[1].raw)
	say("Chests after legal = " .. tostring(LP:GetAttribute("Chests")))
else
	say("no inventory entry to place")
end

if controlOk then
	say("=== F: place forged 9:7 ===")
	fire("FORGED 9:7", "9:7")
else
	say("=== F: skipped - control failed ===")
end

-- ══ G: state ══
say("=== G: state ===")
task.wait(1.0)
say("PlacedChests = " .. tostring(LP:GetAttribute("PlacedChests")))
say("Chests       = " .. tostring(LP:GetAttribute("Chests")))
say("IncomeRate   = " .. tostring(LP:GetAttribute("IncomeRate")))
say("Money        = " .. tostring(LP:GetAttribute("Money")))
say("done - paste everything")
