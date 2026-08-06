-- ═══════════════════════════════════════════════════════════════
-- SHIELD TEAM | THROW A COIN
-- Compact UI - Purple/Black Theme
-- ═══════════════════════════════════════════════════════════════

local Players = game:GetService("Players")
local LocalPlayer = Players.LocalPlayer
local RS = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local VirtualUser = game:GetService("VirtualUser")
local TweenService = game:GetService("TweenService")

--// REMOTES
local Events = RS:WaitForChild("Assets"):WaitForChild("Events")
local CoinThrow = Events:WaitForChild("CoinThrow")
local CoinLanded = Events:WaitForChild("CoinLanded")
local SellAll = Events:WaitForChild("SellAll")
local SellStack = Events:WaitForChild("SellStack")
local BuyCoin = Events:WaitForChild("BuyCoin")
local BuyAllCoins = Events:WaitForChild("BuyAllCoins")
local EquipCoin = Events:WaitForChild("EquipCoin")
local SyncCoins = Events:WaitForChild("SyncCoins")
local RequestUpgrade = Events:WaitForChild("RequestUpgrade")
local RequestWorldTeleport = Events:WaitForChild("RequestWorldTeleport")
local SetAFKSafe = Events:WaitForChild("SetAFKSafe")
local StartAFKSafe = Events:WaitForChild("StartAFKSafe")

--// MODULES
local ProgressionModule = require(RS:WaitForChild("Assets"):WaitForChild("Modules"):WaitForChild("ProgressionModule"))
local CoinsData = ProgressionModule.Coins
local CurrentWorld = ProgressionModule:GetWorldForPlaceId(game.PlaceId)

--// STATE
getgenv().ShieldConfig = {
    AutoThrow = false,
    AutoSell = false,
    AutoBuy = false,
    AutoEquip = false,
    AutoLuck = false,
    AutoValue = false,
    AutoSpeed = false,
    AntiAFK = true,
}

local lastThrow = 0
local lastSell = 0
local lastBuy = 0
local lastLuck = 0
local lastValue = 0
local lastSpeed = 0
local OwnedCoins = {}
local throwId = 0

--// CONSTANTS
local THROW_INTERVAL = 3.0
local SELL_INTERVAL = 5.0
local UPGRADE_INTERVAL = 1.5

--// UTILITY
local function GetCash()
    local ls = LocalPlayer:FindFirstChild("leaderstats")
    if ls then
        local cash = ls:FindFirstChild("Cash")
        if cash then return cash.Value end
    end
    return 0
end

local function GetEquippedCoin()
    local ui = LocalPlayer:FindFirstChild("PlayerGui")
    if not ui then return nil end
    local folder = ui:FindFirstChild("UiFolder")
    if not folder then return nil end
    local main = folder:FindFirstChild("Main")
    if not main then return nil end
    local hud = main:FindFirstChild("HUD")
    if not hud then return nil end
    local coinFrame = hud:FindFirstChild("Coin")
    if not coinFrame then return nil end
    local mainCoin = coinFrame:FindFirstChild("Main")
    if not mainCoin then return nil end
    local coinName = mainCoin:FindFirstChild("CoinName")
    if coinName and coinName.Text ~= "No Coins" and coinName.Text ~= "" then
        return coinName.Text
    end
    return nil
end

local function GetCoinTarget()
    local wp = workspace:FindFirstChild("Waypoints")
    if wp then
        return wp:FindFirstChild("CoinTarget")
    end
    return nil
end

local function GetLandingPos()
    local target = GetCoinTarget()
    if not target then return nil end
    local char = LocalPlayer.Character
    if not char then return nil end
    local hrp = char:FindFirstChild("HumanoidRootPart")
    if not hrp then return nil end
    local pPos = hrp.Position
    local fPos = target.Position
    local dir = Vector3.new(pPos.X, fPos.Y, pPos.Z) - fPos
    if dir.Magnitude < 0.05 then dir = Vector3.new(0, 0, 1) else dir = dir.Unit end
    return fPos + dir * 8
end

--// SYNC COINS
SyncCoins.OnClientEvent:Connect(function(coins)
    OwnedCoins = {}
    for _, name in ipairs(coins or {}) do
        OwnedCoins[name] = true
    end
end)
SyncCoins:FireServer()

--// ANTI-AFK
if getgenv().ShieldConfig.AntiAFK then
    LocalPlayer.Idled:Connect(function()
        VirtualUser:Button2Down(Vector2.new(0, 0), workspace.CurrentCamera.CFrame)
        task.wait(1)
        VirtualUser:Button2Up(Vector2.new(0, 0), workspace.CurrentCamera.CFrame)
    end)
end

--// AUTO FEATURES
local function DoThrow()
    local cfg = getgenv().ShieldConfig
    if not cfg.AutoThrow then return end
    local now = tick()
    if now - lastThrow < THROW_INTERVAL then return end
    lastThrow = now
    throwId = throwId + 1
    
    local coin = GetEquippedCoin()
    if not coin then
        local claimStarter = Events:FindFirstChild("ClaimStarterCash")
        if claimStarter then claimStarter:FireServer() end
        return
    end
    
    local pos = GetLandingPos()
    if not pos then return end
    
    local isDouble = LocalPlayer:GetAttribute("DoubleThrow") == true
    local pos2 = nil
    local throwPos = pos
    
    if isDouble then
        local flatDir = (pos - GetCoinTarget().Position) * Vector3.new(1, 0, 1)
        if flatDir.Magnitude > 0 then flatDir = flatDir.Unit else flatDir = Vector3.new(0, 0, 1) end
        local perp = Vector3.new(-flatDir.Z, 0, flatDir.X)
        throwPos = pos + perp * 3
        pos2 = pos - perp * 3
    end
    
    pcall(function()
        if isDouble then
            CoinThrow:FireServer(coin, throwPos, pos2)
        else
            CoinThrow:FireServer(coin, throwPos)
        end
    end)
    
    task.delay(1.2, function()
        if cfg.AutoThrow then
            pcall(function()
                local desiredLuck = tonumber(LocalPlayer:GetAttribute("DesiredLuck")) or 0
                CoinLanded:FireServer(1, pos, coin, pos2, desiredLuck, throwId)
            end)
        end
    end)
end

local function DoSell()
    local now = tick()
    if now - lastSell < SELL_INTERVAL then return end
    lastSell = now
    SellAll:FireServer()
end

local function DoBuy()
    local cfg = getgenv().ShieldConfig
    if not cfg.AutoBuy then return end
    local now = tick()
    if now - lastBuy < 1 then return end
    local cash = GetCash()
    local bestLuck = -1
    local target = nil
    
    for name, data in pairs(CoinsData) do
        if not OwnedCoins[name] then
            local cost = data.Cost or 0
            local world = data.World or 1
            if cash >= cost and CurrentWorld >= world then
                if data.Luck > bestLuck then
                    bestLuck = data.Luck
                    target = name
                end
            end
        end
    end
    
    if target then
        lastBuy = now
        BuyCoin:FireServer(target)
    end
end

local function DoEquip()
    local cfg = getgenv().ShieldConfig
    if not cfg.AutoEquip then return end
    local bestLuck = -1
    local bestCoin = nil
    for name, _ in pairs(OwnedCoins) do
        local data = CoinsData[name]
        if data and data.Luck > bestLuck then
            bestLuck = data.Luck
            bestCoin = name
        end
    end
    if bestCoin and GetEquippedCoin() ~= bestCoin then
        EquipCoin:Fire(bestCoin)
    end
end

local function DoUpgradeLuck()
    local cfg = getgenv().ShieldConfig
    if not cfg.AutoLuck then return end
    local now = tick()
    if now - lastLuck < UPGRADE_INTERVAL then return end
    lastLuck = now
    pcall(function() RequestUpgrade:FireServer("Luck Multiplier") end)
end

local function DoUpgradeValue()
    local cfg = getgenv().ShieldConfig
    if not cfg.AutoValue then return end
    local now = tick()
    if now - lastValue < UPGRADE_INTERVAL then return end
    lastValue = now
    pcall(function() RequestUpgrade:FireServer("Value Multiplier") end)
end

local function DoUpgradeSpeed()
    local cfg = getgenv().ShieldConfig
    if not cfg.AutoSpeed then return end
    local now = tick()
    if now - lastSpeed < UPGRADE_INTERVAL then return end
    lastSpeed = now
    pcall(function() RequestUpgrade:FireServer("Throw Speed") end)
end

--// MAIN LOOP
RunService.Heartbeat:Connect(function()
    local cfg = getgenv().ShieldConfig
    if cfg.AutoThrow then DoThrow() end
    if cfg.AutoSell then DoSell() end
    if cfg.AutoBuy then DoBuy() end
    if cfg.AutoEquip then DoEquip() end
    if cfg.AutoLuck then DoUpgradeLuck() end
    if cfg.AutoValue then DoUpgradeValue() end
    if cfg.AutoSpeed then DoUpgradeSpeed() end
end)

--// ═══════════════════════════════════════════════════════════════
-- UI - COMPACT PURPLE/BLACK
--// ═══════════════════════════════════════════════════════════════

local screenGui = Instance.new("ScreenGui")
screenGui.Name = "ShieldTeamTAC"
screenGui.ResetOnSpawn = false
screenGui.Parent = game:GetService("CoreGui")

local mainFrame = Instance.new("Frame")
mainFrame.Name = "Main"
mainFrame.Size = UDim2.new(0, 220, 0, 320)
mainFrame.Position = UDim2.new(0, 10, 0.5, -160)
mainFrame.BackgroundColor3 = Color3.fromRGB(15, 10, 25)
mainFrame.BorderSizePixel = 0
mainFrame.Active = true
mainFrame.Draggable = true
mainFrame.Parent = screenGui

local corner = Instance.new("UICorner")
corner.CornerRadius = UDim.new(0, 8)
corner.Parent = mainFrame

local stroke = Instance.new("UIStroke")
stroke.Color = Color3.fromRGB(120, 50, 180)
stroke.Thickness = 1.5
stroke.Parent = mainFrame

-- Title Bar
local titleBar = Instance.new("Frame")
titleBar.Name = "TitleBar"
titleBar.Size = UDim2.new(1, 0, 0, 28)
titleBar.BackgroundColor3 = Color3.fromRGB(80, 30, 140)
titleBar.BorderSizePixel = 0
titleBar.Parent = mainFrame

local titleCorner = Instance.new("UICorner")
titleCorner.CornerRadius = UDim.new(0, 8)
titleCorner.Parent = titleBar

local titleText = Instance.new("TextLabel")
titleText.Name = "Title"
titleText.Size = UDim2.new(1, -50, 1, 0)
titleText.Position = UDim2.new(0, 8, 0, 0)
titleText.BackgroundTransparency = 1
titleText.Text = "Shield Team | TAC"
titleText.TextColor3 = Color3.fromRGB(230, 200, 255)
titleText.TextSize = 12
titleText.Font = Enum.Font.GothamBold
titleText.TextXAlignment = Enum.TextXAlignment.Left
titleText.Parent = titleBar

-- Close Button
local closeBtn = Instance.new("TextButton")
closeBtn.Size = UDim2.new(0, 22, 0, 22)
closeBtn.Position = UDim2.new(1, -26, 0, 3)
closeBtn.BackgroundColor3 = Color3.fromRGB(180, 40, 60)
closeBtn.Text = "×"
closeBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
closeBtn.TextSize = 14
closeBtn.Font = Enum.Font.GothamBold
closeBtn.Parent = titleBar

local closeCorner = Instance.new("UICorner")
closeCorner.CornerRadius = UDim.new(0, 4)
closeCorner.Parent = closeBtn

closeBtn.MouseButton1Click:Connect(function()
    screenGui:Destroy()
    getgenv().ShieldConfig.AutoThrow = false
    getgenv().ShieldConfig.AutoSell = false
    getgenv().ShieldConfig.AutoBuy = false
    getgenv().ShieldConfig.AutoEquip = false
    getgenv().ShieldConfig.AutoLuck = false
    getgenv().ShieldConfig.AutoValue = false
    getgenv().ShieldConfig.AutoSpeed = false
end)

-- Minimize Button
local minBtn = Instance.new("TextButton")
minBtn.Size = UDim2.new(0, 22, 0, 22)
minBtn.Position = UDim2.new(1, -50, 0, 3)
minBtn.BackgroundColor3 = Color3.fromRGB(60, 60, 80)
minBtn.Text = "−"
minBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
minBtn.TextSize = 14
minBtn.Font = Enum.Font.GothamBold
minBtn.Parent = titleBar

local minCorner = Instance.new("UICorner")
minCorner.CornerRadius = UDim.new(0, 4)
minCorner.Parent = minBtn

-- Content Frame
local content = Instance.new("Frame")
content.Name = "Content"
content.Size = UDim2.new(1, -12, 1, -36)
content.Position = UDim2.new(0, 6, 0, 32)
content.BackgroundTransparency = 1
content.Parent = mainFrame

local contentLayout = Instance.new("UIListLayout")
contentLayout.Padding = UDim.new(0, 4)
contentLayout.Parent = content

-- Toggle Creator
local function createToggle(name, configKey)
    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(1, 0, 0, 26)
    btn.BackgroundColor3 = Color3.fromRGB(40, 25, 60)
    btn.Text = "  " .. name
    btn.TextColor3 = Color3.fromRGB(180, 160, 200)
    btn.TextSize = 11
    btn.Font = Enum.Font.GothamSemibold
    btn.TextXAlignment = Enum.TextXAlignment.Left
    btn.Parent = content
    
    local btnCorner = Instance.new("UICorner")
    btnCorner.CornerRadius = UDim.new(0, 6)
    btnCorner.Parent = btn
    
    local indicator = Instance.new("Frame")
    indicator.Name = "Indicator"
    indicator.Size = UDim2.new(0, 8, 0, 8)
    indicator.Position = UDim2.new(1, -16, 0.5, -4)
    indicator.BackgroundColor3 = Color3.fromRGB(80, 80, 100)
    indicator.BorderSizePixel = 0
    indicator.Parent = btn
    
    local indCorner = Instance.new("UICorner")
    indCorner.CornerRadius = UDim.new(1, 0)
    indCorner.Parent = indicator
    
    btn.MouseButton1Click:Connect(function()
        getgenv().ShieldConfig[configKey] = not getgenv().ShieldConfig[configKey]
        if getgenv().ShieldConfig[configKey] then
            btn.BackgroundColor3 = Color3.fromRGB(80, 35, 130)
            btn.TextColor3 = Color3.fromRGB(255, 255, 255)
            indicator.BackgroundColor3 = Color3.fromRGB(0, 255, 100)
        else
            btn.BackgroundColor3 = Color3.fromRGB(40, 25, 60)
            btn.TextColor3 = Color3.fromRGB(180, 160, 200)
            indicator.BackgroundColor3 = Color3.fromRGB(80, 80, 100)
        end
    end)
    
    return btn
end

-- World Button Creator
local function createWorldBtn(num)
    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(0, 64, 0, 24)
    btn.BackgroundColor3 = Color3.fromRGB(50, 30, 80)
    btn.Text = "W" .. num
    btn.TextColor3 = Color3.fromRGB(200, 180, 230)
    btn.TextSize = 11
    btn.Font = Enum.Font.GothamBold
    btn.Parent = content
    
    local btnCorner = Instance.new("UICorner")
    btnCorner.CornerRadius = UDim.new(0, 6)
    btnCorner.Parent = btn
    
    btn.MouseButton1Click:Connect(function()
        RequestWorldTeleport:FireServer(num)
    end)
    
    btn.MouseEnter:Connect(function()
        btn.BackgroundColor3 = Color3.fromRGB(90, 50, 140)
    end)
    
    btn.MouseLeave:Connect(function()
        btn.BackgroundColor3 = Color3.fromRGB(50, 30, 80)
    end)
    
    return btn
end

-- Separator
local function createSep(text)
    local label = Instance.new("TextLabel")
    label.Size = UDim2.new(1, 0, 0, 16)
    label.BackgroundTransparency = 1
    label.Text = text
    label.TextColor3 = Color3.fromRGB(120, 80, 170)
    label.TextSize = 10
    label.Font = Enum.Font.GothamBold
    label.TextXAlignment = Enum.TextXAlignment.Left
    label.Parent = content
    return label
end

-- BUILD UI
createSep("━ AUTO THROW")
createToggle("Auto Throw", "AutoThrow")
createToggle("Auto Sell", "AutoSell")

createSep("━ AUTO BUY")
createToggle("Auto Buy Best", "AutoBuy")
createToggle("Auto Equip Best", "AutoEquip")

createSep("━ AUTO UPGRADE")
createToggle("Upgrade Luck", "AutoLuck")
createToggle("Upgrade Value", "AutoValue")
createToggle("Upgrade Speed", "AutoSpeed")

createSep("━ WORLD TELEPORT")
local worldFrame = Instance.new("Frame")
worldFrame.Size = UDim2.new(1, 0, 0, 24)
worldFrame.BackgroundTransparency = 1
worldFrame.Parent = content

local worldLayout = Instance.new("UIListLayout")
worldLayout.FillDirection = Enum.FillDirection.Horizontal
worldLayout.Padding = UDim.new(0, 4)
worldLayout.Parent = worldFrame

createWorldBtn(1).Parent = worldFrame
createWorldBtn(2).Parent = worldFrame
createWorldBtn(3).Parent = worldFrame

createSep("━ MISC")
createToggle("Anti AFK", "AntiAFK")

-- Status Label
local statusLabel = Instance.new("TextLabel")
statusLabel.Size = UDim2.new(1, 0, 0, 14)
statusLabel.BackgroundTransparency = 1
statusLabel.Text = "Ready | Coin: None"
statusLabel.TextColor3 = Color3.fromRGB(100, 80, 130)
statusLabel.TextSize = 9
statusLabel.Font = Enum.Font.Gotham
statusLabel.TextXAlignment = Enum.TextXAlignment.Left
statusLabel.Parent = content

-- Minimize Logic
local minimized = false
minBtn.MouseButton1Click:Connect(function()
    minimized = not minimized
    content.Visible = not minimized
    if minimized then
        mainFrame.Size = UDim2.new(0, 220, 0, 32)
        minBtn.Text = "+"
    else
        mainFrame.Size = UDim2.new(0, 220, 0, 320)
        minBtn.Text = "−"
    end
end)

-- Toggle UI Keybind
local UIS = game:GetService("UserInputService")
UIS.InputBegan:Connect(function(input, gameProcessed)
    if not gameProcessed and input.KeyCode == Enum.KeyCode.RightShift then
        screenGui.Enabled = not screenGui.Enabled
    end
end)

-- Status Update
task.spawn(function()
    while task.wait(0.5) do
        if not screenGui.Parent then break end
        local coin = GetEquippedCoin() or "None"
        local cash = GetCash()
        local cfg = getgenv().ShieldConfig
        local active = 0
        for _, v in pairs(cfg) do
            if v then active = active + 1 end
        end
        statusLabel.Text = string.format("Coin: %s | $%s | %d active", coin, cash, active)
    end
end)

print("[Shield Team] TAC Loaded | Press RightShift to toggle")
