-- ffl/main.lua - FIGHT FOR LOOT! toolkit | v0.1 area teleport
-- loadstring(game:HttpGet("https://raw.githubusercontent.com/TheScripter101/roblox-scripts/main/ffl/main.lua"))()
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

local function fire(name, ...)
	local r = Remotes:FindFirstChild(name)
	if not r then
		return false, "missing"
	end
	-- '...' is not visible inside a nested closure in Luau; capture it first
	local argCount = select("#", ...)
	local args = { ... }
	local ok, err = pcall(function()
		r:FireServer(table.unpack(args, 1, argCount))
	end)
	return ok, err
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
					local label
					if type(m.Get) == "function" then
						local ok2, a = pcall(m.Get, id)
						if ok2 and type(a) == "table" then
							label = a.Name or a.Title or a.DisplayName
							if type(label) ~= "string" then
								label = nil
							end
						elseif ok2 and type(a) == "string" then
							label = a
						end
					end
					if type(id) == "number" then
						list[#list + 1] = { id = id, label = type(label) == "string" and label or ("Area " .. id) }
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
main.Size = UDim2.fromOffset(230, 300)
main.Position = UDim2.fromOffset(40, 120)
main.BackgroundColor3 = Color3.fromRGB(16, 16, 16)
main.BorderSizePixel = 0
main.Active = true
main.Draggable = true
main.Parent = gui

local stroke = Instance.new("UIStroke")
stroke.Color = Color3.fromRGB(44, 44, 46)
stroke.Parent = main

local title = Instance.new("TextLabel")
title.Size = UDim2.new(1, -12, 0, 30)
title.Position = UDim2.fromOffset(12, 0)
title.BackgroundTransparency = 1
title.Font = Enum.Font.GothamMedium
title.Text = "FFL  v0.1"
title.TextColor3 = Color3.new(1, 1, 1)
title.TextSize = 14
title.TextXAlignment = Enum.TextXAlignment.Left
title.Parent = main

local status = Instance.new("TextLabel")
status.Size = UDim2.new(1, -12, 0, 18)
status.Position = UDim2.fromOffset(12, 274)
status.BackgroundTransparency = 1
status.Font = Enum.Font.Gotham
status.Text = "ready"
status.TextColor3 = Color3.fromRGB(161, 161, 170)
status.TextSize = 11
status.TextXAlignment = Enum.TextXAlignment.Left
status.Parent = main

local function setStatus(s)
	status.Text = s
	task.delay(3, function()
		if status.Text == s then
			status.Text = "ready"
		end
	end)
end

local scroll = Instance.new("ScrollingFrame")
scroll.Size = UDim2.new(1, -24, 1, -70)
scroll.Position = UDim2.fromOffset(12, 34)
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

local function button(text, order, y, onClick)
	local b = Instance.new("TextButton")
	b.Size = UDim2.new(1, 0, 0, y or 28)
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

local info = Instance.new("TextLabel")
info.Size = UDim2.new(1, 0, 0, 18)
info.BackgroundTransparency = 1
info.Font = Enum.Font.GothamMedium
info.Text = "Teleport"
info.TextColor3 = Color3.fromRGB(161, 161, 170)
info.TextSize = 11
info.TextXAlignment = Enum.TextXAlignment.Left
info.LayoutOrder = 1
info.Parent = scroll

local areas = areaList()
if #areas == 0 then
	areas = {}
	for i = 1, 9 do
		areas[i] = { id = i, label = "Area " .. i }
	end
end

for i, a in ipairs(areas) do
	button(string.format("%s  [%d]", tostring(a.label), a.id), 10 + i, 26, function()
		local ok, err = fire("Areas", "Teleport", a.id)
		setStatus(ok and ("teleport -> " .. a.label) or ("fail: " .. tostring(err)))
	end)
end

local home = button("Teleport home", 900, 26, function()
	local ok, err = fire("TeleportHome")
	setStatus(ok and "home" or ("fail: " .. tostring(err)))
end)
home.TextColor3 = Color3.fromRGB(0, 145, 255)

setStatus(string.format("loaded %d areas", #areas))
