--[[
    CLIENT SIDE WAVE SURVIVAL
    LocalScript -> StarterPlayer > StarterPlayerScripts

    Features:
    - Start menu inspired by the provided image
    - Easy / Normal / Hard / Hell
    - 5 waves per game
    - Random and chasing client-side monsters
    - Click / Tool swing / mobile ATTACK button damages nearby monsters
    - Every kill gives Điểm
    - Shop upgrades damage
    - Different monster appearance by wave
    - Fake local player HP
    - All gameplay objects are created locally by this script
    - V3 UI: compact mode buttons, relocated HP bar, consistent menu spacing
    - Skill menu has a dedicated X close button
]]

--========================================================
-- SERVICES
--========================================================

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")
local HttpService = game:GetService("HttpService")

local Player = Players.LocalPlayer
local PlayerGui = Player:WaitForChild("PlayerGui")

--========================================================
-- SETTINGS
--========================================================

local TOTAL_WAVES = 5
local BASE_PLAYER_HP = 100
local ATTACK_RANGE = 5
local ATTACK_COOLDOWN = 0.24
local HIT_FLASH_TIME = 0.08
local RESPAWN_DELAY = 2
local WAVE_DELAY = 2.2

local MODES = {
    Easy = {
        Name = "EASY",
        Description = "Quái chậm hơn và ít máu hơn",
        CountMultiplier = 0.80,
        HealthMultiplier = 0.70,
        DamageMultiplier = 0.65,
        SpeedMultiplier = 0.80,
        CoinMultiplier = 0.85,
    },

    Normal = {
        Name = "NORMAL",
        Description = "Cân bằng để chơi bình thường",
        CountMultiplier = 1.00,
        HealthMultiplier = 1.00,
        DamageMultiplier = 1.00,
        SpeedMultiplier = 1.00,
        CoinMultiplier = 1.00,
    },

    Hard = {
        Name = "HARD",
        Description = "Nhiều quái hơn, mạnh hơn",
        CountMultiplier = 1.30,
        HealthMultiplier = 1.45,
        DamageMultiplier = 1.40,
        SpeedMultiplier = 1.25,
        CoinMultiplier = 1.65,
    },

    Hell = {
        Name = "HELL",
        Description = "Chế độ khó nhất",
        CountMultiplier = 1.65,
        HealthMultiplier = 2.20,
        DamageMultiplier = 2.00,
        SpeedMultiplier = 1.55,
        CoinMultiplier = 2.50,
    },

    Endless = {
        Name = "ENDLESS",
        Description = "Không giới hạn wave • Càng lâu quái càng mạnh",
        CountMultiplier = 1.25,
        HealthMultiplier = 1.65,
        DamageMultiplier = 1.55,
        SpeedMultiplier = 1.18,
        CoinMultiplier = 2.00,
    },
}

local WAVE_BASE = {
    [1] = {Count = 8,  Health = 100, Damage = 10, Speed = 6.0, Coin = 10},
    [2] = {Count = 11, Health = 145, Damage = 13, Speed = 7.0, Coin = 15},
    [3] = {Count = 15, Health = 205, Damage = 17, Speed = 8.5, Coin = 22},
    [4] = {Count = 19, Health = 285, Damage = 22, Speed = 10.0, Coin = 32},
    [5] = {Count = 1,  Health = 1400,Damage = 38, Speed = 8.0, Coin = 180, Boss = true},
}

local APPEARANCES = {
    [1] = {
        Name = "Slime",
        BodyColor = Color3.fromRGB(69, 205, 102),
        HeadColor = Color3.fromRGB(122, 255, 145),
        Material = Enum.Material.Neon,
        Shape = "Round",
    },
    [2] = {
        Name = "Crystal",
        BodyColor = Color3.fromRGB(60, 120, 255),
        HeadColor = Color3.fromRGB(140, 205, 255),
        Material = Enum.Material.Neon,
        Shape = "Crystal",
    },
    [3] = {
        Name = "Void",
        BodyColor = Color3.fromRGB(156, 65, 255),
        HeadColor = Color3.fromRGB(230, 145, 255),
        Material = Enum.Material.Neon,
        Shape = "Round",
    },
    [4] = {
        Name = "Inferno",
        BodyColor = Color3.fromRGB(255, 73, 45),
        HeadColor = Color3.fromRGB(255, 176, 80),
        Material = Enum.Material.Neon,
        Shape = "Spikes",
    },
    [5] = {
        Name = "OVERLORD",
        BodyColor = Color3.fromRGB(28, 28, 35),
        HeadColor = Color3.fromRGB(255, 35, 35),
        Material = Enum.Material.Metal,
        Shape = "Boss",
    },
}

-- MULTISIGMA: client-side co-op simulation
MODES.MultiSigma = {
    Name = "MULTISIGMA",
    Description = "Phòng 4 người giả lập • bot đánh quái + bot hồi máu",
    CountMultiplier = 1.15,
    HealthMultiplier = 1.15,
    DamageMultiplier = 1.05,
    SpeedMultiplier = 1.00,
    CoinMultiplier = 1.25,
}

--========================================================
-- GAME STATE
--========================================================

local State = {
    Running = false,
    Starting = false,
    CurrentWave = 0,
    SelectedMode = "Normal",
    Coins = 0,
    DamageLevel = 0,
    Damage = 25,
    PlayerHP = BASE_PLAYER_HP,
    MaxPlayerHP = BASE_PLAYER_HP,
    LastAttack = 0,
    LastHit = 0,
    WaveTransition = false,

    -- Persistent progression
    MaxHealthLevel = 0,
    Inventory = {},
    EquippedRelic = nil,
    UnlockedSkills = {},
    SkillCooldowns = {},
    SkillBerserkUntil = 0,
    MultiSigmaActive = false,
    MultiSigmaMap = nil,
    MultiSigmaRoom = nil,
}

local Mobs = {}
local MobFolder
local Character
local PlayerRoot
local Connections = {}

--========================================================
-- LOCAL PERSISTENCE
--========================================================
-- If readfile/writefile exist, progression survives rejoin on
-- clients/executors that support local files. Otherwise this
-- script still works but progression is session-only.

local SAVE_FILE = "ClientSide_Wave_Survival_Save.json"
local PersistenceAvailable = type(readfile) == "function"
    and type(writefile) == "function"
    and type(isfile) == "function"

local DefaultSave = {
    Version = 4,
    Coins = 0,
    DamageLevel = 0,
    Damage = 25,
    MaxHealthLevel = 0,
    Inventory = {},
    EquippedRelic = nil,
    UnlockedSkills = {},
    Map = 1,
    UnlockedMaps = {[1]=true,[2]=false,[3]=false,[4]=false},
    MapWins = {
        [1]={Easy=false,Normal=false,Hard=false,Hell=false},
        [2]={Easy=false,Normal=false,Hard=false,Hell=false},
        [3]={Easy=false,Normal=false,Hard=false,Hell=false},
        [4]={Easy=false,Normal=false,Hard=false,Hell=false},
    },
    HasSet = false,
    SetEquipped = false,
}

local function sanitizeSave(data)
    if type(data) ~= "table" then
        return DefaultSave
    end

    local clean = {}
    for key, value in pairs(DefaultSave) do
        clean[key] = data[key]
        if clean[key] == nil then
            if type(value) == "table" then
                clean[key] = {}
            else
                clean[key] = value
            end
        end
    end
    return clean
end

local function loadProgress()


-- V4 map progression defaults
State.Map = State.Map or 1
State.UnlockedMaps = State.UnlockedMaps or {[1]=true,[2]=false,[3]=false,[4]=false}
State.MapWins = State.MapWins or {}
for i=1,4 do
    State.MapWins[i] = State.MapWins[i] or {}
    for _,m in ipairs({"Easy","Normal","Hard","Hell"}) do
        if State.MapWins[i][m] == nil then State.MapWins[i][m] = false end
    end
end
State.HasSet = State.HasSet == true
State.SetEquipped = State.SetEquipped == true
    if not PersistenceAvailable then
        return
    end

    local ok, content = pcall(function()
        if isfile(SAVE_FILE) then
            return readfile(SAVE_FILE)
        end
        return nil
    end)

    if not ok or not content or content == "" then
        return
    end

    local decodedOk, decoded = pcall(function()
        return HttpService:JSONDecode(content)
    end)

    if not decodedOk then
        return
    end

    local data = sanitizeSave(decoded)

    State.Coins = tonumber(data.Coins) or 0
    State.DamageLevel = tonumber(data.DamageLevel) or 0
    State.Damage = tonumber(data.Damage) or 25
    State.MaxHealthLevel = tonumber(data.MaxHealthLevel) or 0
    State.Inventory = type(data.Inventory) == "table" and data.Inventory or {}
    State.EquippedRelic = data.EquippedRelic
    State.UnlockedSkills = type(data.UnlockedSkills) == "table" and data.UnlockedSkills or {}
    State.Map = tonumber(data.Map) or 1
    State.UnlockedMaps = type(data.UnlockedMaps) == "table" and data.UnlockedMaps or {[1]=true}
    State.MapWins = type(data.MapWins) == "table" and data.MapWins or {}
    State.HasSet = data.HasSet == true
    State.SetEquipped = data.SetEquipped == true
end

local function saveProgress()
    if not PersistenceAvailable then
        return
    end

    local data = {
        Version = 4,
        Coins = State.Coins,
        DamageLevel = State.DamageLevel,
        Damage = State.Damage,
        MaxHealthLevel = State.MaxHealthLevel,
        Inventory = State.Inventory,
        EquippedRelic = State.EquippedRelic,
        UnlockedSkills = State.UnlockedSkills,
        Map = State.Map,
        UnlockedMaps = State.UnlockedMaps,
        MapWins = State.MapWins,
        HasSet = State.HasSet,
        SetEquipped = State.SetEquipped,
    }

    pcall(function()
        writefile(SAVE_FILE, HttpService:JSONEncode(data))
    end)
end

loadProgress()

--========================================================
-- RELIC / INVENTORY EFFECTS
--========================================================

local RELICS = {
    TitanCore = {
        Id = "TitanCore",
        Name = "TITAN CORE",
        Chance = 2,
        Description = "Trang bị: x3 Damage hiện tại và x4 Max HP",
        DamageMultiplier = 3,
        HealthMultiplier = 4,
    },
}

local function hasInventoryItem(id)
    for _, item in ipairs(State.Inventory) do
        if item == id then
            return true
        end
    end
    return false
end

local function isRelicEquipped(id)
    return State.EquippedRelic == id
end

local function getHealthUpgradeBase()
    return BASE_PLAYER_HP + State.MaxHealthLevel * 25
end

local function getEffectiveMaxHealth()
    local hp = getHealthUpgradeBase()

    local relic = State.EquippedRelic and RELICS[State.EquippedRelic]
    if relic then
        hp *= relic.HealthMultiplier
    end

    return hp
end

local function getEffectiveDamage()
    local damage = State.Damage

    local relic = State.EquippedRelic and RELICS[State.EquippedRelic]
    if relic then
        damage *= relic.DamageMultiplier
    end

    if time() < (State.SkillBerserkUntil or 0) then
        damage *= 2
    end

    return math.floor(damage + 0.5)
end

local function healthUpgradePrice()
    return 45 + State.MaxHealthLevel * 55
end

--========================================================
-- CLEAN OLD LOCAL OBJECTS
--========================================================

local oldFolder = Workspace:FindFirstChild("ClientSideSurvivalMobs")
if oldFolder then
    oldFolder:Destroy()
end

MobFolder = Instance.new("Folder")
MobFolder.Name = "ClientSideSurvivalMobs"
MobFolder.Parent = Workspace

local oldGui = PlayerGui:FindFirstChild("ClientSideSurvivalGui")
if oldGui then
    oldGui:Destroy()
end

--========================================================
-- HELPERS
--========================================================

local function disconnectAll()
    for _, connection in ipairs(Connections) do
        if connection then
            connection:Disconnect()
        end
    end
    table.clear(Connections)
end

local function getCharacter()
    Character = Player.Character or Player.CharacterAdded:Wait()
    PlayerRoot = Character:WaitForChild("HumanoidRootPart")
end

getCharacter()

table.insert(Connections, Player.CharacterAdded:Connect(function(character)
    Character = character
    PlayerRoot = character:WaitForChild("HumanoidRootPart")
end))

local function round(number)
    return math.floor(number + 0.5)
end

local function damageUpgradePrice()
    return 35 + State.DamageLevel * 45
end

local function currentMode()
    return MODES[State.SelectedMode]
end

local function clearMobs()
    for i = #Mobs, 1, -1 do
        local mob = Mobs[i]
        if mob.Model then
            mob.Model:Destroy()
        end
        table.remove(Mobs, i)
    end
end

local function make(className, properties)
    local object = Instance.new(className)
    for property, value in pairs(properties or {}) do
        object[property] = value
    end
    return object
end

local function corner(parent, radius)
    make("UICorner", {
        CornerRadius = UDim.new(0, radius or 10),
        Parent = parent,
    })
end

local function stroke(parent, color, thickness, transparency)
    make("UIStroke", {
        Color = color or Color3.fromRGB(255, 255, 255),
        Thickness = thickness or 1,
        Transparency = transparency or 0,
        Parent = parent,
    })
end

--========================================================
-- GUI
--========================================================

local Gui = make("ScreenGui", {
    Name = "ClientSideSurvivalGui",
    ResetOnSpawn = false,
    IgnoreGuiInset = true,
    ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
    Parent = PlayerGui,
})

local function createText(parent, text, size, position, fontSize)
    return make("TextLabel", {
        BackgroundTransparency = 1,
        Size = size,
        Position = position,
        Text = text,
        Font = Enum.Font.GothamBold,
        TextColor3 = Color3.fromRGB(245, 245, 245),
        TextScaled = false,
        TextSize = fontSize or 18,
        Parent = parent,
    })
end

-- Main overlay/menu
local MainMenu = make("Frame", {
    Name = "MainMenu",
    Size = UDim2.fromScale(1, 1),
    BackgroundColor3 = Color3.fromRGB(8, 10, 15),
    BackgroundTransparency = 0.16,
    BorderSizePixel = 0,
    Parent = Gui,
})

local Back = make("Frame", {
    Size = UDim2.new(0.92, 0, 0.76, 0),
    Position = UDim2.new(0.04, 0, 0.12, 0),
    BackgroundColor3 = Color3.fromRGB(18, 18, 23),
    BackgroundTransparency = 0.06,
    BorderSizePixel = 0,
    Parent = MainMenu,
})
corner(Back, 16)
stroke(Back, Color3.fromRGB(95, 105, 125), 2, 0.25)

local Header = make("Frame", {
    Size = UDim2.new(1, 0, 0, 80),
    BackgroundColor3 = Color3.fromRGB(20, 24, 34),
    BorderSizePixel = 0,
    Parent = Back,
})
corner(Header, 16)

local Title = createText(Header, "DUNGEON WAVE SURVIVAL", UDim2.new(0.65, 0, 1, 0), UDim2.new(0.03, 0, 0, 0), 26)
Title.Font = Enum.Font.GothamBlack
Title.TextXAlignment = Enum.TextXAlignment.Left

local CoinTop = createText(Header, "ĐIỂM: 0", UDim2.new(0.30, 0, 1, 0), UDim2.new(0.68, 0, 0, 0), 20)
CoinTop.TextXAlignment = Enum.TextXAlignment.Right

-- Left mode panel
local ModePanel = make("Frame", {
    Size = UDim2.new(0.56, -20, 1, -105),
    Position = UDim2.new(0.02, 0, 0, 92),
    BackgroundColor3 = Color3.fromRGB(25, 28, 37),
    BorderSizePixel = 0,
    Parent = Back,
})
corner(ModePanel, 12)
stroke(ModePanel, Color3.fromRGB(100, 110, 135), 1, 0.4)

local ModeTitle = createText(ModePanel, "CHỌN MODE", UDim2.new(1, -30, 0, 45), UDim2.new(0, 15, 0, 8), 22)
ModeTitle.TextXAlignment = Enum.TextXAlignment.Left

local ModeDescription = createText(ModePanel, "", UDim2.new(1, -30, 0, 40), UDim2.new(0, 15, 0, 50), 14)
ModeDescription.TextColor3 = Color3.fromRGB(180, 185, 200)
ModeDescription.TextWrapped = true
ModeDescription.TextXAlignment = Enum.TextXAlignment.Left

local ModeContainer = make("Frame", {
    -- Compact mode buttons: roughly 3x smaller than the old large cards.
    Size = UDim2.new(0, 230, 0, 78),
    Position = UDim2.new(0.5, -115, 0, 100),
    BackgroundTransparency = 1,
    Parent = ModePanel,
})

local ModeLayout = make("UIGridLayout", {
    -- Every mode follows the same exact size and spacing rule.
    CellSize = UDim2.new(0, 105, 0, 32),
    CellPadding = UDim2.new(0, 10, 0, 10),
    FillDirectionMaxCells = 2,
    HorizontalAlignment = Enum.HorizontalAlignment.Center,
    VerticalAlignment = Enum.VerticalAlignment.Center,
    SortOrder = Enum.SortOrder.LayoutOrder,
    Parent = ModeContainer,
})

-- Right shop panel
local ShopPanel = make("Frame", {
    Size = UDim2.new(0.40, -15, 1, -105),
    Position = UDim2.new(0.59, 0, 0, 92),
    BackgroundColor3 = Color3.fromRGB(25, 28, 37),
    BorderSizePixel = 0,
    Parent = Back,
})
corner(ShopPanel, 12)
stroke(ShopPanel, Color3.fromRGB(100, 110, 135), 1, 0.4)

local ShopTitle = createText(ShopPanel, "SHOP", UDim2.new(1, -30, 0, 50), UDim2.new(0, 15, 0, 8), 24)
ShopTitle.Font = Enum.Font.GothamBlack
ShopTitle.TextXAlignment = Enum.TextXAlignment.Left

local DamageCard = make("Frame", {
    Size = UDim2.new(1, -30, 0, 150),
    Position = UDim2.new(0, 15, 0, 70),
    BackgroundColor3 = Color3.fromRGB(35, 40, 54),
    BorderSizePixel = 0,
    Parent = ShopPanel,
})
corner(DamageCard, 10)
stroke(DamageCard, Color3.fromRGB(125, 145, 190), 1, 0.25)

local DamageName = createText(DamageCard, "⚔ DAMAGE UPGRADE", UDim2.new(1, -20, 0, 35), UDim2.new(0, 10, 0, 8), 18)
DamageName.TextXAlignment = Enum.TextXAlignment.Left

local DamageInfo = createText(DamageCard, "", UDim2.new(1, -20, 0, 45), UDim2.new(0, 10, 0, 42), 16)
DamageInfo.TextXAlignment = Enum.TextXAlignment.Left
DamageInfo.TextColor3 = Color3.fromRGB(205, 215, 235)

local UpgradeButton = make("TextButton", {
    Size = UDim2.new(1, -20, 0, 42),
    Position = UDim2.new(0, 10, 1, -52),
    BackgroundColor3 = Color3.fromRGB(50, 115, 220),
    BorderSizePixel = 0,
    Text = "",
    Font = Enum.Font.GothamBold,
    TextColor3 = Color3.fromRGB(255, 255, 255),
    TextSize = 17,
    Parent = DamageCard,
})
corner(UpgradeButton, 9)

local HealthCard = make("Frame", {
    Size = UDim2.new(1, -30, 0, 135),
    Position = UDim2.new(0, 15, 0, 235),
    BackgroundColor3 = Color3.fromRGB(35, 40, 54),
    BorderSizePixel = 0,
    Parent = ShopPanel,
})
corner(HealthCard, 10)
stroke(HealthCard, Color3.fromRGB(115, 190, 150), 1, 0.25)

local HealthName = createText(HealthCard, "❤ MAX HP UPGRADE", UDim2.new(1, -20, 0, 32), UDim2.new(0, 10, 0, 6), 17)
HealthName.TextXAlignment = Enum.TextXAlignment.Left

local HealthInfo = createText(HealthCard, "", UDim2.new(1, -20, 0, 40), UDim2.new(0, 10, 0, 38), 15)
HealthInfo.TextXAlignment = Enum.TextXAlignment.Left
HealthInfo.TextColor3 = Color3.fromRGB(205, 235, 215)

local HealthUpgradeButton = make("TextButton", {
    Size = UDim2.new(1, -20, 0, 38),
    Position = UDim2.new(0, 10, 1, -48),
    BackgroundColor3 = Color3.fromRGB(55, 150, 100),
    BorderSizePixel = 0,
    Text = "",
    Font = Enum.Font.GothamBold,
    TextColor3 = Color3.fromRGB(255, 255, 255),
    TextSize = 15,
    Parent = HealthCard,
})
corner(HealthUpgradeButton, 9)

local StartButton = make("TextButton", {
    Size = UDim2.new(0.56, -30, 0, 58),
    Position = UDim2.new(0.02, 0, 1, -75),
    BackgroundColor3 = Color3.fromRGB(46, 155, 90),
    BorderSizePixel = 0,
    Text = "PLAY SOLO",
    Font = Enum.Font.GothamBlack,
    TextColor3 = Color3.fromRGB(255, 255, 255),
    TextSize = 22,
    Parent = Back,
})
corner(StartButton, 12)
stroke(StartButton, Color3.fromRGB(150, 255, 190), 1, 0.45)

local Hint = createText(Back, "Swing / Click / ATTACK để đánh quái gần bạn", UDim2.new(0.40, -15, 0, 55), UDim2.new(0.59, 0, 1, -72), 14)
Hint.TextWrapped = true
Hint.TextColor3 = Color3.fromRGB(190, 195, 210)

-- HUD
local HUD = make("Frame", {
    Size = UDim2.fromScale(1, 1),
    BackgroundTransparency = 1,
    Visible = false,
    Parent = Gui,
})

local WaveLabel = createText(HUD, "WAVE 0/5", UDim2.new(0, 280, 0, 50), UDim2.new(0.5, -140, 0, 20), 28)
WaveLabel.Font = Enum.Font.GothamBlack
WaveLabel.TextStrokeTransparency = 0.35

local StatusLabel = createText(HUD, "", UDim2.new(0, 500, 0, 35), UDim2.new(0.5, -250, 0, 68), 18)
StatusLabel.TextColor3 = Color3.fromRGB(255, 225, 110)
StatusLabel.TextStrokeTransparency = 0.45

local HPBack = make("Frame", {
    -- HP moved away from the bottom controls.
    Size = UDim2.new(0, 250, 0, 28),
    Position = UDim2.new(0, 18, 0, 82),
    BackgroundColor3 = Color3.fromRGB(25, 25, 30),
    BorderSizePixel = 0,
    Parent = HUD,
})
corner(HPBack, 9)

local HPBar = make("Frame", {
    Size = UDim2.fromScale(1, 1),
    BackgroundColor3 = Color3.fromRGB(50, 215, 90),
    BorderSizePixel = 0,
    Parent = HPBack,
})
corner(HPBar, 9)

local HPText = createText(HPBack, "HP 100 / 100", UDim2.fromScale(1, 1), UDim2.fromScale(0, 0), 16)
HPText.TextStrokeTransparency = 0.2

local HUDCoin = createText(HUD, "ĐIỂM: 0", UDim2.new(0, 220, 0, 42), UDim2.new(1, -235, 0, 15), 20)
HUDCoin.TextXAlignment = Enum.TextXAlignment.Right

local DamageHUD = createText(HUD, "DMG: 25", UDim2.new(0, 220, 0, 35), UDim2.new(1, -235, 0, 52), 16)
DamageHUD.TextXAlignment = Enum.TextXAlignment.Right
DamageHUD.TextColor3 = Color3.fromRGB(220, 225, 240)

local AttackButton = make("TextButton", {
    Size = UDim2.new(0, 125, 0, 125),
    Position = UDim2.new(1, -145, 1, -155),
    BackgroundColor3 = Color3.fromRGB(170, 55, 55),
    BorderSizePixel = 0,
    Text = "ATTACK",
    Font = Enum.Font.GothamBlack,
    TextColor3 = Color3.fromRGB(255, 255, 255),
    TextSize = 18,
    Parent = HUD,
})
corner(AttackButton, 62)
stroke(AttackButton, Color3.fromRGB(255, 180, 180), 2, 0.25)

local ActionMenu = make("Frame", {
    Size = UDim2.new(0, 390, 0, 42),
    Position = UDim2.new(0, 18, 1, -62),
    BackgroundTransparency = 1,
    Parent = HUD,
})

local ActionMenuLayout = make("UIListLayout", {
    FillDirection = Enum.FillDirection.Horizontal,
    HorizontalAlignment = Enum.HorizontalAlignment.Left,
    VerticalAlignment = Enum.VerticalAlignment.Center,
    Padding = UDim.new(0, 10),
    Parent = ActionMenu,
})

local OpenShopButton = make("TextButton", {
    Size = UDim2.new(0, 120, 0, 42),
    Position = UDim2.new(0, 0, 0, 0),
    BackgroundColor3 = Color3.fromRGB(45, 75, 140),
    BorderSizePixel = 0,
    Text = "SHOP",
    Font = Enum.Font.GothamBold,
    TextColor3 = Color3.fromRGB(255, 255, 255),
    TextSize = 16,
    Parent = ActionMenu,
})
corner(OpenShopButton, 10)

local OpenInventoryButton = make("TextButton", {
    Size = UDim2.new(0, 120, 0, 42),
    Position = UDim2.new(0, 0, 0, 0),
    BackgroundColor3 = Color3.fromRGB(100, 70, 150),
    BorderSizePixel = 0,
    Text = "KHO",
    Font = Enum.Font.GothamBold,
    TextColor3 = Color3.fromRGB(255, 255, 255),
    TextSize = 16,
    Parent = ActionMenu,
})
corner(OpenInventoryButton, 10)

local OpenSkillButton = make("TextButton", {
    Size = UDim2.new(0, 120, 0, 42),
    Position = UDim2.new(0, 0, 0, 0),
    BackgroundColor3 = Color3.fromRGB(190, 100, 45),
    BorderSizePixel = 0,
    Text = "SKILL",
    Font = Enum.Font.GothamBold,
    TextColor3 = Color3.fromRGB(255, 255, 255),
    TextSize = 16,
    Parent = ActionMenu,
})
corner(OpenSkillButton, 10)

-- Small in-game shop popup
local GameShop = make("Frame", {
    Size = UDim2.new(0, 320, 0, 190),
    Position = UDim2.new(0.5, -160, 0.5, -95),
    BackgroundColor3 = Color3.fromRGB(20, 23, 32),
    BorderSizePixel = 0,
    Visible = false,
    Parent = HUD,
})
corner(GameShop, 14)
stroke(GameShop, Color3.fromRGB(100, 130, 210), 2, 0.2)

local GameShopTitle = createText(GameShop, "SHOP", UDim2.new(1, -50, 0, 45), UDim2.new(0, 15, 0, 5), 22)
GameShopTitle.TextXAlignment = Enum.TextXAlignment.Left

local CloseShop = make("TextButton", {
    Size = UDim2.new(0, 38, 0, 38),
    Position = UDim2.new(1, -48, 0, 5),
    BackgroundColor3 = Color3.fromRGB(115, 45, 45),
    BorderSizePixel = 0,
    Text = "✕",
    Font = Enum.Font.GothamBlack,
    TextColor3 = Color3.fromRGB(255, 255, 255),
    TextSize = 18,
    Parent = GameShop,
})
corner(CloseShop, 10)

local GameShopInfo = createText(GameShop, "", UDim2.new(1, -30, 0, 70), UDim2.new(0, 15, 0, 52), 16)
GameShopInfo.TextWrapped = true
GameShopInfo.TextXAlignment = Enum.TextXAlignment.Left

local GameUpgradeButton = make("TextButton", {
    Size = UDim2.new(1, -30, 0, 48),
    Position = UDim2.new(0, 15, 1, -62),
    BackgroundColor3 = Color3.fromRGB(50, 115, 220),
    BorderSizePixel = 0,
    Text = "",
    Font = Enum.Font.GothamBold,
    TextColor3 = Color3.fromRGB(255, 255, 255),
    TextSize = 16,
    Parent = GameShop,
})
corner(GameUpgradeButton, 10)

--========================================================
-- INVENTORY / STORAGE
--========================================================

local InventoryFrame = make("Frame", {
    Size = UDim2.new(0, 440, 0, 310),
    Position = UDim2.new(0.5, -220, 0.5, -155),
    BackgroundColor3 = Color3.fromRGB(22, 18, 35),
    BorderSizePixel = 0,
    Visible = false,
    Parent = HUD,
})
corner(InventoryFrame, 14)
stroke(InventoryFrame, Color3.fromRGB(150, 100, 220), 2, 0.2)

local InventoryTitle = createText(InventoryFrame, "KHO LƯU TRỮ", UDim2.new(1, -55, 0, 45), UDim2.new(0, 15, 0, 5), 22)
InventoryTitle.TextXAlignment = Enum.TextXAlignment.Left

local CloseInventory = make("TextButton", {
    Size = UDim2.new(0, 38, 0, 38),
    Position = UDim2.new(1, -48, 0, 5),
    BackgroundColor3 = Color3.fromRGB(115, 45, 45),
    BorderSizePixel = 0,
    Text = "X",
    Font = Enum.Font.GothamBlack,
    TextColor3 = Color3.fromRGB(255, 255, 255),
    TextSize = 18,
    Parent = InventoryFrame,
})
corner(CloseInventory, 10)

local InventoryChance = createText(InventoryFrame, "Mỗi lần WIN toàn bộ 5 Wave: 2% nhận TITAN CORE", UDim2.new(1, -30, 0, 38), UDim2.new(0, 15, 0, 48), 14)
InventoryChance.TextColor3 = Color3.fromRGB(235, 210, 120)
InventoryChance.TextXAlignment = Enum.TextXAlignment.Left
InventoryChance.TextWrapped = true

local RelicCard = make("Frame", {
    Size = UDim2.new(1, -30, 0, 145),
    Position = UDim2.new(0, 15, 0, 100),
    BackgroundColor3 = Color3.fromRGB(38, 31, 58),
    BorderSizePixel = 0,
    Parent = InventoryFrame,
})
corner(RelicCard, 12)
stroke(RelicCard, Color3.fromRGB(175, 125, 255), 1, 0.2)

local RelicName = createText(RelicCard, "🔮 TITAN CORE", UDim2.new(1, -20, 0, 35), UDim2.new(0, 10, 0, 8), 19)
RelicName.TextXAlignment = Enum.TextXAlignment.Left

local RelicInfo = createText(RelicCard, "", UDim2.new(1, -20, 0, 50), UDim2.new(0, 10, 0, 42), 15)
RelicInfo.TextWrapped = true
RelicInfo.TextXAlignment = Enum.TextXAlignment.Left
RelicInfo.TextColor3 = Color3.fromRGB(225, 215, 250)

local EquipRelicButton = make("TextButton", {
    Size = UDim2.new(0.55, 0, 0, 38),
    Position = UDim2.new(0.225, 0, 1, -48),
    BackgroundColor3 = Color3.fromRGB(105, 65, 185),
    BorderSizePixel = 0,
    Text = "LOCKED",
    Font = Enum.Font.GothamBold,
    TextColor3 = Color3.fromRGB(255, 255, 255),
    TextSize = 15,
    Parent = RelicCard,
})
corner(EquipRelicButton, 9)

--========================================================
-- SKILL MENU
--========================================================

local SkillFrame = make("Frame", {
    Size = UDim2.new(0, 520, 0, 430),
    Position = UDim2.new(0.5, -260, 0.5, -215),
    BackgroundColor3 = Color3.fromRGB(24, 24, 34),
    BorderSizePixel = 0,
    Visible = false,
    Parent = HUD,
})
corner(SkillFrame, 14)
stroke(SkillFrame, Color3.fromRGB(220, 140, 60), 2, 0.2)

local SkillTitle = createText(SkillFrame, "SKILL MENU", UDim2.new(1, -55, 0, 45), UDim2.new(0, 15, 0, 5), 23)
SkillTitle.TextXAlignment = Enum.TextXAlignment.Left

local CloseSkill = make("TextButton", {
    Size = UDim2.new(0, 38, 0, 38),
    Position = UDim2.new(1, -48, 0, 5),
    BackgroundColor3 = Color3.fromRGB(115, 45, 45),
    BorderSizePixel = 0,
    Text = "✕",
    Font = Enum.Font.GothamBlack,
    TextColor3 = Color3.fromRGB(255, 255, 255),
    TextSize = 18,
    Parent = SkillFrame,
})
corner(CloseSkill, 10)

local SkillList = make("ScrollingFrame", {
    Size = UDim2.new(1, -20, 1, -62),
    Position = UDim2.new(0, 10, 0, 52),
    BackgroundTransparency = 1,
    BorderSizePixel = 0,
    ScrollBarThickness = 6,
    CanvasSize = UDim2.new(0, 0, 0, 0),
    Parent = SkillFrame,
})

local SkillLayout = make("UIListLayout", {
    Padding = UDim.new(0, 10),
    SortOrder = Enum.SortOrder.LayoutOrder,
    Parent = SkillList,
})

local SKILLS = {
    Berserk = {
        Name = "BERSERK",
        Cost = 150,
        Cooldown = 35,
        Description = "10 giây: Damage hiện tại x2",
    },
    Shockwave = {
        Name = "SHOCKWAVE",
        Cost = 250,
        Cooldown = 18,
        Description = "Đánh tất cả quái trong 12 studs với x3 Damage",
    },
    Heal = {
        Name = "HEAL",
        Cost = 180,
        Cooldown = 25,
        Description = "Hồi 50% Max HP",
    },
    Freeze = {
        Name = "TIME FREEZE",
        Cost = 350,
        Cooldown = 32,
        Description = "Đóng băng quái trong 6 giây",
    },
    Meteor = {
        Name = "METEOR",
        Cost = 500,
        Cooldown = 45,
        Description = "Damage lớn tất cả quái trong 18 studs",
    },
}

local SkillButtons = {}

for _, skillId in ipairs({"Berserk", "Shockwave", "Heal", "Freeze", "Meteor"}) do
    local data = SKILLS[skillId]

    local card = make("Frame", {
        Size = UDim2.new(1, -8, 0, 82),
        BackgroundColor3 = Color3.fromRGB(37, 39, 53),
        BorderSizePixel = 0,
        Parent = SkillList,
    })
    corner(card, 10)

    local name = createText(card, data.Name, UDim2.new(0.52, 0, 0, 30), UDim2.new(0, 10, 0, 5), 16)
    name.TextXAlignment = Enum.TextXAlignment.Left

    local desc = createText(card, data.Description, UDim2.new(0.52, 0, 0, 40), UDim2.new(0, 10, 0, 32), 12)
    desc.TextColor3 = Color3.fromRGB(190, 195, 210)
    desc.TextWrapped = true
    desc.TextXAlignment = Enum.TextXAlignment.Left

    local button = make("TextButton", {
        Size = UDim2.new(0.42, 0, 0, 52),
        Position = UDim2.new(0.56, 0, 0.5, -26),
        BackgroundColor3 = Color3.fromRGB(65, 95, 165),
        BorderSizePixel = 0,
        Text = "",
        Font = Enum.Font.GothamBold,
        TextColor3 = Color3.fromRGB(255, 255, 255),
        TextSize = 13,
        Parent = card,
    })
    corner(button, 9)

    SkillButtons[skillId] = button
end

-- Result screen
local ResultFrame = make("Frame", {
    Size = UDim2.new(0, 450, 0, 260),
    Position = UDim2.new(0.5, -225, 0.5, -130),
    BackgroundColor3 = Color3.fromRGB(18, 20, 28),
    BorderSizePixel = 0,
    Visible = false,
    Parent = Gui,
})
corner(ResultFrame, 16)
stroke(ResultFrame, Color3.fromRGB(255, 215, 100), 2, 0.2)

local ResultTitle = createText(ResultFrame, "", UDim2.new(1, -30, 0, 70), UDim2.new(0, 15, 0, 20), 30)
ResultTitle.Font = Enum.Font.GothamBlack

local ResultInfo = createText(ResultFrame, "", UDim2.new(1, -50, 0, 70), UDim2.new(0, 25, 0, 92), 18)
ResultInfo.TextWrapped = true

local ReturnButton = make("TextButton", {
    Size = UDim2.new(0.7, 0, 0, 52),
    Position = UDim2.new(0.15, 0, 1, -70),
    BackgroundColor3 = Color3.fromRGB(45, 115, 220),
    BorderSizePixel = 0,
    Text = "RETURN TO MENU",
    Font = Enum.Font.GothamBlack,
    TextColor3 = Color3.fromRGB(255, 255, 255),
    TextSize = 18,
    Parent = ResultFrame,
})
corner(ReturnButton, 12)

--========================================================
-- UI UPDATE
--========================================================

local ModeButtons = {}

local function updateShop()
    local price = damageUpgradePrice()
    local hpPrice = healthUpgradePrice()

    DamageInfo.Text = string.format(
        "Base Damage: %d\nLevel: %d\nEffective: %d",
        State.Damage,
        State.DamageLevel,
        getEffectiveDamage()
    )

    UpgradeButton.Text = string.format(
        "UPGRADE +10 DMG  |  %d ĐIỂM",
        price
    )

    HealthInfo.Text = string.format(
        "Base Max HP: %d\nEffective Max HP: %d\nLevel: %d",
        getHealthUpgradeBase(),
        getEffectiveMaxHealth(),
        State.MaxHealthLevel
    )

    HealthUpgradeButton.Text = string.format(
        "UPGRADE +25 HP  |  %d ĐIỂM",
        hpPrice
    )

    GameShopInfo.Text = string.format(
        "Damage: %d\nMax HP: %d\nDamage Upgrade: %d Điểm\nHP Upgrade: %d Điểm",
        getEffectiveDamage(),
        getEffectiveMaxHealth(),
        price,
        hpPrice
    )

    GameUpgradeButton.Text = string.format(
        "MUA +10 DAMAGE - %d ĐIỂM",
        price
    )
end

local function updateHUD()
    State.MaxPlayerHP = getEffectiveMaxHealth()
    State.PlayerHP = math.clamp(State.PlayerHP, 0, State.MaxPlayerHP)

    local hpPercent = math.clamp(State.PlayerHP / State.MaxPlayerHP, 0, 1)

    HPBar.Size = UDim2.new(hpPercent, 0, 1, 0)
    HPText.Text = string.format(
        "HP %d / %d",
        round(State.PlayerHP),
        State.MaxPlayerHP
    )

    if hpPercent > 0.60 then
        HPBar.BackgroundColor3 = Color3.fromRGB(50, 215, 90)
    elseif hpPercent > 0.30 then
        HPBar.BackgroundColor3 = Color3.fromRGB(245, 175, 45)
    else
        HPBar.BackgroundColor3 = Color3.fromRGB(230, 60, 60)
    end

    CoinTop.Text = "ĐIỂM: " .. State.Coins
    HUDCoin.Text = "ĐIỂM: " .. State.Coins
    DamageHUD.Text = "DMG: " .. getEffectiveDamage()
    if State.SelectedMode == "Endless" then
        WaveLabel.Text = string.format("ENDLESS  •  WAVE %d", State.CurrentWave)
    else
        WaveLabel.Text = string.format(
            "%s  •  WAVE %d/%d",
            MODES[State.SelectedMode].Name,
            State.CurrentWave,
            TOTAL_WAVES
        )
    end

    updateShop()
end

local function selectMode(modeName)
    State.SelectedMode = modeName

    for name, button in pairs(ModeButtons) do
        if name == modeName then
            button.BackgroundColor3 = Color3.fromRGB(55, 115, 220)
            button.TextColor3 = Color3.fromRGB(255, 255, 255)
        else
            button.BackgroundColor3 = Color3.fromRGB(40, 44, 56)
            button.TextColor3 = Color3.fromRGB(210, 215, 225)
        end
    end

    local data = MODES[modeName]
    ModeDescription.Text = data.Description
    updateHUD()
end

for _, modeName in ipairs({"Easy", "Normal", "Hard", "Hell", "Endless"}) do
    local button = make("TextButton", {
        BackgroundColor3 = Color3.fromRGB(40, 44, 56),
        BorderSizePixel = 0,
        Text = MODES[modeName].Name,
        Font = Enum.Font.GothamBlack,
        TextColor3 = Color3.fromRGB(220, 225, 235),
        TextSize = 18,
        Parent = ModeContainer,
    })
    corner(button, 10)
    stroke(button, Color3.fromRGB(110, 120, 145), 1, 0.35)

    ModeButtons[modeName] = button
    button.MouseButton1Click:Connect(function()
        if not State.Running then
            selectMode(modeName)
        end
    end)
end

selectMode("Normal")
updateHUD()

--========================================================
-- SHOP
--========================================================

local function buyDamage()
    local price = damageUpgradePrice()

    if State.Coins < price then
        StatusLabel.Text = "KHÔNG ĐỦ ĐIỂM!"
        return false
    end

    State.Coins -= price
    State.DamageLevel += 1
    State.Damage += 10

    StatusLabel.Text = "DAMAGE +10!"
    saveProgress()
    updateHUD()
    return true
end

local function buyHealth()
    local price = healthUpgradePrice()

    if State.Coins < price then
        StatusLabel.Text = "KHÔNG ĐỦ ĐIỂM!"
        return false
    end

    State.Coins -= price
    State.MaxHealthLevel += 1

    State.MaxPlayerHP = getEffectiveMaxHealth()
    State.PlayerHP = math.min(State.MaxPlayerHP, State.PlayerHP + 25)

    StatusLabel.Text = "MAX HP +25!"
    saveProgress()
    updateHUD()
    return true
end

UpgradeButton.MouseButton1Click:Connect(buyDamage)
GameUpgradeButton.MouseButton1Click:Connect(buyDamage)
HealthUpgradeButton.MouseButton1Click:Connect(buyHealth)

OpenShopButton.MouseButton1Click:Connect(function()
    GameShop.Visible = not GameShop.Visible
end)

CloseShop.MouseButton1Click:Connect(function()
    GameShop.Visible = false
end)

--========================================================
-- INVENTORY / SKILL LOGIC
--========================================================

local function updateInventoryUI()
    local relic = RELICS.TitanCore
    local owned = hasInventoryItem(relic.Id)
    local equipped = isRelicEquipped(relic.Id)

    RelicInfo.Text = relic.Description
        .. "\nChance nhận sau khi WIN: "
        .. relic.Chance
        .. "%\n"
        .. (owned and "ĐÃ NHẬN" or "CHƯA CÓ")

    if not owned then
        EquipRelicButton.Text = "LOCKED"
        EquipRelicButton.BackgroundColor3 = Color3.fromRGB(75, 75, 85)
    elseif equipped then
        EquipRelicButton.Text = "UNEQUIP"
        EquipRelicButton.BackgroundColor3 = Color3.fromRGB(125, 70, 200)
    else
        EquipRelicButton.Text = "EQUIP"
        EquipRelicButton.BackgroundColor3 = Color3.fromRGB(75, 135, 90)
    end
end

local function updateSkillUI()
    for skillId, button in pairs(SkillButtons) do
        local data = SKILLS[skillId]
        local unlocked = State.UnlockedSkills[skillId] == true
        local remaining = math.max(0, (State.SkillCooldowns[skillId] or 0) - time())

        if not unlocked then
            button.Text = "UNLOCK\n" .. data.Cost .. " ĐIỂM"
            button.BackgroundColor3 = Color3.fromRGB(65, 95, 165)
        elseif remaining > 0 then
            button.Text = string.format("COOLDOWN\n%.1fs", remaining)
            button.BackgroundColor3 = Color3.fromRGB(75, 75, 85)
        else
            button.Text = "USE\nCD " .. data.Cooldown .. "s"
            button.BackgroundColor3 = Color3.fromRGB(180, 100, 45)
        end
    end
end

local function equipRelic()
    local id = "TitanCore"

    if not hasInventoryItem(id) then
        StatusLabel.Text = "CHƯA CÓ TITAN CORE!"
        return
    end

    if State.EquippedRelic == id then
        State.EquippedRelic = nil
        StatusLabel.Text = "UNEQUIPPED TITAN CORE"
    else
        State.EquippedRelic = id
        StatusLabel.Text = "TITAN CORE EQUIPPED!"
    end

    State.MaxPlayerHP = getEffectiveMaxHealth()
    State.PlayerHP = math.min(State.PlayerHP, State.MaxPlayerHP)
    saveProgress()
    updateInventoryUI()
    updateHUD()
end

EquipRelicButton.MouseButton1Click:Connect(equipRelic)

OpenInventoryButton.MouseButton1Click:Connect(function()
    InventoryFrame.Visible = not InventoryFrame.Visible
    SkillFrame.Visible = false
    GameShop.Visible = false
    updateInventoryUI()
end)

CloseInventory.MouseButton1Click:Connect(function()
    InventoryFrame.Visible = false
end)

OpenSkillButton.MouseButton1Click:Connect(function()
    -- Skill is its own menu. Opening it always closes the other popup menus.
    SkillFrame.Visible = not SkillFrame.Visible
    InventoryFrame.Visible = false
    GameShop.Visible = false
    updateSkillUI()
end)

CloseSkill.MouseButton1Click:Connect(function()
    SkillFrame.Visible = false
end)

local function unlockOrUseSkill(skillId)
    local data = SKILLS[skillId]

    if not State.UnlockedSkills[skillId] then
        if State.Coins < data.Cost then
            StatusLabel.Text = "KHÔNG ĐỦ ĐIỂM!"
            return
        end

        State.Coins -= data.Cost
        State.UnlockedSkills[skillId] = true
        saveProgress()
        StatusLabel.Text = data.Name .. " UNLOCKED!"
        updateHUD()
        updateSkillUI()
        return
    end

    local readyAt = State.SkillCooldowns[skillId] or 0
    if time() < readyAt then
        return
    end

    State.SkillCooldowns[skillId] = time() + data.Cooldown

    if skillId == "Berserk" then
        State.SkillBerserkUntil = time() + 10
        StatusLabel.Text = "BERSERK: x2 DAMAGE!"

    elseif skillId == "Shockwave" then
        if PlayerRoot then
            for i = #Mobs, 1, -1 do
                local mob = Mobs[i]
                if mob.Root and mob.Root.Parent then
                    local distance = (PlayerRoot.Position - mob.Root.Position).Magnitude
                    if distance <= 12 then
                        local hitDamage = getEffectiveDamage() * 3
                        mob.Health -= hitDamage
                        mob.Health = math.max(0, mob.Health)
                        mob.HealthText.Text = string.format("%d / %d", mob.Health, mob.MaxHealth)
                        mob.HitFlash = 0.25

                        if mob.Health <= 0 then
                            rewardKill(mob)
                            removeMob(mob)
                        end
                    end
                end
            end
            if #Mobs == 0 then
                task.spawn(completeWave)
            end
        end
        StatusLabel.Text = "SHOCKWAVE!"

    elseif skillId == "Heal" then
        local healAmount = math.floor(State.MaxPlayerHP * 0.50)
        State.PlayerHP = math.min(State.MaxPlayerHP, State.PlayerHP + healAmount)
        StatusLabel.Text = "HEAL +" .. healAmount

    elseif skillId == "Freeze" then
        for _, mob in ipairs(Mobs) do
            mob.FrozenUntil = time() + 6
        end
        StatusLabel.Text = "TIME FREEZE!"

    elseif skillId == "Meteor" then
        if PlayerRoot then
            for i = #Mobs, 1, -1 do
                local mob = Mobs[i]
                if mob.Root and mob.Root.Parent then
                    local distance = (PlayerRoot.Position - mob.Root.Position).Magnitude
                    if distance <= 18 then
                        local hitDamage = getEffectiveDamage() * 6
                        mob.Health -= hitDamage
                        mob.Health = math.max(0, mob.Health)
                        mob.HealthText.Text = string.format("%d / %d", mob.Health, mob.MaxHealth)
                        mob.HitFlash = 0.45

                        if mob.Health <= 0 then
                            rewardKill(mob)
                            removeMob(mob)
                        end
                    end
                end
            end
            if #Mobs == 0 then
                task.spawn(completeWave)
            end
        end
        StatusLabel.Text = "METEOR IMPACT!"
    end

    updateHUD()
    updateSkillUI()
end

for skillId, button in pairs(SkillButtons) do
    button.MouseButton1Click:Connect(function()
        unlockOrUseSkill(skillId)
    end)
end

--========================================================
-- MOB CREATION
--========================================================

local function createMob(wave, index, spawnPosition, stats)
    local appearance = APPEARANCES[((wave-1)%#APPEARANCES)+1]

    local model = make("Model", {
        Name = string.format("%s_%d_%d", appearance.Name, wave, index),
        Parent = MobFolder,
    })

    local root = make("Part", {
        Name = "HumanoidRootPart",
        Size = Vector3.new(2, 2, 2),
        Anchored = true,
        CanCollide = false,
        Transparency = 1,
        CFrame = CFrame.new(spawnPosition),
        Parent = model,
    })

    local bodySize = stats.Boss and 8 or 3.3
    local headSize = stats.Boss and 4.8 or 2.1

    local body = make("Part", {
        Name = "Body",
        Size = Vector3.new(bodySize, bodySize, bodySize),
        Anchored = true,
        CanCollide = false,
        Material = appearance.Material,
        Color = appearance.BodyColor,
        Shape = Enum.PartType.Ball,
        CFrame = root.CFrame,
        Parent = model,
    })

    local head = make("Part", {
        Name = "Head",
        Size = Vector3.new(headSize, headSize, headSize),
        Anchored = true,
        CanCollide = false,
        Material = appearance.Material,
        Color = appearance.HeadColor,
        Shape = Enum.PartType.Ball,
        CFrame = root.CFrame * CFrame.new(0, bodySize * 0.72, 0),
        Parent = model,
    })

    -- Eyes
    for side = -1, 1, 2 do
        local eye = make("Part", {
            Name = "Eye",
            Shape = Enum.PartType.Ball,
            Size = Vector3.new(stats.Boss and 0.85 or 0.38, stats.Boss and 0.85 or 0.38, stats.Boss and 0.85 or 0.38),
            Anchored = true,
            CanCollide = false,
            Material = Enum.Material.Neon,
            Color = Color3.fromRGB(255, 255, 255),
            CFrame = head.CFrame * CFrame.new((stats.Boss and 1.1 or 0.45) * side, 0, -(stats.Boss and 1.9 or 0.9)),
            Parent = model,
        })
    end

    -- Extra appearance
    if appearance.Shape == "Spikes" or appearance.Shape == "Boss" then
        local spikeCount = appearance.Shape == "Boss" and 8 or 5
        for spike = 1, spikeCount do
            local angle = (math.pi * 2 / spikeCount) * spike
            local offset = Vector3.new(math.cos(angle) * bodySize * 0.55, 0.2, math.sin(angle) * bodySize * 0.55)

            make("Part", {
                Name = "Spike",
                Shape = Enum.PartType.Ball,
                Size = Vector3.new(stats.Boss and 1.8 or 0.8, stats.Boss and 1.8 or 0.8, stats.Boss and 1.8 or 0.8),
                Anchored = true,
                CanCollide = false,
                Material = Enum.Material.Neon,
                Color = appearance.HeadColor,
                CFrame = root.CFrame * CFrame.new(offset),
                Parent = model,
            })
        end
    end

    local billboard = make("BillboardGui", {
        Name = "HealthGui",
        Size = UDim2.new(0, stats.Boss and 190 or 130, 0, 45),
        StudsOffset = Vector3.new(0, stats.Boss and 6 or 3, 0),
        AlwaysOnTop = true,
        Parent = head,
    })

    local healthText = make("TextLabel", {
        Size = UDim2.fromScale(1, 1),
        BackgroundTransparency = 1,
        Text = string.format("%d / %d", stats.Health, stats.MaxHealth),
        Font = Enum.Font.GothamBlack,
        TextColor3 = stats.Boss and Color3.fromRGB(255, 80, 80) or Color3.fromRGB(255, 255, 255),
        TextStrokeTransparency = 0,
        TextScaled = true,
        Parent = billboard,
    })

    local mob = {
        Model = model,
        Root = root,
        Body = body,
        Head = head,
        HealthText = healthText,
        Health = stats.Health,
        MaxHealth = stats.MaxHealth,
        Damage = stats.Damage,
        Speed = stats.Speed,
        Reward = stats.Reward,
        Boss = stats.Boss,
        FollowPlayer = stats.Boss or math.random() < 0.58,
        MoveDirection = Vector3.new(0, 0, 0),
        NextDirectionTime = 0,
        Bob = math.random() * 6,
        HitFlash = 0,
    }

    table.insert(Mobs, mob)
    return mob
end

--========================================================
-- WAVE
--========================================================

local function getWaveStats(wave)
    local base = WAVE_BASE[wave]
    local mode = currentMode()

    return {
        Count = math.max(1, round(base.Count * mode.CountMultiplier)),
        Health = round(base.Health * mode.HealthMultiplier),
        MaxHealth = round(base.Health * mode.HealthMultiplier),
        Damage = round(base.Damage * mode.DamageMultiplier),
        Speed = base.Speed * mode.SpeedMultiplier,
        Reward = round(base.Coin * mode.CoinMultiplier),
        Boss = base.Boss == true,
    }
end

local function spawnWave(wave)
    if not PlayerRoot then
        getCharacter()
    end

    local stats = getWaveStats(wave)
    StatusLabel.Text = string.format("WAVE %d START!", wave)

    for i = 1, stats.Count do
        if not State.Running then
            return
        end

        local angle = math.random() * math.pi * 2
        local distance = stats.Boss and 18 or math.random(9, 20)

        local spawnPosition = PlayerRoot.Position + Vector3.new(
            math.cos(angle) * distance,
            0,
            math.sin(angle) * distance
        )

        local perMobStats = {
            Health = stats.Health,
            MaxHealth = stats.MaxHealth,
            Damage = stats.Damage,
            Speed = stats.Speed,
            Reward = stats.Reward,
            Boss = stats.Boss,
        }

        if not stats.Boss then
            local variation = math.random(90, 110) / 100
            perMobStats.Health = round(perMobStats.Health * variation)
            perMobStats.MaxHealth = perMobStats.Health
        end

        createMob(wave, i, spawnPosition, perMobStats)
        task.wait(stats.Boss and 0 or 0.06)
    end

    updateHUD()

    task.delay(1, function()
        if State.Running and #Mobs > 0 then
            StatusLabel.Text = ""
        end
    end)
end

local function showResult(win)
    if win and not hasInventoryItem("TitanCore") then
        if math.random(1, 100) <= RELICS.TitanCore.Chance then
            table.insert(State.Inventory, "TitanCore")
            StatusLabel.Text = "LEGENDARY DROP: TITAN CORE!"
            saveProgress()
        end
    end

    State.Running = false
    HUD.Visible = false
    GameShop.Visible = false
    clearMobs()

    ResultFrame.Visible = true

    if win then
        ResultTitle.Text = "YOU WIN!"
        ResultTitle.TextColor3 = Color3.fromRGB(255, 220, 90)
        ResultInfo.Text = string.format(
            "Bạn đã clear toàn bộ 5 wave ở mode %s.\nTổng Điểm còn lại: %d\nDamage cuối: %d",
            MODES[State.SelectedMode].Name,
            State.Coins,
            getEffectiveDamage()
        )
    else
        ResultTitle.Text = "DEFEATED"
        ResultTitle.TextColor3 = Color3.fromRGB(255, 85, 85)
        ResultInfo.Text = "Bạn đã bị hạ. Quay lại menu để chơi lại!"
    end
end

local function completeWave()
    if State.WaveTransition or not State.Running then
        return
    end

    State.WaveTransition = true

    if State.SelectedMode ~= "Endless" and State.CurrentWave >= TOTAL_WAVES then
        StatusLabel.Text = "ALL WAVES CLEARED!"
        task.wait(1.2)
        if State.Running then
            showResult(true)
        end
        -- Safety refresh: some mobile/executor UIs can miss the first visibility update.
        State.Running = false
        HUD.Visible = false
        GameShop.Visible = false
        ResultFrame.Visible = true
        MainMenu.Visible = false
        if MapMenu then MapMenu.Visible = false end
        State.WaveTransition = false
        return
    end

    StatusLabel.Text = State.SelectedMode == "Endless" and ("ENDLESS WAVE " .. State.CurrentWave .. " CLEARED!") or "WAVE CLEARED!"
    task.wait(WAVE_DELAY)

    if State.Running then
        State.CurrentWave += 1
        updateHUD()
        spawnWave(State.CurrentWave)
    end

    State.WaveTransition = false
end

--========================================================
-- DAMAGE
--========================================================

local function rewardKill(mob)
    State.Coins += mob.Reward
    saveProgress()
    StatusLabel.Text = "+" .. mob.Reward .. " ĐIỂM"
    updateHUD()

    task.delay(0.55, function()
        if State.Running and #Mobs > 0 and StatusLabel.Text:find("ĐIỂM") then
            StatusLabel.Text = ""
        end
    end)
end

local function removeMob(mob)
    for i = #Mobs, 1, -1 do
        if Mobs[i] == mob then
            table.remove(Mobs, i)
            break
        end
    end

    if mob.Model then
        mob.Model:Destroy()
    end
end

local function damageMob(mob)
    if not State.Running then
        return
    end

    if not mob.Model or not mob.Model.Parent then
        return
    end

    mob.Health -= getEffectiveDamage()
    mob.Health = math.max(0, mob.Health)
    mob.HealthText.Text = string.format("%d / %d", mob.Health, mob.MaxHealth)

    mob.HitFlash = HIT_FLASH_TIME

    if mob.Health <= 0 then
        rewardKill(mob)
        removeMob(mob)

        if #Mobs == 0 then
            task.spawn(completeWave)
        end
    end
end

local function swingAttack()
    if not State.Running or not PlayerRoot then
        return
    end

    local now = time()
    if now - State.LastAttack < ATTACK_COOLDOWN then
        return
    end

    State.LastAttack = now

    for i = #Mobs, 1, -1 do
        local mob = Mobs[i]
        if mob.Root and mob.Root.Parent then
            local distance = (PlayerRoot.Position - mob.Root.Position).Magnitude
            local allowedRange = ATTACK_RANGE + (mob.Boss and 1.5 or 0)

            if distance <= allowedRange then
                damageMob(mob)
            end
        end
    end
end

local function damagePlayer(amount)
    if not State.Running then
        return
    end

    local now = time()
    if now - State.LastHit < 0.70 then
        return
    end

    State.LastHit = now
    State.PlayerHP = math.max(0, State.PlayerHP - amount)
    updateHUD()

    if State.PlayerHP <= 0 then
        StatusLabel.Text = "YOU DIED!"
        task.wait(RESPAWN_DELAY)

        -- Restart current wave
        clearMobs()
        State.PlayerHP = State.MaxPlayerHP
        State.LastHit = 0
        updateHUD()

        if State.Running then
            StatusLabel.Text = "RESTARTING WAVE..."
            task.wait(1)
            spawnWave(State.CurrentWave)
        end
    end
end

--========================================================
-- MOB AI
--========================================================

table.insert(Connections, RunService.RenderStepped:Connect(function(dt)
    if not State.Running or not PlayerRoot then
        return
    end

    for i = #Mobs, 1, -1 do
        local mob = Mobs[i]

        if not mob.Root or not mob.Root.Parent then
            table.remove(Mobs, i)
            continue
        end

        local position = mob.Root.Position
        local moveDirection

        if mob.FrozenUntil and time() < mob.FrozenUntil then
            moveDirection = Vector3.zero
        elseif mob.FollowPlayer then
            local offset = PlayerRoot.Position - position
            local flat = Vector3.new(offset.X, 0, offset.Z)

            if flat.Magnitude > 0.001 then
                moveDirection = flat.Unit
            else
                moveDirection = Vector3.zero
            end
        else
            if time() >= mob.NextDirectionTime then
                mob.NextDirectionTime = time() + math.random(8, 20) / 10

                local randomDirection = Vector3.new(
                    math.random(-100, 100),
                    0,
                    math.random(-100, 100)
                )

                if randomDirection.Magnitude > 0 then
                    mob.MoveDirection = randomDirection.Unit
                end

                -- Random mobs occasionally switch to chasing
                if math.random() < 0.18 then
                    mob.FollowPlayer = true
                end
            end

            moveDirection = mob.MoveDirection
        end

        -- Random mobs that wander too far are redirected
        if not mob.FollowPlayer and (position - PlayerRoot.Position).Magnitude > 40 then
            local toward = PlayerRoot.Position - position
            moveDirection = Vector3.new(toward.X, 0, toward.Z).Unit
        end

        local newPosition = position + moveDirection * mob.Speed * dt
        newPosition = Vector3.new(newPosition.X, PlayerRoot.Position.Y, newPosition.Z)

        local lookCFrame
        if moveDirection.Magnitude > 0.001 then
            lookCFrame = CFrame.lookAt(newPosition, newPosition + moveDirection)
        else
            lookCFrame = CFrame.new(newPosition)
        end

        mob.Root.CFrame = lookCFrame

        local bobOffset = math.sin(time() * 3 + mob.Bob) * 0.12

        mob.Body.CFrame = lookCFrame * CFrame.new(0, bobOffset, 0)
        mob.Head.CFrame = lookCFrame * CFrame.new(0, mob.Body.Size.Y * 0.72 + bobOffset, 0)

        -- Move all visual extras with body
        for _, child in ipairs(mob.Model:GetChildren()) do
            if child:IsA("BasePart") and child ~= mob.Root and child ~= mob.Body and child ~= mob.Head then
                if child.Name == "Eye" or child.Name == "Spike" then
                    -- approximate orbit/attachment from the current model center
                    local relative = child.Position - position
                    if child.Name == "Spike" then
                        local localOffset = lookCFrame:VectorToObjectSpace(relative)
                        child.CFrame = lookCFrame * CFrame.new(localOffset)
                    end
                end
            end
        end

        -- Reposition eyes by simple local offsets
        local eyeIndex = 0
        for _, child in ipairs(mob.Model:GetChildren()) do
            if child:IsA("BasePart") and child.Name == "Eye" then
                eyeIndex += 1
                local side = eyeIndex == 1 and -1 or 1
                local scale = mob.Boss and 1.1 or 0.45
                local front = mob.Boss and 1.9 or 0.9
                child.CFrame = mob.Head.CFrame * CFrame.new(scale * side, 0, -front)
            end
        end

        if mob.HitFlash > 0 then
            mob.HitFlash -= dt
            mob.Body.Color = Color3.fromRGB(255, 255, 255)
        else
            mob.Body.Color = APPEARANCES[State.CurrentWave].BodyColor
        end

        local distance = (PlayerRoot.Position - newPosition).Magnitude
        local touchRange = mob.Boss and 5.0 or 3.2

        if distance <= touchRange then
            damagePlayer(mob.Damage)
        end
    end
end))

--========================================================
-- INPUT
--========================================================

table.insert(Connections, UserInputService.InputBegan:Connect(function(input, processed)
    if processed then
        return
    end

    if input.UserInputType == Enum.UserInputType.MouseButton1 then
        swingAttack()
    end

    if input.KeyCode == Enum.KeyCode.F or input.KeyCode == Enum.KeyCode.ButtonR2 then
        swingAttack()
    end
end))

AttackButton.MouseButton1Click:Connect(swingAttack)

local function connectTool(tool)
    if not tool:IsA("Tool") then
        return
    end

    tool.Activated:Connect(swingAttack)
end

local function connectCharacterTools(character)
    for _, child in ipairs(character:GetChildren()) do
        connectTool(child)
    end

    character.ChildAdded:Connect(connectTool)
end

if Player.Character then
    connectCharacterTools(Player.Character)
end

table.insert(Connections, Player.CharacterAdded:Connect(function(character)
    task.wait()
    connectCharacterTools(character)
end))

--========================================================
-- V8 MULTISIGMA ROOMS + CLIENT BOTS
--========================================================

local MultiSigmaFolder = Workspace:FindFirstChild("ClientSideMultiSigma")
if MultiSigmaFolder then MultiSigmaFolder:Destroy() end
MultiSigmaFolder = Instance.new("Folder")
MultiSigmaFolder.Name = "ClientSideMultiSigma"
MultiSigmaFolder.Parent = Workspace

local MultiSigmaRoomFrame = make("Frame", {
    Size = UDim2.new(0.88,0,0,390),
    Position = UDim2.new(.5,0,.5,0),
    AnchorPoint = Vector2.new(.5,.5),
    BackgroundColor3 = Color3.fromRGB(18,20,29),
    BorderSizePixel = 0,
    Visible = false,
    ZIndex = 700,
    Parent = Gui,
})
corner(MultiSigmaRoomFrame,16)
stroke(MultiSigmaRoomFrame,Color3.fromRGB(120,150,255),2,.2)
local MSRoomTitle=createText(MultiSigmaRoomFrame,"MULTISIGMA • RANDOM ROOMS",UDim2.new(1,-60,0,45),UDim2.new(0,20,0,10),22)
MSRoomTitle.Font=Enum.Font.GothamBlack
MSRoomTitle.ZIndex=701
local MSRoomInfo=createText(MultiSigmaRoomFrame,"Chọn phòng để vào. Mỗi phòng có tối đa 4 slot.",UDim2.new(1,-40,0,28),UDim2.new(0,20,0,50),13)
MSRoomInfo.TextColor3=Color3.fromRGB(185,195,215);MSRoomInfo.ZIndex=701
local MSRoomList=make("ScrollingFrame",{Size=UDim2.new(1,-30,1,-115),Position=UDim2.new(0,15,0,85),BackgroundTransparency=1,BorderSizePixel=0,ScrollBarThickness=5,CanvasSize=UDim2.new(),ZIndex=701,Parent=MultiSigmaRoomFrame})
local MSRoomLayout=make("UIListLayout",{Padding=UDim.new(0,9),SortOrder=Enum.SortOrder.LayoutOrder,Parent=MSRoomList})
local MSClose=make("TextButton",{Size=UDim2.new(0,40,0,40),Position=UDim2.new(1,-50,0,8),BackgroundTransparency=1,Text="X",Font=Enum.Font.GothamBlack,TextColor3=Color3.fromRGB(255,90,90),TextSize=25,ZIndex=702,Parent=MultiSigmaRoomFrame})
MSClose.Activated:Connect(function() MultiSigmaRoomFrame.Visible=false end)

local MultiSigmaBots = {}
local MultiSigmaLastHeal = 0

local function destroyMultiSigmaBots()
    for i=#MultiSigmaBots,1,-1 do
        local b=MultiSigmaBots[i]
        if b.Model then b.Model:Destroy() end
        table.remove(MultiSigmaBots,i)
    end
    MultiSigmaLastHeal=0
end

local function makeBotModel(name, role, spawnPos)
    local source=Player.Character
    if not source then return nil end
    local clone
    pcall(function() clone=source:Clone() end)
    if not clone then return nil end
    clone.Name=name
    clone.Parent=MultiSigmaFolder
    for _,d in ipairs(clone:GetDescendants()) do
        if d:IsA("Script") or d:IsA("LocalScript") or d:IsA("ModuleScript") then
            d:Destroy()
        elseif d:IsA("BasePart") then
            d.Anchored=true
            d.CanCollide=false
            d.CanTouch=false
            d.CanQuery=false
        end
    end
    local hum=clone:FindFirstChildOfClass("Humanoid")
    local root=clone:FindFirstChild("HumanoidRootPart")
    if hum then hum.DisplayName=role=="Healer" and "💚 HEAL BOT" or "⚔ ATTACK BOT" end
    if root then clone:PivotTo(CFrame.new(spawnPos)) end
    return {Model=clone,Root=root,Role=role,NextAttack=0,NextMove=0}
end

local function spawnMultiSigmaBots(roomMap, occupancy)
    destroyMultiSigmaBots()
    if not PlayerRoot then return end
    local base=PlayerRoot.Position
    local attackers=math.clamp(occupancy-1,1,2)
    for i=1,attackers do
        local b=makeBotModel("MultiSigma_Attacker_"..i,"Attacker",base+Vector3.new((i==1 and -9 or 9),0,7))
        if b then table.insert(MultiSigmaBots,b) end
    end
    local healer=makeBotModel("MultiSigma_Healer","Healer",base+Vector3.new(0,0,13))
    if healer then table.insert(MultiSigmaBots,healer) end
    MultiSigmaLastHeal=time()
end

local function chooseNearestMob(pos)
    local best,dist
    for _,mob in ipairs(Mobs) do
        if mob and mob.Model and mob.Model.Parent and mob.Root and mob.Health>0 then
            local d=(mob.Root.Position-pos).Magnitude
            if not dist or d<dist then best,dist=mob,d end
        end
    end
    return best,dist
end

local function updateMultiSigmaBots(dt)
    if not State.MultiSigmaActive or not State.Running or not PlayerRoot then return end
    local now=time()
    for _,bot in ipairs(MultiSigmaBots) do
        if bot.Model and bot.Model.Parent and bot.Root then
            if bot.Role=="Healer" then
                local target=PlayerRoot.Position+Vector3.new(0,0,8)
                local delta=target-bot.Root.Position
                if delta.Magnitude>2 then
                    local step=math.min(delta.Magnitude,7*dt)
                    bot.Model:PivotTo(CFrame.new(bot.Root.Position+delta.Unit*step, target))
                end
                if now-MultiSigmaLastHeal>=40 then
                    local amount=math.max(1,math.floor(State.MaxPlayerHP*0.35))
                    State.PlayerHP=math.min(State.MaxPlayerHP,State.PlayerHP+amount)
                    MultiSigmaLastHeal=now
                    StatusLabel.Text="💚 HEAL BOT: +"..amount.." HP"
                    updateHUD()
                end
            else
                local mob,dist=chooseNearestMob(bot.Root.Position)
                if mob and mob.Root then
                    local target=mob.Root.Position+Vector3.new(0,0,4.5)
                    local delta=target-bot.Root.Position
                    if delta.Magnitude>2 then
                        local step=math.min(delta.Magnitude,10*dt)
                        bot.Model:PivotTo(CFrame.new(bot.Root.Position+delta.Unit*step,mob.Root.Position))
                    elseif now>=bot.NextAttack then
                        bot.NextAttack=now+0.45
                        local oldDamage=State.Damage
                        State.Damage=math.max(8,math.floor(oldDamage*0.55))
                        damageMob(mob)
                        State.Damage=oldDamage
                    end
                end
            end
        end
    end
end

table.insert(Connections,RunService.Heartbeat:Connect(updateMultiSigmaBots))

local function randomMultiSigmaRooms()
    for _,c in ipairs(MSRoomList:GetChildren()) do
        if not c:IsA("UIListLayout") then c:Destroy() end
    end
    local maps={{id=3,name="MAGMA",icon="🔥"},{id=1,name="SNOW",icon="❄"}}
    for i=1,6 do
        local m=maps[math.random(1,#maps)]
        local slots=math.random(1,3)
        -- Ensure the requested examples appear frequently.
        if i==1 then m={id=3,name="MAGMA",icon="🔥"};slots=2 end
        if i==2 then m={id=1,name="SNOW",icon="❄"};slots=3 end
        local card=make("TextButton",{Size=UDim2.new(1,-8,0,52),BackgroundColor3=Color3.fromRGB(35,39,53),BorderSizePixel=0,Text="",Font=Enum.Font.GothamBold,TextColor3=Color3.new(1,1,1),TextSize=15,ZIndex=702,Parent=MSRoomList})
        corner(card,10);stroke(card,m.id==3 and Color3.fromRGB(255,90,45) or Color3.fromRGB(100,190,255),1,.35)
        card.Text=string.format("%s  %s MAP  •  %d/4",m.icon,m.name,slots)
        card.Activated:Connect(function()
            if State.Starting or State.Running then return end
            State.MultiSigmaActive=true
            State.MultiSigmaMap=m.id
            State.MultiSigmaRoom=slots
            State.Map=m.id
            State.SelectedMode="MultiSigma"
            MultiSigmaRoomFrame.Visible=false
            State.Starting=true
            MainMenu.Visible=false
            ResultFrame.Visible=false
            HUD.Visible=true
            StatusLabel.Text=string.format("MULTISIGMA • %s • START IN 4s",m.name)
            task.wait(4)
            if not State.MultiSigmaActive then State.Starting=false return end
            resetRunState()
            spawnMultiSigmaBots(m.name,slots)
            StatusLabel.Text="MULTISIGMA READY • BOT TEAM ONLINE"
            if State.Running then spawnWave(State.CurrentWave) end
            State.Starting=false
        end)
    end
    MSRoomList.CanvasSize=UDim2.new(0,0,0,6*61)
end

local MultiSigmaButton=make("TextButton",{Size=UDim2.new(0.56,-30,0,45),Position=UDim2.new(0.02,0,1,-128),BackgroundColor3=Color3.fromRGB(100,65,185),BorderSizePixel=0,Text="🤖 MULTISIGMA",Font=Enum.Font.GothamBlack,TextColor3=Color3.new(1,1,1),TextSize=17,Parent=Back})
corner(MultiSigmaButton,11);stroke(MultiSigmaButton,Color3.fromRGB(190,150,255),1,.35)
MultiSigmaButton.Activated:Connect(function()
    if State.Running or State.Starting then return end
    State.SelectedMode="MultiSigma"
    MultiSigmaRoomFrame.Visible=true
    randomMultiSigmaRooms()
end)

local function endMultiSigma()
    State.MultiSigmaActive=false
    State.MultiSigmaMap=nil
    State.MultiSigmaRoom=nil
    destroyMultiSigmaBots()
end

-- Make sure any normal result/return also cleans the client bots.
local oldShowResultV8=showResult
showResult=function(win)
    endMultiSigma()
    return oldShowResultV8(win)
end

--========================================================
-- START / RETURN
--========================================================

local function resetRunState()
    clearMobs()

    State.Running = true
    State.CurrentWave = 1
    State.MaxPlayerHP = getEffectiveMaxHealth()
    State.PlayerHP = State.MaxPlayerHP
    State.LastAttack = 0
    State.LastHit = 0
    State.WaveTransition = false

    updateHUD()
end

StartButton.MouseButton1Click:Connect(function()
    if State.Starting or State.Running then
        return
    end
    if State.SelectedMode == "MultiSigma" then
        MultiSigmaRoomFrame.Visible=true
        randomMultiSigmaRooms()
        return
    end

    State.Starting = true
    MainMenu.Visible = false
    if MapMenu then MapMenu.Visible = false end
    ResultFrame.Visible = false
    HUD.Visible = true
    GameShop.Visible = false

    resetRunState()
    StatusLabel.Text = "PREPARE..."

    task.wait(1.5)

    if State.Running then
        spawnWave(State.CurrentWave)
    end

    State.Starting = false
end)

ReturnButton.MouseButton1Click:Connect(function()
    endMultiSigma()
    MultiSigmaRoomFrame.Visible=false
    ResultFrame.Visible = false
    HUD.Visible = false
    MainMenu.Visible = true
    MainMenu.Active = true
    if MapMenu then MapMenu.Visible = false end
    GameShop.Visible = false

    State.Running = false
    clearMobs()

    State.CurrentWave = 0
    State.MaxPlayerHP = getEffectiveMaxHealth()
    State.PlayerHP = State.MaxPlayerHP
    updateHUD()
end)


--========================================================
-- V4 MAPS / SET / SIGMAGO
--========================================================

local MapConfig = {
    [1]={Name="SNOW MAP", Short="SNOW", Mult=1.0, Ground=Color3.fromRGB(225,240,255), Accent=Color3.fromRGB(100,190,255)},
    [2]={Name="FOREST MAP", Short="FOREST", Mult=1.55, Ground=Color3.fromRGB(45,100,55), Accent=Color3.fromRGB(70,190,95)},
    [3]={Name="MAGMA MAP", Short="MAGMA", Mult=2.35, Ground=Color3.fromRGB(85,40,30), Accent=Color3.fromRGB(255,80,35)},
    [4]={Name="VOID", Short="VOID", Mult=3.5, Ground=Color3.fromRGB(18,12,35), Accent=Color3.fromRGB(150,55,255)},
}

local MapFolder = workspace:FindFirstChild("ClientSideV4Map")
if MapFolder then MapFolder:Destroy() end
MapFolder = Instance.new("Folder")
MapFolder.Name = "ClientSideV4Map"
MapFolder.Parent = workspace

local function mapPart(name,size,cf,color,material)
    local p=Instance.new("Part")
    p.Name=name;p.Size=size;p.CFrame=cf;p.Anchored=true;p.CanCollide=true
    p.Color=color;p.Material=material;p.Parent=MapFolder
    return p
end

local function buildSelectedMap()
    MapFolder:ClearAllChildren()
    local cfg=MapConfig[State.Map]
    local y=3000
    local origin=Vector3.new(0,y,0)
    mapPart("GROUND",Vector3.new(1400,20,1400),CFrame.new(origin+Vector3.new(0,-10,0)),cfg.Ground,Enum.Material.SmoothPlastic)
    for _,d in ipairs({
        {Vector3.new(1400,60,10),Vector3.new(0,20,-700)},
        {Vector3.new(1400,60,10),Vector3.new(0,20,700)},
        {Vector3.new(10,60,1400),Vector3.new(-700,20,0)},
        {Vector3.new(10,60,1400),Vector3.new(700,20,0)}
    }) do
        local b=mapPart("BORDER",d[1],CFrame.new(origin+d[2]),cfg.Accent,Enum.Material.Neon); b.Transparency=.4
    end
    mapPart("SPAWN",Vector3.new(45,3,45),CFrame.new(origin+Vector3.new(0,2,0)),cfg.Accent,Enum.Material.Neon)
    for i=1,65 do
        local x,z=math.random(-620,620),math.random(-620,620)
        if math.abs(x)>80 or math.abs(z)>80 then
            if State.Map==1 then
                local h=math.random(8,35)
                mapPart("Ice",Vector3.new(4,h,4),CFrame.new(origin+Vector3.new(x,h/2,z)),Color3.fromRGB(150,225,255),Enum.Material.Neon)
            elseif State.Map==2 then
                mapPart("Trunk",Vector3.new(5,26,5),CFrame.new(origin+Vector3.new(x,13,z)),Color3.fromRGB(80,50,25),Enum.Material.Wood)
                local c=mapPart("Leaves",Vector3.new(25,25,25),CFrame.new(origin+Vector3.new(x,32,z)),Color3.fromRGB(35,135,50),Enum.Material.Grass);c.Shape=Enum.PartType.Ball
            elseif State.Map==3 then
                local l=mapPart("Lava",Vector3.new(math.random(15,42),1,math.random(15,42)),CFrame.new(origin+Vector3.new(x,.5,z)),Color3.fromRGB(255,65,20),Enum.Material.Neon);l.Shape=Enum.PartType.Ball
            else
                local h=math.random(25,100)
                local p=mapPart("VoidPillar",Vector3.new(math.random(4,12),h,math.random(4,12)),CFrame.new(origin+Vector3.new(x,h/2,z)),cfg.Accent,Enum.Material.Neon);p.Transparency=.25
            end
        end
    end
    return origin+Vector3.new(0,8,0)
end

-- Compact map selector
local MapOpen=make("TextButton",{Size=UDim2.new(0,110,0,38),Position=UDim2.new(1,-125,1,-58),BackgroundColor3=Color3.fromRGB(70,80,150),BorderSizePixel=0,Text="MAPS",Font=Enum.Font.GothamBold,TextColor3=Color3.new(1,1,1),TextSize=15,Parent=MainMenu})
corner(MapOpen,9)

local MapMenu=make("Frame",{Size=UDim2.new(0.82,0,0,210),Position=UDim2.new(.5,0,.5,0),AnchorPoint=Vector2.new(.5,.5),BackgroundColor3=Color3.fromRGB(20,22,30),BorderSizePixel=0,Visible=false,ZIndex=500,Parent=Gui})
corner(MapMenu,14)
stroke(MapMenu,Color3.fromRGB(120,130,180),2,.25)
local MapTitle=createText(MapMenu,"CHỌN MAP",UDim2.new(1,-20,0,32),UDim2.new(0,10,0,5),20);MapTitle.Font=Enum.Font.GothamBlack
local MapHolder=make("Frame",{Size=UDim2.new(1,-30,0,120),Position=UDim2.new(0,15,0,58),BackgroundTransparency=1,ZIndex=501,Parent=MapMenu})
local gl=make("UIGridLayout",{CellSize=UDim2.new(0.235,0,0,105),CellPadding=UDim2.new(0.02,0,0,0),HorizontalAlignment=Enum.HorizontalAlignment.Center,FillDirectionMaxCells=4,Parent=MapHolder})
local MapButtons={}
local MapClose=make("TextButton",{Size=UDim2.new(0,42,0,42),Position=UDim2.new(1,-52,0,7),BackgroundTransparency=1,Text="X",Font=Enum.Font.GothamBlack,TextColor3=Color3.fromRGB(255,90,90),TextSize=28,ZIndex=503,Parent=MapMenu})
MapClose.Activated:Connect(function() MapMenu.Visible=false end)

local function allModesWon(map)
    for _,m in ipairs({"Easy","Normal","Hard","Hell"}) do if not State.MapWins[map][m] then return false end end
    return true
end
local function getMapProgress(map)
    local won=0
    if State.MapWins[map] then
        for _,m in ipairs({"Easy","Normal","Hard","Hell"}) do
            if State.MapWins[map][m] then won += 1 end
        end
    end
    return won,4
end

local function refreshMaps()
    for i,b in pairs(MapButtons) do
        local unlocked=State.UnlockedMaps[i]==true
        local won,total=getMapProgress(i)
        if unlocked then
            b.Text=string.format("%s\nPROGRESS %d/%d",MapConfig[i].Short,won,total)
        else
            b.Text=string.format("LOCKED\n%d/%d MODES",won,total)
        end
        b.BackgroundColor3=(unlocked and i==State.Map) and MapConfig[i].Accent or Color3.fromRGB(45,48,60)
    end
end
for i=1,4 do
    local b=make("TextButton",{BackgroundColor3=Color3.fromRGB(45,48,60),BorderSizePixel=0,TextSize=14,TextWrapped=true,Font=Enum.Font.GothamBlack,TextColor3=Color3.new(1,1,1),ZIndex=502,Parent=MapHolder})
    corner(b,10);stroke(b,MapConfig[i].Accent,1,.35);MapButtons[i]=b
    b.MouseButton1Click:Connect(function()
        if State.UnlockedMaps[i] then State.Map=i; saveProgress(); refreshMaps(); updateHUD() end
    end)
end
MapOpen.Activated:Connect(function()
    if not State.Running then
        refreshMaps()
        MapMenu.Visible = true
    end
end)

-- Map-aware stats wrapper
local oldGetWaveStatsV4=getWaveStats
getWaveStats=function(wave)
    local safeWave=math.min(wave,TOTAL_WAVES)
    local s=oldGetWaveStatsV4(safeWave)
    if State.SelectedMode=="Endless" and wave>TOTAL_WAVES then
        local extra=wave-TOTAL_WAVES
        local power=1.5^extra
        s.Count=math.min(120,math.max(1,round(s.Count*(1+extra*0.35))))
        s.Health=round(s.Health*power)
        s.MaxHealth=s.Health
        s.Damage=round(s.Damage*power)
        s.Speed=s.Speed*(1+math.min(extra*0.03,1.2))
        s.Reward=round(s.Reward*(1+extra*0.35))
        s.Boss=(wave%5==0)
    end
    local mult=MapConfig[State.Map].Mult
    s.Health=round(s.Health*mult);s.MaxHealth=s.Health;s.Damage=round(s.Damage*mult);s.Reward=round(s.Reward*(1+(State.Map-1)*.5));s.Speed=s.Speed*(1+(State.Map-1)*.08)
    return s
end

-- SET inventory extension
local SetInfo=createText(InventoryFrame,"",UDim2.new(1,-30,0,40),UDim2.new(0,15,0,130),14);SetInfo.TextWrapped=true
local SetButton=make("TextButton",{Size=UDim2.new(1,-30,0,38),Position=UDim2.new(0,15,1,-48),BackgroundColor3=Color3.fromRGB(80,65,140),BorderSizePixel=0,TextColor3=Color3.new(1,1,1),Font=Enum.Font.GothamBold,TextSize=14,Parent=InventoryFrame});corner(SetButton,9)
local function refreshSet()
    if State.HasSet then
        SetInfo.Text=State.SetEquipped and "SET EQUIPPED • +15% DAMAGE • +20% HP" or "SET OWNED • Trang bị để nhận +15% DAMAGE • +20% HP"
        SetButton.Text=State.SetEquipped and "UNEQUIP SET" or "EQUIP SET"
    else
        SetInfo.Text="SET • 10% DROP CHANCE SAU KHI WIN RUN"
        SetButton.Text="SET LOCKED"
    end
end
SetButton.MouseButton1Click:Connect(function()
    if State.HasSet then State.SetEquipped=not State.SetEquipped;saveProgress();refreshSet();updateHUD() end
end)

local oldDamageV4=damageMob
damageMob=function(mob)
    if State.SetEquipped then
        local old=State.Damage;State.Damage=round(old*1.15);oldDamageV4(mob);State.Damage=old
    else oldDamageV4(mob) end
end

-- Special SigmaGo in VOID
local oldSpawnV4=spawnWave
spawnWave=function(wave)
    oldSpawnV4(wave)
    if State.Map==4 and wave>=3 and math.random()<.65 and PlayerRoot then
        local mode=currentMode()
        local hp=round((4000+wave*1600)*mode.HealthMultiplier)
        local sigma=createMob(5,999,PlayerRoot.Position+Vector3.new(35,0,0),{Health=hp,MaxHealth=hp,Damage=round((55+wave*10)*mode.DamageMultiplier),Speed=11,Reward=500,Boss=true})
        sigma.SigmaGo=true;sigma.NextUltimate=time()+7;sigma.Model.Name="SigmaGo"
        sigma.HealthText.TextColor3=Color3.fromRGB(220,70,255)
        StatusLabel.Text="⚠ SIGMAGO HAS APPEARED ⚠"
    end
end

local VoidOverlay=make("Frame",{Size=UDim2.fromScale(1,1),BackgroundColor3=Color3.new(0,0,0),BackgroundTransparency=1,BorderSizePixel=0,Visible=false,ZIndex=30,Parent=HUD})
local VoidText=createText(VoidOverlay,"ULTIMATE VOID",UDim2.new(1,0,0,80),UDim2.new(0,0,.1,0),34);VoidText.Font=Enum.Font.GothamBlack;VoidText.TextColor3=Color3.fromRGB(190,70,255);VoidText.ZIndex=31
State.VoidUltimate=false;State.VoidEnd=0;State.VoidDrain=0

local function startUltimate()
    if State.VoidUltimate or not State.Running then return end
    State.VoidUltimate=true;State.VoidEnd=time()+8;State.VoidDrain=0
    VoidOverlay.Visible=true;VoidOverlay.BackgroundTransparency=.3
    local sphere=Instance.new("Part");sphere.Name="UltimateVoid";sphere.Shape=Enum.PartType.Ball;sphere.Size=Vector3.new(150,150,150);sphere.Anchored=true;sphere.CanCollide=false;sphere.Material=Enum.Material.ForceField;sphere.Color=Color3.fromRGB(90,25,160);sphere.Transparency=.75;sphere.Parent=MobFolder
    task.spawn(function()
        while State.Running and State.VoidUltimate and time()<State.VoidEnd do
            if PlayerRoot then sphere.CFrame=CFrame.new(PlayerRoot.Position) end
            task.wait()
        end
        State.VoidUltimate=false
        if sphere.Parent then sphere:Destroy() end
        VoidOverlay.Visible=false
        VoidOverlay.BackgroundTransparency=1
    end)
end

table.insert(Connections,RunService.Heartbeat:Connect(function(dt)
    if not State.Running then return end
    if State.VoidUltimate then
        State.VoidDrain+=dt
        if State.VoidDrain>=1 then
            State.VoidDrain-=1
            State.PlayerHP=math.max(0,State.PlayerHP-1)
            updateHUD()
        end
    end
    for _,mob in ipairs(Mobs) do
        if mob.SigmaGo and time()>=(mob.NextUltimate or math.huge) and not State.VoidUltimate then
            mob.NextUltimate=time()+18;startUltimate()
        end
    end
end))

-- Start wrapper: build + teleport to 3000 studs
local oldResetV4=resetRunState
resetRunState=function()
    oldResetV4()
    local spawn=buildSelectedMap()
    if PlayerRoot then PlayerRoot.CFrame=CFrame.new(spawn) end
    if State.SetEquipped then
        State.MaxPlayerHP=round(State.MaxPlayerHP*1.20)
        State.PlayerHP=State.MaxPlayerHP
    end
end

-- Win wrapper: unlock next map and 10% SET drop
local oldResultV4=showResult
showResult=function(win)
    if endMultiSigma then endMultiSigma() end
    if win then
        local map=State.Map
        if State.SelectedMode ~= "Endless" then
            State.MapWins[map][State.SelectedMode]=true
        end
        if map<4 and allModesWon(map) then State.UnlockedMaps[map+1]=true end
        local gotSet=false
        if not State.HasSet and math.random()<=.10 then State.HasSet=true;gotSet=true end
        saveProgress()
        oldResultV4(win)
        if gotSet then ResultInfo.Text=ResultInfo.Text.."\n\n🎁 SET DROPPED! (10%)" end
        local progress=0
        for _,m in ipairs({"Easy","Normal","Hard","Hell"}) do
            if State.MapWins[map][m] then progress += 1 end
        end
        ResultInfo.Text=ResultInfo.Text..string.format("\n📊 MAP %d MODE PROGRESS: %d/4",map,progress)
        if map<4 and State.UnlockedMaps[map+1] and allModesWon(map) then
            ResultInfo.Text=ResultInfo.Text.."\n🔓 "..MapConfig[map+1].Name.." UNLOCKED!"
        elseif map<4 then
            ResultInfo.Text=ResultInfo.Text..string.format("\n🔒 Next map: %d/4 modes needed",progress)
        end
        refreshMaps();refreshSet()
    else oldResultV4(win) end
end

refreshMaps()
refreshSet()

--========================================================
-- FINAL INITIAL STATE
--========================================================

State.MaxPlayerHP = getEffectiveMaxHealth()
State.PlayerHP = State.MaxPlayerHP

MainMenu.Visible = true
HUD.Visible = false
ResultFrame.Visible = false
GameShop.Visible = false
InventoryFrame.Visible = false
SkillFrame.Visible = false
if MapMenu then MapMenu.Visible = false end

updateInventoryUI()
updateSkillUI()
updateHUD()

-- Keep skill cooldown labels fresh while the menu is open.
task.spawn(function()
    while Gui.Parent do
        task.wait(0.2)
        if SkillFrame.Visible then
            updateSkillUI()
        end
    end
end)

--========================================================
-- V6: VOID FINALE / AMPEX / RETURN PORTAL
--========================================================
State.OriginalWorldCFrame=State.OriginalWorldCFrame or nil
State.VoidFinale=false

local V6Folder=Workspace:FindFirstChild("ClientSideV6")
if V6Folder then V6Folder:Destroy() end
V6Folder=Instance.new("Folder")
V6Folder.Name="ClientSideV6"
V6Folder.Parent=Workspace

local Story=make("Frame",{
 Size=UDim2.new(0,720,0,115),Position=UDim2.new(.5,-360,1,-145),
 BackgroundColor3=Color3.fromRGB(10,7,18),BorderSizePixel=0,
 Visible=false,ZIndex=200,Parent=Gui})
corner(Story,14)
stroke(Story,Color3.fromRGB(170,70,255),2,.15)

local StoryName=createText(Story,"UNKNOWN",UDim2.new(1,-30,0,28),UDim2.new(0,15,0,8),18)
StoryName.Font=Enum.Font.GothamBlack
StoryName.TextColor3=Color3.fromRGB(210,110,255)
StoryName.ZIndex=201

local StoryText=createText(Story,"",UDim2.new(1,-30,0,62),UDim2.new(0,15,0,40),19)
StoryText.TextWrapped=true
StoryText.TextXAlignment=Enum.TextXAlignment.Left
StoryText.ZIndex=201

local function say(n,t,d)
 StoryName.Text=n;StoryText.Text=t;Story.Visible=true;task.wait(d or 3)
end

local function portal(pos,title,c)
 local m=Instance.new("Model");m.Name=title;m.Parent=V6Folder
 local p=Instance.new("Part");p.Shape=Enum.PartType.Cylinder;p.Size=Vector3.new(2,15,15)
 p.CFrame=CFrame.new(pos)*CFrame.Angles(0,0,math.rad(90));p.Anchored=true;p.CanCollide=false
 p.Material=Enum.Material.Neon;p.Color=c;p.Transparency=.2;p.Parent=m
 local light=Instance.new("PointLight");light.Color=c;light.Brightness=5;light.Range=30;light.Parent=p
 local b=Instance.new("BillboardGui");b.Size=UDim2.new(0,260,0,42);b.StudsOffset=Vector3.new(0,10,0);b.AlwaysOnTop=true;b.Parent=p
 local l=Instance.new("TextLabel");l.Size=UDim2.fromScale(1,1);l.BackgroundTransparency=1;l.Text=title
 l.TextColor3=Color3.new(1,1,1);l.TextStrokeTransparency=0;l.Font=Enum.Font.GothamBlack;l.TextScaled=true;l.Parent=b
 return m,p
end

local function cleanupArenaV6()
 clearMobs()
 if MapFolder and MapFolder.Parent then MapFolder:Destroy() end
 MapFolder=nil
 if V6Folder then V6Folder:ClearAllChildren() end
end

local function returnWorldV6()
 if endMultiSigma then endMultiSigma() end
 State.Running=false;State.Starting=false;State.WaveTransition=false;State.VoidFinale=false
 cleanupArenaV6()
 if State.OriginalWorldCFrame and PlayerRoot then PlayerRoot.CFrame=State.OriginalWorldCFrame end
 State.OriginalWorldCFrame=nil
 State.CurrentWave=0
 State.MaxPlayerHP=getEffectiveMaxHealth();State.PlayerHP=State.MaxPlayerHP
 Story.Visible=false;HUD.Visible=false;ResultFrame.Visible=false
 GameShop.Visible=false;InventoryFrame.Visible=false;SkillFrame.Visible=false
 MapMenu.Visible=false;MainMenu.Visible=true
 updateHUD()
end

local function ampexSceneV6()
 local pos=PlayerRoot and PlayerRoot.Position or Vector3.new(0,3005,0)
 local a=Instance.new("Part");a.Name="Ampex";a.Shape=Enum.PartType.Ball;a.Size=Vector3.new(10,10,10)
 a.CFrame=CFrame.new(pos+Vector3.new(0,5,-32));a.Anchored=true;a.CanCollide=false
 a.Material=Enum.Material.Neon;a.Color=Color3.fromRGB(255,125,40);a.Parent=V6Folder
 local li=Instance.new("PointLight");li.Color=a.Color;li.Brightness=7;li.Range=35;li.Parent=a

 say("AMPEX","Hay đấy... tao khá thích điều đó.",3)
 say("AMPEX","Nhưng mày nghĩ 1 triệu điểm rất dễ sao?",3.5)
 say("AMPEX","Ampex đang làm khó mày đó.",3)
 say("AMPEX","Đừng tưởng mọi thứ kết thúc ở đây.",2.5)
 for i=1,10 do if a.Parent then a.Transparency=i/10 end;task.wait(.06) end
 if a.Parent then a:Destroy() end
 Story.Visible=false

 local m,p=portal(pos+Vector3.new(0,0,24),"RETURN TO WORLD",Color3.fromRGB(70,170,255))
 while State.VoidFinale and p.Parent do
  if PlayerRoot and (PlayerRoot.Position-p.Position).Magnitude<=8 then
   m:Destroy();returnWorldV6();return
  end
  task.wait(.1)
 end
end

local function startVoidFinaleV6()
 if State.VoidFinale then return end
 State.VoidFinale=true;State.WaveTransition=true
 task.spawn(function()
  local pos=PlayerRoot and PlayerRoot.Position or Vector3.new(0,3005,0)
  local m,p=portal(pos+Vector3.new(0,0,-24),"ENTER THE UNKNOWN",Color3.fromRGB(175,60,255))
  say("SYSTEM","SigmaGo đã bị đánh bại... một cánh cổng xuất hiện.",3)
  Story.Visible=false
  while State.VoidFinale and p.Parent do
   if PlayerRoot and (PlayerRoot.Position-p.Position).Magnitude<=8 then
    m:Destroy();ampexSceneV6();return
   end
   task.wait(.1)
  end
 end)
end

-- Save the pre-arena position when a run starts.
local oldStartRunV6=startRun
startRun=function(...)
 if PlayerRoot then State.OriginalWorldCFrame=PlayerRoot.CFrame end
 return oldStartRunV6(...)
end

-- Hook lethal SigmaGo damage.
local oldDamageV6=damageMob
damageMob=function(mob)
 local lethal=mob and mob.SigmaGo and mob.Health>0 and mob.Health<=getEffectiveDamage()
     and State.Map==4 and not State.VoidFinale
 oldDamageV6(mob)
 if lethal then startVoidFinaleV6() end
end

-- Always restore menu after result.
ReturnButton.MouseButton1Click:Connect(function()
 if endMultiSigma then endMultiSigma() end
 State.Running=false;State.Starting=false;State.WaveTransition=false
 clearMobs();if V6Folder then V6Folder:ClearAllChildren() end
 Story.Visible=false;ResultFrame.Visible=false;HUD.Visible=false
 MainMenu.Visible=true;MapMenu.Visible=false;State.CurrentWave=0
 State.PlayerHP=getEffectiveMaxHealth();State.MaxPlayerHP=State.PlayerHP
 updateHUD()
end)



-- V8 safety: never leave the player without a playable menu after a clear/result.
task.spawn(function()
    while Gui.Parent do
        task.wait(1)
        if not State.Running and not State.Starting and not State.VoidFinale then
            if not ResultFrame.Visible and not MultiSigmaRoomFrame.Visible and not MainMenu.Visible and not HUD.Visible then
                MainMenu.Visible=true
                HUD.Visible=false
                GameShop.Visible=false
                if MapMenu then MapMenu.Visible=false end
                updateHUD()
            end
        end
    end
end)
