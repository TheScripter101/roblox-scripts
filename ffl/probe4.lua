-- ffl/probe4.lua - structure read + zero-arg oracle | FIGHT FOR LOOT!
-- loadstring(game:HttpGet("https://raw.githubusercontent.com/TheScripter101/roblox-scripts/main/ffl/probe4.lua"))()
local RS = game:GetService("ReplicatedStorage")
local WS = game:GetService("Workspace")
local LP = game:GetService("Players").LocalPlayer
local R = RS:FindFirstChild("Remotes")

local function say(s)
	print(s)
end

say("=== A: chest id scheme ===")

local function dump_container(cont, label, cap)
	if not cont then
		say(label .. " = missing")
		return
	end
	local n = 0
	for _, c in ipairs(cont:GetChildren()) do
		n = n + 1
		if n > cap then
			say(label .. " (truncated)")
			break
		end
		local attrs = {}
		for k, v in pairs(c:GetAttributes()) do
			attrs[#attrs + 1] = k .. "=" .. tostring(v)
		end
		local okp, pos = pcall(function()
			return tostring(c:GetPivot().Position):gsub("%s+", " ")
		end)
		say(string.format(
			"%s | %s <%s> pos=%s attr={%s}",
			label,
			c.Name,
			c.ClassName,
			okp and pos or "?",
			table.concat(attrs, ",")
		))
	end
	say(label .. " count=" .. tostring(#cont:GetChildren()))
end

dump_container(WS:FindFirstChild("DroppedChests"), "DroppedChests", 14)
for _, plot in ipairs(WS:FindFirstChild("Plots") and WS.Plots:GetChildren() or {}) do
	local pc = plot:FindFirstChild("PlacedChests")
	if pc and #pc:GetChildren() > 0 then
		dump_container(pc, "PlacedChests." .. plot.Name, 8)
	end
end

say("=== B: player attributes ===")
local keys = {}
for k in pairs(LP:GetAttributes()) do
	keys[#keys + 1] = k
end
table.sort(keys)
say(table.concat(keys, ", "))

say("=== C: ChestData id helpers ===")
local mods = RS:FindFirstChild("Modules")
local CD = mods and mods:FindFirstChild("ChestData")
if CD then
	local ok, m = pcall(require, CD)
	if ok and type(m) == "table" then
		for _, fn in ipairs({ "GetTiers", "GetName", "GetRarity", "IsTicket", "IsAuraRoll", "Exists" }) do
			if type(m[fn]) == "function" then
				local ok2, v = pcall(m[fn], 20)
				say(string.format("%s(20) -> %s", fn, ok2 and tostring(v) or ("err: " .. tostring(v))))
			end
		end
	end
else
	say("ChestData missing")
end

say("=== D: zero-arg oracle ===")
say("firing PlaytimeUpdate / DailyUpdate / DropChests twice each, 1.2s apart")

local function poke(name)
	if not (R and R:FindFirstChild(name)) then
		say("  " .. name .. " -> remote missing")
		return
	end
	for i = 1, 2 do
		local ok, err = pcall(function()
			R[name]:FireServer()
		end)
		say(string.format("  %s #%d ok=%s %s", name, i, tostring(ok), ok and "" or tostring(err)))
		task.wait(1.2)
	end
end

for _, n in ipairs({ "PlaytimeUpdate", "DailyUpdate", "DropChests" }) do
	poke(n)
end

say("=== done ===")
