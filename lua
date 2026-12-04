-- PLAYER ESP (BOXES + SKELETONS) + AIMBOT + NO RECOIL + POTATO GRAPHICS
-- LocalScript | StarterPlayerScripts (or executor autoexec)
-- F1 = menu | END = shutdown | Hold RIGHT CLICK = aim at nearest visible target in FOV
-- NoRecoil binds at high render priority so it runs AFTER the game's recoil script

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local HttpService = game:GetService("HttpService")
local Lighting = game:GetService("Lighting")

local LocalPlayer = Players.LocalPlayer

pcall(function()
    LocalPlayer.CameraMode = Enum.CameraMode.Classic
end)

local Settings = {
    ESP = true,
    Boxes = true,
    Skeletons = true,
    Names = true,
    Health = true,
    Distance = true,
    Tracers = true,
    ESPRadius = 1000, -- studs (max distance to render ESP)
    BoxFillOpacity = 0.1,
    BoxColor = Color3.fromRGB(255, 40, 40),
    SkeletonColor = Color3.fromRGB(235, 235, 240),
    TracerColor = Color3.fromRGB(255, 40, 40),

    Aimbot = true,
    VisibleOnly = true,
    TeamCheck = true,
    AimMethod = "Camera",       -- "Camera" (CFrame lerp) or "Mouse" (mousemoverel)
    TargetPriority = "Nearest", -- "Nearest" (closest 3D distance) or "Crosshair"
    TargetBone = "Head",
    MinDistance = 0,            -- studs (minimum distance to lock onto a player)
    MaxDistance = 500,          -- studs (maximum distance to lock onto a player)
    ShowFOV = true,
    FOVColor = Color3.fromRGB(232, 232, 232),

    NoRecoil = false,
    RecoilStrength = 1.0, -- 0..1.2, % of recoil to cancel (1.0 = full)
    PotatoGraphics = false,

    FOV = 120,
    Smoothness = 10
}

-- ── AUTO-SAVE / AUTO-LOAD CONFIG ───────────────────────────────────────────
local CONFIG_FOLDER = "HiddenMistScriptz"
local CONFIG_FILE = CONFIG_FOLDER .. "/config.json"
local CONFIG_FLAT_FILE = "HiddenMistScriptz_config.json"
local CONFIG_ATTR = "HiddenMistConfig"

local hasFileIO = (type(writefile) == "function" and type(readfile) == "function")
local hasFolderIO = (type(isfolder) == "function" and type(makefolder) == "function")
local hasIsFile = (type(isfile) == "function")

local isShutdown = false
local connections = {}

local function trackConn(conn)
    table.insert(connections, conn)
    return conn
end

local function getConfigPath()
    if hasFolderIO then
        local ok, exists = pcall(isfolder, CONFIG_FOLDER)
        if ok and not exists then
            pcall(makefolder, CONFIG_FOLDER)
        end
        return CONFIG_FILE
    end
    return CONFIG_FLAT_FILE
end

local function encodeSettings()
    local payload = {}
    for key, value in pairs(Settings) do
        if typeof(value) == "Color3" then
            payload[key] = {
                __color3 = true,
                r = math.floor(value.R * 255 + 0.5),
                g = math.floor(value.G * 255 + 0.5),
                b = math.floor(value.B * 255 + 0.5),
            }
        elseif type(value) == "boolean" or type(value) == "number" or type(value) == "string" then
            payload[key] = value
        end
    end

    local ok, json = pcall(function()
        return HttpService:JSONEncode(payload)
    end)
    return ok and json or nil
end

local function saveSettings()
    local json = encodeSettings()
    if not json then return end

    if hasFileIO then
        pcall(writefile, getConfigPath(), json)
    end
    pcall(function()
        LocalPlayer:SetAttribute(CONFIG_ATTR, json)
    end)
end

local saveToken = 0
local pendingSave = false
local function scheduleSave()
    if isShutdown then return end
    pendingSave = true
    saveToken += 1
    local myToken = saveToken
    task.delay(0.2, function()
        if not isShutdown and myToken == saveToken then
            pendingSave = false
            saveSettings()
        end
    end)
end

local function loadSettings()
    local raw = nil

    if hasFileIO then
        local path = getConfigPath()
        local canRead = true
        if hasIsFile then
            local ok, exists = pcall(isfile, path)
            canRead = (ok and exists == true)
        end
        if canRead then
            local ok, data = pcall(readfile, path)
            if ok and type(data) == "string" and #data > 0 then
                raw = data
            end
        end
    end

    if not raw then
        local ok, attr = pcall(function()
            return LocalPlayer:GetAttribute(CONFIG_ATTR)
        end)
        if ok and type(attr) == "string" and #attr > 0 then
            raw = attr
        end
    end

    if not raw then return end

    local ok, decoded = pcall(function()
        return HttpService:JSONDecode(raw)
    end)
    if not ok or type(decoded) ~= "table" then return end

    for key, defaultVal in pairs(Settings) do
        local savedVal = decoded[key]
        if savedVal ~= nil then
            local expectedType = typeof(defaultVal)
            if expectedType == "Color3" then
                if type(savedVal) == "table" and savedVal.__color3
                    and type(savedVal.r) == "number"
                    and type(savedVal.g) == "number"
                    and type(savedVal.b) == "number" then
                    Settings[key] = Color3.fromRGB(
                        math.clamp(math.floor(savedVal.r + 0.5), 0, 255),
                        math.clamp(math.floor(savedVal.g + 0.5), 0, 255),
                        math.clamp(math.floor(savedVal.b + 0.5), 0, 255)
                    )
                end
            elseif expectedType == type(savedVal) then
                Settings[key] = savedVal
            end
        end
    end
end

loadSettings()

-- ── POTATO GRAPHICS (FPS BOOST) ────────────────────────────────────────────
local potatoSavedLighting = nil
local potatoSavedTerrain = nil
local potatoSavedQuality = nil
local potatoSavedInstances = setmetatable({}, { __mode = "k" })
local potatoDescConn = nil
local potatoToken = 0

local EFFECT_CLASSES = {
    BloomEffect = true,
    BlurEffect = true,
    ColorCorrectionEffect = true,
    DepthOfFieldEffect = true,
    SunRaysEffect = true,
    Clouds = true,
}

local PARTICLE_CLASSES = {
    ParticleEmitter = true,
    Trail = true,
    Smoke = true,
    Fire = true,
    Sparkles = true,
    Beam = true,
}

local function applyPotatoToInstance(inst)
    if not inst or not inst.Parent then return end

    if inst:IsA("BasePart") and not inst:IsA("Terrain") then
        if not potatoSavedInstances[inst] then
            potatoSavedInstances[inst] = {
                Type = "Part",
                Material = inst.Material,
                Reflectance = inst.Reflectance,
                CastShadow = inst.CastShadow,
            }
        end
        inst.Material = Enum.Material.SmoothPlastic
        inst.Reflectance = 0
        inst.CastShadow = false
    elseif inst:IsA("Decal") or inst:IsA("Texture") then
        if not potatoSavedInstances[inst] then
            potatoSavedInstances[inst] = {
                Type = "Decal",
                Transparency = inst.Transparency,
            }
        end
        inst.Transparency = 1
    elseif PARTICLE_CLASSES[inst.ClassName] then
        if not potatoSavedInstances[inst] then
            potatoSavedInstances[inst] = {
                Type = "Toggle",
                Enabled = inst.Enabled,
            }
        end
        inst.Enabled = false
    elseif inst:IsA("Explosion") then
        if not potatoSavedInstances[inst] then
            potatoSavedInstances[inst] = {
                Type = "Explosion",
                Visible = inst.Visible,
            }
        end
        inst.Visible = false
    end
end

local function applyPotatoToLightingItem(inst)
    if EFFECT_CLASSES[inst.ClassName] then
        if not potatoSavedInstances[inst] then
            potatoSavedInstances[inst] = {
                Type = "Toggle",
                Enabled = inst.Enabled,
            }
        end
        inst.Enabled = false
    end
end

local function setPotatoGraphics(enabled)
    potatoToken += 1
    local myToken = potatoToken

    if potatoDescConn then
        pcall(function()
            potatoDescConn:Disconnect()
        end)
        potatoDescConn = nil
    end

    if enabled then
        if not potatoSavedLighting then
            potatoSavedLighting = {
                GlobalShadows = Lighting.GlobalShadows,
                FogEnd = Lighting.FogEnd,
                EnvironmentDiffuseScale = Lighting.EnvironmentDiffuseScale,
                EnvironmentSpecularScale = Lighting.EnvironmentSpecularScale,
            }
        end
        pcall(function()
            Lighting.GlobalShadows = false
            Lighting.FogEnd = 9e9
            Lighting.EnvironmentDiffuseScale = 0
            Lighting.EnvironmentSpecularScale = 0
        end)

        for _, inst in ipairs(Lighting:GetDescendants()) do
            applyPotatoToLightingItem(inst)
        end
        local cam = workspace.CurrentCamera
        if cam then
            for _, inst in ipairs(cam:GetDescendants()) do
                applyPotatoToLightingItem(inst)
            end
        end

        local terrain = workspace:FindFirstChildOfClass("Terrain")
        if terrain then
            if not potatoSavedTerrain then
                potatoSavedTerrain = {
                    WaterWaveSize = terrain.WaterWaveSize,
                    WaterWaveSpeed = terrain.WaterWaveSpeed,
                    WaterReflectance = terrain.WaterReflectance,
                    WaterTransparency = terrain.WaterTransparency,
                }
            end
            pcall(function()
                terrain.WaterWaveSize = 0
                terrain.WaterWaveSpeed = 0
                terrain.WaterReflectance = 0
                terrain.WaterTransparency = 0
            end)
        end

        pcall(function()
            local renderSettings = settings().Rendering
            if potatoSavedQuality == nil then
                potatoSavedQuality = renderSettings.QualityLevel
            end
            renderSettings.QualityLevel = Enum.QualityLevel.Level01
        end)

        potatoDescConn = trackConn(workspace.DescendantAdded:Connect(function(inst)
            if not isShutdown and Settings.PotatoGraphics then
                applyPotatoToInstance(inst)
            end
        end))

        task.spawn(function()
            local descendants = workspace:GetDescendants()
            for i, inst in ipairs(descendants) do
                if isShutdown or not Settings.PotatoGraphics or myToken ~= potatoToken then
                    return
                end
                applyPotatoToInstance(inst)
                if i % 400 == 0 then
                    task.wait()
                end
            end
        end)
    else
        if potatoSavedLighting then
            pcall(function()
                Lighting.GlobalShadows = potatoSavedLighting.GlobalShadows
                Lighting.FogEnd = potatoSavedLighting.FogEnd
                Lighting.EnvironmentDiffuseScale = potatoSavedLighting.EnvironmentDiffuseScale
                Lighting.EnvironmentSpecularScale = potatoSavedLighting.EnvironmentSpecularScale
            end)
            potatoSavedLighting = nil
        end

        local terrain = workspace:FindFirstChildOfClass("Terrain")
        if terrain and potatoSavedTerrain then
            pcall(function()
                terrain.WaterWaveSize = potatoSavedTerrain.WaterWaveSize
                terrain.WaterWaveSpeed = potatoSavedTerrain.WaterWaveSpeed
                terrain.WaterReflectance = potatoSavedTerrain.WaterReflectance
                terrain.WaterTransparency = potatoSavedTerrain.WaterTransparency
            end)
            potatoSavedTerrain = nil
        end

        if potatoSavedQuality ~= nil then
            pcall(function()
                settings().Rendering.QualityLevel = potatoSavedQuality
            end)
            potatoSavedQuality = nil
        end

        for inst, saved in pairs(potatoSavedInstances) do
            if inst and inst.Parent then
                pcall(function()
                    if saved.Type == "Part" then
                        inst.Material = saved.Material
                        inst.Reflectance = saved.Reflectance
                        inst.CastShadow = saved.CastShadow
                    elseif saved.Type == "Decal" then
                        inst.Transparency = saved.Transparency
                    elseif saved.Type == "Toggle" then
                        inst.Enabled = saved.Enabled
                    elseif saved.Type == "Explosion" then
                        inst.Visible = saved.Visible
                    end
                end)
            end
        end
        potatoSavedInstances = setmetatable({}, { __mode = "k" })
    end
end

if Settings.PotatoGraphics then
    setPotatoGraphics(true)
end

local Objects = {}
local Aiming = false

local moveMouseRel = (type(mousemoverel) == "function" and mousemoverel)
    or (type(Input) == "table" and type(Input.MouseMove) == "function" and Input.MouseMove)
    or nil

local R15Bones = {
    { "Head", "UpperTorso" },
    { "UpperTorso", "LowerTorso" },
    { "UpperTorso", "LeftUpperArm" },
    { "LeftUpperArm", "LeftLowerArm" },
    { "LeftLowerArm", "LeftHand" },
    { "UpperTorso", "RightUpperArm" },
    { "RightUpperArm", "RightLowerArm" },
    { "RightLowerArm", "RightHand" },
    { "LowerTorso", "LeftUpperLeg" },
    { "LeftUpperLeg", "LeftLowerLeg" },
    { "LeftLowerLeg", "LeftFoot" },
    { "LowerTorso", "RightUpperLeg" },
    { "RightUpperLeg", "RightLowerLeg" },
    { "RightLowerLeg", "RightFoot" },
}

local R6Bones = {
    { "Head", "Torso" },
    { "Torso", "Left Arm" },
    { "Torso", "Right Arm" },
    { "Torso", "Left Leg" },
    { "Torso", "Right Leg" },
}

local MAX_SKELETON_LINES = #R15Bones

-- ── THEME ──────────────────────────────────────────────────────────────────
local Theme = {
    Bg         = Color3.fromRGB(10, 10, 10),  -- #0a0a0a
    BgTopFoot  = Color3.fromRGB(16, 16, 16),  -- #101010
    BgRail     = Color3.fromRGB(13, 13, 13),  -- #0d0d0d
    BgSub      = Color3.fromRGB(11, 11, 11),  -- #0b0b0b
    BgElevated = Color3.fromRGB(20, 20, 20),  -- #141414
    BgTabOn    = Color3.fromRGB(26, 26, 26),  -- #1a1a1a
    Border     = Color3.fromRGB(51, 51, 51),  -- #333333
    BorderSub  = Color3.fromRGB(42, 42, 42),  -- #2a2a2a
    Divider    = Color3.fromRGB(24, 24, 24),  -- #181818
    Text       = Color3.fromRGB(232, 232, 232),-- #e8e8e8
    TextWhite  = Color3.fromRGB(255, 255, 255),-- #ffffff
    TextMuted  = Color3.fromRGB(138, 138, 138),-- #8a8a8a
    TextDim    = Color3.fromRGB(90, 90, 90),  -- #5a5a5a
    TextHex    = Color3.fromRGB(106, 106, 106),-- #6a6a6a
    Accent     = Color3.fromRGB(232, 232, 232),-- #e8e8e8
    AccentDark = Color3.fromRGB(10, 10, 10),  -- #0a0a0a
    ToggleOff  = Color3.fromRGB(34, 34, 34),  -- #222222
    ToggleBdr  = Color3.fromRGB(58, 58, 58),  -- #3a3a3a
    Track      = Color3.fromRGB(32, 32, 32),
}

local ColorPalette = {
    Color3.fromRGB(232, 232, 232), -- #E8E8E8
    Color3.fromRGB(255, 65, 65),   -- #FF4141
    Color3.fromRGB(90, 200, 250),  -- #5AC8FA
    Color3.fromRGB(80, 225, 135),  -- #50E187
    Color3.fromRGB(255, 210, 75),  -- #FFD24B
    Color3.fromRGB(190, 130, 255), -- #BE82FF
}

local function addStroke(parent, color, thickness)
    local stroke = Instance.new("UIStroke")
    stroke.Color = color or Theme.BorderSub
    stroke.Thickness = thickness or 1
    stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
    stroke.Parent = parent
    return stroke
end

local function addCorner(parent, radius)
    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, radius or 4)
    corner.Parent = parent
    return corner
end

local function makeDivider(parent, pos, size, color)
    local line = Instance.new("Frame")
    line.BorderSizePixel = 0
    line.BackgroundColor3 = color or Theme.BorderSub
    line.Position = pos
    line.Size = size
    line.Parent = parent
    return line
end

local function applySciFiFont(lbl, weight)
    lbl.Font = Enum.Font.SciFi
    pcall(function()
        lbl.FontFace = Font.new(
            "rbxasset://fonts/families/Michroma.json",
            weight or Enum.FontWeight.Bold,
            Enum.FontStyle.Normal
        )
    end)
end

-- ── GUI ROOT ───────────────────────────────────────────────────────────────
local Gui = Instance.new("ScreenGui")
Gui.Name = "HiddenMist Scriptz"
Gui.ResetOnSpawn = false
Gui.IgnoreGuiInset = true
Gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
Gui.Parent = LocalPlayer:WaitForChild("PlayerGui")

local ESPContainer = Instance.new("Frame")
ESPContainer.Name = "ESPContainer"
ESPContainer.Size = UDim2.fromScale(1, 1)
ESPContainer.BackgroundTransparency = 1
ESPContainer.ZIndex = 1
ESPContainer.Parent = Gui

local Main = Instance.new("Frame")
Main.Name = "MainWindow"
Main.Size = UDim2.fromOffset(720, 480)
Main.Position = UDim2.new(0.5, -360, 0.5, -240)
Main.BackgroundColor3 = Theme.Bg
Main.BorderSizePixel = 0
Main.ClipsDescendants = true
Main.Active = true
Main.ZIndex = 10
Main.Parent = Gui
addCorner(Main, 6)
addStroke(Main, Theme.Border, 1)

-- ── TOP SECTION (.top: brand + meta) ───────────────────────────────────────
local TopSection = Instance.new("Frame")
TopSection.Size = UDim2.new(1, 0, 0, 82)
TopSection.BackgroundColor3 = Theme.BgTopFoot
TopSection.BorderSizePixel = 0
TopSection.Parent = Main
makeDivider(Main, UDim2.fromOffset(0, 82), UDim2.new(1, 0, 0, 1), Theme.BorderSub)

-- Animated Logo Tile (purple slit-eyes + moving mist bars + scan sweep)
local LogoTile = Instance.new("Frame")
LogoTile.Size = UDim2.fromOffset(36, 36)
LogoTile.Position = UDim2.fromOffset(12, 7)
LogoTile.BackgroundColor3 = Color3.fromRGB(11, 11, 13)
LogoTile.BorderSizePixel = 0
LogoTile.ClipsDescendants = true
LogoTile.Parent = TopSection
addCorner(LogoTile, 6)
addStroke(LogoTile, Color3.fromRGB(48, 48, 54), 1)

local LogoScanSweep = Instance.new("Frame")
LogoScanSweep.Position = UDim2.fromOffset(0, 0)
LogoScanSweep.Size = UDim2.new(1, 0, 0, 3)
LogoScanSweep.BackgroundColor3 = Color3.fromRGB(140, 105, 190)
LogoScanSweep.BackgroundTransparency = 0.86
LogoScanSweep.BorderSizePixel = 0
LogoScanSweep.ZIndex = 1
LogoScanSweep.Parent = LogoTile

local function createEye(centerX, centerY, tiltDeg, pupilOffsetX)
    local holder = Instance.new("Frame")
    holder.AnchorPoint = Vector2.new(0.5, 0.5)
    holder.Position = UDim2.fromOffset(centerX, centerY)
    holder.Size = UDim2.fromOffset(10, 7)
    holder.Rotation = tiltDeg
    holder.BackgroundTransparency = 1
    holder.ZIndex = 2
    holder.Parent = LogoTile

    local redGhost = Instance.new("Frame")
    redGhost.Position = UDim2.fromOffset(-1, 1)
    redGhost.Size = UDim2.fromScale(1, 1)
    redGhost.BackgroundColor3 = Color3.fromRGB(220, 36, 52)
    redGhost.BorderSizePixel = 0
    redGhost.Parent = holder
    addCorner(redGhost, 2)

    local purpleBody = Instance.new("Frame")
    purpleBody.Size = UDim2.fromScale(1, 1)
    purpleBody.BackgroundColor3 = Color3.fromRGB(156, 88, 255)
    purpleBody.BorderSizePixel = 0
    purpleBody.Parent = holder
    addCorner(purpleBody, 2)

    local pupil = Instance.new("Frame")
    pupil.AnchorPoint = Vector2.new(0.5, 0.5)
    pupil.Position = UDim2.fromScale(pupilOffsetX, 0.5)
    pupil.Size = UDim2.fromOffset(2, 5)
    pupil.BackgroundColor3 = Color3.fromRGB(10, 10, 12)
    pupil.BorderSizePixel = 0
    pupil.Parent = purpleBody

    return {
        Holder = holder,
        RedGhost = redGhost,
        Pupil = pupil,
        BaseX = centerX,
        BaseY = centerY,
    }
end

local LeftEye  = createEye(11, 11, 13, 0.56)
local RightEye = createEye(25, 11, -13, 0.44)

-- 4 white mist bars with red chromatic left-edge offset
local MistBars = {}
local mistConfigs = {
    { y = 19, w = 18, baseX = 4,  amp = 4, speed = 1.6, phase = 0.0 },
    { y = 23, w = 22, baseX = 11, amp = 5, speed = 2.0, phase = 1.5 },
    { y = 27, w = 20, baseX = 5,  amp = 4, speed = 1.8, phase = 3.1 },
    { y = 31, w = 14, baseX = 10, amp = 4, speed = 1.5, phase = 4.6 },
}

for _, cfg in ipairs(mistConfigs) do
    local barHolder = Instance.new("Frame")
    barHolder.Position = UDim2.fromOffset(cfg.baseX, cfg.y)
    barHolder.Size = UDim2.fromOffset(cfg.w, 2)
    barHolder.BackgroundTransparency = 1
    barHolder.ZIndex = 2
    barHolder.Parent = LogoTile

    local redEdge = Instance.new("Frame")
    redEdge.Position = UDim2.fromOffset(-1, 0)
    redEdge.Size = UDim2.fromScale(1, 1)
    redEdge.BackgroundColor3 = Color3.fromRGB(220, 38, 54)
    redEdge.BorderSizePixel = 0
    redEdge.Parent = barHolder
    addCorner(redEdge, 99)

    local whiteBar = Instance.new("Frame")
    whiteBar.Size = UDim2.fromScale(1, 1)
    whiteBar.BackgroundColor3 = Color3.fromRGB(238, 238, 240)
    whiteBar.BorderSizePixel = 0
    whiteBar.Parent = barHolder
    addCorner(whiteBar, 99)

    table.insert(MistBars, {
        Holder = barHolder,
        RedEdge = redEdge,
        Cfg = cfg,
    })
end

-- Subtle horizontal scanlines inside LogoTile
for sy = 1, 35, 2 do
    local scan = Instance.new("Frame")
    scan.Position = UDim2.fromOffset(0, sy)
    scan.Size = UDim2.new(1, 0, 0, 1)
    scan.BackgroundColor3 = Color3.fromRGB(8, 8, 10)
    scan.BackgroundTransparency = 0.65
    scan.BorderSizePixel = 0
    scan.ZIndex = 4
    scan.Parent = LogoTile
end

-- Glitching Script Name (Michroma / SciFi font)
local TitleContainer = Instance.new("Frame")
TitleContainer.Position = UDim2.fromOffset(58, 11)
TitleContainer.Size = UDim2.new(1, -72, 0, 28)
TitleContainer.BackgroundTransparency = 1
TitleContainer.Parent = TopSection

local function makeTitleText(parent, color, yOff)
    local lbl = Instance.new("TextLabel")
    lbl.Position = UDim2.fromOffset(0, yOff or 0)
    lbl.Size = UDim2.new(1, 0, 0, 28)
    lbl.BackgroundTransparency = 1
    lbl.Text = "HIDDENMIST SCRIPTZ"
    lbl.TextColor3 = color
    lbl.TextSize = 17
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.Parent = parent
    applySciFiFont(lbl, Enum.FontWeight.Heavy)
    return lbl
end

local TitleLabel = makeTitleText(TitleContainer, Theme.TextWhite, 0)

local function makeTitleSlice(sliceY, sliceH, color)
    local clip = Instance.new("Frame")
    clip.Position = UDim2.fromOffset(0, sliceY)
    clip.Size = UDim2.new(1, 0, 0, sliceH)
    clip.BackgroundTransparency = 1
    clip.ClipsDescendants = true
    clip.Visible = false
    clip.Parent = TitleContainer

    local lbl = makeTitleText(clip, color, -sliceY)
    return clip, lbl
end

local t1Clip, t1Lbl = makeTitleSlice(5, 5, Color3.fromRGB(122, 122, 122))
local t2Clip, t2Lbl = makeTitleSlice(16, 5, Color3.fromRGB(255, 255, 255))

-- Meta row inside TopSection (Active title + v1.0 chip + right glitch credit)
local MetaLeft = Instance.new("Frame")
MetaLeft.Position = UDim2.fromOffset(12, 50)
MetaLeft.Size = UDim2.new(0.6, 0, 0, 24)
MetaLeft.BackgroundTransparency = 1
MetaLeft.Parent = TopSection

local metaLayout = Instance.new("UIListLayout")
metaLayout.FillDirection = Enum.FillDirection.Horizontal
metaLayout.VerticalAlignment = Enum.VerticalAlignment.Center
metaLayout.Padding = UDim.new(0, 6)
metaLayout.SortOrder = Enum.SortOrder.LayoutOrder
metaLayout.Parent = MetaLeft

local ActiveSectionTitle = Instance.new("TextLabel")
ActiveSectionTitle.Size = UDim2.fromOffset(0, 24)
ActiveSectionTitle.AutomaticSize = Enum.AutomaticSize.X
ActiveSectionTitle.BackgroundTransparency = 1
ActiveSectionTitle.Text = "Aimbot"
ActiveSectionTitle.TextColor3 = Theme.TextMuted
ActiveSectionTitle.Font = Enum.Font.RobotoMono
ActiveSectionTitle.TextSize = 12
ActiveSectionTitle.TextXAlignment = Enum.TextXAlignment.Left
ActiveSectionTitle.LayoutOrder = 1
ActiveSectionTitle.Parent = MetaLeft

local VersionPill = Instance.new("TextLabel")
VersionPill.Size = UDim2.fromOffset(34, 16)
VersionPill.BackgroundColor3 = Theme.Accent
VersionPill.Text = "v1.0"
VersionPill.TextColor3 = Theme.AccentDark
VersionPill.Font = Enum.Font.RobotoMono
VersionPill.TextSize = 10
VersionPill.LayoutOrder = 2
VersionPill.Parent = MetaLeft
addCorner(VersionPill, 3)

-- Glitching Credit ("Made By Vyper", same Michroma/SciFi font & glitch slices)
local CreditContainer = Instance.new("Frame")
CreditContainer.AnchorPoint = Vector2.new(1, 0)
CreditContainer.Position = UDim2.new(1, -12, 0, 50)
CreditContainer.Size = UDim2.fromOffset(220, 22)
CreditContainer.BackgroundTransparency = 1
CreditContainer.Parent = TopSection

local function makeCreditText(parent, color, yOff)
    local lbl = Instance.new("TextLabel")
    lbl.Position = UDim2.fromOffset(0, yOff or 0)
    lbl.Size = UDim2.new(1, 0, 0, 22)
    lbl.BackgroundTransparency = 1
    lbl.Text = "Made By Vyper"
    lbl.TextColor3 = color
    lbl.TextSize = 12
    lbl.TextXAlignment = Enum.TextXAlignment.Right
    lbl.Parent = parent
    applySciFiFont(lbl, Enum.FontWeight.Heavy)
    return lbl
end

local CreditLabel = makeCreditText(CreditContainer, Theme.TextWhite, 0)

local function makeCreditSlice(sliceY, sliceH, color)
    local clip = Instance.new("Frame")
    clip.Position = UDim2.fromOffset(0, sliceY)
    clip.Size = UDim2.new(1, 0, 0, sliceH)
    clip.BackgroundTransparency = 1
    clip.ClipsDescendants = true
    clip.Visible = false
    clip.Parent = CreditContainer

    local lbl = makeCreditText(clip, color, -sliceY)
    return clip, lbl
end

local c1Clip, c1Lbl = makeCreditSlice(4, 4, Color3.fromRGB(122, 122, 122))
local c2Clip, c2Lbl = makeCreditSlice(12, 4, Color3.fromRGB(255, 255, 255))

-- Title & credit text glitch slices
task.spawn(function()
    local sliceShifts = { -3, 2, -2, 3, 0 }
    local step = 0
    while not isShutdown and Gui.Parent do
        if Main.Visible then
            step += 1
            local tx = (step % 9 == 0) and -1 or ((step % 11 == 0) and 2 or 0)
            local transp = (step % 10 == 0) and 0.2 or 0
            local shift1 = sliceShifts[(step % #sliceShifts) + 1]
            local shift2 = -sliceShifts[((step + 2) % #sliceShifts) + 1]

            TitleLabel.Position = UDim2.fromOffset(tx, 0)
            TitleLabel.TextTransparency = transp
            t1Clip.Visible = (step % 3 == 0)
            t1Lbl.Position = UDim2.fromOffset(shift1, -5)
            t2Clip.Visible = (step % 4 == 2)
            t2Lbl.Position = UDim2.fromOffset(shift2, -16)

            CreditLabel.Position = UDim2.fromOffset(tx, 0)
            CreditLabel.TextTransparency = transp
            c1Clip.Visible = (step % 3 == 0)
            c1Lbl.Position = UDim2.fromOffset(shift1, -4)
            c2Clip.Visible = (step % 4 == 2)
            c2Lbl.Position = UDim2.fromOffset(shift2, -12)
        end
        task.wait(0.14)
    end
end)

-- Smooth dragging on TopSection
do
    local dragging, dragStart, startPos
    TopSection.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1
            or input.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            dragStart = input.Position
            startPos = Main.Position
        end
    end)
    trackConn(UserInputService.InputChanged:Connect(function(input)
        if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement
            or input.UserInputType == Enum.UserInputType.Touch) then
            local delta = input.Position - dragStart
            Main.Position = UDim2.new(
                startPos.X.Scale, startPos.X.Offset + delta.X,
                startPos.Y.Scale, startPos.Y.Offset + delta.Y
            )
        end
    end))
    trackConn(UserInputService.InputEnded:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1
            or input.UserInputType == Enum.UserInputType.Touch then
            dragging = false
        end
    end))
end

-- ── BODY LAYOUT (3 COLUMNS) ────────────────────────────────────────────────
local BodyTop = 83
local FooterHeight = 26
local BodyHeight = -(BodyTop + FooterHeight + 1)

local IconRail = Instance.new("Frame")
IconRail.Position = UDim2.fromOffset(0, BodyTop)
IconRail.Size = UDim2.new(0, 42, 1, BodyHeight)
IconRail.BackgroundColor3 = Theme.BgRail
IconRail.BorderSizePixel = 0
IconRail.Parent = Main
makeDivider(Main, UDim2.fromOffset(42, BodyTop), UDim2.new(0, 1, 1, BodyHeight), Theme.BorderSub)

local Sidebar = Instance.new("Frame")
Sidebar.Position = UDim2.fromOffset(43, BodyTop)
Sidebar.Size = UDim2.new(0, 98, 1, BodyHeight)
Sidebar.BackgroundColor3 = Theme.BgSub
Sidebar.BorderSizePixel = 0
Sidebar.Parent = Main
makeDivider(Main, UDim2.fromOffset(141, BodyTop), UDim2.new(0, 1, 1, BodyHeight), Theme.BorderSub)

local SidebarComment = Instance.new("TextLabel")
SidebarComment.Position = UDim2.fromOffset(12, 10)
SidebarComment.Size = UDim2.new(1, -18, 0, 16)
SidebarComment.BackgroundTransparency = 1
SidebarComment.Text = "// combat"
SidebarComment.TextColor3 = Theme.TextDim
SidebarComment.Font = Enum.Font.RobotoMono
SidebarComment.TextSize = 10
SidebarComment.TextXAlignment = Enum.TextXAlignment.Left
SidebarComment.Parent = Sidebar

local ContentHost = Instance.new("Frame")
ContentHost.Position = UDim2.fromOffset(142, BodyTop)
ContentHost.Size = UDim2.new(1, -142, 1, BodyHeight)
ContentHost.BackgroundColor3 = Theme.Bg
ContentHost.BorderSizePixel = 0
ContentHost.ClipsDescendants = true
ContentHost.Parent = Main

-- ── FOOTER STATUS BAR (.ft) ────────────────────────────────────────────────
makeDivider(Main, UDim2.new(0, 0, 1, -(FooterHeight + 1)), UDim2.new(1, 0, 0, 1), Theme.BorderSub)

local Footer = Instance.new("Frame")
Footer.Position = UDim2.new(0, 0, 1, -FooterHeight)
Footer.Size = UDim2.new(1, 0, 0, FooterHeight)
Footer.BackgroundColor3 = Theme.BgTopFoot
Footer.BorderSizePixel = 0
Footer.Parent = Main

local StatusLabel = Instance.new("TextLabel")
StatusLabel.Position = UDim2.fromOffset(12, 0)
StatusLabel.Size = UDim2.new(0.5, -12, 1, 0)
StatusLabel.BackgroundTransparency = 1
StatusLabel.Text = "status: idle"
StatusLabel.TextColor3 = Theme.TextDim
StatusLabel.Font = Enum.Font.RobotoMono
StatusLabel.TextSize = 10
StatusLabel.TextXAlignment = Enum.TextXAlignment.Left
StatusLabel.Parent = Footer

local BrandFooter = Instance.new("TextLabel")
BrandFooter.Position = UDim2.new(0.5, 0, 0, 0)
BrandFooter.Size = UDim2.new(0.5, -12, 1, 0)
BrandFooter.BackgroundTransparency = 1
BrandFooter.Text = "hiddenmist scriptz"
BrandFooter.TextColor3 = Theme.TextDim
BrandFooter.Font = Enum.Font.RobotoMono
BrandFooter.TextSize = 10
BrandFooter.TextXAlignment = Enum.TextXAlignment.Right
BrandFooter.Parent = Footer

-- Subtle scanlines across the whole menu window (.w::after)
local ScanOverlay = Instance.new("Frame")
ScanOverlay.Size = UDim2.fromScale(1, 1)
ScanOverlay.BackgroundTransparency = 1
ScanOverlay.ZIndex = 20
ScanOverlay.Parent = Main

for sy = 0, 480, 3 do
    local line = Instance.new("Frame")
    line.Position = UDim2.fromOffset(0, sy)
    line.Size = UDim2.new(1, 0, 0, 1)
    line.BackgroundColor3 = Theme.TextWhite
    line.BackgroundTransparency = 0.965
    line.BorderSizePixel = 0
    line.Parent = ScanOverlay
end

-- ── UI BUILDER HELPERS ─────────────────────────────────────────────────────
local activeSlider = nil

trackConn(UserInputService.InputChanged:Connect(function(input)
    if activeSlider and (input.UserInputType == Enum.UserInputType.MouseMovement
        or input.UserInputType == Enum.UserInputType.Touch) then
        activeSlider(input.Position.X)
    end
end))

trackConn(UserInputService.InputEnded:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1
        or input.UserInputType == Enum.UserInputType.Touch then
        activeSlider = nil
    end
end))

local function createPage(sectionComment)
    local scroll = Instance.new("ScrollingFrame")
    scroll.Size = UDim2.fromScale(1, 1)
    scroll.BackgroundTransparency = 1
    scroll.BorderSizePixel = 0
    scroll.ScrollBarThickness = 2
    scroll.ScrollBarImageColor3 = Theme.Border
    scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
    scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
    scroll.Visible = false
    scroll.Parent = ContentHost

    local pad = Instance.new("UIPadding")
    pad.PaddingLeft = UDim.new(0, 12)
    pad.PaddingRight = UDim.new(0, 12)
    pad.PaddingTop = UDim.new(0, 8)
    pad.PaddingBottom = UDim.new(0, 10)
    pad.Parent = scroll

    local list = Instance.new("UIListLayout")
    list.SortOrder = Enum.SortOrder.LayoutOrder
    list.Padding = UDim.new(0, 0)
    list.Parent = scroll

    local header = Instance.new("TextLabel")
    header.Size = UDim2.new(1, 0, 0, 20)
    header.BackgroundTransparency = 1
    header.Text = sectionComment
    header.TextColor3 = Theme.TextDim
    header.Font = Enum.Font.RobotoMono
    header.TextSize = 10
    header.TextXAlignment = Enum.TextXAlignment.Left
    header.LayoutOrder = 1
    header.Parent = scroll

    return scroll
end

local function addRowDivider(parent, order)
    local div = Instance.new("Frame")
    div.Size = UDim2.new(1, 0, 0, 1)
    div.BackgroundColor3 = Theme.Divider
    div.BorderSizePixel = 0
    div.LayoutOrder = order
    div.Parent = parent
end

local function addToggle(parent, order, labelText, settingKey, onChange)
    local row = Instance.new("Frame")
    row.Size = UDim2.new(1, 0, 0, 32)
    row.BackgroundTransparency = 1
    row.LayoutOrder = order
    row.Parent = parent

    local label = Instance.new("TextLabel")
    label.Size = UDim2.new(1, -44, 1, 0)
    label.BackgroundTransparency = 1
    label.Text = labelText
    label.TextColor3 = Theme.Text
    label.Font = Enum.Font.Gotham
    label.TextSize = 13
    label.TextXAlignment = Enum.TextXAlignment.Left
    label.Parent = row

    local switch = Instance.new("TextButton")
    switch.AnchorPoint = Vector2.new(1, 0.5)
    switch.Position = UDim2.new(1, 0, 0.5, 0)
    switch.Size = UDim2.fromOffset(28, 15)
    switch.BackgroundColor3 = Theme.ToggleOff
    switch.Text = ""
    switch.AutoButtonColor = false
    switch.Parent = row
    addCorner(switch, 3)
    local switchStroke = addStroke(switch, Theme.ToggleBdr, 1)

    local knob = Instance.new("Frame")
    knob.AnchorPoint = Vector2.new(0, 0.5)
    knob.Size = UDim2.fromOffset(9, 9)
    knob.Position = UDim2.new(0, 3, 0.5, 0)
    knob.BackgroundColor3 = Theme.TextHex
    knob.BorderSizePixel = 0
    knob.Parent = switch
    addCorner(knob, 1)

    local function refresh(instant)
        local state = Settings[settingKey] == true
        local targetPos = state and UDim2.new(0, 16, 0.5, 0) or UDim2.new(0, 3, 0.5, 0)
        local targetKnob = state and Theme.AccentDark or Theme.TextHex
        local targetStroke = state and Theme.Accent or Theme.ToggleBdr
        local targetBg = state and Theme.Accent or Theme.ToggleOff

        if instant then
            knob.Position = targetPos
            knob.BackgroundColor3 = targetKnob
            switchStroke.Color = targetStroke
            switch.BackgroundColor3 = targetBg
        else
            local info = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
            TweenService:Create(knob, info, { Position = targetPos, BackgroundColor3 = targetKnob }):Play()
            TweenService:Create(switchStroke, info, { Color = targetStroke }):Play()
            TweenService:Create(switch, info, { BackgroundColor3 = targetBg }):Play()
        end
    end

    switch.MouseButton1Click:Connect(function()
        Settings[settingKey] = not Settings[settingKey]
        refresh(false)
        scheduleSave()
        if onChange then onChange(Settings[settingKey]) end
    end)

    refresh(true)
    addRowDivider(parent, order + 1)
    return row
end

local function addSlider(parent, order, labelText, settingKey, minVal, maxVal, step, formatFn, onChange)
    local row = Instance.new("Frame")
    row.Size = UDim2.new(1, 0, 0, 44)
    row.BackgroundTransparency = 1
    row.LayoutOrder = order
    row.Parent = parent

    local label = Instance.new("TextLabel")
    label.Position = UDim2.fromOffset(0, 5)
    label.Size = UDim2.new(0.7, 0, 0, 16)
    label.BackgroundTransparency = 1
    label.Text = labelText
    label.TextColor3 = Theme.TextMuted
    label.Font = Enum.Font.Gotham
    label.TextSize = 13
    label.TextXAlignment = Enum.TextXAlignment.Left
    label.Parent = row

    local valueLabel = Instance.new("TextLabel")
    valueLabel.Position = UDim2.new(0.7, 0, 0, 5)
    valueLabel.Size = UDim2.new(0.3, 0, 0, 16)
    valueLabel.BackgroundTransparency = 1
    valueLabel.TextColor3 = Theme.TextWhite
    valueLabel.Font = Enum.Font.RobotoMono
    valueLabel.TextSize = 12
    valueLabel.TextXAlignment = Enum.TextXAlignment.Right
    valueLabel.Parent = row

    local track = Instance.new("TextButton")
    track.Position = UDim2.fromOffset(0, 28)
    track.Size = UDim2.new(1, 0, 0, 6)
    track.BackgroundColor3 = Theme.Track
    track.Text = ""
    track.AutoButtonColor = false
    track.Parent = row
    addCorner(track, 3)

    local fill = Instance.new("Frame")
    fill.Size = UDim2.fromScale(0, 1)
    fill.BackgroundColor3 = Theme.Accent
    fill.BorderSizePixel = 0
    fill.Parent = track
    addCorner(fill, 3)

    local thumb = Instance.new("Frame")
    thumb.AnchorPoint = Vector2.new(0.5, 0.5)
    thumb.Position = UDim2.fromScale(0, 0.5)
    thumb.Size = UDim2.fromOffset(12, 12)
    thumb.BackgroundColor3 = Theme.TextWhite
    thumb.Parent = track
    addCorner(thumb, 99)

    local function updateDisplay()
        local val = math.clamp(Settings[settingKey], minVal, maxVal)
        local ratio = (val - minVal) / (maxVal - minVal)
        fill.Size = UDim2.fromScale(ratio, 1)
        thumb.Position = UDim2.fromScale(ratio, 0.5)
        valueLabel.Text = formatFn and formatFn(val) or tostring(val)
    end

    local function applyInputX(inputX)
        local absPos = track.AbsolutePosition.X
        local absSize = math.max(track.AbsoluteSize.X, 1)
        local ratio = math.clamp((inputX - absPos) / absSize, 0, 1)
        local raw = minVal + ratio * (maxVal - minVal)
        local snapped = math.floor((raw / step) + 0.5) * step
        snapped = math.clamp(snapped, minVal, maxVal)
        snapped = math.floor(snapped * 100 + 0.5) / 100
        if snapped ~= Settings[settingKey] then
            Settings[settingKey] = snapped
            updateDisplay()
            scheduleSave()
            if onChange then onChange(snapped) end
        end
    end

    track.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1
            or input.UserInputType == Enum.UserInputType.Touch then
            activeSlider = applyInputX
            applyInputX(input.Position.X)
        end
    end)

    updateDisplay()
    addRowDivider(parent, order + 1)
    return row
end

local function addDropdown(parent, order, commentText, settingKey, options)
    local row = Instance.new("Frame")
    row.Size = UDim2.new(1, 0, 0, 56)
    row.BackgroundTransparency = 1
    row.LayoutOrder = order
    row.Parent = parent

    local comment = Instance.new("TextLabel")
    comment.Position = UDim2.fromOffset(0, 6)
    comment.Size = UDim2.new(1, 0, 0, 14)
    comment.BackgroundTransparency = 1
    comment.Text = commentText
    comment.TextColor3 = Theme.TextDim
    comment.Font = Enum.Font.RobotoMono
    comment.TextSize = 10
    comment.TextXAlignment = Enum.TextXAlignment.Left
    comment.Parent = row

    local box = Instance.new("TextButton")
    box.Position = UDim2.fromOffset(0, 22)
    box.Size = UDim2.new(1, 0, 0, 28)
    box.BackgroundColor3 = Theme.BgElevated
    box.Text = ""
    box.AutoButtonColor = false
    box.Parent = row
    addCorner(box, 4)
    addStroke(box, Theme.BorderSub, 1)

    local valueText = Instance.new("TextLabel")
    valueText.Position = UDim2.fromOffset(10, 0)
    valueText.Size = UDim2.new(1, -34, 1, 0)
    valueText.BackgroundTransparency = 1
    valueText.Text = tostring(Settings[settingKey])
    valueText.TextColor3 = Theme.Text
    valueText.Font = Enum.Font.Gotham
    valueText.TextSize = 12
    valueText.TextXAlignment = Enum.TextXAlignment.Left
    valueText.Parent = box

    local chevron = Instance.new("TextLabel")
    chevron.AnchorPoint = Vector2.new(1, 0.5)
    chevron.Position = UDim2.new(1, -10, 0.5, 0)
    chevron.Size = UDim2.fromOffset(14, 14)
    chevron.BackgroundTransparency = 1
    chevron.Text = "v"
    chevron.TextColor3 = Theme.TextMuted
    chevron.Font = Enum.Font.RobotoMono
    chevron.TextSize = 11
    chevron.Parent = box

    box.MouseButton1Click:Connect(function()
        local current = Settings[settingKey]
        local idx = 1
        for i, opt in ipairs(options) do
            if opt == current then
                idx = (i % #options) + 1
                break
            end
        end
        Settings[settingKey] = options[idx]
        valueText.Text = tostring(Settings[settingKey])
        scheduleSave()
    end)

    addRowDivider(parent, order + 1)
    return row
end

local function addColorPicker(parent, order, labelText, settingKey, onChange)
    local row = Instance.new("Frame")
    row.Size = UDim2.new(1, 0, 0, 34)
    row.BackgroundTransparency = 1
    row.LayoutOrder = order
    row.Parent = parent

    local label = Instance.new("TextLabel")
    label.Size = UDim2.new(0.6, 0, 1, 0)
    label.BackgroundTransparency = 1
    label.Text = labelText
    label.TextColor3 = Theme.Text
    label.Font = Enum.Font.Gotham
    label.TextSize = 13
    label.TextXAlignment = Enum.TextXAlignment.Left
    label.Parent = row

    local btn = Instance.new("TextButton")
    btn.AnchorPoint = Vector2.new(1, 0.5)
    btn.Position = UDim2.new(1, 0, 0.5, 0)
    btn.Size = UDim2.fromOffset(105, 22)
    btn.BackgroundTransparency = 1
    btn.Text = ""
    btn.Parent = row

    local hexLabel = Instance.new("TextLabel")
    hexLabel.Size = UDim2.new(1, -18, 1, 0)
    hexLabel.BackgroundTransparency = 1
    hexLabel.TextColor3 = Theme.TextHex
    hexLabel.Font = Enum.Font.RobotoMono
    hexLabel.TextSize = 11
    hexLabel.TextXAlignment = Enum.TextXAlignment.Right
    hexLabel.Parent = btn

    local swatch = Instance.new("Frame")
    swatch.AnchorPoint = Vector2.new(1, 0.5)
    swatch.Position = UDim2.new(1, 0, 0.5, 0)
    swatch.Size = UDim2.fromOffset(12, 12)
    swatch.BorderSizePixel = 0
    swatch.Parent = btn
    addCorner(swatch, 2)
    addStroke(swatch, Color3.fromRGB(68, 68, 68), 1)

    local function refresh()
        local c = Settings[settingKey]
        swatch.BackgroundColor3 = c
        hexLabel.Text = "#" .. string.upper(c:ToHex())
    end

    local idx = 1
    local currentHex = string.upper(Settings[settingKey]:ToHex())
    for i, palColor in ipairs(ColorPalette) do
        if string.upper(palColor:ToHex()) == currentHex then
            idx = i
            break
        end
    end

    btn.MouseButton1Click:Connect(function()
        idx = (idx % #ColorPalette) + 1
        Settings[settingKey] = ColorPalette[idx]
        refresh()
        scheduleSave()
        if onChange then onChange(Settings[settingKey]) end
    end)

    refresh()
    addRowDivider(parent, order + 1)
    return row
end

local function addInfoRow(parent, order, leftText, rightText)
    local row = Instance.new("Frame")
    row.Size = UDim2.new(1, 0, 0, 32)
    row.BackgroundTransparency = 1
    row.LayoutOrder = order
    row.Parent = parent

    local l = Instance.new("TextLabel")
    l.Size = UDim2.new(0.6, 0, 1, 0)
    l.BackgroundTransparency = 1
    l.Text = leftText
    l.TextColor3 = Theme.Text
    l.Font = Enum.Font.Gotham
    l.TextSize = 13
    l.TextXAlignment = Enum.TextXAlignment.Left
    l.Parent = row

    local r = Instance.new("TextLabel")
    r.Size = UDim2.new(0.4, 0, 1, 0)
    r.Position = UDim2.fromScale(0.6, 0)
    r.BackgroundTransparency = 1
    r.Text = rightText
    r.TextColor3 = Theme.TextMuted
    r.Font = Enum.Font.RobotoMono
    r.TextSize = 11
    r.TextXAlignment = Enum.TextXAlignment.Right
    r.Parent = row

    addRowDivider(parent, order + 1)
end

-- ── BUILD TABS & PAGES (ALL FEATURES PRESERVED) ────────────────────────────
local AimbotPage  = createPage("// aimbot")
local ESPPage     = createPage("// players")
local VisualsPage = createPage("// visuals")
local MiscPage    = createPage("// menu")

-- Aimbot Page
addToggle(AimbotPage, 10, "Enabled", "Aimbot")
addToggle(AimbotPage, 15, "Visible only", "VisibleOnly")
addToggle(AimbotPage, 20, "Team check", "TeamCheck")
addDropdown(AimbotPage, 22, "// aim method", "AimMethod", { "Camera", "Mouse" })
addDropdown(AimbotPage, 25, "// priority", "TargetPriority", { "Nearest", "Crosshair" })
addDropdown(AimbotPage, 30, "// target bone", "TargetBone", { "Head", "HumanoidRootPart" })
addSlider(AimbotPage, 40, "FOV radius", "FOV", 40, 400, 5)
addSlider(AimbotPage, 50, "Smoothing", "Smoothness", 1, 30, 1)
addSlider(AimbotPage, 54, "Min lock distance", "MinDistance", 0, 300, 5, function(v)
    return v .. " studs"
end)
addSlider(AimbotPage, 56, "Max lock distance", "MaxDistance", 25, 2000, 25, function(v)
    return v .. " studs"
end)
addToggle(AimbotPage, 60, "Draw FOV circle", "ShowFOV")
addColorPicker(AimbotPage, 70, "FOV color", "FOVColor")

-- ESP Page
addToggle(ESPPage, 10, "Enabled", "ESP")
addToggle(ESPPage, 20, "Boxes", "Boxes")
addToggle(ESPPage, 30, "Skeletons", "Skeletons")
addToggle(ESPPage, 40, "Names", "Names")
addToggle(ESPPage, 50, "Health", "Health")
addToggle(ESPPage, 60, "Distance", "Distance")
addToggle(ESPPage, 70, "Tracers", "Tracers")
addSlider(ESPPage, 80, "ESP radius", "ESPRadius", 50, 3000, 25, function(v)
    return v .. " studs"
end)

-- Visuals Page
addColorPicker(VisualsPage, 10, "Box color", "BoxColor")
addColorPicker(VisualsPage, 20, "Skeleton color", "SkeletonColor")
addColorPicker(VisualsPage, 30, "Tracer color", "TracerColor")
addSlider(VisualsPage, 40, "Box fill", "BoxFillOpacity", 0, 1, 0.05, function(v)
    return math.floor(v * 100 + 0.5) .. "%"
end)

-- Misc Page
addToggle(MiscPage, 10, "No recoil", "NoRecoil")
addSlider(MiscPage, 20, "Recoil cancel", "RecoilStrength", 0, 1.2, 0.05, function(v)
    return math.floor(v * 100 + 0.5) .. "%"
end)
addToggle(MiscPage, 25, "Potato graphics", "PotatoGraphics", function(enabled)
    setPotatoGraphics(enabled)
end)
addInfoRow(MiscPage, 30, "Menu key", "F1")
addInfoRow(MiscPage, 40, "Aim key", "RMB")
addInfoRow(MiscPage, 45, "Shutdown key", "END")
addInfoRow(MiscPage, 50, "Auto save", hasFileIO and "File" or "Session")

-- ── NAVIGATION (ICON RAIL + FLAT SIDEBAR) ──────────────────────────────────
local Tabs = {
    { Name = "Aimbot",  Section = "// combat",  Page = AimbotPage,  Glyph = "+" },
    { Name = "ESP",     Section = "// combat",  Page = ESPPage,     Glyph = "[]" },
    { Name = "Visuals", Section = "// render",  Page = VisualsPage, Glyph = "<>" },
    { Name = "Misc",    Section = "// utility", Page = MiscPage,    Glyph = "::" },
}

local tabWidgets = {}
local railWidgets = {}

local function selectTab(index)
    for i, tab in ipairs(Tabs) do
        local isCurrent = (i == index)
        tab.Page.Visible = isCurrent

        local w = tabWidgets[i]
        w.Label.TextColor3 = isCurrent and Theme.TextWhite or Theme.TextMuted
        w.AccentBar.Visible = isCurrent
        w.Btn.BackgroundColor3 = isCurrent and Theme.BgTabOn or Theme.BgSub
        w.Btn.BackgroundTransparency = isCurrent and 0 or 1

        local r = railWidgets[i]
        r.Btn.BackgroundColor3 = isCurrent and Theme.Accent or Theme.BgRail
        r.Btn.BackgroundTransparency = isCurrent and 0 or 1
        r.Label.TextColor3 = isCurrent and Theme.AccentDark or Theme.TextHex
    end

    local active = Tabs[index]
    ActiveSectionTitle.Text = active.Name
    SidebarComment.Text = active.Section

    task.spawn(function()
        ContentHost.Position = UDim2.fromOffset(139, BodyTop)
        task.wait(0.03)
        if isShutdown or not ContentHost.Parent then return end
        ContentHost.Position = UDim2.fromOffset(145, BodyTop)
        task.wait(0.03)
        if isShutdown or not ContentHost.Parent then return end
        ContentHost.Position = UDim2.fromOffset(142, BodyTop)
    end)
end

for i, tab in ipairs(Tabs) do
    local rBtn = Instance.new("TextButton")
    rBtn.Size = UDim2.fromOffset(28, 28)
    rBtn.Position = UDim2.fromOffset(7, 8 + (i - 1) * 32)
    rBtn.BackgroundColor3 = Theme.BgRail
    rBtn.BackgroundTransparency = 1
    rBtn.Text = ""
    rBtn.AutoButtonColor = false
    rBtn.Parent = IconRail
    addCorner(rBtn, 4)

    local rLbl = Instance.new("TextLabel")
    rLbl.Size = UDim2.fromScale(1, 1)
    rLbl.BackgroundTransparency = 1
    rLbl.Text = tab.Glyph
    rLbl.TextColor3 = Theme.TextHex
    rLbl.Font = Enum.Font.RobotoMono
    rLbl.TextSize = 12
    rLbl.Parent = rBtn

    rBtn.MouseButton1Click:Connect(function()
        selectTab(i)
    end)

    railWidgets[i] = { Btn = rBtn, Label = rLbl }

    local sBtn = Instance.new("TextButton")
    sBtn.Size = UDim2.new(1, -12, 0, 29)
    sBtn.Position = UDim2.fromOffset(6, 28 + (i - 1) * 31)
    sBtn.BackgroundColor3 = Theme.BgSub
    sBtn.BackgroundTransparency = 1
    sBtn.Text = ""
    sBtn.AutoButtonColor = false
    sBtn.ClipsDescendants = true
    sBtn.Parent = Sidebar
    addCorner(sBtn, 4)

    local accentBar = Instance.new("Frame")
    accentBar.Position = UDim2.fromOffset(0, 0)
    accentBar.Size = UDim2.new(0, 2, 1, 0)
    accentBar.BackgroundColor3 = Theme.TextWhite
    accentBar.BorderSizePixel = 0
    accentBar.Visible = false
    accentBar.Parent = sBtn

    local sLabel = Instance.new("TextLabel")
    sLabel.Position = UDim2.fromOffset(10, 0)
    sLabel.Size = UDim2.new(1, -12, 1, 0)
    sLabel.BackgroundTransparency = 1
    sLabel.Text = tab.Name
    sLabel.TextColor3 = Theme.TextMuted
    sLabel.Font = Enum.Font.Gotham
    sLabel.TextSize = 12
    sLabel.TextXAlignment = Enum.TextXAlignment.Left
    sLabel.Parent = sBtn

    sBtn.MouseButton1Click:Connect(function()
        selectTab(i)
    end)

    tabWidgets[i] = { Btn = sBtn, AccentBar = accentBar, Label = sLabel }
end

local RailBottomBtn = Instance.new("TextButton")
RailBottomBtn.AnchorPoint = Vector2.new(0, 1)
RailBottomBtn.Position = UDim2.new(0, 7, 1, -8)
RailBottomBtn.Size = UDim2.fromOffset(28, 28)
RailBottomBtn.BackgroundTransparency = 1
RailBottomBtn.Text = "*"
RailBottomBtn.TextColor3 = Theme.TextHex
RailBottomBtn.Font = Enum.Font.RobotoMono
RailBottomBtn.TextSize = 15
RailBottomBtn.Parent = IconRail

RailBottomBtn.MouseButton1Click:Connect(function()
    selectTab(4)
end)

selectTab(1)

-- ── FOV CIRCLE ─────────────────────────────────────────────────────────────
local FOVCircle = Instance.new("Frame")
FOVCircle.Name = "FOVCircle"
FOVCircle.AnchorPoint = Vector2.new(0.5, 0.5)
FOVCircle.BackgroundTransparency = 1
FOVCircle.BorderSizePixel = 0
FOVCircle.Visible = false
FOVCircle.ZIndex = 2
FOVCircle.Parent = Gui
Instance.new("UICorner", FOVCircle).CornerRadius = UDim.new(1, 0)
local circleStroke = Instance.new("UIStroke")
circleStroke.Color = Settings.FOVColor
circleStroke.Thickness = 1.5
circleStroke.Parent = FOVCircle

-- ── ESP OBJECTS (2D BOX + SKELETON + INFO + TRACER) ────────────────────────
local function createLineFrame(parent)
    local line = Instance.new("Frame")
    line.AnchorPoint = Vector2.new(0.5, 0.5)
    line.BorderSizePixel = 0
    line.Visible = false
    line.Parent = parent
    return line
end

local function drawLine(lineFrame, posA, posB, color, thickness)
    local diff = posB - posA
    lineFrame.BackgroundColor3 = color
    lineFrame.Position = UDim2.fromOffset((posA.X + posB.X) * 0.5, (posA.Y + posB.Y) * 0.5)
    lineFrame.Size = UDim2.fromOffset(diff.Magnitude, thickness)
    lineFrame.Rotation = math.deg(math.atan2(diff.Y, diff.X))
    lineFrame.Visible = true
end

local function createPlayer(player)
    if isShutdown or player == LocalPlayer or Objects[player] then return end

    local box = Instance.new("Frame")
    box.BackgroundColor3 = Settings.BoxColor
    box.BackgroundTransparency = 1 - Settings.BoxFillOpacity
    box.BorderSizePixel = 0
    box.Visible = false
    box.Parent = ESPContainer
    local boxStroke = addStroke(box, Settings.BoxColor, 1.5)

    local boxOutline = Instance.new("Frame")
    boxOutline.Position = UDim2.fromOffset(-1, -1)
    boxOutline.Size = UDim2.new(1, 2, 1, 2)
    boxOutline.BackgroundTransparency = 1
    boxOutline.BorderSizePixel = 0
    boxOutline.Parent = box
    addStroke(boxOutline, Color3.new(0, 0, 0), 1)

    local skeletonLines = {}
    for i = 1, MAX_SKELETON_LINES do
        skeletonLines[i] = createLineFrame(ESPContainer)
    end

    local billboard = Instance.new("BillboardGui")
    billboard.Size = UDim2.fromOffset(160, 65)
    billboard.StudsOffset = Vector3.new(0, 3, 0)
    billboard.AlwaysOnTop = true
    billboard.Enabled = false
    billboard.Parent = Gui

    local label = Instance.new("TextLabel")
    label.Size = UDim2.new(1, 0, 1, 0)
    label.BackgroundTransparency = 1
    label.TextColor3 = Color3.new(1, 1, 1)
    label.TextStrokeTransparency = 0
    label.Font = Enum.Font.GothamBold
    label.TextSize = 12
    label.Parent = billboard

    local tracer = createLineFrame(ESPContainer)

    Objects[player] = {
        Box = box,
        BoxStroke = boxStroke,
        SkeletonLines = skeletonLines,
        Billboard = billboard,
        Label = label,
        Tracer = tracer
    }
end

local function hidePlayerESP(obj)
    obj.Box.Visible = false
    obj.Billboard.Enabled = false
    obj.Tracer.Visible = false
    for _, line in ipairs(obj.SkeletonLines) do
        line.Visible = false
    end
end

local function removePlayer(player)
    local obj = Objects[player]
    if not obj then return end
    obj.Box:Destroy()
    obj.Billboard:Destroy()
    obj.Tracer:Destroy()
    for _, line in ipairs(obj.SkeletonLines) do
        line:Destroy()
    end
    Objects[player] = nil
end

for _, player in ipairs(Players:GetPlayers()) do createPlayer(player) end
trackConn(Players.PlayerAdded:Connect(createPlayer))
trackConn(Players.PlayerRemoving:Connect(removePlayer))

-- ── SHUTDOWN ───────────────────────────────────────────────────────────────
local function shutdownCheat()
    if isShutdown then return end
    isShutdown = true
    Aiming = false
    activeSlider = nil

    if pendingSave then
        saveToken += 1
        pendingSave = false
        saveSettings()
    end

    if Settings.PotatoGraphics then
        setPotatoGraphics(false)
    end

    pcall(function()
        RunService:UnbindFromRenderStep("NoRecoil")
    end)

    for _, conn in ipairs(connections) do
        pcall(function()
            conn:Disconnect()
        end)
    end
    connections = {}

    for player in pairs(Objects) do
        removePlayer(player)
    end

    if Gui and Gui.Parent then
        Gui:Destroy()
    end
end

-- ── TARGET FILTER ──────────────────────────────────────────────────────────
local function isEnemy(player)
    if player == LocalPlayer then return false end
    if Settings.TeamCheck
        and LocalPlayer.Team ~= nil
        and player.Team == LocalPlayer.Team then
        return false
    end
    return true
end

local function isValidTarget(player)
    if not isEnemy(player) then return false end
    local character = player.Character
    if not character then return false end
    local humanoid = character:FindFirstChildOfClass("Humanoid")
    local part = character:FindFirstChild(Settings.TargetBone) or character:FindFirstChild("Head")
    return humanoid ~= nil
        and humanoid.Health > 0
        and part ~= nil
end

local function isVisible(camera, targetPart, targetCharacter)
    local origin = camera.CFrame.Position
    local direction = targetPart.Position - origin

    local ignoreList = {}
    if LocalPlayer.Character then
        table.insert(ignoreList, LocalPlayer.Character)
    end

    local rayParams = RaycastParams.new()
    rayParams.FilterType = Enum.RaycastFilterType.Exclude
    rayParams.IgnoreWater = true

    for _ = 1, 5 do
        rayParams.FilterDescendantsInstances = ignoreList
        local result = workspace:Raycast(origin, direction, rayParams)
        if not result then
            return true
        end

        local hit = result.Instance
        if hit:IsDescendantOf(targetCharacter) then
            return true
        end

        if not hit.CanCollide and hit.Transparency >= 0.95 then
            table.insert(ignoreList, hit)
        else
            return false
        end
    end

    return false
end

local function getCharacterScreenBounds(camera, character)
    local minX, minY = math.huge, math.huge
    local maxX, maxY = -math.huge, -math.huge
    local validCorners = 0

    for _, child in ipairs(character:GetChildren()) do
        if child:IsA("BasePart") and child.Name ~= "HumanoidRootPart" then
            local cf = child.CFrame
            local half = child.Size * 0.5
            for sx = -1, 1, 2 do
                for sy = -1, 1, 2 do
                    for sz = -1, 1, 2 do
                        local worldPos = cf:PointToWorldSpace(
                            Vector3.new(half.X * sx, half.Y * sy, half.Z * sz)
                        )
                        local sp = camera:WorldToViewportPoint(worldPos)
                        if sp.Z > 0 then
                            validCorners += 1
                            if sp.X < minX then minX = sp.X end
                            if sp.Y < minY then minY = sp.Y end
                            if sp.X > maxX then maxX = sp.X end
                            if sp.Y > maxY then maxY = sp.Y end
                        end
                    end
                end
            end
        end
    end

    if validCorners < 2 then return nil end
    return minX, minY, maxX, maxY
end

-- ── INPUT ──────────────────────────────────────────────────────────────────
trackConn(UserInputService.InputBegan:Connect(function(input, processed)
    if isShutdown then return end
    if input.UserInputType == Enum.UserInputType.MouseButton2 then
        Aiming = true
    end
    if processed then return end
    if input.KeyCode == Enum.KeyCode.F1 then
        Main.Visible = not Main.Visible
    elseif input.KeyCode == Enum.KeyCode.End then
        shutdownCheat()
    end
end))

trackConn(UserInputService.InputEnded:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton2 then
        Aiming = false
    end
end))

-- ── NO-RECOIL ──────────────────────────────────────────────────────────────
local lastRecoilPitch = nil
RunService:BindToRenderStep("NoRecoil", Enum.RenderPriority.Camera.Value + 1, function()
    if isShutdown or not Settings.NoRecoil then
        lastRecoilPitch = nil
        return
    end

    local cam = workspace.CurrentCamera
    if not cam then return end

    local rx, ry, rz = cam.CFrame:ToEulerAnglesYXZ()

    if lastRecoilPitch then
        local delta = rx - lastRecoilPitch
        if delta > 0.012 then
            local counter = CFrame.Angles(-delta * Settings.RecoilStrength, 0, 0)
            cam.CFrame = cam.CFrame * counter
        end
    end

    rx, ry, rz = cam.CFrame:ToEulerAnglesYXZ()
    lastRecoilPitch = rx
end)

-- ── MAIN LOOP ──────────────────────────────────────────────────────────────
trackConn(RunService.RenderStepped:Connect(function()
    if isShutdown then return end

    -- Animate top-left logo (sweeping scan bar, blinking/glitching eyes, gliding mist bars)
    if Main.Visible then
        local now = os.clock()
        local cycle = now % 6.0
        local isGlitch = (cycle < 0.22)
        local isBlink = (cycle >= 1.40 and cycle < 1.56) or (cycle >= 4.10 and cycle < 4.26)

        LogoScanSweep.Position = UDim2.fromOffset(0, ((now * 16) % 40) - 3)

        local eyeH = isBlink and 2 or 7
        local pupilH = isBlink and 1 or 5
        local glitchX = isGlitch and ((math.floor(now * 60) % 2 == 0) and 2 or -2) or 0
        local redShift = isGlitch and -2 or -1

        for idx, eye in ipairs({ LeftEye, RightEye }) do
            local dir = (idx == 1) and 1 or -1
            eye.Holder.Position = UDim2.fromOffset(eye.BaseX + glitchX * dir, eye.BaseY)
            eye.Holder.Size = UDim2.fromOffset(10, eyeH)
            eye.RedGhost.Position = UDim2.fromOffset(redShift, 1)
            eye.Pupil.Size = UDim2.fromOffset(2, pupilH)
        end

        for i, bar in ipairs(MistBars) do
            local cfg = bar.Cfg
            local sway = math.sin(now * cfg.speed + cfg.phase) * cfg.amp
            local jx = isGlitch and (((i % 2 == 0) and 2 or -2)) or 0
            bar.Holder.Position = UDim2.fromOffset(cfg.baseX + sway + jx, cfg.y)
            bar.RedEdge.Position = UDim2.fromOffset(redShift, 0)
        end
    end

    local camera = workspace.CurrentCamera
    if not camera then return end

    local mousePosition = UserInputService:GetMouseLocation()

    circleStroke.Color = Settings.FOVColor
    FOVCircle.Position = UDim2.fromOffset(mousePosition.X, mousePosition.Y)
    FOVCircle.Size = UDim2.fromOffset(Settings.FOV * 2, Settings.FOV * 2)
    FOVCircle.Visible = Settings.ShowFOV

    if Settings.Aimbot and Aiming then
        StatusLabel.Text = "status: aiming (" .. string.lower(Settings.AimMethod) .. ")"
    elseif Settings.ESP or Settings.Aimbot or Settings.NoRecoil or Settings.PotatoGraphics then
        StatusLabel.Text = "status: active"
    else
        StatusLabel.Text = "status: idle"
    end

    local screenSize = camera.ViewportSize
    local myCharacter = LocalPlayer.Character
    local myRoot = myCharacter and myCharacter:FindFirstChild("HumanoidRootPart")

    -- ESP
    for player, obj in pairs(Objects) do
        local character = player.Character
        local root = character and character:FindFirstChild("HumanoidRootPart")
        local humanoid = character and character:FindFirstChildOfClass("Humanoid")
        local playerDistance = (root and myRoot) and (myRoot.Position - root.Position).Magnitude or math.huge

        local active = Settings.ESP
            and root and humanoid and myRoot
            and humanoid.Health > 0
            and playerDistance <= Settings.ESPRadius
            and isEnemy(player)

        if not active then
            hidePlayerESP(obj)
        else
            obj.Billboard.Adornee = root
            obj.Billboard.Enabled = (Settings.Names or Settings.Health or Settings.Distance)

            if obj.Billboard.Enabled then
                local lines = {}
                if Settings.Names then
                    table.insert(lines, player.DisplayName)
                end
                if Settings.Health then
                    table.insert(lines, "HP: " .. math.floor(humanoid.Health))
                end
                if Settings.Distance then
                    table.insert(lines, math.floor(playerDistance) .. " studs")
                end
                obj.Label.Text = table.concat(lines, "\n")
            end

            local rootScreen, rootOnScreen = camera:WorldToViewportPoint(root.Position)

            -- Tight 2D Bounding Box
            if Settings.Boxes and rootScreen.Z > 0 then
                local minX, minY, maxX, maxY = getCharacterScreenBounds(camera, character)
                if minX
                    and maxX > 0 and minX < screenSize.X
                    and maxY > 0 and minY < screenSize.Y then
                    obj.Box.Position = UDim2.fromOffset(minX, minY)
                    obj.Box.Size = UDim2.fromOffset(math.max(2, maxX - minX), math.max(2, maxY - minY))
                    obj.Box.BackgroundColor3 = Settings.BoxColor
                    obj.Box.BackgroundTransparency = 1 - Settings.BoxFillOpacity
                    obj.BoxStroke.Color = Settings.BoxColor
                    obj.Box.Visible = true
                else
                    obj.Box.Visible = false
                end
            else
                obj.Box.Visible = false
            end

            -- 2D Skeleton
            local usedBones = 0
            if Settings.Skeletons and rootScreen.Z > 0 then
                local bones = character:FindFirstChild("UpperTorso") and R15Bones or R6Bones
                for _, pair in ipairs(bones) do
                    local partA = character:FindFirstChild(pair[1])
                    local partB = character:FindFirstChild(pair[2])
                    if partA and partB then
                        local spA = camera:WorldToViewportPoint(partA.Position)
                        local spB = camera:WorldToViewportPoint(partB.Position)
                        if spA.Z > 0 and spB.Z > 0 then
                            usedBones += 1
                            drawLine(
                                obj.SkeletonLines[usedBones],
                                Vector2.new(spA.X, spA.Y),
                                Vector2.new(spB.X, spB.Y),
                                Settings.SkeletonColor,
                                1.5
                            )
                        end
                    end
                end
            end
            for i = usedBones + 1, MAX_SKELETON_LINES do
                obj.SkeletonLines[i].Visible = false
            end

            -- Tracer
            if Settings.Tracers and rootOnScreen and rootScreen.Z > 0 then
                drawLine(
                    obj.Tracer,
                    Vector2.new(screenSize.X * 0.5, screenSize.Y),
                    Vector2.new(rootScreen.X, rootScreen.Y),
                    Settings.TracerColor,
                    1.5
                )
            else
                obj.Tracer.Visible = false
            end
        end
    end

    -- AIMBOT
    if Settings.Aimbot and Aiming then
        local cameraCF = camera.CFrame
        local originPos = myRoot and myRoot.Position or cameraCF.Position
        local bestTarget = nil
        local bestScreenPos = nil
        local bestScore = math.huge

        for _, player in ipairs(Players:GetPlayers()) do
            if isValidTarget(player) then
                local character = player.Character
                local part = character:FindFirstChild(Settings.TargetBone)
                    or character:FindFirstChild("Head")
                local screenPosition, onScreen = camera:WorldToViewportPoint(part.Position)

                if onScreen and screenPosition.Z > 0 then
                    local targetPosition = Vector2.new(screenPosition.X, screenPosition.Y)
                    local screenDistance = (targetPosition - mousePosition).Magnitude

                    if screenDistance <= Settings.FOV then
                        local worldDistance = (part.Position - originPos).Magnitude
                        if worldDistance >= Settings.MinDistance and worldDistance <= Settings.MaxDistance then
                            if not Settings.VisibleOnly or isVisible(camera, part, character) then
                                local score = (Settings.TargetPriority == "Nearest")
                                    and worldDistance
                                    or screenDistance

                                if score < bestScore then
                                    bestScore = score
                                    bestTarget = part
                                    bestScreenPos = targetPosition
                                end
                            end
                        end
                    end
                end
            end
        end

        if bestTarget then
            local alpha = math.clamp(1 / Settings.Smoothness, 0, 1)
            if Settings.AimMethod == "Mouse" then
                if moveMouseRel then
                    local delta = bestScreenPos - mousePosition
                    moveMouseRel(delta.X * alpha, delta.Y * alpha)
                else
                    StatusLabel.Text = "status: mousemoverel n/a"
                end
            else
                local targetCF = CFrame.new(cameraCF.Position, bestTarget.Position)
                camera.CFrame = cameraCF:Lerp(targetCF, alpha)
            end
        end
    end
end))

print("HiddenMist Scriptz")
