-- ffl/main.lua - FIGHT FOR LOOT! toolkit | v0.2
-- loadstring(game:HttpGet("https://raw.githubusercontent.com/TheScripter101/roblox-scripts/main/ffl/main.lua"))()
-- proven only, no guessed args.
-- PlaceChest facts, measured:
--   FireServer(Vector3(worldX, anyY, worldZ), "<tier>:<mult>")
--   string must match a chest you own exactly - unowned tier or inflated mult rejects silently
--   Y is never validated - a chest fired 6 studs above the floor was accepted
--   must sit > 5.5 studs from every placed chest; 5.5 exactly is rejected
--   plot frame from PlacedChests entry "<tier>:<mult>;<ts>;<dz>;<ndx>":
--     cx = pivotX + ndx      cz = pivotZ - dz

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

local PLOT_Y = 1.84
local HALF = 16.5
local SPACING = 6.0
local SP2 = SPACING * SPACING

local function fire(name, ...)
	local r = Remotes:FindFirstChild(name)
	if not r then
		return false, "missing " .. name
	end
	-- '...' is not visible inside a nested closure in Luau; capture it first
	local argCount = select("#", ...)
	local args = { ... }
	local ok, err = pcall(function()
		r:FireServer(table.unpack(args, 1, argCount))
	end)
	return ok, err
end

local function inv()
	local out = {}
	for e in (LP:GetAttribute("Chests") or ""):gmatch("[^,]+") do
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
	local name = LP:GetAttribute("Plot")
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
			local rb = LP:GetAttribute("Rebirths") or 0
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
-- Lattice step is finer than SPACING on purpose - the resolver does the spacing, not the grid.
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

local function fillPlot(say)
	if filling then
		say("already running")
		return
	end
	local items = inv()
	if #items == 0 then
		say("inventory empty")
		return
	end
	local cx, cz, pts, have = plotFrame()
	if not cx then
		say("plot frame unknown - place one chest by hand once")
		return
	end
	local cap = capacity()
	local room = cap and (cap - have) or #items
	if room <= 0 then
		say(("plot full %d/%s"):format(have, tostring(cap)))
		return
	end
	local free = freePoints(cx, cz, pts)
	if #free == 0 then
		say("no free anchor point")
		return
	end
	local want = math.min(#items, room)
	filling = true
	say(("placing %d/%d, %d anchors"):format(want, #items, #free))
	local i, pi, done, rejects = 1, 1, 0, 0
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
	filling = false
	say(("placed %d this pass, %d left"):format(done, #inv()))
end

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

if getgenv().ffl_gui then
	pcall(function()
		getgenv().ffl_gui:Destroy()
	end)
end

local gui = Instance.new("ScreenGui")
gui.Name = "ffl_toolkit"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.Parent = LP:WaitForChild("PlayerGui")
getgenv().ffl_gui = gui

local main = Instance.new("Frame")
main.Size = UDim2.fromOffset(250, 392)
main.Position = UDim2.fromOffset(40, 120)
main.BackgroundColor3 = Color3.fromRGB(16, 16, 16)
main.BorderSizePixel = 0
main.Active = true
main.Draggable = true
main.Parent = gui

local stroke = Instance.new("UIStroke")
stroke.Color = Color3.fromRGB(44, 44, 46)
stroke.Parent = main

local corner = Instance.new("UICorner")
corner.CornerRadius = UDim.new(0, 8)
corner.Parent = main

local title = Instance.new("TextLabel")
title.Size = UDim2.new(1, -14, 0, 30)
title.Position = UDim2.fromOffset(14, 0)
title.BackgroundTransparency = 1
title.Font = Enum.Font.GothamMedium
title.Text = "FFL  v0.2"
title.TextColor3 = Color3.new(1, 1, 1)
title.TextSize = 14
title.TextXAlignment = Enum.TextXAlignment.Left
title.Parent = main

local stats = Instance.new("TextLabel")
stats.Size = UDim2.new(1, -14, 0, 14)
stats.Position = UDim2.fromOffset(14, 28)
stats.BackgroundTransparency = 1
stats.Font = Enum.Font.Gotham
stats.Text = ""
stats.TextColor3 = Color3.fromRGB(161, 161, 170)
stats.TextSize = 10
stats.TextXAlignment = Enum.TextXAlignment.Left
stats.Parent = main

local status = Instance.new("TextLabel")
status.Size = UDim2.new(1, -14, 0, 16)
status.Position = UDim2.fromOffset(14, 366)
status.BackgroundTransparency = 1
status.Font = Enum.Font.Gotham
status.Text = "ready"
status.TextColor3 = Color3.fromRGB(161, 161, 170)
status.TextSize = 11
status.TextXAlignment = Enum.TextXAlignment.Left
status.Parent = main

local function say(s)
	status.Text = s
	local mine = s
	task.delay(4, function()
		if status.Text == mine then
			status.Text = "ready"
		end
	end)
end

local scroll = Instance.new("ScrollingFrame")
scroll.Size = UDim2.new(1, -28, 1, -98)
scroll.Position = UDim2.fromOffset(14, 46)
scroll.BackgroundTransparency = 1
scroll.BorderSizePixel = 0
scroll.ScrollBarThickness = 3
scroll.ScrollBarImageColor3 = Color3.fromRGB(58, 58, 60)
scroll.CanvasSize = UDim2.new()
scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
scroll.Parent = main

local layout = Instance.new("UIListLayout")
layout.Padding = UDim.new(0, 6)
layout.SortOrder = Enum.SortOrder.LayoutOrder
layout.Parent = scroll

local function header(text, order)
	local l = Instance.new("TextLabel")
	l.Size = UDim2.new(1, 0, 0, 14)
	l.BackgroundTransparency = 1
	l.Font = Enum.Font.GothamMedium
	l.Text = text
	l.TextColor3 = Color3.fromRGB(161, 161, 170)
	l.TextSize = 10
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.LayoutOrder = order
	l.Parent = scroll
	return l
end

local function button(text, order, onClick, tall)
	local b = Instance.new("TextButton")
	b.Size = UDim2.new(1, 0, 0, tall and 34 or 26)
	b.BackgroundColor3 = Color3.fromRGB(42, 42, 44)
	b.BorderSizePixel = 0
	b.Font = Enum.Font.GothamMedium
	b.Text = text
	b.TextColor3 = Color3.new(1, 1, 1)
	b.TextSize = 12
	b.AutoButtonColor = true
	b.LayoutOrder = order
	b.Parent = scroll
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 6)
	c.Parent = b
	b.MouseButton1Click:Connect(onClick)
	return b
end

local function refresh()
	local n = placedCount()
	local cap = capacity()
	local items = inv()
	stats.Text = ("chests %d/%s   inv %d   rebirth %d   lvl %d"):format(
		n,
		tostring(cap or "?"),
		#items,
		LP:GetAttribute("Rebirths") or 0,
		LP:GetAttribute("Level") or 0
	)
end

header("PLOT", 1)

button("Fill plot from inventory", 2, function()
	refresh()
	task.spawn(fillPlot, say)
	task.delay(0.4, refresh)
end, true).TextColor3 = Color3.fromRGB(0, 145, 255)

button("Refresh readout", 3, function()
	refresh()
	say("readout refreshed")
end)

header("ACCOUNT", 4)

button("Rebirth  (server accepts bare, no confirm)", 5, function()
	local ok, err = fire("Rebirth")
	say(ok and "Rebirth fired" or ("fail: " .. tostring(err)))
	task.delay(0.6, refresh)
end)

button("Drop chests", 6, function()
	local ok, err = fire("DropChests")
	say(ok and "DropChests fired" or ("fail: " .. tostring(err)))
end)

button("Teleport home", 7, function()
	local ok, err = fire("TeleportHome")
	say(ok and "home" or ("fail: " .. tostring(err)))
end)

header("AREAS", 8)

local areas = areaList()
if #areas == 0 then
	for i = 1, 9 do
		areas[i] = { id = i, label = "Area " .. i }
	end
end

for i, a in ipairs(areas) do
	button(("%s  [%d]"):format(tostring(a.label), a.id), 100 + i, function()
		local ok, err = fire("Areas", "Teleport", a.id)
		say(ok and ("teleport -> " .. a.label) or ("fail: " .. tostring(err)))
	end)
end

refresh()
say(("loaded %d areas"):format(#areas))
