-- ffl/probe2.lua - read-only remote call-site mapper | FIGHT FOR LOOT! (10770121163)
-- run: loadstring(game:HttpGet("https://raw.githubusercontent.com/TheScripter101/roblox-scripts/main/ffl/probe2.lua"))()
local RS = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local LP = Players.LocalPlayer

local out = {}
local function say(s)
	out[#out + 1] = s
	print(s)
end

local R = RS:FindFirstChild("Remotes")
local names = {}
if R then
	for _, v in ipairs(R:GetChildren()) do
		if v:IsA("RemoteEvent") or v:IsA("RemoteFunction") then
			names[#names + 1] = v.Name
		end
	end
end
table.sort(names)

local function src_of(o)
	local ok, s = pcall(function()
		return o.Source
	end)
	if ok and type(s) == "string" and #s > 0 then
		return s
	end
	return nil
end

local scripts = {}
local seen = {}
local function collect(root, depth)
	if not root or depth > 4 then
		return
	end
	for _, d in ipairs(root:GetDescendants()) do
		if (d:IsA("LocalScript") or d:IsA("ModuleScript")) and not seen[d] then
			seen[d] = true
			local s = src_of(d)
			if s then
				scripts[#scripts + 1] = { name = d:GetFullName(), src = s }
			end
		end
	end
end

local roots = {}
local ps = LP:FindFirstChild("PlayerScripts")
if ps then
	roots[#roots + 1] = ps
end
local rf = game:GetService("ReplicatedFirst")
roots[#roots + 1] = rf
local mods = RS:FindFirstChild("Modules")
if mods then
	roots[#roots + 1] = mods
end
local skills = RS:FindFirstChild("Skills")
if skills then
	roots[#roots + 1] = skills
end
for _, r in ipairs(roots) do
	collect(r, 0)
end

say("=== probe2: source scan ===")
say("remotes=" .. tostring(#names) .. " scripts_with_source=" .. tostring(#scripts))

local function trim(s)
	s = s:gsub("^%s+", ""):gsub("%s+$", "")
	if #s > 200 then
		s = s:sub(1, 200) .. "~"
	end
	return s
end

local hits = {}
local function note(remote, where, line)
	local key = remote
	hits[key] = hits[key] or { n = 0, lines = {} }
	if hits[key].n >= 6 then
		return
	end
	hits[key].n = hits[key].n + 1
	hits[key].lines[#hits[key].lines + 1] = where .. " | " .. trim(line)
end

for _, sc in ipairs(scripts) do
	local ln = 0
	for line in (sc.src .. "\n"):gmatch("(.-)\n") do
		ln = ln + 1
		for _, rname in ipairs(names) do
			if line:find(rname, 1, true) and (line:find("FireServer", 1, true) or line:find("InvokeServer", 1, true)) then
				note(rname, sc.name .. ":" .. ln, line)
			end
		end
	end
end

for _, rname in ipairs(names) do
	local h = hits[rname]
	if h then
		say("--- " .. rname .. " (" .. h.n .. ")")
		for _, l in ipairs(h.lines) do
			say("   " .. l)
		end
	end
end

say("=== anti-cheat keywords ===")
local kw = {
	"Kick(", "kick(", "Kick (", "banned", ":Kick", "exploiter", "exploit(",
	"anticheat", "anti-cheat", "AntiCheat", "RateLimit", "rate limit", "rateLimit",
	"suspicious", "detected", "sanitize", "validate", "Validate", "serverSide", "ServerCheck",
}
local kwseen = {}
for _, sc in ipairs(scripts) do
	local ln = 0
	for line in (sc.src .. "\n"):gmatch("(.-)\n") do
		ln = ln + 1
		for _, k in ipairs(kw) do
			if line:find(k, 1, true) then
				local id = sc.name .. ":" .. ln
				if not kwseen[id] and #out < 220 then
					kwseen[id] = true
					say("   " .. id .. " | " .. trim(line))
				end
				break
			end
		end
	end
end

say("=== module shapes ===")
local function shape(tbl, label)
	local keys = {}
	for k in pairs(tbl) do
		keys[#keys + 1] = tostring(k)
	end
	table.sort(keys)
	if #keys > 40 then
		keys = { unpack(keys, 1, 40) }
		keys[#keys + 1] = "..."
	end
	say(label .. " = { " .. table.concat(keys, ", ") .. " }")
end

if mods then
	for _, name in ipairs({ "TrainingData", "ChestData", "RebirthData", "LootData", "EnemyData", "SkillData", "WeaponData", "AreaData" }) do
		local m = mods:FindFirstChild(name)
		if m then
			local ok, req = pcall(require, m)
			if ok and type(req) == "table" then
				shape(req, name)
				for k, v in pairs(req) do
					if type(v) == "table" and #out < 260 then
						shape(v, "  " .. name .. "." .. tostring(k))
					end
				end
			else
				say(name .. " require failed")
			end
		end
	end
end

say("=== done rows=" .. tostring(#out) .. " ===")

