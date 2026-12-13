--[[
    equ-priv  |  v1.0.0
    Pilgrammed utility hub. WindUI shell + toggleable modules.

    Credits:
      Auto Parry  - erikthetwin (gist "pilgrammed poorly designed autoparry")
      Aim Assist  - rscripts.net open-source silent aim for Pilgrammed
]]

local HUB_NAME = "equ-priv"
local HUB_VERSION = "v1.0.0"

--[=[ kill a previous copy so re-running never stacks two hubs ]=]--

local previous = getgenv and getgenv().equ_priv
if type(previous) == "table" and type(previous.Destroy) == "function" then
    pcall(previous.Destroy, previous)
end

local Hub = {
    Name = HUB_NAME,
    Version = HUB_VERSION,
    Modules = {},
    Order = {},
}

if getgenv then
    getgenv().equ_priv = Hub
end

--[=[ helpers ]=]--

function Hub:Notify(text, duration)
    if not (self.Window and self.Window.Notify) then
        return
    end
    pcall(function()
        self.Window:Notify({
            Title = self.Name,
            Content = tostring(text),
            Duration = duration or 4,
        })
    end)
end

function Hub:Warn(id, err)
    warn(("[%s] %s: %s"):format(self.Name, id, tostring(err)))
    self:Notify(("%s failed - see console"):format(id), 6)
end

--[=[ module registry ]=]--

-- start/stop are the only contract. A module that cannot stop must not exist.
function Hub:Register(id, name, startFn, stopFn)
    local module = {
        id = id,
        name = name,
        start = startFn,
        stop = stopFn,
        running = false,
    }
    self.Modules[id] = module
    table.insert(self.Order, module)
    return module
end

function Hub:IsRunning(id)
    local module = self.Modules[id]
    return module and module.running or false
end

-- returns true on success, false + reason on failure
function Hub:SetRunning(id, wanted)
    local module = self.Modules[id]
    if not module then
        return false, "unknown module " .. tostring(id)
    end
    if wanted == module.running then
        return true
    end

    if wanted then
        local ok, err = pcall(module.start)
        if not ok then
            self:Warn(module.name, err)
            return false, err
        end
        module.running = true
    else
        pcall(module.stop)
        module.running = false
    end
    return true
end

function Hub:Destroy()
    for _, module in ipairs(self.Order) do
        if module.running then
            pcall(module.stop)
            module.running = false
        end
    end
    if self.CharacterConn then
        pcall(function()
            self.CharacterConn:Disconnect()
        end)
        self.CharacterConn = nil
    end
    if self.Window then
        pcall(function()
            self.Window:Destroy()
        end)
        self.Window = nil
    end
    if getgenv and getgenv().equ_priv == self then
        getgenv().equ_priv = nil
    end
end

--[=[ window ]=]--

local okWind, WindUI = pcall(function()
    return loadstring(game:HttpGet("https://raw.githubusercontent.com/Footagesus/WindUI/main/dist/main.lua"))()
end)

if not okWind or type(WindUI) ~= "table" then
    error("[equ-priv] WindUI failed to load: " .. tostring(WindUI))
end

local Window = WindUI:CreateWindow({
    Title = HUB_NAME,
    Icon = "moon-star",
    Author = HUB_VERSION,
    Folder = HUB_NAME,
    Size = UDim2.fromOffset(520, 360),
    MinSize = Vector2.new(480, 320),
    MaxSize = Vector2.new(760, 540),
    Theme = "Dark",
    Resizable = true,
    Transparent = true,
    SideBarWidth = 150,
    HideSearchBar = true,
})

Hub.Window = Window
Window:SetToggleKey(Enum.KeyCode.RightControl)

local GroupHome = Window:Section({ Title = "General", Opened = true })
local GroupCombat = Window:Section({ Title = "Combat", Opened = true })
local GroupChar = Window:Section({ Title = "Character", Opened = true })
local GroupMisc = Window:Section({ Title = "Utility", Opened = true })

local Tabs = {
    Home = GroupHome:Tab({ Title = "Home", Icon = "house" }),
    Combat = GroupCombat:Tab({ Title = "Combat", Icon = "swords" }),
    Movement = GroupChar:Tab({ Title = "Movement", Icon = "wind" }),
    Player = GroupChar:Tab({ Title = "Player", Icon = "user" }),
    Misc = GroupMisc:Tab({ Title = "Misc", Icon = "settings" }),
}

Hub.Tabs = Tabs

--[=[ home ]=]--

local HomeCard = Tabs.Home:Section({
    Title = "Overview",
    Desc = "Pilgrammed utility hub",
})

-- crescent-and-star mark: lucide moon-star, so the brand needs no uploaded asset
HomeCard:Paragraph({
    Title = HUB_NAME .. "   " .. HUB_VERSION,
    Desc = "RightControl toggles this window. Toggles start and stop real work - nothing keeps running in the background.",
    Image = "moon-star",
    ImageSize = 28,
})

HomeCard:Paragraph({
    Title = "Credits",
    Desc = "Auto Parry by erikthetwin. Aim Assist from the rscripts.net open-source release.",
    Image = "info",
    ImageSize = 20,
})

HomeCard:Button({
    Title = "Unload hub",
    Desc = "Stops every running module and closes the window",
    Icon = "power",
    Callback = function()
        -- defer: the click handler lives inside the GUI that Destroy tears down
        task.defer(function()
            Hub:Destroy()
        end)
    end,
})

--[=[ settings shared by modules ]=]--

local Settings = {
    parryDelay = 0.11,   -- seconds after a windup animation starts
    parryRange = 32,     -- studs; ignore enemies further away
    aimRadius = 140,     -- pixels from screen centre
    aimVisibleOnly = true,
}
Hub.Settings = Settings

--[=[ combat ui ]=]--

local ParryCard = Tabs.Combat:Section({
    Title = "Parry",
    Desc = "Blocks telegraphed enemy attacks",
})

ParryCard:Toggle({
    Title = "Auto Parry",
    Desc = "Presses F shortly after an enemy starts an attack animation",
    Icon = "shield",
    Value = false,
    Callback = function(state)
        local ok, err = Hub:SetRunning("autoparry", state)
        if not ok and state then
            warn("[equ-priv] autoparry: " .. tostring(err))
        end
    end,
})

ParryCard:Slider({
    Title = "Reaction delay",
    Desc = "Lower is faster and riskier",
    Value = { Min = 0.04, Max = 0.26, Default = 0.11 },
    Step = 0.01,
    Callback = function(value)
        Settings.parryDelay = value
    end,
})

ParryCard:Slider({
    Title = "Max range",
    Value = { Min = 12, Max = 60, Default = 32 },
    Step = 1,
    Callback = function(value)
        Settings.parryRange = value
    end,
})

local AimCard = Tabs.Combat:Section({
    Title = "Aim",
    Desc = "Camera assist toward the nearest enemy",
})

AimCard:Toggle({
    Title = "Aim Assist",
    Desc = "Smoothly pulls the camera toward the closest enemy on screen",
    Icon = "crosshair",
    Value = false,
    Callback = function(state)
        Hub:SetRunning("aimassist", state)
    end,
})

AimCard:Slider({
    Title = "Radius",
    Desc = "Pixels from the centre of your screen",
    Value = { Min = 40, Max = 400, Default = 140 },
    Step = 10,
    Callback = function(value)
        Settings.aimRadius = value
    end,
})

AimCard:Toggle({
    Title = "Visible only",
    Desc = "Ignore enemies behind walls",
    Icon = "eye",
    Value = true,
    Callback = function(state)
        Settings.aimVisibleOnly = state
    end,
})

--[=[ shared enemy cache ]=]--

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local LocalPlayer = Players.LocalPlayer

local Enemies = {
    list = {},       -- { humanoid = Humanoid, root = BasePart }
    users = 0,
    conn = nil,
    lastScan = 0,
}
Hub.Enemies = Enemies

local function collectEnemies()
    local out = {}
    for _, inst in ipairs(workspace:GetDescendants()) do
        if inst:IsA("Humanoid") and inst.Health > 0 then
            local model = inst.Parent
            if model
                and model ~= LocalPlayer.Character
                and not Players:GetPlayerFromCharacter(model)
            then
                local root = model:FindFirstChild("HumanoidRootPart")
                if root then
                    table.insert(out, { humanoid = inst, root = root })
                end
            end
        end
    end
    Enemies.list = out
    Enemies.lastScan = os.clock()
end

function Enemies:Refresh()
    collectEnemies()
end

function Enemies:Get()
    if os.clock() - self.lastScan > 0.4 then
        collectEnemies()
    end
    return self.list
end

-- scanning only runs while a module needs it
function Enemies:Acquire()
    self.users += 1
    if self.conn or self.users > 1 then
        return
    end
    collectEnemies()
    self.conn = RunService.Heartbeat:Connect(function()
        if os.clock() - Enemies.lastScan > 0.4 then
            collectEnemies()
        end
    end)
end

function Enemies:Release()
    self.users = math.max(0, self.users - 1)
    if self.users == 0 and self.conn then
        self.conn:Disconnect()
        self.conn = nil
    end
end

--[=[ module: auto parry ]=]--

-- Heuristic port of erikthetwin's gist: a fresh animation on a nearby enemy is
-- treated as a windup, and F is pressed after a fixed delay. The original also
-- learns per-attack offsets from successful parries; that is the next upgrade.
do
    local connections = {}
    local hooked = {}
    local lastParry = 0
    local scanClock = 0
    local running = false

    -- upstream presses the block remote directly, so it does not depend on the
    -- player's block keybind. Falls back to a synthetic F press if it is missing.
    local blockRemote
    local function getBlockRemote()
        if blockRemote == nil then
            local remotes = game:GetService("ReplicatedStorage"):FindFirstChild("Remotes")
            blockRemote = (remotes and remotes:FindFirstChild("Block")) or false
        end
        return blockRemote or nil
    end

    local function parryNow()
        if UserInputService:GetFocusedTextBox() then
            return
        end
        local remote = getBlockRemote()
        if remote then
            pcall(function()
                remote:FireServer(true)
            end)
            task.delay(0.06, function()
                pcall(function()
                    remote:FireServer(false)
                end)
            end)
            return
        end
        if type(keypress) == "function" then
            pcall(keypress, 0x46) -- F
            task.delay(0.05, function()
                if type(keyrelease) == "function" then
                    pcall(keyrelease, 0x46)
                end
            end)
            return
        end
        pcall(function()
            local vim = game:GetService("VirtualInputManager")
            vim:SendKeyEvent(true, Enum.KeyCode.F, false, game)
            task.delay(0.05, function()
                vim:SendKeyEvent(false, Enum.KeyCode.F, false, game)
            end)
        end)
    end

    local function isTarget(humanoid)
        local model = humanoid.Parent
        return model ~= nil
            and humanoid.Health > 0
            and model ~= LocalPlayer.Character
            and not Players:GetPlayerFromCharacter(model)
    end

    local function onAnimation(animator)
        if not running then
            return
        end
        local humanoid = animator.Parent
        if not humanoid or not isTarget(humanoid) then
            return
        end
        local root = humanoid.Parent:FindFirstChild("HumanoidRootPart")
        local mine = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
        if not root or not mine then
            return
        end
        if (root.Position - mine.Position).Magnitude > Settings.parryRange then
            return
        end

        local now = os.clock()
        if now - lastParry < 0.3 then
            return
        end
        lastParry = now

        local delay = Settings.parryDelay
        task.delay(delay, function()
            if running then
                parryNow()
            end
        end)
    end

    local function scan()
        if not running then
            return
        end
        Enemies:Refresh()
        for _, entry in ipairs(Enemies.list) do
            local animator = entry.humanoid:FindFirstChildOfClass("Animator")
            if animator and not hooked[animator] then
                hooked[animator] = true
                table.insert(connections, animator.AnimationPlayed:Connect(function()
                    onAnimation(animator)
                end))
            end
        end
    end

    Hub:Register("autoparry", "Auto Parry", function()
        running = true
        Enemies:Acquire()
        scan()
        table.insert(connections, RunService.Heartbeat:Connect(function(dt)
            scanClock += dt
            if scanClock >= 1 then
                scanClock = 0
                scan()
            end
        end))
    end, function()
        running = false
        Enemies:Release()
        for _, conn in ipairs(connections) do
            pcall(function()
                conn:Disconnect()
            end)
        end
        connections = {}
        hooked = {}
    end)
end

--[=[ module: aim assist ]=]--

-- Camera-side assist, not a CommonToolModule hook. It never invents a remote or
-- touches the game's aim calculation, so it can be stopped cleanly at any frame.
do
    local BIND = "equ-priv-aim"
    local alpha = 12 -- pull strength per second

    local function raycastClear(root)
        local camera = workspace.CurrentCamera
        if not camera then
            return false
        end
        local origin = camera.CFrame.Position
        local goal = root.Position
        local params = RaycastParams.new()
        params.FilterType = Enum.RaycastFilterType.Exclude
        params.FilterDescendantsInstances = {
            LocalPlayer.Character,
            root.Parent,
        }
        params.IgnoreWater = true
        return workspace:Raycast(origin, goal - origin, params) == nil
    end

    local function bestTarget()
        local camera = workspace.CurrentCamera
        if not camera then
            return nil
        end
        local viewport = camera.ViewportSize
        local centre = Vector2.new(viewport.X * 0.5, viewport.Y * 0.5)
        local best, bestScore = nil, math.huge

        for _, entry in ipairs(Enemies:Get()) do
            local point = camera:WorldToViewportPoint(entry.root.Position)
            if point.Z > 0 then
                local px = (Vector2.new(point.X, point.Y) - centre).Magnitude
                if px <= Settings.aimRadius and px < bestScore then
                    if not Settings.aimVisibleOnly or raycastClear(entry.root) then
                        best, bestScore = entry.root, px
                    end
                end
            end
        end
        return best
    end

    local function step(dt)
        local camera = workspace.CurrentCamera
        if not camera then
            return
        end
        local target = bestTarget()
        if not target then
            return
        end
        local current = camera.CFrame
        local desired = CFrame.lookAt(current.Position, target.Position)
        camera.CFrame = current:Lerp(desired, math.clamp(alpha * dt, 0, 1))
    end

    Hub:Register("aimassist", "Aim Assist", function()
        if not workspace.CurrentCamera then
            error("no camera")
        end
        Enemies:Acquire()
        RunService:UnbindFromRenderStep(BIND)
        RunService:BindToRenderStep(BIND, Enum.RenderPriority.Camera.Value + 1, step)
    end, function()
        RunService:UnbindFromRenderStep(BIND)
        Enemies:Release()
    end)
end

--[=[ player ]=]--

Settings.walkSpeed = 16

local function applyWalkSpeed(speed)
    local character = LocalPlayer.Character
    local humanoid = character and character:FindFirstChildOfClass("Humanoid")
    if humanoid then
        humanoid.WalkSpeed = speed
    end
end

local PlayerCard = Tabs.Player:Section({
    Title = "Character",
    Desc = "Local movement values",
})

PlayerCard:Toggle({
    Title = "WalkSpeed",
    Desc = "Overrides your walk speed until disabled",
    Icon = "footprints",
    Value = false,
    Callback = function(state)
        Hub:SetRunning("walkspeed", state)
    end,
})

PlayerCard:Slider({
    Title = "Speed",
    Value = { Min = 16, Max = 80, Default = 16 },
    Step = 1,
    Callback = function(value)
        Settings.walkSpeed = value
        if Hub:IsRunning("walkspeed") then
            applyWalkSpeed(value)
        end
    end,
})

Hub:Register("walkspeed", "WalkSpeed", function()
    applyWalkSpeed(Settings.walkSpeed)
end, function()
    applyWalkSpeed(16)
end)

-- respawn resets WalkSpeed; reapply while the module is on
if LocalPlayer.CharacterAdded then
    Hub.CharacterConn = LocalPlayer.CharacterAdded:Connect(function()
        task.wait(0.35)
        if Hub:IsRunning("walkspeed") then
            applyWalkSpeed(Settings.walkSpeed)
        end
    end)
end

--[=[ movement / misc ]=]--

local MoveCard = Tabs.Movement:Section({
    Title = "Movement",
    Desc = "Reserved",
})

MoveCard:Paragraph({
    Title = "Nothing here yet",
    Desc = "Flight, noclip and jump modifiers land in the next drop.",
    Image = "wind",
    ImageSize = 22,
})

local MiscCard = Tabs.Misc:Section({
    Title = "Utility",
    Desc = "Hub controls",
})

MiscCard:Paragraph({
    Title = HUB_NAME .. " " .. HUB_VERSION,
    Desc = "RightControl opens the menu. Home has the unload button.",
    Image = "info",
    ImageSize = 20,
})

return Hub
