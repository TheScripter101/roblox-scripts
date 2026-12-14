-- ffl/probe12.lua - quiet two-way namecall logger, type-pattern dedupe
-- Replaces probe11's logger, which printed one line per call because position
-- args made every signature unique. This keeps ONE sample per
-- (direction, remote, arg-type-pattern) and counts the rest.
-- No attribute spam. No infinite growth. Kill with getgenv().ffl_stop()
-- (that call unhooks namecall and stops every listener dead).
-- loadstring(game:HttpGet("https://raw.githubusercontent.com/TheScripter101/roblox-scripts/main/ffl/probe12.lua"))()

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local LP = Players.LocalPlayer

local R = RS:FindFirstChild("Remotes")
if not R then
	print("[p12] no Remotes folder")
	return
end

local T0 = os.clock()
local patterns = {}   -- key -> {dir, name, pat, n, first, last, ret, t0, t1}
local total = 0
local stop = false
local oldNamecall
getgenv().ffl_stop = function()
	stop = true
	if oldNamecall then
		pcall(function() hookmetamethod(game, "__namecall", oldNamecall) end)
	end
	print("[p12] stopped - namecall unhooked, listeners idle. getgenv().ffl_report() still works")
end

local function tok(v, d)
	local t = typeof(v)
	if t == "string" then
		local s = v
		if #s > 48 then s = s:sub(1, 48) .. ".." end
		return string.format("%q", s)
	elseif t == "number" then
		if v == math.floor(v) and math.abs(v) < 1e15 then return tostring(v) end
		return string.format("%.4g", v)
	elseif t == "boolean" or t == "nil" then
		return tostring(v)
	elseif t == "Instance" then
		return v.Name .. "<" .. v.ClassName .. ">"
	elseif t == "Vector3" then
		return string.format("V3(%.3f,%.3f,%.3f)", v.X, v.Y, v.Z)
	elseif t == "Vector2" then
		return string.format("V2(%.3f,%.3f)", v.X, v.Y)
	elseif t == "CFrame" then
		local p = v.Position
		return string.format("CF(%.2f,%.2f,%.2f)", p.X, p.Y, p.Z)
	elseif t == "table" then
		if d <= 0 then return "{..}" end
		local parts, n = {}, 0
		for k, vv in pairs(v) do
			n = n + 1
			if n > 6 then parts[#parts + 1] = ".."; break end
			parts[#parts + 1] = tostring(k) .. "=" .. tok(vv, d - 1)
		end
		return "{" .. table.concat(parts, ",") .. "}"
	end
	return "<" .. t .. ">"
end

-- type pattern only: values are sampled, never part of the identity key
local function typePat(...)
	local n = select("#", ...)
	local parts = {}
	for i = 1, n do
		parts[#parts + 1] = typeof((select(i, ...)))
	end
	return n .. ":" .. table.concat(parts, ",")
end

local function sigOf(...)
	local n = select("#", ...)
	local parts = {}
	for i = 1, n do
		parts[#parts + 1] = tok((select(i, ...)), 2)
	end
	return table.concat(parts, ", ")
end

local function record(dir, name, pat, sig, ret)
	total = total + 1
	local key = dir .. "|" .. name .. "|" .. pat
	local e = patterns[key]
	local now = os.clock() - T0
	if not e then
		e = { dir = dir, name = name, pat = pat, n = 0, first = sig, last = sig,
			ret = ret, t0 = now, t1 = now }
		patterns[key] = e
		print(string.format("[p12] NEW %s %s(%s)%s", dir, name, sig,
			ret and (" -> " .. ret) or ""))
	else
		e.n = e.n + 1
		e.last = sig
		e.t1 = now
		if ret and not e.ret then e.ret = ret end
	end
end

oldNamecall = hookmetamethod(game, "__namecall", function(self, ...)
	if stop then return oldNamecall(self, ...) end
	local m = getnamecallmethod()
	if m ~= "FireServer" and m ~= "InvokeServer" then
		return oldNamecall(self, ...)
	end
	local mine = false
	pcall(function() mine = typeof(self) == "Instance" and self.Parent == R end)
	if not mine then
		return oldNamecall(self, ...)
	end
	local n = select("#", ...)
	local args = table.pack(...)
	local pat = typePat(table.unpack(args, 1, n))
	local sig = sigOf(table.unpack(args, 1, n))
	local r = oldNamecall(self, ...)
	local ret
	if m == "InvokeServer" then
		pcall(function()
			if type(r) == "table" then
				local k, v = next(r)
				ret = "table" .. (k ~= nil and ("(" .. tostring(k) .. "=" .. tok(v, 1) .. ")") or "()")
			else
				ret = tok(r, 1)
			end
		end)
	end
	pcall(record, m == "InvokeServer" and "IN" or "FIRE", self.Name, pat, sig, ret)
	return r
end)
print("[p12] namecall hook armed (quiet, type-pattern dedupe)")

-- server -> client: counts only, no per-event print
local s2c = {}
for _, r in ipairs(R:GetChildren()) do
	if r:IsA("RemoteEvent") then
		r.OnClientEvent:Connect(function(...)
			total = total + 1
			local name = r.Name
			local pat = typePat(...)
			local key = "BACK|" .. name .. "|" .. pat
			local e = patterns[key]
			local now = os.clock() - T0
			if not e then
				patterns[key] = { dir = "BACK", name = name, pat = pat, n = 0,
					first = sigOf(...), last = sigOf(...), t0 = now, t1 = now }
				s2c[name] = (s2c[name] or 0) + 1
			else
				e.n = e.n + 1
				e.t1 = now
				s2c[name] = (s2c[name] or 0) + 1
			end
		end)
	end
end

-- attribute watcher: count drops, never print per change
local attrSeen = {}
for k, v in pairs(LP:GetAttributes()) do
	attrSeen[k] = { first = v, last = v, n = 0 }
end
LP.AttributeChanged:Connect(function(name)
	local v = LP:GetAttribute(name)
	local e = attrSeen[name]
	if not e then
		attrSeen[name] = { first = v, last = v, n = 1, isNew = true }
		return
	end
	e.last = v
	e.n = e.n + 1
end)

-- heartbeat: proves it is alive without flooding
task.spawn(function()
	while not stop do
		task.wait(15)
		if stop then break end
		local np = 0
		for _ in pairs(patterns) do np = np + 1 end
		print(string.format("[p12] alive %.0fs | events=%d | patterns=%d", os.clock() - T0, total, np))
	end
end)

print([[
[p12] ===== CAPTURE WINDOW - one action every few seconds =====
  1. Store / Robux stands -> click one, back out
  2. One Enchant roll, one Aura roll, one Skill roll
  3. Claim playtime, claim daily
  4. Training pad -> start session, 5 hits, stop
  5. Swing at an enemy 5x
  6. Own plot -> interact with a placed chest
  Then:  getgenv().ffl_report()
]])

getgenv().ffl_report = function()
	local list = {}
	for _, e in pairs(patterns) do list[#list + 1] = e end
	table.sort(list, function(a, b)
		if a.name ~= b.name then return a.name < b.name end
		return a.pat < b.pat
	end)

	print(string.format("[p12] ===== REPORT: %d events, %d patterns, %.0fs =====",
		total, #list, os.clock() - T0))

	local cur = nil
	for _, e in ipairs(list) do
		if e.name ~= cur then
			cur = e.name
			print("")
			print("[p12] --- " .. cur .. " ---")
		end
		local n = e.n + 1
		local same = (e.first == e.last)
		print(string.format("  %-6s %-9s x%-4d %s",
			e.dir, e.pat:sub(1, 9), n, e.first:sub(1, 110)))
		if not same then
			print(string.format("  %-6s %-9s      last: %s", "", "", e.last:sub(1, 110)))
		end
		if e.ret then
			print(string.format("  %-6s %-9s      ret : %s", "", "", e.ret:sub(1, 110)))
		end
	end

	print("")
	print("[p12] ===== attribute movement (count only) =====")
	local ak = {}
	for k in pairs(attrSeen) do ak[#ak + 1] = k end
	table.sort(ak)
	for _, k in ipairs(ak) do
		local e = attrSeen[k]
		if e.isNew then
			print(string.format("[p12] ATTR+ %s = %s", k, tok(e.last, 1)))
		elseif e.n > 0 then
			print(string.format("[p12] ATTR~ %-22s x%-4d %s -> %s",
				k, e.n, tok(e.first, 1), tok(e.last, 1)))
		end
	end
	print("[p12] ===== end report =====")
end

getgenv().ffl_sig = function(fragment)
	local f = string.lower(fragment)
	local list = {}
	for _, e in pairs(patterns) do
		if string.find(string.lower(e.name), f, 1, true) then list[#list + 1] = e end
	end
	table.sort(list, function(a, b) return a.t0 < b.t0 end)
	print("[p12] ---- matching '" .. fragment .. "' (" .. #list .. ") ----")
	for _, e in ipairs(list) do
		print(string.format("  %s %s %s x%d", e.dir, e.name, e.pat, e.n + 1))
		print("    " .. e.first:sub(1, 140))
		if e.ret then print("    ret " .. e.ret:sub(1, 140)) end
	end
end

print("[p12] armed. act in game, then getgenv().ffl_report()")
