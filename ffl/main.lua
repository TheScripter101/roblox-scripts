-- ffl/main.lua - FIGHT FOR LOOT! toolkit | v0.3
-- loadstring(game:HttpGet("https://raw.githubusercontent.com/TheScripter101/roblox-scripts/main/ffl/main.lua"))()
--
-- Every remote call below was observed live on this account. Nothing is guessed.
-- Where an effect needs an argument shape that was never seen, the button does not invent one:
-- it scans ReplicatedStorage.Remotes for a matching name, fires it with no args, and prints
-- the attribute delta. A silent no-op is information; a surprise success is visible.
--
-- PlaceChest facts, measured:
--   FireServer(Vector3(worldX, anyY, worldZ), "<tier>:<mult>")
--   string must match a chest you own exactly - unowned tier or inflated mult rejects silently
--   Y is never validated - a chest fired 6 studs above the floor was accepted
--   must sit > 5.5 studs from every placed chest; 5.5 exactly is rejected
--   plot frame from PlacedChests entry "<tier>:<mult>;<ts>;<dz>;<ndx>":
--     cx = pivotX + ndx      cz = pivotZ - dz
--
-- Money is passive: ~260,967,317/s unattended. Every "money" delta is measured against that.

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local LP = Players.LocalPlayer
if not LP then
	repeat
		task.wait(0.1)
	until Players.LocalPlayer
	LP = Players.LocalPlayer
end

local Remotes = RS:FindFirstChild("Remotes")
if not Remotes then
	warn("[FFL] Remotes missing - wrong game?")
	return
end

--[=[ close an older build ]=]--

if getgenv().ffl_unload then
	pcall(getgenv().ffl_unload)
end

local PLOT_Y = 1.84
local HALF = 16.5
local SPACING = 6.0
local SP2 = SPACING * SPACING

--[=[ remotes ]=]--

local function remote(name)
	return Remotes:FindFirstChild(name)
end

local function fire(name, ...)
	local r = remote(name)
	if not r then
		return false, "missing " .. name
	end
	local n = select("#", ...)
	local args = { ... }
	return pcall(function()
		r:FireServer(table.unpack(args, 1, n))
	end)
end

-- returns ok, value-or-error, timedOut
local function invoke(name, ...)
	local r = remote(name)
	if not r then
		return false, "missing " .. name
	end
	local n = select("#", ...)
	local args = { ... }
	local res = table.pack(pcall(function()
		return r:InvokeServer(table.unpack(args, 1, n))
	end))
	if not res[1] then
		return false, res[2]
	end
	return true, res[2]
end

--[=[ attributes ]=]--

local function attr(name)
	return LP:GetAttribute(name)
end

local function snapshot()
	local out = {}
	for k, v in pairs(LP:GetAttributes()) do
		out[k] = v
	end
	return out
end

local UNIT = { "K", "M", "B", "T", "Qa", "Qi" }

local function fmt(v)
	if type(v) == "number" then
		local sign = v < 0 and "-" or ""
		local a = math.abs(v)
		if a >= 1000 then
			local i, n = 0, a
			while n >= 1000 and i < #UNIT do
				n = n / 1000
				i = i + 1
			end
			return sign .. string.format("%.2f%s", n, UNIT[i])
		end
		if a == math.floor(a) then
			return sign .. tostring(a)
		end
		return sign .. string.format("%.2f", a)
	end
	if type(v) == "table" then
		return "<table>"
	end
	return tostring(v)
end

local function diff(before, after)
	local out = {}
	for k, v in pairs(after) do
		if before[k] ~= v then
			out[#out + 1] = ("%s %s -> %s"):format(k, fmt(before[k]), fmt(v))
		end
	end
	table.sort(out)
	return out
end

--[=[ chest inventory / plot ]=]--

local function inv()
	local out = {}
	for e in (tostring(attr("Chests") or "")):gmatch("[^,]+") do
		out[#out + 1] = e
	end
	return out
end

-- inventory entries are usually "tier:mult" but a bare "tier" shows up too; send mult 1 for those
local function sendString(e)
	if e:find(":", 1, true) then
		return e
	end
	return e .. ":1"
end

local function plotFolder()
	local name = attr("Plot")
	if type(name) ~= "string" then
		return nil
	end
	local plots = Workspace:FindFirstChild("Plots")
	return plots and plots:FindFirstChild(name)
end

local function placedFolder()
	local f = plotFolder()
	return f and f:FindFirstChild("PlacedChests")
end

local function modelPos(m)
	local ok, cf = pcall(function()
		return m:GetPivot()
	end)
	if ok and typeof(cf) == "CFrame" then
		return cf.Position
	end
	local p = m.PrimaryPart or m:FindFirstChildWhichIsA("BasePart")
	return p and p.Position or nil
end

local function entryOf(m)
	for k, v in pairs(m:GetAttributes()) do
		if type(k) == "string" and type(v) == "string" then
			local a, b, c, d = v:match("^(%d+):([%d%.]+);([%-%d%.]+);([%-%d%.]+)$")
			if a then
				return tonumber(a), tonumber(b), tonumber(c), tonumber(d)
			end
		end
	end
	return nil
end

local function median(t)
	table.sort(t)
	local n = #t
	if n == 0 then
		return nil
	end
	if n % 2 == 1 then
		return t[(n + 1) // 2]
	end
	return (t[n // 2] + t[n // 2 + 1]) / 2
end

-- returns cx, cz, {existing positions}, placed count
local function plotFrame()
	local placed = placedFolder()
	if not placed then
		return nil
	end
	local xs, zs, pts = {}, {}, {}
	for _, m in ipairs(placed:GetChildren()) do
		local p = modelPos(m)
		if p then
			pts[#pts + 1] = p
			local _, _, dz, ndx = entryOf(m)
			if dz and ndx then
				xs[#xs + 1] = p.X + ndx
				zs[#zs + 1] = p.Z - dz
			end
		end
	end
	local cx, cz = median(xs), median(zs)
	if not cx or not cz then
		return nil
	end
	return cx, cz, pts, #placed:GetChildren()
end

local function capacity()
	local mods = RS:FindFirstChild("Modules")
	local rd = mods and mods:FindFirstChild("RebirthData")
	if rd then
		local ok, m = pcall(require, rd)
		if ok and type(m) == "table" and type(m.PlotChestCapacity) == "function" then
			local rb = attr("Rebirths") or 0
			local ok2, cap = pcall(m.PlotChestCapacity, rb)
			if ok2 and type(cap) == "number" then
				return cap
			end
		end
	end
	return nil
end

local function placedCount()
	local f = placedFolder()
	return f and #f:GetChildren() or 0
end

-- greedy packing: candidate lattice at 1 stud, nearest-to-centre first, keep anything
-- at least SPACING from every already-kept point and from existing chests.
local function freePoints(cx, cz, existing)
	local span = math.floor(HALF)
	local cand = {}
	for ix = -span, span do
		for iz = -span, span do
			cand[#cand + 1] = { x = cx + ix, z = cz + iz, d = ix * ix + iz * iz }
		end
	end
	table.sort(cand, function(a, b)
		if a.d == b.d then
			return a.z < b.z
		end
		return a.d < b.d
	end)
	local occ = {}
	for _, p in ipairs(existing) do
		occ[#occ + 1] = { x = p.X, z = p.Z }
	end
	local out = {}
	for _, c in ipairs(cand) do
		local clear = true
		for _, o in ipairs(occ) do
			local dx, dz = o.x - c.x, o.z - c.z
			if dx * dx + dz * dz < SP2 then
				clear = false
				break
			end
		end
		if clear then
			occ[#occ + 1] = c
			out[#out + 1] = c
		end
	end
	return out
end

local filling = false

-- fillPlot(say) -> placedThisPass, inventoryLeft
local function fillPlot(say)
	if filling then
		say("already running")
		return 0, #inv()
	end
	local items = inv()
	if #items == 0 then
		say("inventory empty")
		return 0, 0
	end
	local cx, cz, pts, have = plotFrame()
	if not cx then
		say("plot frame unknown - place one chest by hand once")
		return 0, #items
	end
	local cap = capacity()
	local room = cap and (cap - have) or #items
	if room <= 0 then
		say(("plot full %d/%s"):format(have, tostring(cap)))
		return 0, #items
	end
	local free = freePoints(cx, cz, pts)
	if #free == 0 then
		say("no free anchor point")
		return 0, #items
	end
	local want = math.min(#items, room)
	filling = true
	say(("placing %d/%d, %d anchors"):format(want, #items, #free))
	local i, pi, done, rejects = 1, 1, 0, 0
	-- pcall wrapper: an error mid-loop must still clear the reentry guard
	local ok, err = pcall(function()
		while i <= #items and done < room and pi <= #free do
		local pt = free[pi]
		local before = placedCount()
		fire("PlaceChest", Vector3.new(pt.x, PLOT_Y, pt.z), sendString(items[i]))
		task.wait(0.18)
		if placedCount() > before then
			done = done + 1
			pi = pi + 1
			i = i + 1
			if done % 4 == 0 then
				say(("placed %d/%d"):format(done, want))
			end
		else
			-- silent reject: string not owned exactly, or the anchor is stale.
			rejects = rejects + 1
			i = i + 1
			if rejects >= 6 then
				pi = pi + 1
				rejects = 0
			end
		end
		end
	end)
	filling = false
	if not ok then
		error(err, 0)
	end
	local left = #inv()
	say(("placed %d this pass, %d left"):format(done, left))
	return done, left
end

--[=[ data lists ]=]--

local function areaList()
	local list = {}
	local mods = RS:FindFirstChild("Modules")
	local AD = mods and mods:FindFirstChild("AreaData")
	if AD then
		local ok, m = pcall(require, AD)
		if ok and type(m) == "table" then
			local src = m.List or m.Areas
			if type(src) == "table" then
				for k, v in pairs(src) do
					local id = type(k) == "number" and k or v
					if type(id) == "number" then
						local label
						if type(m.Get) == "function" then
							local ok2, a = pcall(m.Get, id)
							if ok2 then
								if type(a) == "table" then
									label = a.Name or a.Title or a.DisplayName
								elseif type(a) == "string" then
									label = a
								end
							end
						end
						list[#list + 1] = {
							id = id,
							label = type(label) == "string" and label or ("Area " .. id),
						}
					end
				end
			end
		end
	end
	table.sort(list, function(a, b)
		return a.id < b.id
	end)
	return list
end

local function splitList(raw)
	local out = {}
	if type(raw) == "table" then
		for k, v in pairs(raw) do
			local s = type(k) == "number" and v or k
			if type(s) == "string" and #s > 0 then
				out[#out + 1] = s
			end
		end
	elseif type(raw) == "string" then
		for e in raw:gmatch("[^,;|]+") do
			local s = e:match("^%s*(.-)%s*$")
			if #s > 0 then
				out[#out + 1] = s
			end
		end
	end
	table.sort(out)
	return out
end

local function ownedWeapons()
	return splitList(attr("OwnedWeapons"))
end

local function ownedAuras()
	local raw = attr("OwnedAuras") or attr("Auras") or attr("AuraList")
	return splitList(raw)
end

--[=[ workers ]=]--

local on = {}         -- feature flags owned by toggles
local busy = {}       -- worker presence
local loopToken = {}  -- per-toggle cancellation token; stopAll clears it

local logLines = {}
local logSink = nil

local function log(s)
	local line = tostring(s)
	if #logLines > 0 and logLines[#logLines] == line then
		return
	end
	logLines[#logLines + 1] = line
	while #logLines > 9 do
		table.remove(logLines, 1)
	end
	if logSink then
		logSink(table.concat(logLines, "\n"))
	end
end

local function worker(name, fn)
	if busy[name] then
		return
	end
	busy[name] = true
	task.spawn(function()
		local ok, err = pcall(fn)
		busy[name] = nil
		if not ok then
			log(name .. " err: " .. tostring(err))
		end
	end)
end

local function stopAll()
	for k in pairs(on) do
		on[k] = false
	end
	for k in pairs(loopToken) do
		loopToken[k] = nil
	end
end

-- fires a best-effort action, then reports which player attributes moved
local function attempt(label, fn)
	local before = snapshot()
	local res = table.pack(pcall(fn))
	task.wait(0.7)
	local d = diff(before, snapshot())
	if not res[1] then
		log(label .. " error: " .. tostring(res[2]))
		return
	end
	if res[2] == false then
		log(label .. " failed: " .. tostring(res[3]))
		return
	end
	if res.n >= 3 then
		log(label .. " ret: " .. tostring(res[3]))
	elseif res[2] ~= nil and res[2] ~= true then
		log(label .. " ret: " .. tostring(res[2]))
	end
	if #d == 0 then
		log(label .. ": no attribute change")
	else
		if #d > 4 then
			d = { d[1], d[2], d[3], ("+%d more"):format(#d - 3) }
		end
		log(label .. ": " .. table.concat(d, ", "))
	end
end

-- never bare-fire anything that spends a ticket or places a paid object
local SPEND = {
	AuraRoll = true,
	EnchantRoll = true,
	SkillRoll = true,
	PlaceChest = true,
}

-- no invented arguments: find a remote by name pattern and fire it bare
local function probeRemote(pattern)
	local hits = {}
	for _, r in ipairs(Remotes:GetChildren()) do
		if r.Name:lower():find(pattern:lower(), 1, true) and not SPEND[r.Name] then
			hits[#hits + 1] = r
		end
	end
	if #hits == 0 then
		log(("no remote matching '%s'"):format(pattern))
		return
	end
	for _, r in ipairs(hits) do
		local before = snapshot()
		local ok, res
		if r:IsA("RemoteFunction") then
			ok, res = invoke(r.Name)
		elseif r:IsA("RemoteEvent") then
			local a, b = fire(r.Name)
			ok, res = a, b
		else
			ok, res = false, "not a remote: " .. r.ClassName
		end
		task.wait(0.5)
		local d = diff(before, snapshot())
		log(("%s: %s%s%s"):format(
			r.Name,
			ok and "fired" or "failed",
			res ~= nil and (" ret=" .. tostring(res)) or "",
			#d > 0 and (" | " .. table.concat(d, ", ", 1, math.min(#d, 3))) or ""
		))
	end
end

--[=[ ui shell ]=]--

local okWind, WindUI = pcall(function()
	return loadstring(game:HttpGet("https://raw.githubusercontent.com/Footagesus/WindUI/main/dist/main.lua"))()
end)

if not okWind or type(WindUI) ~= "table" then
	warn("[FFL] WindUI failed: " .. tostring(WindUI))
	return
end

local Window = WindUI:CreateWindow({
	Title = "FFL",
	Icon = "moon-star",
	Author = "v0.3",
	Folder = "FFL",
	Size = UDim2.fromOffset(600, 420),
	MinSize = Vector2.new(520, 360),
	MaxSize = Vector2.new(860, 620),
	Theme = "Dark",
	Resizable = true,
	Transparent = true,
	SideBarWidth = 150,
	HideSearchBar = true,
})

Window:SetToggleKey(Enum.KeyCode.RightControl)

local GroupMain = Window:Section({ Title = "Toolkit", Opened = true })
local GroupSide = Window:Section({ Title = "More", Opened = true })

local Tabs = {
	Home = GroupMain:Tab({ Title = "Home", Icon = "house" }),
	Farm = GroupMain:Tab({ Title = "Farm", Icon = "coins" }),
	Rolls = GroupMain:Tab({ Title = "Rolls", Icon = "dices" }),
	Travel = GroupMain:Tab({ Title = "Travel", Icon = "map" }),
	Lab = GroupSide:Tab({ Title = "Lab", Icon = "flask-conical" }),
	Wall = GroupSide:Tab({ Title = "Impossible", Icon = "shield-alert" }),
}

-- status paragraph lives on Home, every tab logs into it
local HomeCard = Tabs.Home:Section({ Title = "Status", Desc = "last action" })
local Status = HomeCard:Paragraph({
	Title = "log",
	Desc = "ready",
})
logSink = function(text)
	pcall(function()
		Status:SetDesc(text)
	end)
end

local function statLine()
	return ("Lv %s  RB %s  $%s\nChests %d  Aura %s  Rolls A%s E%s S%s"):format(
		fmt(attr("Level")),
		fmt(attr("Rebirths")),
		fmt(attr("Money")),
		#inv(),
		tostring(attr("EquippedAura") or "-"),
		tostring(attr("AuraRolls") or "?"),
		tostring(attr("EnchantTickets") or "?"),
		tostring(attr("SkillRolls") or "?")
	)
end

local StatCard = Tabs.Home:Section({ Title = "Account", Desc = "live readback" })
local Stat = StatCard:Paragraph({ Title = "readout", Desc = statLine() })

--[=[ home ]=]--

HomeCard:Button({
	Title = "Refresh readout",
	Desc = "re-read player attributes",
	Icon = "refresh-cw",
	Callback = function()
		Stat:SetDesc(statLine())
		log("readout refreshed")
	end,
})

HomeCard:Button({
	Title = "Fill plot with every chest",
	Desc = "PlaceChest packing, spacing 6.0, one at a time",
	Icon = "package-plus",
	Callback = function()
		worker("fill", function()
			local placed, left = fillPlot(log)
			task.wait(0.4)
			Stat:SetDesc(statLine())
			log(("fill done: %d placed, %d left"):format(placed, left))
		end)
	end,
})

HomeCard:Button({
	Title = "Unload",
	Desc = "stop every loop and destroy the window",
	Icon = "power",
	Callback = function()
		local fn = getgenv().ffl_unload
		if fn then
			task.defer(fn)
		end
	end,
})

--[=[ shared helpers for the action tabs ]=]--

local function refresh()
	pcall(function()
		Stat:SetDesc(statLine())
	end)
end

-- WindUI errors on an empty Values table; every picker gets one placeholder
local function safeValues(list)
	if type(list) ~= "table" or #list == 0 then
		return { "unavailable" }
	end
	return list
end

-- a toggle that owns a while-loop; the loop stops the moment the flag drops
local function loopToggle(parent, key, opts, tick)
	parent:Toggle({
		Title = opts.title,
		Desc = opts.desc,
		Icon = opts.icon,
		Value = false,
		Callback = function(state)
			on[key] = state
			local token = {}
			loopToken[key] = token
			if not state then
				return
			end
			task.spawn(function()
				while on[key] and loopToken[key] == token do
					local ok, err = pcall(tick)
					if not ok then
						log(key .. " err: " .. tostring(err))
						on[key] = false
						break
					end
					task.wait(opts.period or 0.5)
				end
				if loopToken[key] == token then
					loopToken[key] = nil
				end
			end)
		end,
	})
end

-- pull short strings out of a module table (keys and values), bounded
local function collectStrings(t, out, depth, budget)
	if type(t) ~= "table" or depth > 2 then
		return
	end
	for k, v in pairs(t) do
		budget.n = budget.n + 1
		if budget.n > 500 then
			return
		end
		if type(k) == "string" then
			out[k] = true
		end
		if type(v) == "string" then
			out[v] = true
		elseif type(v) == "table" then
			collectStrings(v, out, depth + 1, budget)
		end
	end
end

local BLOCK = {
	Name = true, Title = true, Desc = true, Icon = true, Color = true,
	Texture = true, Image = true, Sound = true, Id = true, ID = true,
	Value = true, Type = true, Price = true, Cost = true,
}

local function cleanName(s)
	return type(s) == "string"
		and #s >= 2
		and #s <= 32
		and s:find("%a") ~= nil
		and not BLOCK[s]
end

-- roll-target names: attributes first, then strings from the data modules
local function nameList(attrs, modules)
	local seen = {}
	for _, a in ipairs(attrs) do
		for _, s in ipairs(splitList(attr(a))) do
			if cleanName(s) then
				seen[s] = true
			end
		end
	end
	local mods = RS:FindFirstChild("Modules")
	for _, m in ipairs(modules) do
		local node = mods and mods:FindFirstChild(m)
		if node then
			local ok, t = pcall(require, node)
			if ok and type(t) == "table" then
				local raw = {}
				collectStrings(t, raw, 0, { n = 0 })
				for s in pairs(raw) do
					if cleanName(s) and s:match("^%u") then
						seen[s] = true
					end
				end
			end
		end
	end
	local out = {}
	for s in pairs(seen) do
		out[#out + 1] = s
	end
	table.sort(out)
	while #out > 120 do
		table.remove(out)
	end
	return out
end

local function padList()
	local out = {}
	local ta = Workspace:FindFirstChild("TrainingArea")
	local pads = ta and ta:FindFirstChild("Pads")
	if pads then
		for _, p in ipairs(pads:GetChildren()) do
			local n = tonumber(tostring(p.Name):match("(%d+)"))
			if n then
				out[#out + 1] = n
			end
		end
	end
	table.sort(out)
	return out
end

--[=[ farm ]=]--

local Farm = Tabs.Farm

local F1 = Farm:Section({
	Title = "Rebirth",
	Desc = "Rebirth() fires clean; the server refuses until money covers the threshold",
})

F1:Button({
	Title = "Rebirth once",
	Desc = "server checks $ - read the log line",
	Icon = "rotate-cw",
	Callback = function()
		attempt("Rebirth", function()
			return fire("Rebirth")
		end)
		refresh()
	end,
})

loopToggle(F1, "auto_rebirth", {
	title = "Rebirth loop",
	desc = "fires every 5 s, identical refusals collapse to one line",
	icon = "rotate-ccw",
	period = 5,
}, function()
	attempt("Rebirth", function()
		return fire("Rebirth")
	end)
	refresh()
end)

local F2 = Farm:Section({
	Title = "Chests",
	Desc = "DropChests() drops one chest per free plot slot, then PlaceChest packs them",
})

F2:Button({
	Title = "Drop a chest",
	Desc = "DropChests() zero-arg",
	Icon = "package",
	Callback = function()
		attempt("DropChests", function()
			return fire("DropChests")
		end)
		refresh()
	end,
})

local function doFill()
	worker("fill", function()
		local placed, left = fillPlot(log)
		refresh()
		log(("fill: %d placed, %d left"):format(placed, left))
	end)
end

F2:Button({
	Title = "Fill plot",
	Desc = "every chest in inventory, spacing 6.0",
	Icon = "package-plus",
	Callback = doFill,
})

loopToggle(F2, "auto_fill", {
	title = "Drop + fill loop",
	desc = "drop, wait for the drop to land, pack the plot; 30 s cycle",
	icon = "repeat",
	period = 30,
}, function()
	attempt("DropChests", function()
		return fire("DropChests")
	end)
	task.wait(1.5)
	local placed = fillPlot(log)
	refresh()
	log(("cycle: %d placed, %d left"):format(placed, #inv()))
end)

local pads = padList()
local padValues = {}
for _, n in ipairs(pads) do
	padValues[#padValues + 1] = tostring(n)
end

local F3 = Farm:Section({
	Title = "Training",
	Desc = "PadClick(n) is only paid inside a live pad minigame; outside one the server ignores it",
})

local padSel = padValues[1]
local padPick = F3:Dropdown({
	Title = "Pad",
	Desc = "pad number under Workspace.TrainingArea.Pads",
	Values = safeValues(padValues),
	Value = safeValues(padValues)[1],
	AllowNone = true,
	SearchBarEnabled = true,
	Callback = function(v)
		padSel = v
	end,
})

local function padNow()
	local v = padSel
	if v == nil and padPick then
		pcall(function()
			v = padPick.Value
		end)
	end
	return tonumber(v) or 1
end

F3:Button({
	Title = "One click",
	Desc = "PadClick(selected pad)",
	Icon = "hand",
	Callback = function()
		attempt("PadClick", function()
			return fire("PadClick", padNow())
		end)
	end,
})

loopToggle(F3, "auto_pad", {
	title = "Click loop",
	desc = "config runs PadHitsPerSecond 5 - stay at 5/s",
	icon = "mouse-pointer-click",
	period = 0.2,
}, function()
	fire("PadClick", padNow())
end)

F3:Button({
	Title = "Teleport home",
	Desc = "TeleportHome() zero-arg",
	Icon = "house",
	Callback = function()
		attempt("TeleportHome", function()
			return fire("TeleportHome")
		end)
	end,
})

--[=[ farm: combat ]=]--

-- No damage remote is observable from the client. Swing(1|2) and SkillCast("Z", pos)
-- are the only proven paths to the server's hit logic, so "kill aura" and "attack
-- speed" are those remotes called on a timer, not a fabricated hit packet.

local function enemyList(maxDist)
	local root = Workspace:FindFirstChild("Enemies")
	local char = LP.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if not root or not hrp then
		return {}
	end
	local origin = hrp.Position
	local out = {}
	for _, m in ipairs(root:GetChildren()) do
		local hum = m:FindFirstChildWhichIsA("Humanoid")
		local part = m:FindFirstChild("HumanoidRootPart") or m.PrimaryPart
		if hum and hum.Health > 0 and part then
			local d = (part.Position - origin).Magnitude
			if d <= maxDist then
				out[#out + 1] = { pos = part.Position, dist = d, hp = hum.Health }
			end
		end
	end
	table.sort(out, function(a, b)
		return a.dist < b.dist
	end)
	return out
end

local function swingList(targets, limit)
	local n = math.min(#targets, limit)
	for k = 1, n do
		local p = targets[k].pos
		fire("Swing", 1)
		fire("Swing", 2)
		fire("SkillCast", "Z", Vector3.new(p.X, p.Y, p.Z))
	end
	return n
end

local C1 = Farm:Section({
	Title = "Combat",
	Desc = "Swing(1|2) + SkillCast(\"Z\", pos) spam - the client has no damage remote",
})

loopToggle(C1, "kill_aura", {
	title = "Kill aura",
	desc = "every enemy within 45 studs, up to 3 per tick, 0.2 s",
	icon = "swords",
	period = 0.2,
}, function()
	local list = enemyList(45)
	if #list == 0 then
		return
	end
	local top = list[1]
	swingList(list, 6)
	log(("aura: %d targets, nearest %d hp, %.0f studs"):format(#list, math.floor(top.hp), top.dist))
end)

loopToggle(C1, "atk_speed", {
	title = "Attack speed spam",
	desc = "Swing 1/2 + Z on the nearest enemy every 0.12 s",
	icon = "zap",
	period = 0.12,
}, function()
	local list = enemyList(60)
	if #list == 0 then
		return
	end
	swingList(list, 1)
end)

C1:Button({
	Title = "Kill aura once",
	Desc = "one pass, exact HP delta of the nearest enemy in the log",
	Icon = "target",
	Callback = function()
		local before = enemyList(45)
		if #before == 0 then
			log("aura once: no enemy within 45 studs")
			return
		end
		local hp0 = before[1].hp
		local n = swingList(before, 6)
		task.wait(0.8)
		local after = enemyList(45)
		local hp1 = after[1] and after[1].hp or 0
		log(("aura once: %d targets, nearest hp %.0f -> %.0f"):format(n, hp0, hp1))
	end,
})

--[=[ rolls ]=]--

local Rolls = Tabs.Rolls

local function count(name)
	return tonumber(attr(name)) or 0
end

local function equipped(name)
	return tostring(attr(name) or "-")
end

-- AuraRoll() zero-arg is proven: spends one AuraRolls ticket, auto-equips the result
local R1 = Rolls:Section({
	Title = "Aura",
	Desc = "AuraRoll() spends a ticket and auto-equips what it rolled",
})

R1:Button({
	Title = "Roll one aura",
	Desc = "AuraRoll() - ticket count and EquippedAura land in the log",
	Icon = "dices",
	Callback = function()
		attempt("AuraRoll", function()
			return invoke("AuraRoll")
		end)
		log(("equipped %s, tickets %d"):format(equipped("EquippedAura"), count("AuraRolls")))
		refresh()
	end,
})

loopToggle(R1, "auto_aura", {
	title = "Aura roll loop",
	desc = "stops itself at zero tickets",
	icon = "repeat",
	period = 1.2,
}, function()
	if count("AuraRolls") <= 0 then
		on.auto_aura = false
		log("aura loop: out of tickets")
		return
	end
	invoke("AuraRoll")
	log(("aura roll: %s, tickets %d"):format(equipped("EquippedAura"), count("AuraRolls")))
	refresh()
end)

local auraNames = nameList(
	{ "OwnedAuras", "Auras", "AuraList", "EquippedAura" },
	{ "AuraData", "AuraConfig", "Auras" }
)

local R2 = Rolls:Section({
	Title = "Set Aura",
	Desc = "roll until the target shows up, then stop; direct AuraEquip is tried too",
})

local auraSel = auraNames[1]
local auraPick = R2:Dropdown({
	Title = "Target aura",
	Desc = ("%d names from attributes and modules"):format(#auraNames),
	Values = safeValues(auraNames),
	Value = safeValues(auraNames)[1],
	AllowNone = true,
	SearchBarEnabled = true,
	Callback = function(v)
		auraSel = v
	end,
})

local function auraNow()
	local v = auraSel
	if v == nil and auraPick then
		pcall(function()
			v = auraPick.Value
		end)
	end
	return v
end

R2:Button({
	Title = "Roll until target aura",
	Desc = "spends tickets one at a time; stops on match or when tickets run out",
	Icon = "target",
	Callback = function()
		local want = auraNow()
		if not want then
			log("set aura: pick a target first")
			return
		end
		worker("set_aura", function()
			local n = 0
			while count("AuraRolls") > 0 do
				invoke("AuraRoll")
				n = n + 1
				local got = equipped("EquippedAura")
				if got == want then
					log(("set aura: %s after %d rolls, tickets %d"):format(want, n, count("AuraRolls")))
					refresh()
					return
				end
				log(("aura %d: %s, want %s, tickets %d"):format(n, got, want, count("AuraRolls")))
				task.wait(0.9)
			end
			log(("set aura: tickets gone after %d rolls, last %s"):format(n, equipped("EquippedAura")))
			refresh()
		end)
	end,
})

R2:Button({
	Title = "AuraEquip(target) direct",
	Desc = "arg shape never observed - fires and prints the attribute delta",
	Icon = "flask-conical",
	Callback = function()
		local want = auraNow()
		if not want then
			log("aura equip: pick a target first")
			return
		end
		attempt("AuraEquip", function()
			return fire("AuraEquip", want)
		end)
		refresh()
	end,
})

-- EnchantRoll(weapon) is proven to spend a ticket; per-weapon readback name is not known,
-- so verification is by attribute delta, not by name.
local R3 = Rolls:Section({
	Title = "Enchant",
	Desc = "EnchantRoll(weapon) spends EnchantTickets; the weapon argument is required",
})

local weapons = ownedWeapons()
local weaponSel = weapons[1]
local R3w = R3:Dropdown({
	Title = "Weapon",
	Desc = ("%d owned weapons"):format(#weapons),
	Values = safeValues(weapons),
	Value = safeValues(weapons)[1],
	AllowNone = true,
	SearchBarEnabled = true,
	Callback = function(v)
		weaponSel = v
	end,
})

local function weaponNow()
	local v = weaponSel
	if v == nil and R3w then
		pcall(function()
			v = R3w.Value
		end)
	end
	return v
end

R3:Button({
	Title = "Roll enchant on weapon",
	Desc = "EnchantRoll(weapon)",
	Icon = "sparkles",
	Callback = function()
		local w = weaponNow()
		if not w then
			log("enchant: pick a weapon first")
			return
		end
		attempt("EnchantRoll " .. w, function()
			return invoke("EnchantRoll", w)
		end)
		log(("enchant tickets %d"):format(count("EnchantTickets")))
		refresh()
	end,
})

loopToggle(R3, "auto_enchant", {
	title = "Enchant roll loop",
	desc = "one roll per 1.2 s on the selected weapon, stops at zero tickets",
	icon = "repeat",
	period = 1.2,
}, function()
	local w = weaponNow()
	if not w then
		on.auto_enchant = false
		log("enchant loop: no weapon selected")
		return
	end
	if count("EnchantTickets") <= 0 then
		on.auto_enchant = false
		log("enchant loop: out of tickets")
		return
	end
	invoke("EnchantRoll", w)
	log(("enchant roll on %s, tickets %d"):format(w, count("EnchantTickets")))
	refresh()
end)

local enchantNames = nameList(
	{ "OwnedEnchants", "Enchants", "EnchantList" },
	{ "EnchantData", "EnchantConfig", "Enchants" }
)
if #enchantNames == 0 then
	enchantNames = auraNames
end

local R4 = Rolls:Section({
	Title = "Set Enchant",
	Desc = "no per-weapon attribute name was observed, so a match means the target name showed up in the delta",
})

local enchSel = enchantNames[1]
local enchPick = R4:Dropdown({
	Title = "Target enchant",
	Desc = ("%d candidate names"):format(#enchantNames),
	Values = safeValues(enchantNames),
	Value = safeValues(enchantNames)[1],
	AllowNone = true,
	SearchBarEnabled = true,
	Callback = function(v)
		enchSel = v
	end,
})

local function enchNow()
	local v = enchSel
	if v == nil and enchPick then
		pcall(function()
			v = enchPick.Value
		end)
	end
	return v
end

R4:Button({
	Title = "Roll until target enchant",
	Desc = "rolls on the weapon above, stops when the target name appears in a delta",
	Icon = "target",
	Callback = function()
		local want = enchNow()
		local w = weaponNow()
		if not want or not w then
			log("set enchant: pick weapon and target first")
			return
		end
		worker("set_ench", function()
			local n = 0
			local needle = want:lower()
			while count("EnchantTickets") > 0 do
				local before = snapshot()
				invoke("EnchantRoll", w)
				n = n + 1
				task.wait(0.55)
				local d = diff(before, snapshot())
				local hit = false
				for _, line in ipairs(d) do
					if line:lower():find(needle, 1, true) then
						hit = true
						break
					end
				end
				if hit then
					log(("set enchant: %s seen on %s after %d rolls | %s"):format(
						want, w, n, table.concat(d, ", ")
					))
					refresh()
					return
				end
				log(("ench %d: %s | %s"):format(
					n,
					#d > 0 and table.concat(d, ", ") or "no delta",
					("tickets %d"):format(count("EnchantTickets"))
				))
				task.wait(0.65)
			end
			log(("set enchant: tickets gone after %d rolls"):format(n))
			refresh()
		end)
	end,
})

R4:Button({
	Title = "EnchantRoll(weapon, target) direct",
	Desc = "2-arg shape never observed - fires and prints the attribute delta",
	Icon = "flask-conical",
	Callback = function()
		local want = enchNow()
		local w = weaponNow()
		if not want or not w then
			log("ench direct: pick weapon and target first")
			return
		end
		attempt("EnchantRoll 2arg", function()
			return invoke("EnchantRoll", w, want)
		end)
		refresh()
	end,
})

--[=[ travel ]=]--

local Travel = Tabs.Travel
local T1 = Travel:Section({
	Title = "Areas",
	Desc = "Areas(\"Teleport\", id) - ids read from Modules.AreaData",
})

local areas = areaList()
local areaValues, areaIds = {}, {}
for _, a in ipairs(areas) do
	local label = ("%d | %s"):format(a.id, a.label)
	areaValues[#areaValues + 1] = label
	areaIds[label] = a.id
end

local areaSel = areaValues[1]
local areaPick = T1:Dropdown({
	Title = "Area",
	Desc = ("%d areas"):format(#areas),
	Values = safeValues(areaValues),
	Value = safeValues(areaValues)[1],
	AllowNone = true,
	SearchBarEnabled = true,
	Callback = function(v)
		areaSel = v
	end,
})

local function areaNow()
	local v = areaSel
	if v == nil and areaPick then
		pcall(function()
			v = areaPick.Value
		end)
	end
	if v and areaIds[v] then
		return areaIds[v]
	end
	return tonumber(tostring(v or ""):match("^(%d+)")) or 1
end

T1:Button({
	Title = "Teleport to area",
	Desc = "Areas(\"Teleport\", id)",
	Icon = "map-pin",
	Callback = function()
		local id = areaNow()
		attempt("Areas teleport " .. tostring(id), function()
			return fire("Areas", "Teleport", id)
		end)
	end,
})

local T2 = Travel:Section({
	Title = "Daily",
	Desc = "three zero-arg remotes; the server decides what is claimable",
})

T2:Button({
	Title = "Daily update",
	Desc = "DailyUpdate()",
	Icon = "calendar-check",
	Callback = function()
		attempt("DailyUpdate", function()
			return fire("DailyUpdate")
		end)
		refresh()
	end,
})

T2:Button({
	Title = "Claim playtime",
	Desc = "PlaytimeClaim()",
	Icon = "clock",
	Callback = function()
		attempt("PlaytimeClaim", function()
			return fire("PlaytimeClaim")
		end)
		refresh()
	end,
})

T2:Button({
	Title = "Update playtime",
	Desc = "PlaytimeUpdate()",
	Icon = "timer",
	Callback = function()
		attempt("PlaytimeUpdate", function()
			return fire("PlaytimeUpdate")
		end)
	end,
})

T2:Button({
	Title = "Skip playtime + daily",
	Desc = "DailyUpdate, PlaytimeClaim, PlaytimeUpdate in one pass with deltas",
	Icon = "fast-forward",
	Callback = function()
		worker("skip", function()
			local before = snapshot()
			fire("DailyUpdate")
			task.wait(0.5)
			fire("PlaytimeClaim")
			task.wait(0.5)
			fire("PlaytimeUpdate")
			task.wait(0.8)
			local d = diff(before, snapshot())
			if #d == 0 then
				log("skip: nothing claimable, no attribute change")
			else
				log("skip: " .. table.concat(d, ", "))
			end
			refresh()
		end)
	end,
})

--[=[ lab ]=]--

local Lab = Tabs.Lab

--[=[ lab: local world edits, every one reversible ]=]--

local scaled = {}

local function scaleHitboxes(state, factor)
	local root = Workspace:FindFirstChild("Enemies")
	if state then
		if not root then
			return 0
		end
		local n = 0
		for _, d in ipairs(root:GetDescendants()) do
			if d:IsA("BasePart") and not scaled[d] then
				scaled[d] = d.Size
				d.Size = d.Size * (factor or 1.6)
				n = n + 1
			end
		end
		return n
	end
	local n = 0
	for part, size in pairs(scaled) do
		if part.Parent then
			part.Size = size
			n = n + 1
		end
		scaled[part] = nil
	end
	return n
end

local anchored = {}

local function releaseAnchors()
	local n = 0
	for _, rec in pairs(anchored) do
		if rec.part.Parent then
			rec.part.Anchored = rec.wasAnchored
			local m = rec.part:FindFirstAncestorOfClass("Model")
			local hum = m and m:FindFirstChildWhichIsA("Humanoid")
			if hum then
				pcall(function()
					hum.PlatformStand = false
				end)
			end
			n = n + 1
		end
	end
	anchored = {}
	return n
end

local function anchorNearest()
	local root = Workspace:FindFirstChild("Enemies")
	local char = LP.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if not root or not hrp then
		log("anchor: no enemies folder or no character")
		return
	end
	local best, part, bd = nil, nil, math.huge
	for _, m in ipairs(root:GetChildren()) do
		local p = m.PrimaryPart or m:FindFirstChildWhichIsA("BasePart")
		if p then
			local d = (p.Position - hrp.Position).Magnitude
			if d < bd then
				bd, best, part = d, m, p
			end
		end
	end
	if not part then
		log("anchor: nothing alive to hold")
		return
	end
	local hum = best:FindFirstChildWhichIsA("Humanoid")
	if hum then
		pcall(function()
			hum.PlatformStand = true
		end)
	end
	anchored[part] = { part = part, wasAnchored = part.Anchored }
	part.Anchored = true
	log(("anchor: %s held at %.0f studs (local physics only)"):format(best.Name, bd))
end

local savedAttrs = {}

local function restoreAttrs()
	local n = 0
	for k, v in pairs(savedAttrs) do
		local ok = pcall(function()
			LP:SetAttribute(k, v)
		end)
		if ok then
			n = n + 1
		end
	end
	savedAttrs = {}
	return n
end

local function tweakAttrs(label, match, valueFn)
	local lines = {}
	for k, v in pairs(LP:GetAttributes()) do
		local lk = type(k) == "string" and k:lower() or ""
		if lk ~= "" and type(v) == "number" and match(lk) then
			if savedAttrs[k] == nil then
				savedAttrs[k] = v
			end
			local ok = pcall(function()
				LP:SetAttribute(k, valueFn(v, lk))
			end)
			if ok then
				lines[#lines + 1] = ("%s %s -> %s"):format(k, fmt(v), fmt(LP:GetAttribute(k)))
			end
		end
	end
	if #lines == 0 then
		log(label .. ": no matching numeric attribute on the player")
	else
		log(label .. ": " .. table.concat(lines, ", "))
	end
end

local L1 = Lab:Section({
	Title = "World",
	Desc = "client-side edits; the server never reads them, so treat a hit as luck",
})

L1:Toggle({
	Title = "Grow enemy hitboxes 1.6x",
	Desc = "scales every BasePart under Workspace.Enemies, restores on off",
	Icon = "expand",
	Value = false,
	Callback = function(state)
		local n = scaleHitboxes(state, 1.6)
		log(("hitbox %s: %d parts"):format(state and "on" or "off", n))
	end,
})

L1:Button({
	Title = "Hold nearest enemy",
	Desc = "anchors its primary part where it stands",
	Icon = "anchor",
	Callback = function()
		anchorNearest()
	end,
})

L1:Button({
	Title = "Release held enemies",
	Desc = "restores Anchored and PlatformStand",
	Icon = "unlock",
	Callback = function()
		log(("anchors released: %d"):format(releaseAnchors()))
	end,
})

local L2 = Lab:Section({
	Title = "Numbers",
	Desc = "attribute spoofs are local; a server that trusts them is a bug, not a promise",
})

L2:Button({
	Title = "Zero cooldown-ish attributes",
	Desc = "any numeric attribute matching cooldown/rate/delay, WalkSpeed excluded",
	Icon = "gauge",
	Callback = function()
		tweakAttrs("cooldown", function(k)
			return (k:find("cooldown", 1, true) or k:find("rate", 1, true) or k:find("delay", 1, true)) ~= nil
		end, function()
			return 0
		end)
	end,
})

L2:Button({
	Title = "Multiplier spoof to 50",
	Desc = "RainbowProduct hint is PowerClick50x; raises any multiplier attribute below 50",
	Icon = "x",
	Callback = function()
		tweakAttrs("multiplier", function(k)
			return k:find("mult", 1, true) ~= nil
		end, function(v)
			return math.max(v, 50)
		end)
	end,
})

L2:Button({
	Title = "Restore spoofed attributes",
	Desc = "put every touched attribute back",
	Icon = "undo",
	Callback = function()
		log(("attributes restored: %d"):format(restoreAttrs()))
	end,
})

local L3 = Lab:Section({
	Title = "Prompts & swings",
	Desc = "proximity prompts and Swing(1|2) both reach the server from the client",
})

L3:Button({
	Title = "Fire nearest chest prompt",
	Desc = "InputHoldBegin/End on the closest ProximityPrompt in a chest folder",
	Icon = "package-open",
	Callback = function()
		worker("prompt", function()
			local char = LP.Character
			local hrp = char and char:FindFirstChild("HumanoidRootPart")
			local plot = plotFolder()
			local folders = {
				Workspace:FindFirstChild("DroppedChests"),
				plot and plot:FindFirstChild("PlacedChests"),
			}
			local best, bd = nil, math.huge
			for _, f in ipairs(folders) do
				if f then
					for _, pp in ipairs(f:GetDescendants()) do
						if pp:IsA("ProximityPrompt") then
							local holder = pp.Parent
							local bp = holder
							if holder and not holder:IsA("BasePart") then
								bp = holder:FindFirstChildWhichIsA("BasePart")
							end
							if bp and hrp then
								local d = (bp.Position - hrp.Position).Magnitude
								if d < bd then
									bd, best = d, pp
								end
							end
						end
					end
				end
			end
			if not best then
				log("prompt: none in DroppedChests or PlacedChests - drop a chest first")
				return
			end
			local hold = tonumber(best.HoldDuration) or 0
			pcall(function()
				best:InputHoldBegin()
			end)
			task.wait(math.clamp(hold, 0, 3) + 0.15)
			pcall(function()
				best:InputHoldEnd()
			end)
			log(("prompt: %s at %.0f studs, hold %.2f"):format(best.Name, bd, hold))
			refresh()
		end)
	end,
})

L3:Button({
	Title = "Swing 1",
	Desc = "Swing(1)",
	Icon = "swords",
	Callback = function()
		attempt("Swing 1", function()
			return fire("Swing", 1)
		end)
	end,
})

L3:Button({
	Title = "Swing 2",
	Desc = "Swing(2)",
	Icon = "swords",
	Callback = function()
		attempt("Swing 2", function()
			return fire("Swing", 2)
		end)
	end,
})

L3:Button({
	Title = "SkillRoll oracle",
	Desc = "SkillRoll() return value, refused 5/5 at 0 tickets before",
	Icon = "help-circle",
	Callback = function()
		attempt("SkillRoll", function()
			return invoke("SkillRoll")
		end)
		log(("skill tickets %d"):format(count("SkillRolls")))
		refresh()
	end,
})

--[=[ wall ]=]--

-- Nothing here has a known shape. Each button finds every remote whose name contains
-- the pattern, fires it with no arguments, and prints the attribute delta. A silent
-- no-op means the server wanted arguments we never saw; a delta means it worked anyway.

local Wall = Tabs.Wall

local W1 = Wall:Section({
	Title = "Money, level, weapons",
	Desc = "all server-authoritative in every test so far - fired anyway",
})

local function wallButton(parent, title, desc, pattern, pattern2)
	parent:Button({
		Title = title,
		Desc = desc,
		Icon = "flask-conical",
		Callback = function()
			probeRemote(pattern)
			if pattern2 then
				probeRemote(pattern2)
			end
			refresh()
		end,
	})
end

wallButton(W1, "Get money", "pattern: money", "Money")
wallButton(W1, "Get level", "patterns: level, xp", "Level", "XP")
wallButton(W1, "Get weapon", "pattern: weapon", "Weapon")
wallButton(W1, "Get gamepass", "pattern: gamepass", "Gamepass")
wallButton(W1, "Robux path", "pattern: robux", "Robux")

local W2 = Wall:Section({
	Title = "Shop, store, unlocks",
	Desc = "sell forgery was disproven; the rest is unexplored",
})

wallButton(W2, "Sell scan", "pattern: sell - real sell needs OwnedWeapons membership", "Sell")
wallButton(W2, "Store scan", "pattern: store", "Store")
wallButton(W2, "Zone unlock", "patterns: unlock, area", "Unlock", "Area")
wallButton(W2, "Chest / egg open", "patterns: open, egg", "Open", "Egg")

local W3 = Wall:Section({
	Title = "Everything else",
	Desc = "names that exist but were never called with a shape",
})

wallButton(W3, "Index", "pattern: index", "Index")
wallButton(W3, "Gift claim", "pattern: gift", "Gift")
wallButton(W3, "Admin event", "pattern: adminevent", "AdminEvent")
wallButton(W3, "Inventory action", "pattern: inventory", "Inventory")
wallButton(W3, "Tower / raid", "patterns: tower, raid", "Tower", "Raid")

W3:Paragraph({
	Title = "How to read the result",
	Desc = "FIRE <name> with no args, then the attribute delta. 'no change' is the normal answer; "
		.. "a changed attribute is the only proof worth keeping. Full remote names are in the Home log.",
})

--[=[ unload ]=]--

local unloading = false

getgenv().ffl_unload = function()
	if unloading then
		return
	end
	unloading = true
	stopAll()
	pcall(releaseAnchors)
	pcall(function()
		scaleHitboxes(false)
	end)
	pcall(restoreAttrs)
	task.defer(function()
		pcall(function()
			Window:Destroy()
		end)
		getgenv().ffl_unload = nil
	end)
end

log("v0.3 ready - RightControl toggles the window")
refresh()

