-- language: Luau, file: ffl/probe.lua, target: FIGHT FOR LOOT! (universe 10770121163)
-- paste into executor in-game. read-only: nothing fires, nothing changes.
-- prints remote inventory + keyword-matching instances + local attributes,
-- formatted so the console output can be copied out whole.

local RS = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local lp = Players.LocalPlayer

local line = string.rep("=", 74)
local out = {}
local function say(fmt, ...)
	local s = select("#", ...) > 0 and string.format(fmt, ...) or fmt
	out[#out + 1] = s
	print(s)
end

-- things worth seeing, matched case-insensitively against instance names
local KEYWORDS = {
	"boss", "loot", "chest", "plot", "train", "weight", "rebirth", "variant",
	"mutation", "steal", "carry", "luck", "damage", "speed", "money", "cash",
	"drop", "rarity", "roll", "upgrade", "shop", "quest", "prestige", "raid",
	"pvp", "attack", "hit", "swing", "power", "pet", "egg",
}
local function wanted(name)
	local n = string.lower(name)
	for _, k in ipairs(KEYWORDS) do
		if string.find(n, k, 1, true) then return true end
	end
	return false
end

local function full_path(inst)
	local parts, cur = {}, inst
	while cur and cur ~= game do
		table.insert(parts, 1, cur.Name)
		cur = cur.Parent
	end
	return table.concat(parts, ".")
end

-- 1. every remote in ReplicatedStorage, no filtering: these are the verbs
say(line)
say("REMOTES IN REPLICATEDSTORAGE")
say(line)
local remote_count = 0
for _, d in ipairs(RS:GetDescendants()) do
	if d:IsA("RemoteEvent") or d:IsA("RemoteFunction") or d:IsA("UnreliableRemoteEvent") then
		remote_count += 1
		local kind = d:IsA("RemoteFunction") and "RF" or "RE"
		say("%-3s %s", kind, full_path(d))
	end
end
say("-- %d remotes", remote_count)

-- 2. local player surface: attributes, leaderstats, tools
say(line)
say("LOCAL PLAYER: " .. lp.Name)
say(line)
for k, v in pairs(lp:GetAttributes()) do
	say("attr  %s = %s", k, tostring(v))
end
local stats = lp:FindFirstChild("leaderstats")
if stats then
	for _, s in ipairs(stats:GetChildren()) do
		say("stat  %s = %s", s.Name, tostring(s.Value))
	end
end
local pb = lp:FindFirstChild("PlayerGui")
if pb then
	say("-- PlayerGui children:")
	for _, g in ipairs(pb:GetChildren()) do say("     %s (%s)", g.Name, g.ClassName) end
end
local bp = lp:FindFirstChild("Backpack")
if bp then
	local names = {}
	for _, t in ipairs(bp:GetChildren()) do names[#names + 1] = t.Name end
	table.sort(names)
	say("-- Backpack(%d): %s", #names, table.concat(names, ", "))
end

-- 3. character stats the server may or may not own
local char = lp.Character
if char then
	local hum = char:FindFirstChildOfClass("Humanoid")
	if hum then
		say("-- Humanoid: Health=%d/%d WalkSpeed=%d JumpPower=%d",
			math.floor(hum.Health), math.floor(hum.MaxHealth),
			hum.WalkSpeed, hum.JumpPower)
		for k, v in pairs(hum:GetAttributes()) do
			say("attr  Humanoid.%s = %s", k, tostring(v))
		end
	end
	for k, v in pairs(char:GetAttributes()) do
		say("attr  Character.%s = %s", k, tostring(v))
	end
end

-- 4. keyword sweep of workspace, collapsed by name so it stays readable
say(line)
say("WORKSPACE NODES MATCHING MECHANIC KEYWORDS")
say(line)
local seen, order = {}, {}
for _, d in ipairs(workspace:GetDescendants()) do
	if wanted(d.Name) then
		local key = d.Name .. "|" .. d.ClassName
		if not seen[key] then
			seen[key] = { n = 1, sample = d }
			order[#order + 1] = key
		else
			seen[key].n += 1
		end
	end
end
table.sort(order)
for _, key in ipairs(order) do
	local e = seen[key]
	say("%-40s %-18s x%d   e.g. %s",
		e.sample.Name, e.sample.ClassName, e.n, full_path(e.sample))
end

-- 5. PlayerGui script names: the game's own client code tells us the folder shape
say(line)
say("CLIENT SCRIPTS / MODULES BY NAME")
say(line)
local scripts = {}
for _, d in ipairs(RS:GetDescendants()) do
	if d:IsA("ModuleScript") then scripts[#scripts + 1] = full_path(d) end
end
for _, d in ipairs(game:GetService("StarterPlayer"):GetDescendants()) do
	if d:IsA("LuaSourceContainer") then scripts[#scripts + 1] = full_path(d) end
end
table.sort(scripts)
for _, s in ipairs(scripts) do say("  %s", s) end

-- 6. copy block: one contiguous dump so a single drag selects everything
say(line)
say("COPY BLOCK START")
say(line)
say(table.concat(out, "\n"))
say(line)
say("COPY BLOCK END")
