-- ffl/probe11.lua - one-run feasibility probe | FIGHT FOR LOOT! (10770121163)
-- Answers, in a single run: what args does every unknown remote carry, does the
-- server acknowledge rapid swings, do proximity prompts work at range, does the
-- training session gate PadClick, and which enemy parts are client-writable.
-- Passive first, then five bounded active phases. One report at the end.
-- loadstring(game:HttpGet("https://raw.githubusercontent.com/TheScripter101/roblox-scripts/main/ffl/probe11.lua"))()

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local WS = game:GetService("Workspace")
local LP = Players.LocalPlayer

local R = RS:FindFirstChild("Remotes")
if not R then
	print("[p11] no Remotes folder")
	return
end

-- ══ A. logger: full fidelity, both directions, timestamped ══
local T0 = os.clock()
local calls = {}          -- ordered: {t, dir, name, sig, ret}
local perRemote = {}      -- name -> list of calls
local uniq = {}
local total = 0

local function tok(v, d)
	local t = typeof(v)
	if t == "string" then
		local s = v
		if #s > 60 then s = s:sub(1, 60) .. ".." end
		return string.format("%q", s)
	elseif t == "number" then
		if v == math.floor(v) and math.abs(v) < 1e15 then
			return tostring(v)
		end
		return string.format("%.6g", v)
	elseif t == "boolean" or t == "nil" then
		return tostring(v)
	elseif t == "Instance" then
		return v.Name .. "<" .. v.ClassName .. ">"
	elseif t == "table" or t == "buffer" then
		if d <= 0 then return "{..}" end
		local parts, n = {}, 0
		for k, vv in pairs(v) do
			n = n + 1
			if n > 8 then parts[#parts + 1] = ".."; break end
			parts[#parts + 1] = tostring(k) .. "=" .. tok(vv, d - 1)
		end
		return "{" .. table.concat(parts, ",") .. "}"
	elseif t == "Vector3" then
		return string.format("V3(%.4f,%.4f,%.4f)", v.X, v.Y, v.Z)
	elseif t == "Vector2" then
		return string.format("V2(%.4f,%.4f)", v.X, v.Y)
	elseif t == "CFrame" then
		local p = v.Position
		return string.format("CF(%.2f,%.2f,%.2f)", p.X, p.Y, p.Z)
	elseif t == "EnumItem" then
		return tostring(v)
	end
	return t
end

local function sigOf(n, ...)
	local parts = {}
	for i = 1, n do
		parts[#parts + 1] = tok(select(i, ...), 2)
	end
	return table.concat(parts, ", ")
end

local function push(dir, name, sig, ret)
	total = total + 1
	local e = { t = os.clock() - T0, dir = dir, name = name, sig = sig, ret = ret }
	calls[#calls + 1] = e
	if #calls > 3000 then table.remove(calls, 1) end
	local l = perRemote[name]
	if not l then l = {}; perRemote[name] = l end
	l[#l + 1] = e
	local key = dir .. " " .. name .. "(" .. sig .. ")" .. (ret and (" -> " .. ret) or "")
	if not uniq[key] then
		uniq[key] = true
		print(string.format("[p11] %s %s(%s)%s", dir, name, sig,
			ret and (" -> " .. ret) or ""))
	end
end

local oldNamecall
oldNamecall = hookmetamethod(game, "__namecall", function(self, ...)
	local m = getnamecallmethod()
	if m ~= "FireServer" and m ~= "InvokeServer" then
		return oldNamecall(self, ...)
	end
	local n = select("#", ...)
	local args = table.pack(...)
	local isOurs = false
	pcall(function()
		isOurs = typeof(self) == "Instance" and self.Parent == R
	end)
	if not isOurs then
		return oldNamecall(self, ...)
	end
	local sig = sigOf(n, table.unpack(args, 1, n))
	local r = oldNamecall(self, ...)
	local ret
	pcall(function()
		if m == "InvokeServer" then
			if type(r) == "table" then
				local k, v = next(r)
				ret = "table" .. (k ~= nil and ("(" .. tostring(k) .. "=" .. tok(v, 1) .. ")") or "")
			else
				ret = tostring(r)
			end
		end
	end)
	push(m == "InvokeServer" and "IN" or "FIRE", self.Name, sig, ret)
	return r
end)

-- server -> client: additive listener on every RemoteEvent, non-destructive
local s2c = {}
for _, r in ipairs(R:GetChildren()) do
	if r:IsA("RemoteEvent") then
		r.OnClientEvent:Connect(function(...)
			local n = select("#", ...)
			local sig = sigOf(n, ...)
			push("BACK", r.Name, sig, nil)
		end)
	end
end

-- ══ B. attribute watcher ══
local attrLog = {}
local attrBefore = {}
for k, v in pairs(LP:GetAttributes()) do
	attrBefore[k] = { v = v, n = 0, first = 0 }
	if type(v) == "number" then attrLog[k] = 0 end
end

LP.AttributeChanged:Connect(function(name)
	local v = LP:GetAttribute(name)
	local e = attrBefore[name]
	if not e then
		e = { v = v, n = 0, first = os.clock() - T0 }
		attrBefore[name] = e
		print(string.format("[p11] ATTR+ %s = %s", name, tostring(v)))
		return
	end
	if e.v ~= v then
		local old = e.v
		if e.first == 0 then e.first = os.clock() - T0 end
		if type(old) == "number" and type(v) == "number" then
			attrLog[name] = (attrLog[name] or 0) + (v - old)
		end
		e.v = v
		e.n = e.n + 1
		print(string.format("[p11] ATTR~ %s %s -> %s", name,
			tostring(old), tostring(v)))
	end
end)

local function snap()
	local t = {}
	for k, v in pairs(LP:GetAttributes()) do t[k] = v end
	return t
end

local function num(a, k)
	return tonumber(a[k]) or 0
end

local function mark(label)
	print("[p11] ===== MARK: " .. label .. " @ " .. string.format("%.2f", os.clock() - T0) .. "s =====")
end
getgenv().ffl_mark = mark

getgenv().ffl_q = function(name)
	local l = perRemote[name]
	print("[p11] ---- history: " .. tostring(name) .. " (" .. (l and #l or 0) .. ") ----")
	if not l then return end
	for _, e in ipairs(l) do
		print(string.format("%7.3f %s(%s)%s", e.t, e.dir, e.sig, e.ret and (" -> " .. e.ret) or ""))
	end
end

getgenv().ffl_dump = function()
	mark("DUMP")
	local nUnique = 0
	for _ in pairs(uniq) do nUnique = nUnique + 1 end
	print("[p11] total=" .. total .. " unique=" .. nUnique)
	local names = {}
	for k in pairs(perRemote) do names[#names + 1] = k end
	table.sort(names)
	for _, name in ipairs(names) do
		local l = perRemote[name]
		print("[p11] " .. name .. " x" .. #l)
		for _, e in ipairs(l) do
			print(string.format("   %8.3f %s(%s)%s", e.t, e.dir, e.sig,
				e.ret and (" -> " .. e.ret) or ""))
		end
	end
	print("[p11] ===== attr deltas =====")
	local ak = {}
	for k in pairs(attrLog) do ak[#ak + 1] = k end
	table.sort(ak)
	for _, k in ipairs(ak) do
		local e = attrBefore[k]
		if e and e.n > 0 then
			print(string.format("[p11] %s: %d changes, first@%.2fs, now %s",
				k, e.n, e.first, tostring(e.v)))
		end
	end
end

print("[p11] logger armed (both directions) + attribute watcher")

-- ══ PASSIVE WINDOW: harvest arg shapes from real UI traffic ══
mark("P1 passive window open")
local go = false
getgenv().ffl_go = function() go = true end

print([[
[p11] ===== PASSIVE WINDOW OPEN - do this in game, ~1 action every few seconds =====
   1. Store / Robux weapon stands -> click one entry, back out
   2. Roll menus -> one Enchant roll, one Aura roll, one Skill roll
   3. Claim playtime reward, claim daily reward
   4. A training pad -> start a session, ~5 hits, stop
   5. Swing at an enemy 5x, take one hit
   6. Own plot -> interact with a placed chest
   Then run:  getgenv().ffl_go()
   Auto-continues after 240s regardless.
]])

local gateOpen = os.clock()
while not go and (os.clock() - gateOpen) < 240 do
	task.wait(0.25)
end
print(string.format("[p11] passive window closed after %.1fs", os.clock() - gateOpen))
getgenv().ffl_go = nil

-- ══ C. local capability: are enemy parts ours to write? ══
mark("C1 enemy part ownership")
local function tryWrite(part, label)
	if not part then
		print("[p11] C1 " .. label .. ": missing")
		return
	end
	local before = part.Size
	local target = Vector3.new(before.X * 3, before.Y * 3, before.Z * 3)
	local ok = pcall(function() part.Size = target end)
	task.wait(0.35)
	local after = part.Size
	local held = (after - target).Magnitude < 0.01
	local moved = (after - before).Magnitude > 0.01
	pcall(function() part.Size = before end)
	print(string.format("[p11] C1 %s setOk=%s moved=%s held=%s anchored=%s canCollide=%s",
		label, tostring(ok), tostring(moved), tostring(held),
		tostring(part.Anchored), tostring(part.CanCollide)))
end

local enemies = WS:FindFirstChild("Enemies")
if enemies then
	local first
	for _, e in ipairs(enemies:GetChildren()) do
		if e:IsA("Model") then first = e; break end
	end
	if first then
		print("[p11] C1 enemy = " .. first:GetFullName())
		tryWrite(first:FindFirstChild("HumanoidRootPart"), "HRP")
		tryWrite(first:FindFirstChild("Head"), "Head")
		local hum = first:FindFirstChildOfClass("Humanoid")
		if hum then
			local h0 = hum.Health
			local ok = pcall(function() hum.Health = 0 end)
			task.wait(0.6)
			print(string.format("[p11] C1 humanoid writeOk=%s health %s -> %s (restored by server = server-owned)",
				tostring(ok), tostring(h0), tostring(hum.Health)))
			pcall(function() hum.Health = h0 end)
		end
	else
		print("[p11] C1 no enemy models in Workspace.Enemies")
	end
else
	print("[p11] C1 Workspace.Enemies missing")
end

-- ══ D. training gate: can PadClick pay outside a session? ══
mark("D2 training gate")
local PC = R:FindFirstChild("PadClick")
local padIdx = tonumber(LP:GetAttribute("TrainingPad")) or 1

local function trainingLive(v)
	return v ~= nil and v ~= false and v ~= "false" and v ~= 0
end

if not PC then
	print("[p11] D2 PadClick missing")
else
	print("[p11] D2 >>> START A TRAINING SESSION NOW: walk to a pad, interact, then wait.")
	print("[p11] D2 Training=" .. tostring(LP:GetAttribute("Training")) ..
		" pad=" .. padIdx .. " -- waiting up to 60s for a live session")
	local t0 = os.clock()
	while os.clock() - t0 < 60 do
		if trainingLive(LP:GetAttribute("Training")) then break end
		task.wait(0.5)
	end
	print("[p11] D2 session at burst = " .. tostring(LP:GetAttribute("Training")))
	local xp0 = num(snap(), "XP")
	local magic0 = num(snap(), "Power")
	for _ = 1, 12 do
		pcall(function() PC:FireServer(padIdx) end)
		task.wait(0.08)
	end
	task.wait(2.0)
	local s1 = snap()
	print(string.format("[p11] D2 PadClick x12 -> XP +%.3f | Power +%.3f | Training=%s",
		num(s1, "XP") - xp0, num(s1, "Power") - magic0, tostring(s1["Training"])))
end

-- ══ E. swing acknowledgement: does the server count rapid swings? ══
mark("E3 swing ack")
local SW = R:FindFirstChild("Swing")
local char = LP.Character
local tool = char and char:FindFirstChildOfClass("Tool")
print("[p11] E3 tool=" .. (tool and tool.Name or "NONE") .. " -- 10 swings at 0.1s")
local winStart = os.clock() - T0
for i = 1, 10 do
	if SW then pcall(function() SW:FireServer((i % 2) + 1) end) end
	task.wait(0.1)
end
task.wait(1.5)
local hitBack = 0
for _, e in ipairs(calls) do
	if e.dir == "BACK" and e.t >= winStart then hitBack = hitBack + 1 end
end
print("[p11] E3 swings=10 server-back-fires=" .. hitBack ..
	" (10 = no throttle, 0-2 = server gates by cooldown or range)")

-- ══ F. proximity prompt at range ══
mark("F4 prompt range")
local function findPromptUnder(root, maxDepth)
	local found = {}
	local function walk(inst, d)
		if d > (maxDepth or 5) then return end
		for _, c in ipairs(inst:GetChildren()) do
			if c:IsA("ProximityPrompt") then
				found[#found + 1] = c
			elseif c:IsA("Model") or c:IsA("Folder") or c:IsA("BasePart") then
				walk(c, d + 1)
			end
		end
	end
	walk(root, 0)
	return found
end

local rootPart = char and char:FindFirstChild("HumanoidRootPart")
local probes = {}
local dropped = WS:FindFirstChild("DroppedChests")
if dropped then
	for _, p in ipairs(findPromptUnder(dropped, 5)) do probes[#probes + 1] = p end
end
local plotName = LP:GetAttribute("Plot")
print("[p11] F4 dropped prompts=" .. #probes .. " plot=" .. tostring(plotName))

local fired = 0
local chests0 = num(snap(), "Chests")
for i, p in ipairs(probes) do
	if i > 2 then break end
	local anchor = p.Parent
	if anchor and anchor:IsA("BasePart") and rootPart then
		local dist = (anchor.Position - rootPart.Position).Magnitude
		print(string.format("[p11] F4 #%d %s dist=%.1f maxDist=%.1f enabled=%s",
			i, p:GetFullName(), dist, p.MaxActivationDistance, tostring(p.Enabled)))
	end
	local ok = pcall(function() fireproximityprompt(p) end)
	fired = fired + 1
	print("[p11] F4 fire #" .. i .. " ok=" .. tostring(ok))
	task.wait(0.8)
end
task.wait(1.2)
print(string.format("[p11] F4 fired=%d Chests %.1f -> %.1f",
	fired, chests0, num(snap(), "Chests")))

-- ══ G. own plot chest timer ══
mark("G5 plot chest")
local plots = WS:FindFirstChild("Plots")
local myPlot = plots and type(plotName) == "string" and plots:FindFirstChild(plotName) or nil
if myPlot then
	local pp = findPromptUnder(myPlot, 5)
	print("[p11] G5 own plot prompts=" .. #pp)
	print("[p11] G5 PlacedChests=" .. tostring(LP:GetAttribute("PlacedChests")):sub(1, 300))
	if #pp > 0 then
		local p = pp[1]
		local chestsBefore = num(snap(), "Chests")
		local ok = pcall(function() fireproximityprompt(p) end)
		task.wait(1.2)
		print(string.format("[p11] G5 fired %s ok=%s Chests %.1f -> %.1f",
			p:GetFullName(), tostring(ok), chestsBefore, num(snap(), "Chests")))
	else
		print("[p11] G5 no prompts in own plot")
	end
else
	print("[p11] G5 own plot unresolved (Plot attr=" .. tostring(plotName) .. ")")
end

-- ══ H. inventory / currency snapshot ══
mark("H6 snapshot")
local fin = snap()
local keys = {}
for k in pairs(fin) do keys[#keys + 1] = k end
table.sort(keys)
for _, k in ipairs(keys) do
	print(string.format("[p11] H6 %s = %s", k, tostring(fin[k])))
end

print("[p11] ===== report follows automatically =====")
getgenv().ffl_dump()
print("[p11] ===== paste everything above =====")
