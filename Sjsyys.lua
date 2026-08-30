-- =================================================================
-- SYSTEM MODULE: ADVANCED OVERLAY & DEFORMABLE UI (DELTA COMPATIBLE)
-- =================================================================

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")
local CoreGui = game:GetService("CoreGui")

local LocalPlayer = Players.LocalPlayer
local Camera = Workspace.CurrentCamera

-- Global Configuration State
local Settings = {
    AimbotEnabled = false,
    WallCheck = true,
    ESPEnabled = false,
    ShowFOVCircle = true,
    FOV = 150,           -- FOV Radius in pixels
    MaxDistance = 300,   -- Max target distance in studs
    TargetPart = "Head",
    -- UI Deforming & Sizing State
    MenuWidth = 290,
    MenuHeight = 360,
    ActiveTab = 1
}

-- Drawing API FOV Circle (Center-Locked)
local fovCircle = nil
pcall(function()
    if Drawing and Drawing.new then
        fovCircle = Drawing.new("Circle")
        fovCircle.Color = Color3.fromRGB(0, 255, 170)
        fovCircle.Thickness = 1.5
        fovCircle.NumSides = 64
        fovCircle.Filled = false
        fovCircle.Visible = false
    end
end)

-- Team & Role Identifier Helpers
local function isCopOrBorder(teamName)
    if not teamName then return false end
    local name = string.lower(teamName)
    return string.find(name, "полиц") or string.find(name, "cop") 
        or string.find(name, "police") or string.find(name, "мент") 
        or string.find(name, "погран") or string.find(name, "border")
end

local function isWanted(player)
    local leaderstats = player:FindFirstChild("leaderstats")
    if leaderstats then
        for _, child in ipairs(leaderstats:GetChildren()) do
            local name = string.lower(child.Name)
            if string.find(name, "звезд") or string.find(name, "star") 
                or string.find(name, "розыск") or string.find(name, "wanted") 
                or string.find(name, "bounty") then
                if typeof(child.Value) == "number" and child.Value > 0 then
                    return true
                elseif typeof(child.Value) == "boolean" and child.Value == true then
                    return true
                end
            end
        end
    end
    
    if player:FindFirstChild("Wanted") or player:FindFirstChild("Stars") or player:FindFirstChild("InWantedList") then
        return true
    end
    if player.Character then
        if player.Character:FindFirstChild("Wanted") or player.Character:FindFirstChild("Stars") or player.Character:FindFirstChild("WantedStar") then
            return true
        end
    end
    
    return false
end

local function shouldTargetPlayer(player)
    if not LocalPlayer.Team or not player.Team then
        return true
    end

    local myTeamName = LocalPlayer.Team.Name
    local targetTeamName = player.Team.Name

    if isCopOrBorder(myTeamName) then
        return isWanted(player)
    end

    return isCopOrBorder(targetTeamName)
end

local function getTeamColor(player)
    if not player.Team then 
        return Color3.fromRGB(255, 255, 255) 
    end
    
    local teamName = player.Team.Name
    if string.find(string.lower(teamName), "погран") or string.find(string.lower(teamName), "border") then
        return Color3.fromRGB(0, 255, 0)
    elseif isCopOrBorder(teamName) then
        return Color3.fromRGB(0, 100, 255)
    else
        return Color3.fromRGB(255, 255, 255)
    end
end

-- ESP Management
local highlights = {}
local function updateESP()
    if not Settings.ESPEnabled then
        for _, highlight in pairs(highlights) do
            if highlight then highlight:Destroy() end
        end
        table.clear(highlights)
        return
    end

    for _, player in ipairs(Players:GetPlayers()) do
        if player ~= LocalPlayer and player.Character and player.Character:FindFirstChild("HumanoidRootPart") then
            local char = player.Character
            local color = getTeamColor(player)
            
            local highlight = highlights[player]
            if not highlight or highlight.Parent ~= char then
                if highlight then highlight:Destroy() end
                highlight = Instance.new("Highlight")
                highlight.Name = "SystemESP"
                highlight.Adornee = char
                highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
                highlight.FillTransparency = 0.4
                highlight.OutlineTransparency = 0.1
                highlight.Parent = char
                highlights[player] = highlight
            end
            
            highlight.FillColor = color
            highlight.OutlineColor = color
        else
            if highlights[player] then
                highlights[player]:Destroy()
                highlights[player] = nil
            end
        end
    end
end

-- Raycast Wall Check
local function isTargetVisible(targetPart)
    if not Settings.WallCheck then return true end

    local origin = Camera.CFrame.Position
    local destination = targetPart.Position
    local direction = destination - origin

    local raycastParams = RaycastParams.new()
    raycastParams.FilterType = Enum.RaycastFilterType.Exclude
    
    local ignoreList = {Camera}
    if LocalPlayer.Character then
        table.insert(ignoreList, LocalPlayer.Character)
    end
    raycastParams.FilterDescendantsInstances = ignoreList

    local result = Workspace:Raycast(origin, direction, raycastParams)
    if result then
        return result.Instance:IsDescendantOf(targetPart.Parent)
    end
    return false
end

-- Screen Center Target Acquisition
local function getClosestTarget()
    local closestPart = nil
    local shortestDistance = Settings.FOV
    local viewportCenter = Vector2.new(Camera.ViewportSize.X / 2, Camera.ViewportSize.Y / 2)
    local myCharacter = LocalPlayer.Character
    local myHRP = myCharacter and myCharacter:FindFirstChild("HumanoidRootPart")

    for _, player in ipairs(Players:GetPlayers()) do
        if player ~= LocalPlayer and player.Character and player.Character:FindFirstChild(Settings.TargetPart) then
            local humanoid = player.Character:FindFirstChildOfClass("Humanoid")
            local targetHRP = player.Character:FindFirstChild("HumanoidRootPart")

            if humanoid and humanoid.Health > 0 and targetHRP then
                if shouldTargetPlayer(player) then
                    local distStuds = myHRP and (targetHRP.Position - myHRP.Position).Magnitude or 0
                    if distStuds <= Settings.MaxDistance then
                        local targetPart = player.Character[Settings.TargetPart]
                        local screenPos, onScreen = Camera:WorldToViewportPoint(targetPart.Position)

                        if onScreen then
                            local screenDist = (Vector2.new(screenPos.X, screenPos.Y) - viewportCenter).Magnitude
                            if screenDist < shortestDistance then
                                if isTargetVisible(targetPart) then
                                    shortestDistance = screenDist
                                    closestPart = targetPart
                                end
                            end
                        end
                    end
                end
            end
        end
    end
    return closestPart
end

-- Main Render Loop
RunService.RenderStepped:Connect(function()
    updateESP()
    
    local screenCenter = Vector2.new(Camera.ViewportSize.X / 2, Camera.ViewportSize.Y / 2)

    -- Fixed Center FOV Rendering
    if fovCircle then
        fovCircle.Visible = Settings.ShowFOVCircle and Settings.AimbotEnabled
        fovCircle.Radius = Settings.FOV
        fovCircle.Position = screenCenter
    end

    -- Aimbot Execution
    if Settings.AimbotEnabled then
        local target = getClosestTarget()
        if target then
            Camera.CFrame = CFrame.new(Camera.CFrame.Position, target.Position)
        end
    end
end)

-- =================================================================
-- DEFORMABLE & TABBED GRAPHICAL USER INTERFACE
-- =================================================================

local screenGui = Instance.new("ScreenGui")
screenGui.Name = "DeltaSystemUI"
screenGui.ResetOnSpawn = false

local guiParent = CoreGui:FindFirstChild("RobloxGui") or LocalPlayer:WaitForChild("PlayerGui")
screenGui.Parent = guiParent

-- Persistent Floating Open Button
local openToggleBtn = Instance.new("TextButton")
openToggleBtn.Name = "OpenToggleBtn"
openToggleBtn.Size = UDim2.new(0, 52, 0, 52)
openToggleBtn.Position = UDim2.new(0, 15, 0.35, 0)
openToggleBtn.BackgroundColor3 = Color3.fromRGB(18, 18, 24)
openToggleBtn.TextColor3 = Color3.fromRGB(0, 255, 170)
openToggleBtn.Text = "⚡ MENU"
openToggleBtn.Font = Enum.Font.GothamBold
openToggleBtn.TextSize = 10
openToggleBtn.Active = true
openToggleBtn.Draggable = true
openToggleBtn.Parent = screenGui

local openBtnCorner = Instance.new("UICorner")
openBtnCorner.CornerRadius = UDim.new(0, 14)
openBtnCorner.Parent = openToggleBtn

local openBtnStroke = Instance.new("UIStroke")
openBtnStroke.Color = Color3.fromRGB(0, 255, 170)
openBtnStroke.Thickness = 1.5
openBtnStroke.Parent = openToggleBtn

-- Main Glass Frame Container
local mainFrame = Instance.new("Frame")
mainFrame.Name = "MainFrame"
mainFrame.Size = UDim2.new(0, Settings.MenuWidth, 0, Settings.MenuHeight)
mainFrame.Position = UDim2.new(0.5, -Settings.MenuWidth/2, 0.4, -Settings.MenuHeight/2)
mainFrame.BackgroundColor3 = Color3.fromRGB(14, 14, 18)
mainFrame.BackgroundTransparency = 0.05
mainFrame.BorderSizePixel = 0
mainFrame.Active = true
mainFrame.Draggable = true
mainFrame.Visible = true
mainFrame.ClipsDescendants = true
mainFrame.Parent = screenGui

local mainCorner = Instance.new("UICorner")
mainCorner.CornerRadius = UDim.new(0, 14)
mainCorner.Parent = mainFrame

local mainStroke = Instance.new("UIStroke")
mainStroke.Color = Color3.fromRGB(0, 255, 170)
mainStroke.Thickness = 1
mainStroke.Transparency = 0.6
mainStroke.Parent = mainFrame

-- Top Navigation Header
local topBar = Instance.new("Frame")
topBar.Size = UDim2.new(1, 0, 0, 42)
topBar.BackgroundColor3 = Color3.fromRGB(20, 20, 26)
topBar.BorderSizePixel = 0
topBar.Parent = mainFrame

local topCorner = Instance.new("UICorner")
topCorner.CornerRadius = UDim.new(0, 14)
topCorner.Parent = topBar

local titleLabel = Instance.new("TextLabel")
titleLabel.Size = UDim2.new(1, -70, 1, 0)
titleLabel.Position = UDim2.new(0, 14, 0, 0)
titleLabel.BackgroundTransparency = 1
titleLabel.Text = "CYBER // CONTROL HUB"
titleLabel.TextColor3 = Color3.fromRGB(240, 240, 240)
titleLabel.Font = Enum.Font.GothamBold
titleLabel.TextSize = 11
titleLabel.TextXAlignment = Enum.TextXAlignment.Left
titleLabel.Parent = topBar

local closeBtn = Instance.new("TextButton")
closeBtn.Size = UDim2.new(0, 32, 0, 32)
closeBtn.Position = UDim2.new(1, -38, 0.5, -16)
closeBtn.BackgroundTransparency = 1
closeBtn.Text = "✕"
closeBtn.TextColor3 = Color3.fromRGB(160, 160, 170)
closeBtn.Font = Enum.Font.GothamBold
closeBtn.TextSize = 14
closeBtn.Parent = topBar

closeBtn.MouseButton1Click:Connect(function()
    mainFrame.Visible = false
end)

openToggleBtn.MouseButton1Click:Connect(function()
    mainFrame.Visible = not mainFrame.Visible
end)

-- Tab Switcher Bar (Swipe Arrows & Tab Indicators)
local tabNavFrame = Instance.new("Frame")
tabNavFrame.Size = UDim2.new(1, -20, 0, 32)
tabNavFrame.Position = UDim2.new(0, 10, 0, 48)
tabNavFrame.BackgroundColor3 = Color3.fromRGB(22, 22, 28)
tabNavFrame.Parent = mainFrame

local tabNavCorner = Instance.new("UICorner")
tabNavCorner.CornerRadius = UDim.new(0, 8)
tabNavCorner.Parent = tabNavFrame

local prevTabBtn = Instance.new("TextButton")
prevTabBtn.Size = UDim2.new(0, 32, 1, 0)
prevTabBtn.Position = UDim2.new(0, 0, 0, 0)
prevTabBtn.BackgroundTransparency = 1
prevTabBtn.Text = "◀"
prevTabBtn.TextColor3 = Color3.fromRGB(0, 255, 170)
prevTabBtn.Font = Enum.Font.GothamBold
prevTabBtn.TextSize = 12
prevTabBtn.Parent = tabNavFrame

local nextTabBtn = Instance.new("TextButton")
nextTabBtn.Size = UDim2.new(0, 32, 1, 0)
nextTabBtn.Position = UDim2.new(1, -32, 0, 0)
nextTabBtn.BackgroundTransparency = 1
nextTabBtn.Text = "▶"
nextTabBtn.TextColor3 = Color3.fromRGB(0, 255, 170)
nextTabBtn.Font = Enum.Font.GothamBold
nextTabBtn.TextSize = 12
nextTabBtn.Parent = tabNavFrame

local tabTitleLabel = Instance.new("TextLabel")
tabTitleLabel.Size = UDim2.new(1, -64, 1, 0)
tabTitleLabel.Position = UDim2.new(0, 32, 0, 0)
tabTitleLabel.BackgroundTransparency = 1
tabTitleLabel.Text = "TAB 1: AIMBOT & FOV"
tabTitleLabel.TextColor3 = Color3.fromRGB(200, 200, 210)
tabTitleLabel.Font = Enum.Font.GothamSemibold
tabTitleLabel.TextSize = 10
tabTitleLabel.Parent = tabNavFrame

-- Tab Content Containers
local tabs = {}
local tabNames = {"TAB 1: AIMBOT & FOV", "TAB 2: ESP & TEAMS", "TAB 3: UI DEFORM"}

for i = 1, 3 do
    local tabFrame = Instance.new("Frame")
    tabFrame.Name = "Tab_" .. i
    tabFrame.Size = UDim2.new(1, -20, 1, -90)
    tabFrame.Position = UDim2.new(0, 10, 0, 86)
    tabFrame.BackgroundTransparency = 1
    tabFrame.Visible = (i == 1)
    tabFrame.Parent = mainFrame
    tabs[i] = tabFrame
end

local function switchTab(direction)
    tabs[Settings.ActiveTab].Visible = false
    Settings.ActiveTab = Settings.ActiveTab + direction
    if Settings.ActiveTab > #tabs then Settings.ActiveTab = 1 end
    if Settings.ActiveTab < 1 then Settings.ActiveTab = #tabs end
    tabs[Settings.ActiveTab].Visible = true
    tabTitleLabel.Text = tabNames[Settings.ActiveTab]
end

prevTabBtn.MouseButton1Click:Connect(function() switchTab(-1) end)
nextTabBtn.MouseButton1Click:Connect(function() switchTab(1) end)

-- Widget Helper Generators
local function createToggle(parent, label, key, yOffset)
    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(1, 0, 0, 36)
    btn.Position = UDim2.new(0, 0, 0, yOffset)
    btn.BackgroundColor3 = Settings[key] and Color3.fromRGB(20, 55, 38) or Color3.fromRGB(24, 24, 30)
    btn.Text = label .. ": " .. (Settings[key] and "ON" or "OFF")
    btn.TextColor3 = Settings[key] and Color3.fromRGB(0, 255, 170) or Color3.fromRGB(160, 160, 170)
    btn.Font = Enum.Font.GothamSemibold
    btn.TextSize = 11
    btn.Parent = parent

    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, 8)
    corner.Parent = btn

    local stroke = Instance.new("UIStroke")
    stroke.Color = Settings[key] and Color3.fromRGB(0, 255, 170) or Color3.fromRGB(45, 45, 55)
    stroke.Thickness = 1
    stroke.Parent = btn

    btn.MouseButton1Click:Connect(function()
        Settings[key] = not Settings[key]
        btn.BackgroundColor3 = Settings[key] and Color3.fromRGB(20, 55, 38) or Color3.fromRGB(24, 24, 30)
        btn.Text = label .. ": " .. (Settings[key] and "ON" or "OFF")
        btn.TextColor3 = Settings[key] and Color3.fromRGB(0, 255, 170) or Color3.fromRGB(160, 160, 170)
        stroke.Color = Settings[key] and Color3.fromRGB(0, 255, 170) or Color3.fromRGB(45, 45, 55)
    end)
end

local function createAdjuster(parent, label, key, step, minVal, maxVal, suffix, yOffset, onChange)
    local container = Instance.new("Frame")
    container.Size = UDim2.new(1, 0, 0, 36)
    container.Position = UDim2.new(0, 0, 0, yOffset)
    container.BackgroundColor3 = Color3.fromRGB(24, 24, 30)
    container.Parent = parent

    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, 8)
    corner.Parent = container

    local stroke = Instance.new("UIStroke")
    stroke.Color = Color3.fromRGB(45, 45, 55)
    stroke.Thickness = 1
    stroke.Parent = container

    local title = Instance.new("TextLabel")
    title.Size = UDim2.new(0.6, 0, 1, 0)
    title.Position = UDim2.new(0, 10, 0, 0)
    title.BackgroundTransparency = 1
    title.Text = label .. ": " .. tostring(Settings[key]) .. suffix
    title.TextColor3 = Color3.fromRGB(180, 180, 190)
    title.Font = Enum.Font.GothamSemibold
    title.TextSize = 10
    title.TextXAlignment = Enum.TextXAlignment.Left
    title.Parent = container

    local decBtn = Instance.new("TextButton")
    decBtn.Size = UDim2.new(0, 28, 0, 24)
    decBtn.Position = UDim2.new(1, -64, 0.5, -12)
    decBtn.BackgroundColor3 = Color3.fromRGB(35, 35, 45)
    decBtn.Text = "-"
    decBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
    decBtn.Font = Enum.Font.GothamBold
    decBtn.TextSize = 12
    decBtn.Parent = container

    local decCorner = Instance.new("UICorner")
    decCorner.CornerRadius = UDim.new(0, 6)
    decCorner.Parent = decBtn

    local incBtn = Instance.new("TextButton")
    incBtn.Size = UDim2.new(0, 28, 0, 24)
    incBtn.Position = UDim2.new(1, -32, 0.5, -12)
    incBtn.BackgroundColor3 = Color3.fromRGB(35, 35, 45)
    incBtn.Text = "+"
    incBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
    incBtn.Font = Enum.Font.GothamBold
    incBtn.TextSize = 12
    incBtn.Parent = container

    local incCorner = Instance.new("UICorner")
    incCorner.CornerRadius = UDim.new(0, 6)
    incCorner.Parent = incBtn

    local function updateVal(newVal)
        Settings[key] = math.clamp(newVal, minVal, maxVal)
        title.Text = label .. ": " .. tostring(Settings[key]) .. suffix
        if onChange then onChange(Settings[key]) end
    end

    decBtn.MouseButton1Click:Connect(function() updateVal(Settings[key] - step) end)
    incBtn.MouseButton1Click:Connect(function() updateVal(Settings[key] + step) end)
end

-- TAB 1: AIM & FOV
createToggle(tabs[1], "AIMBOT SYSTEM", "AimbotEnabled", 0)
createToggle(tabs[1], "WALL CHECK (СТЕНЫ)", "WallCheck", 42)
createToggle(tabs[1], "ОТОБРАЖАТЬ FOV", "ShowFOVCircle", 84)
createAdjuster(tabs[1], "РАДИУС FOV", "FOV", 15, 30, 600, "px", 126)
createAdjuster(tabs[1], "ДИСТАНЦИЯ", "MaxDistance", 50, 50, 3000, "m", 168)

-- TAB 2: ESP & TEAMS
createToggle(tabs[2], "ESP (ПОДСВЕТКА ИГРОКОВ)", "ESPEnabled", 0)

-- TAB 3: UI DEFORM & SIZE
createAdjuster(tabs[3], "ШИРИНА МЕНЮ", "MenuWidth", 20, 220, 450, "px", 0, function(v)
    mainFrame.Size = UDim2.new(0, v, 0, Settings.MenuHeight)
end)
createAdjuster(tabs[3], "ВЫСОТА МЕНЮ", "MenuHeight", 20, 280, 550, "px", 42, function(v)
    mainFrame.Size = UDim2.new(0, Settings.MenuWidth, 0, v)
end)
