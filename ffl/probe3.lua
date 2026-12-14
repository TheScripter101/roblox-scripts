-- ffl/probe3.lua - passive remote logger | FIGHT FOR LOOT! (10770121163)
-- run, then play normally 60s, then: getgenv().ffl_dump()
-- loadstring(game:HttpGet("https://raw.githubusercontent.com/TheScripter101/roblox-scripts/main/ffl/probe3.lua"))()
local RS = game:GetService("ReplicatedStorage")

local R = RS:FindFirstChild("Remotes")
if not R then
	print("probe3: no Remotes folder")
	return
end

if getgenv().ffl_stop then
	pcall(getgenv().ffl_stop)
end

local log = {}
local seen = {}
local count = 0

local function tok(v, d)
	local t = typeof(v)
	if t == "string" then
		local s = v
		if #s > 40 then
			s = s:sub(1, 40) .. ".."
		end
		return string.format("%q", s)
	elseif t == "number" or t == "boolean" or t == "nil" then
		return tostring(v)
	elseif t == "Instance" then
		return v.Name .. "<" .. v.ClassName .. ">"
	elseif t == "table" or t == "buffer" then
		if d <= 0 then
			return "{..}"
		end
		local parts = {}
		local n = 0
		for k, vv in pairs(v) do
			n = n + 1
			if n > 6 then
				parts[#parts + 1] = ".."
				break
			end
			parts[#parts + 1] = tostring(k) .. "=" .. tok(vv, d - 1)
		end
		return "{" .. table.concat(parts, ",") .. "}"
	elseif t == "Vector3" then
		return string.format("V3(%g,%g,%g)", v.X, v.Y, v.Z)
	elseif t == "Vector2" then
		return string.format("V2(%g,%g)", v.X, v.Y)
	elseif t == "CFrame" then
		return "CFrame"
	elseif t == "EnumItem" then
		return "Enum." .. tostring(v)
	end
	return t
end

local function sigOf(args, n)
	local parts = {}
	for i = 1, n do
		parts[#parts + 1] = tok(args[i], 1)
	end
	return table.concat(parts, ", ")
end

local function record(remote, method, args, n)
	count = count + 1
	local sig = method .. "(" .. sigOf(args, n) .. ")"
	local key = remote.Name .. "|" .. sig
	local e = seen[key]
	if e then
		e.n = e.n + 1
		return
	end
	seen[key] = { n = 1 }
	log[#log + 1] = key
	print("[FFL] " .. remote.Name .. ":" .. sig)
end

local oldNamecall
oldNamecall = hookmetamethod(game, "__namecall", function(self, ...)
	local m = getnamecallmethod()
	if m == "FireServer" or m == "InvokeServer" then
		local okp, par = pcall(function()
			if typeof(self) ~= "Instance" then
				return nil
			end
			return self.Parent
		end)
		if okp and par and par.Name == "Remotes" and par.Parent == RS then
			local args = { ... }
			local ok = pcall(record, self, m, args, select("#", ...))
			if not ok then
				-- swallow logger faults, never break the game call
			end
		end
	end
	return oldNamecall(self, ...)
end)

getgenv().ffl_stop = function()
	pcall(function()
		hookmetamethod(game, "__namecall", oldNamecall)
	end)
	getgenv().ffl_stop = nil
	print("[FFL] logger detached after " .. count .. " calls")
end

getgenv().ffl_dump = function()
	print("===== FFL remote log =====")
	print("total calls=" .. count .. " unique=" .. #log)
	table.sort(log)
	for _, k in ipairs(log) do
		print(k)
	end
	print("===== end =====")
end

print("[FFL] probe3 armed. play 60s, then getgenv().ffl_dump()")
print("[FFL] stop early: getgenv().ffl_stop()")
