-- PLAYER ESP (BOXES + SKELETONS) + AIMBOT + TRIGGERBOT + POTATO GRAPHICS
-- LocalScript | StarterPlayerScripts (or executor autoexec)
-- F1 = menu | END = shutdown | Hold RIGHT CLICK = aim at nearest visible target in FOV

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local HttpService = game:GetService("HttpService")
local Lighting = game:GetService("Lighting")
local SoundService = game:GetService("SoundService")

local LocalPlayer = Players.LocalPlayer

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
    BoxColor = Color3.fromRGB(156, 88, 255),
    SkeletonColor = Color3.fromRGB(206, 174, 255),
    TracerColor = Color3.fromRGB(156, 88, 255),

    Aimbot = true,
    AimbotToggleKey = "None",   -- KeyCode / extra mouse button name or "None"
    VisibleOnly = true,
    TeamCheck = true,
    AimMethod = "Camera",       -- "Camera" (CFrame lerp) or "Mouse" (mousemoverel)
    TargetPriority = "Nearest", -- "Nearest" (closest 3D distance) or "Crosshair"
    TargetBone = "Head",
    MinDistance = 0,            -- studs (minimum distance to lock onto a player)
    MaxDistance = 500,          -- studs (maximum distance to lock onto a player)
    ShowFOV = true,
    FOVFill = true,
    FOVFillOpacity = 0.08,
    FOVColor = Color3.fromRGB(156, 88, 255),

    TriggerBot = false,
    TriggerToggleKey = "None",  -- KeyCode / extra mouse button name or "None"
    TriggerTeamCheck = true,
    TriggerMode = "Always",     -- "Always", "Hold (Alt)", or "Hold (RMB)"
    TriggerTarget = "Any",      -- "Any", "Head", or "Torso"
    TriggerDelay = 0.04,        -- seconds before firing once target is under crosshair
    TriggerCooldown = 0.12,     -- seconds between shots
    TriggerMaxDistance = 500,   -- studs

    PotatoGraphics = false,

    ThemeSongEnabled = true,
    MusicVolume = 0.5,
    MusicSoundId = "", -- Roblox audio ID (or leave blank to load EspadaScriptZ/douchebag.mp3 or fallback)

    FOV = 120,
    Smoothness = 10
}

-- ── AUTO-SAVE / AUTO-LOAD CONFIG & AUTH SESSION ────────────────────────────
local CONFIG_FOLDER = "EspadaScriptZ"
local CONFIG_FILE = CONFIG_FOLDER .. "/config.json"
local CONFIG_FLAT_FILE = "EspadaScriptZ_config.json"
local CONFIG_ATTR = "EspadaScriptZConfig"

local AUTH_FILE = CONFIG_FOLDER .. "/auth.json"
local AUTH_FLAT_FILE = "EspadaScriptZ_auth.json"
local AUTH_ATTR = "EspadaScriptZAuth"
local AUTH_DURATION_SECONDS = 3600 -- 1 hour

local hasFileIO = (type(writefile) == "function" and type(readfile) == "function")
local hasFolderIO = (type(isfolder) == "function" and type(makefolder) == "function")
local hasIsFile = (type(isfile) == "function")
local hasDelFile = (type(delfile) == "function")

local isShutdown = false
local isLoaded = false
local isAuthenticated = false
local authExpiresAt = nil
local featuresActivated = false
local connections = {}

local function trackConn(conn)
    table.insert(connections, conn)
    return conn
end

local function ensureConfigFolder()
    if hasFolderIO then
        local ok, exists = pcall(isfolder, CONFIG_FOLDER)
        if ok and not exists then
            pcall(makefolder, CONFIG_FOLDER)
        end
        return true
    end
    return false
end

local function getConfigPath()
    if ensureConfigFolder() then
        return CONFIG_FILE
    end
    return CONFIG_FLAT_FILE
end

local function getAuthPath()
    if ensureConfigFolder() then
        return AUTH_FILE
    end
    return AUTH_FLAT_FILE
end

local function readStoredText(filePath, attrName)
    if hasFileIO then
        local canRead = true
        if hasIsFile then
            local ok, exists = pcall(isfile, filePath)
            canRead = (ok and exists == true)
        end
        if canRead then
            local ok, data = pcall(readfile, filePath)
            if ok and type(data) == "string" and #data > 0 then
                return data
            end
        end
    end

    local ok, attr = pcall(function()
        return LocalPlayer:GetAttribute(attrName)
    end)
    if ok and type(attr) == "string" and #attr > 0 then
        return attr
    end
    return nil
end

local function saveAuthSession(expiresAt, issuedAt)
    local payload = {
        userId = LocalPlayer.UserId,
        username = LocalPlayer.Name,
        issuedAt = issuedAt,
        expiresAt = expiresAt,
    }
    local ok, json = pcall(function()
        return HttpService:JSONEncode(payload)
    end)
    if not ok or not json then return end

    if hasFileIO then
        pcall(writefile, getAuthPath(), json)
    end
    pcall(function()
        LocalPlayer:SetAttribute(AUTH_ATTR, json)
    end)
end

local function clearAuthSession()
    if hasFileIO then
        local path = getAuthPath()
        if hasDelFile then
            pcall(delfile, path)
        else
            pcall(writefile, path, "")
        end
    end
    pcall(function()
        LocalPlayer:SetAttribute(AUTH_ATTR, nil)
    end)
end

local function loadAuthSession()
    local raw = readStoredText(getAuthPath(), AUTH_ATTR)
    if not raw then return false, nil end

    local ok, decoded = pcall(function()
        return HttpService:JSONDecode(raw)
    end)
    if not ok or type(decoded) ~= "table" then
        clearAuthSession()
        return false, nil
    end

    local sameAccount = (decoded.userId == LocalPlayer.UserId)
        and (decoded.username == LocalPlayer.Name)
    local issuedAt = decoded.issuedAt
    local expiresAt = decoded.expiresAt

    if not sameAccount or type(issuedAt) ~= "number" or type(expiresAt) ~= "number" then
        clearAuthSession()
        return false, nil
    end

    local nowUnix = os.time()
    if nowUnix >= issuedAt and nowUnix < expiresAt and (expiresAt - nowUnix) <= AUTH_DURATION_SECONDS then
        return true, expiresAt
    end

    clearAuthSession()
    return false, nil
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
    local raw = readStoredText(getConfigPath(), CONFIG_ATTR)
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
            if not isShutdown and isAuthenticated and Settings.PotatoGraphics then
                applyPotatoToInstance(inst)
            end
        end))

        task.spawn(function()
            local descendants = workspace:GetDescendants()
            for i, inst in ipairs(descendants) do
                if isShutdown or not isAuthenticated or not Settings.PotatoGraphics or myToken ~= potatoToken then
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

local Objects = {}
local Aiming = false
local TriggerKeyHeld = false
local triggerHoverStart = nil
local lastTriggerShot = 0
local triggerClickActive = false

local moveMouseRel = (type(mousemoverel) == "function" and mousemoverel)
    or (type(Input) == "table" and type(Input.MouseMove) == "function" and Input.MouseMove)
    or nil

local pressMouse1 = (type(mouse1press) == "function" and mouse1press) or nil
local releaseMouse1 = (type(mouse1release) == "function" and mouse1release) or nil
local clickMouse1 = (type(mouse1click) == "function" and mouse1click)
    or (type(Input) == "table" and type(Input.LeftClick) == "function" and Input.LeftClick)
    or nil

local VirtualInputManager = nil
pcall(function()
    VirtualInputManager = game:GetService("VirtualInputManager")
end)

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

-- ── THEME (PURPLE & BLACK) ─────────────────────────────────────────────────
local Theme = {
    Bg         = Color3.fromRGB(7, 6, 10),    -- #07060a
    BgTopFoot  = Color3.fromRGB(12, 9, 18),   -- #0c0912
    BgRail     = Color3.fromRGB(9, 7, 14),    -- #09070e
    BgSub      = Color3.fromRGB(8, 6, 12),    -- #08060c
    BgElevated = Color3.fromRGB(17, 13, 26),  -- #110d1a
    BgTabOn    = Color3.fromRGB(30, 19, 48),  -- #1e1330
    Border     = Color3.fromRGB(88, 54, 142), -- #58368e
    BorderSub  = Color3.fromRGB(56, 35, 92),  -- #38235c
    Divider    = Color3.fromRGB(28, 19, 44),  -- #1c132c
    Text       = Color3.fromRGB(228, 214, 255),-- #e4d6ff
    TextWhite  = Color3.fromRGB(246, 238, 255),-- #f6eeff
    TextMuted  = Color3.fromRGB(158, 136, 196),-- #9e88c4
    TextDim    = Color3.fromRGB(108, 86, 145),-- #6c5691
    TextHex    = Color3.fromRGB(132, 106, 174),-- #846aae
    Accent     = Color3.fromRGB(156, 88, 255),-- #9c58ff
    AccentHover= Color3.fromRGB(184, 128, 255),-- #b880ff
    AccentDark = Color3.fromRGB(8, 6, 12),    -- #08060c
    ToggleOff  = Color3.fromRGB(24, 17, 38),  -- #181126
    ToggleBdr  = Color3.fromRGB(72, 46, 118), -- #482e76
    Track      = Color3.fromRGB(26, 19, 40),  -- #1a1328
    Error      = Color3.fromRGB(225, 65, 145),-- #e14191
    Success    = Color3.fromRGB(185, 120, 255),-- #b978ff
    PurpleGlow = Color3.fromRGB(156, 88, 255),-- #9c58ff
}

local ColorPalette = {
    Color3.fromRGB(156, 88, 255),  -- #9C58FF
    Color3.fromRGB(190, 130, 255), -- #BE82FF
    Color3.fromRGB(115, 45, 220),  -- #732DDC
    Color3.fromRGB(206, 174, 255), -- #CEAEFF
    Color3.fromRGB(90, 200, 250),  -- #5AC8FA
    Color3.fromRGB(232, 232, 232), -- #E8E8E8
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

local function applyObsidianGradient(parent, topColor, bottomColor, rot)
    local grad = Instance.new("UIGradient")
    grad.Rotation = rot or 90
    grad.Color = ColorSequence.new({
        ColorSequenceKeypoint.new(0, topColor or Color3.fromRGB(16, 10, 28)),
        ColorSequenceKeypoint.new(1, bottomColor or Theme.Bg),
    })
    grad.Parent = parent
    return grad
end

local function applyAccentGradient(parent, rot)
    local grad = Instance.new("UIGradient")
    grad.Rotation = rot or 0
    grad.Color = ColorSequence.new({
        ColorSequenceKeypoint.new(0, Color3.fromRGB(122, 48, 236)),
        ColorSequenceKeypoint.new(1, Color3.fromRGB(196, 142, 255)),
    })
    grad.Parent = parent
    return grad
end

local function addShimmerBorder(parent, thickness)
    local stroke = addStroke(parent, Color3.new(1, 1, 1), thickness or 1.2)
    local grad = Instance.new("UIGradient")
    grad.Rotation = 35
    grad.Color = ColorSequence.new({
        ColorSequenceKeypoint.new(0.00, Color3.fromRGB(64, 38, 112)),
        ColorSequenceKeypoint.new(0.35, Color3.fromRGB(124, 68, 214)),
        ColorSequenceKeypoint.new(0.50, Color3.fromRGB(218, 178, 255)),
        ColorSequenceKeypoint.new(0.65, Color3.fromRGB(124, 68, 214)),
        ColorSequenceKeypoint.new(1.00, Color3.fromRGB(64, 38, 112)),
    })
    grad.Parent = stroke
    return { Stroke = stroke, Grad = grad }
end

local function addTopHairline(parent, zIndex)
    local line = Instance.new("Frame")
    line.Position = UDim2.fromOffset(0, 0)
    line.Size = UDim2.new(1, 0, 0, 1)
    line.BackgroundColor3 = Color3.fromRGB(204, 158, 255)
    line.BorderSizePixel = 0
    line.ZIndex = zIndex or 15
    line.Parent = parent

    local grad = Instance.new("UIGradient")
    grad.Transparency = NumberSequence.new({
        NumberSequenceKeypoint.new(0.00, 1),
        NumberSequenceKeypoint.new(0.25, 0.25),
        NumberSequenceKeypoint.new(0.50, 0),
        NumberSequenceKeypoint.new(0.75, 0.25),
        NumberSequenceKeypoint.new(1.00, 1),
    })
    grad.Parent = line
    return line
end

local function styleRowCard(parent, order, heightPx, baseAlpha)
    local card = Instance.new("Frame")
    card.Size = UDim2.new(1, 0, 0, heightPx)
    card.BackgroundColor3 = Theme.BgElevated
    card.BackgroundTransparency = baseAlpha or 0.50
    card.BorderSizePixel = 0
    card.LayoutOrder = order
    card.Parent = parent
    addCorner(card, 6)
    local stroke = addStroke(card, Theme.Divider, 1)

    local pad = Instance.new("UIPadding")
    pad.PaddingLeft = UDim.new(0, 10)
    pad.PaddingRight = UDim.new(0, 10)
    pad.Parent = card

    local restAlpha = baseAlpha or 0.50
    local hoverAlpha = math.max(0.14, restAlpha - 0.28)
    card.MouseEnter:Connect(function()
        TweenService:Create(card, TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
            BackgroundTransparency = hoverAlpha,
        }):Play()
        TweenService:Create(stroke, TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
            Color = Theme.Border,
        }):Play()
    end)
    card.MouseLeave:Connect(function()
        TweenService:Create(card, TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
            BackgroundTransparency = restAlpha,
        }):Play()
        TweenService:Create(stroke, TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
            Color = Theme.Divider,
        }):Play()
    end)

    return card, stroke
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

local function addScanlineOverlay(parent, heightPx, zIndex)
    local overlay = Instance.new("Frame")
    overlay.Size = UDim2.fromScale(1, 1)
    overlay.BackgroundTransparency = 1
    overlay.ZIndex = zIndex or 20
    overlay.Parent = parent

    for sy = 0, heightPx, 3 do
        local line = Instance.new("Frame")
        line.Position = UDim2.fromOffset(0, sy)
        line.Size = UDim2.new(1, 0, 0, 1)
        line.BackgroundColor3 = Theme.PurpleGlow
        line.BackgroundTransparency = 0.96
        line.BorderSizePixel = 0
        line.Parent = overlay
    end

    return overlay
end

local PORTRAIT_B64 = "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"
local PORTRAIT_GRID_SIZE = 52
local PORTRAIT_PALETTE = {
    Color3.fromRGB(5, 4, 5),
    Color3.fromRGB(19, 48, 146),
    Color3.fromRGB(32, 82, 204),
    Color3.fromRGB(177, 145, 66),
    Color3.fromRGB(107, 86, 70),
    Color3.fromRGB(201, 177, 132),
    Color3.fromRGB(150, 107, 87),
    Color3.fromRGB(210, 189, 176),
    Color3.fromRGB(169, 79, 89),
    Color3.fromRGB(93, 63, 47),
    Color3.fromRGB(185, 161, 151),
    Color3.fromRGB(162, 131, 110),
    Color3.fromRGB(183, 136, 112),
    Color3.fromRGB(164, 115, 82),
    Color3.fromRGB(21, 38, 100),
    Color3.fromRGB(190, 143, 117),
    Color3.fromRGB(178, 131, 109),
    Color3.fromRGB(132, 94, 74),
    Color3.fromRGB(17, 42, 129),
    Color3.fromRGB(164, 118, 97),
    Color3.fromRGB(171, 143, 133),
    Color3.fromRGB(131, 113, 117),
    Color3.fromRGB(58, 42, 41),
    Color3.fromRGB(175, 129, 107)
}
local PORTRAIT_RUNS = {
    {19,0,0,3},{2,3,0,2},{19,5,0,2},{7,7,0,1},{14,8,0,1},{5,9,0,1},{10,10,0,1},{5,11,0,1},{18,12,0,1},{5,13,0,2},{18,15,0,1},{20,16,0,1},{24,17,0,1},{7,18,0,1},{1,19,0,12},{23,31,0,1},{10,32,0,1},{18,33,0,1},{20,34,0,1},{14,35,0,1},{20,36,0,1},{7,37,0,1},{10,38,0,1},{1,39,0,8},{15,47,0,1},{2,48,0,4},
    {19,0,1,1},{15,1,1,3},{19,4,1,1},{15,5,1,2},{7,7,1,1},{14,8,1,1},{5,9,1,1},{18,10,1,1},{14,11,1,4},{7,15,1,1},{14,16,1,1},{18,17,1,1},{23,18,1,1},{1,19,1,9},{23,28,1,1},{5,29,1,1},{7,30,1,2},{18,32,1,1},{20,33,1,3},{14,36,1,1},{7,37,1,2},{5,39,1,1},{23,40,1,1},{1,41,1,7},{15,48,1,4},
    {15,0,2,3},{19,3,2,1},{15,4,2,2},{5,6,2,1},{7,7,2,2},{18,9,2,1},{14,10,2,1},{18,11,2,4},{7,15,2,1},{14,16,2,1},{23,17,2,1},{1,18,2,6},{23,24,2,2},{18,26,2,1},{7,27,2,1},{16,28,2,1},{13,29,2,1},{7,30,2,1},{18,31,2,1},{20,32,2,1},{14,33,2,3},{7,36,2,1},{24,37,2,1},{13,38,2,1},{16,39,2,2},{24,41,2,1},{10,42,2,1},{1,43,2,7},{19,50,2,2},
    {19,0,3,4},{7,4,3,1},{14,5,3,3},{18,8,3,1},{7,9,3,1},{18,10,3,1},{10,11,3,3},{5,14,3,1},{18,15,3,1},{14,16,3,2},{10,18,3,1},{1,19,3,2},{23,21,3,1},{18,22,3,1},{20,23,3,1},{24,24,3,1},{13,25,3,1},{24,26,3,2},{20,28,3,1},{7,29,3,2},{20,31,3,4},{24,35,3,1},{17,36,3,2},{24,38,3,1},{17,39,3,2},{13,41,3,1},{16,42,3,1},{20,43,3,1},{23,44,3,1},{1,45,3,5},{15,50,3,1},{2,51,3,1},
    {19,0,4,3},{20,3,4,1},{14,4,4,3},{7,7,4,1},{5,8,4,2},{10,10,4,4},{5,14,4,1},{18,15,4,1},{5,16,4,1},{18,17,4,1},{14,18,4,1},{18,19,4,1},{10,20,4,1},{20,21,4,1},{13,22,4,1},{20,23,4,2},{14,25,4,1},{20,26,4,1},{14,27,4,2},{20,29,4,1},{24,30,4,3},{17,33,4,3},{24,36,4,5},{17,41,4,2},{16,43,4,1},{13,44,4,1},{10,45,4,1},{1,46,4,5},{2,51,4,1},
    {19,0,5,2},{18,2,5,1},{14,3,5,2},{7,5,5,2},{18,7,5,1},{10,8,5,2},{5,10,5,1},{10,11,5,8},{18,19,5,1},{14,20,5,1},{7,21,5,1},{14,22,5,1},{20,23,5,1},{14,24,5,1},{20,25,5,1},{14,26,5,2},{20,28,5,1},{24,29,5,12},{17,41,5,3},{13,44,5,1},{16,45,5,1},{10,46,5,1},{1,47,5,4},{15,51,5,1},
    {19,0,6,1},{15,1,6,1},{18,2,6,1},{14,3,6,1},{7,4,6,1},{10,5,6,1},{18,6,6,1},{14,7,6,1},{18,8,6,1},{5,9,6,3},{10,12,6,3},{23,15,6,1},{19,16,6,1},{2,17,6,2},{19,19,6,1},{5,20,6,1},{18,21,6,1},{20,22,6,1},{14,23,6,2},{18,25,6,1},{5,26,6,1},{7,27,6,1},{17,28,6,1},{24,29,6,12},{17,41,6,1},{24,42,6,1},{20,43,6,1},{17,44,6,1},{13,45,6,1},{16,46,6,1},{23,47,6,1},{1,48,6,3},{15,51,6,1},
    {19,0,7,1},{15,1,7,1},{14,2,7,1},{18,3,7,1},{10,4,7,2},{15,6,7,1},{7,7,7,1},{20,8,7,1},{5,9,7,1},{2,10,7,1},{19,11,7,1},{5,12,7,1},{10,13,7,1},{15,14,7,1},{2,15,7,6},{18,21,7,1},{20,22,7,1},{14,23,7,1},{20,24,7,1},{14,25,7,2},{24,27,7,13},{17,40,7,1},{13,41,7,1},{18,42,7,1},{7,43,7,1},{13,44,7,1},{24,45,7,1},{16,46,7,1},{10,47,7,1},{1,48,7,4},
    {19,0,8,1},{5,1,8,1},{18,2,8,1},{10,3,8,2},{15,5,8,1},{19,6,8,4},{2,10,8,3},{19,13,8,1},{2,14,8,7},{20,21,8,1},{14,22,8,1},{18,23,8,1},{20,24,8,1},{13,25,8,1},{17,26,8,2},{24,28,8,2},{17,30,8,3},{24,33,8,7},{17,40,8,1},{13,41,8,1},{18,42,8,1},{7,43,8,1},{17,44,8,1},{24,45,8,1},{16,46,8,1},{23,47,8,1},{1,48,8,4},
    {5,0,9,1},{14,1,9,1},{5,2,9,1},{10,3,9,1},{23,4,9,1},{19,5,9,8},{15,13,9,1},{19,14,9,1},{2,15,9,1},{19,16,9,5},{7,21,9,1},{14,22,9,1},{18,23,9,1},{20,24,9,1},{17,25,9,1},{24,26,9,1},{17,27,9,2},{24,29,9,2},{17,31,9,2},{24,33,9,8},{13,41,9,1},{18,42,9,1},{20,43,9,1},{17,44,9,1},{24,45,9,1},{16,46,9,1},{23,47,9,1},{1,48,9,4},
    {7,0,10,1},{18,1,10,1},{10,2,10,2},{15,4,10,18},{5,22,10,1},{7,23,10,1},{14,24,10,1},{17,25,10,1},{24,26,10,2},{17,28,10,1},{24,29,10,1},{7,30,10,1},{24,31,10,1},{17,32,10,1},{24,33,10,7},{17,40,10,1},{13,41,10,1},{5,42,10,1},{20,43,10,1},{17,44,10,1},{24,45,10,1},{13,46,10,1},{23,47,10,1},{1,48,10,4},
    {14,0,11,1},{10,1,11,3},{19,4,11,3},{15,7,11,2},{19,9,11,2},{2,11,11,9},{19,20,11,1},{2,21,11,1},{10,22,11,1},{7,23,11,1},{20,24,11,1},{24,25,11,1},{20,26,11,2},{24,28,11,1},{17,29,11,1},{7,30,11,2},{24,32,11,1},{17,33,11,2},{24,35,11,6},{17,41,11,1},{5,42,11,1},{20,43,11,1},{17,44,11,3},{1,47,11,5},
    {14,0,12,1},{5,1,12,1},{10,2,12,2},{2,4,12,3},{19,7,12,1},{15,8,12,1},{2,9,12,13},{10,22,12,1},{18,23,12,1},{14,24,12,1},{24,25,12,1},{20,26,12,2},{7,28,12,1},{17,29,12,1},{13,30,12,1},{17,31,12,1},{24,32,12,1},{17,33,12,2},{24,35,12,6},{13,41,12,1},{18,42,12,1},{20,43,12,1},{17,44,12,2},{20,46,12,1},{1,47,12,5},
    {7,0,13,1},{10,1,13,2},{15,3,13,1},{2,4,13,3},{19,7,13,1},{15,8,13,1},{2,9,13,13},{10,22,13,1},{18,23,13,1},{14,24,13,1},{20,25,13,1},{7,26,13,3},{20,29,13,1},{18,30,13,1},{17,31,13,1},{16,32,13,1},{13,33,13,1},{17,34,13,2},{24,36,13,5},{17,41,13,1},{7,42,13,1},{20,43,13,1},{17,44,13,1},{13,45,13,1},{7,46,13,1},{1,47,13,5},
    {14,0,14,1},{10,1,14,2},{15,3,14,1},{2,4,14,3},{19,7,14,1},{15,8,14,1},{2,9,14,2},{19,11,14,2},{2,13,14,9},{10,22,14,1},{7,23,14,1},{14,24,14,1},{20,25,14,1},{7,26,14,1},{20,27,14,1},{7,28,14,1},{20,29,14,1},{23,30,14,2},{10,32,14,1},{18,33,14,1},{24,34,14,1},{13,35,14,5},{17,40,14,2},{20,42,14,2},{17,44,14,2},{23,46,14,1},{1,47,14,5},
    {14,0,15,1},{10,1,15,2},{15,3,15,1},{2,4,15,3},{19,7,15,2},{2,9,15,13},{10,22,15,1},{7,23,15,3},{20,26,15,1},{17,27,15,1},{24,28,15,1},{5,29,15,1},{23,30,15,4},{10,34,15,1},{5,35,15,1},{18,36,15,2},{7,38,15,2},{24,40,15,1},{13,41,15,1},{17,42,15,1},{24,43,15,1},{17,44,15,2},{23,46,15,1},{1,47,15,5},
    {14,0,16,1},{18,1,16,1},{10,2,16,1},{15,3,16,1},{2,4,16,3},{19,7,16,2},{2,9,16,12},{15,21,16,1},{5,22,16,1},{14,23,16,2},{7,25,16,2},{16,27,16,1},{5,28,16,1},{23,29,16,2},{5,31,16,1},{7,32,16,1},{24,33,16,1},{17,34,16,1},{20,35,16,1},{7,36,16,3},{5,39,16,1},{23,40,16,1},{5,41,16,1},{24,42,16,1},{17,43,16,1},{24,44,16,1},{13,45,16,1},{24,46,16,1},{1,47,16,5},
    {18,0,17,2},{10,2,17,2},{2,4,17,3},{19,7,17,2},{2,9,17,2},{19,11,17,2},{2,13,17,8},{10,21,17,1},{7,22,17,1},{18,23,17,1},{20,24,17,1},{17,25,17,1},{20,26,17,1},{13,27,17,1},{10,28,17,1},{5,29,17,1},{20,30,17,1},{17,31,17,1},{20,32,17,2},{24,34,17,2},{17,36,17,1},{13,37,17,1},{17,38,17,1},{13,39,17,1},{7,40,17,1},{10,41,17,1},{20,42,17,1},{17,43,17,1},{24,44,17,2},{16,46,17,1},{10,47,17,1},{1,48,17,4},
    {10,0,18,1},{7,1,18,1},{10,2,18,2},{19,4,18,2},{2,6,18,1},{19,7,18,1},{5,8,18,1},{19,9,18,1},{2,10,18,2},{19,12,18,1},{2,13,18,7},{10,20,18,1},{18,21,18,1},{7,22,18,2},{24,24,18,2},{18,26,18,1},{7,27,18,2},{16,29,18,1},{17,30,18,1},{20,31,18,2},{12,33,18,1},{11,34,18,1},{21,35,18,1},{7,36,18,1},{12,37,18,1},{21,38,18,1},{13,39,18,2},{20,41,18,1},{18,42,18,1},{17,43,18,1},{24,44,18,2},{16,46,18,1},{18,47,18,1},{1,48,18,4},
    {10,0,19,1},{14,1,19,1},{20,2,19,1},{5,3,19,1},{10,4,19,1},{19,5,19,1},{2,6,19,1},{5,7,19,1},{14,8,19,1},{18,9,19,1},{15,10,19,1},{19,11,19,2},{2,13,19,6},{5,19,19,1},{10,20,19,1},{18,21,19,2},{20,23,19,2},{18,25,19,3},{7,28,19,1},{20,29,19,1},{17,30,19,1},{7,31,19,1},{18,32,19,1},{20,33,19,1},{24,34,19,1},{12,35,19,1},{22,36,19,1},{21,37,19,1},{11,38,19,2},{21,40,19,1},{7,41,19,2},{24,43,19,3},{16,46,19,1},{18,47,19,1},{1,48,19,4},
    {15,0,20,1},{14,1,20,3},{10,4,20,2},{15,6,20,1},{5,7,20,1},{18,8,20,1},{14,9,20,1},{7,10,20,1},{18,11,20,1},{5,12,20,1},{19,13,20,4},{15,17,20,1},{10,18,20,1},{18,19,20,3},{7,22,20,1},{18,23,20,1},{7,24,20,1},{20,25,20,4},{18,29,20,1},{7,30,20,1},{20,31,20,1},{7,32,20,2},{24,34,20,1},{17,35,20,1},{24,36,20,1},{20,37,20,3},{24,40,20,1},{17,41,20,2},{24,43,20,3},{16,46,20,1},{18,47,20,1},{1,48,20,4},
    {15,0,21,1},{14,1,21,3},{7,4,21,1},{10,5,21,1},{18,6,21,1},{5,7,21,1},{10,8,21,1},{14,9,21,5},{7,14,21,1},{18,15,21,1},{5,16,21,2},{18,18,21,1},{5,19,21,2},{7,21,21,1},{18,22,21,1},{20,23,21,1},{24,24,21,2},{20,26,21,3},{24,29,21,1},{7,30,21,1},{20,31,21,1},{7,32,21,3},{20,35,21,2},{17,37,21,7},{24,44,21,2},{16,46,21,1},{5,47,21,1},{1,48,21,4},
    {15,0,22,1},{5,1,22,1},{14,2,22,1},{7,3,22,1},{14,4,22,1},{18,5,22,1},{5,6,22,1},{10,7,22,2},{7,9,22,1},{14,10,22,3},{7,13,22,1},{14,14,22,2},{18,16,22,3},{10,19,22,1},{18,20,22,1},{24,21,22,1},{17,22,22,3},{24,25,22,1},{20,26,22,1},{14,27,22,1},{24,28,22,1},{17,29,22,2},{13,31,22,1},{20,32,22,4},{18,36,22,1},{20,37,22,1},{18,38,22,1},{7,39,22,2},{20,41,22,2},{24,43,22,1},{17,44,22,2},{16,46,22,1},{5,47,22,1},{1,48,22,4},
    {2,0,23,1},{19,1,23,1},{18,2,23,1},{4,3,23,1},{14,4,23,1},{10,5,23,4},{18,9,23,1},{14,10,23,2},{18,12,23,1},{5,13,23,3},{10,16,23,2},{5,18,23,1},{7,19,23,1},{24,20,23,1},{17,21,23,2},{24,23,23,1},{17,24,23,1},{20,25,23,2},{7,27,23,1},{24,28,23,4},{17,32,23,4},{24,36,23,2},{20,38,23,2},{24,40,23,1},{20,41,23,1},{7,42,23,1},{18,43,23,1},{7,44,23,1},{20,45,23,1},{16,46,23,1},{10,47,23,1},{1,48,23,2},{5,50,23,1},{20,51,23,1},
    {2,0,24,2},{15,2,24,1},{5,3,24,2},{18,5,24,1},{10,6,24,2},{23,8,24,1},{10,9,24,1},{20,10,24,1},{14,11,24,1},{20,12,24,2},{17,14,24,2},{24,16,24,1},{20,17,24,1},{24,18,24,1},{13,19,24,1},{17,20,24,1},{24,21,24,3},{17,24,24,1},{24,25,24,1},{20,26,24,2},{17,28,24,1},{24,29,24,7},{17,36,24,1},{24,37,24,1},{17,38,24,1},{24,39,24,1},{17,40,24,3},{20,43,24,1},{24,44,24,1},{18,45,24,1},{20,46,24,1},{10,47,24,1},{1,48,24,1},{18,49,24,1},{16,50,24,2},
    {2,0,25,2},{15,2,25,1},{19,3,25,2},{15,5,25,1},{7,6,25,1},{10,7,25,1},{23,8,25,2},{24,10,25,3},{20,13,25,2},{24,15,25,1},{13,16,25,2},{17,18,25,1},{24,19,25,4},{17,23,25,1},{13,24,25,1},{7,25,25,1},{18,26,25,1},{7,27,25,1},{17,28,25,2},{24,30,25,13},{17,43,25,2},{24,45,25,1},{20,46,25,1},{23,47,25,2},{16,49,25,1},{17,50,25,1},{21,51,25,1},
    {2,0,26,2},{15,2,26,2},{2,4,26,1},{19,5,26,1},{22,6,26,1},{10,7,26,1},{23,8,26,2},{24,10,26,1},{20,11,26,2},{13,13,26,1},{20,14,26,1},{18,15,26,1},{20,16,26,1},{24,17,26,1},{17,18,26,1},{24,19,26,3},{17,22,26,1},{24,23,26,1},{18,24,26,1},{23,25,26,3},{10,28,26,1},{24,29,26,1},{17,30,26,1},{24,31,26,14},{17,45,26,1},{24,46,26,1},{23,47,26,1},{24,48,26,1},{20,49,26,1},{22,50,26,2},
    {2,0,27,2},{15,2,27,1},{19,3,27,1},{2,4,27,1},{19,5,27,1},{22,6,27,1},{10,7,27,1},{23,8,27,2},{20,10,27,1},{13,11,27,1},{7,12,27,1},{20,13,27,1},{13,14,27,1},{24,15,27,1},{20,16,27,2},{17,18,27,1},{24,19,27,3},{17,22,27,1},{24,23,27,1},{7,24,27,1},{10,25,27,1},{23,26,27,1},{10,27,27,1},{5,28,27,1},{7,29,27,1},{17,30,27,1},{24,31,27,2},{17,33,27,2},{24,35,27,9},{17,44,27,1},{13,45,27,1},{7,46,27,1},{18,47,27,1},{20,48,27,1},{22,49,27,3},
    {2,0,28,2},{15,2,28,1},{19,3,28,1},{2,4,28,1},{19,5,28,1},{22,6,28,1},{10,7,28,1},{23,8,28,1},{5,9,28,1},{7,10,28,1},{13,11,28,1},{20,12,28,1},{18,13,28,1},{24,14,28,1},{13,15,28,1},{17,16,28,6},{24,22,28,2},{13,24,28,1},{24,25,28,1},{7,26,28,1},{24,27,28,1},{13,28,28,1},{24,29,28,4},{17,33,28,9},{20,42,28,2},{24,44,28,1},{13,45,28,1},{7,46,28,1},{18,47,28,1},{5,48,28,1},{22,49,28,2},{21,51,28,1},
    {2,0,29,2},{15,2,29,1},{19,3,29,1},{2,4,29,1},{19,5,29,1},{5,6,29,2},{23,8,29,1},{7,9,29,2},{24,11,29,1},{13,12,29,1},{18,13,29,1},{9,14,29,1},{14,15,29,1},{24,16,29,1},{20,17,29,5},{12,22,29,1},{24,23,29,2},{17,25,29,1},{12,26,29,1},{17,27,29,2},{13,29,29,1},{12,30,29,2},{24,32,29,3},{20,35,29,3},{24,38,29,1},{17,39,29,1},{24,40,29,1},{13,41,29,2},{20,43,29,1},{5,44,29,2},{10,46,29,1},{23,47,29,1},{10,48,29,1},{22,49,29,1},{21,50,29,2},
    {19,0,30,1},{5,1,30,1},{15,2,30,2},{2,4,30,1},{19,5,30,2},{7,7,30,1},{23,8,30,2},{7,10,30,1},{20,11,30,1},{13,12,30,1},{20,13,30,1},{9,14,30,1},{16,15,30,1},{8,16,30,1},{11,17,30,1},{21,18,30,1},{11,19,30,4},{8,23,30,3},{11,26,30,1},{8,27,30,3},{11,30,30,1},{8,31,30,3},{11,34,30,4},{17,38,30,1},{20,39,30,1},{13,40,30,1},{20,41,30,1},{5,42,30,1},{10,43,30,3},{23,46,30,1},{5,47,30,2},{22,49,30,1},{11,50,30,2},
    {19,0,31,2},{21,2,31,2},{22,4,31,2},{5,6,31,1},{7,7,31,1},{20,8,31,1},{10,9,31,1},{7,10,31,1},{20,11,31,1},{24,12,31,2},{12,14,31,1},{8,15,31,3},{11,18,31,1},{8,19,31,3},{11,22,31,1},{8,23,31,3},{11,26,31,1},{8,27,31,3},{11,30,31,1},{8,31,31,3},{11,34,31,1},{8,35,31,4},{21,39,31,1},{18,40,31,1},{23,41,31,2},{10,43,31,3},{5,46,31,1},{22,47,31,2},{21,49,31,1},{11,50,31,2},
    {19,0,32,2},{15,2,32,1},{12,3,32,1},{6,4,32,3},{12,7,32,1},{14,8,32,2},{20,10,32,3},{13,13,32,1},{7,14,32,1},{11,15,32,1},{8,16,32,2},{11,18,32,1},{8,19,32,3},{11,22,32,1},{8,23,32,3},{11,26,32,1},{8,27,32,3},{11,30,32,1},{8,31,32,3},{11,34,32,1},{8,35,32,3},{18,38,32,1},{23,39,32,1},{10,40,32,6},{22,46,32,3},{11,49,32,3},
    {21,0,33,2},{12,2,33,2},{16,4,33,1},{6,5,33,2},{16,7,33,1},{4,8,33,1},{7,9,33,1},{20,10,33,2},{7,12,33,1},{13,13,33,1},{20,14,33,1},{21,15,33,1},{8,16,33,2},{11,18,33,1},{8,19,33,2},{11,21,33,1},{21,22,33,1},{11,23,33,1},{21,24,33,1},{17,25,33,1},{20,26,33,1},{17,27,33,2},{21,29,33,1},{12,30,33,1},{21,31,33,1},{11,32,33,1},{21,33,33,1},{11,34,33,1},{8,35,33,1},{21,36,33,1},{10,37,33,1},{23,38,33,1},{10,39,33,7},{22,46,33,3},{21,49,33,1},{11,50,33,1},{21,51,33,1},
    {6,0,34,7},{18,7,34,1},{4,8,34,1},{10,9,34,1},{18,10,34,1},{24,11,34,1},{7,12,34,1},{13,13,34,1},{20,14,34,1},{7,15,34,1},{11,16,34,2},{22,18,34,1},{24,19,34,1},{9,20,34,15},{5,35,34,1},{23,36,34,1},{10,37,34,9},{22,46,34,4},{21,50,34,1},{11,51,34,1},
    {6,0,35,6},{12,6,35,1},{1,7,35,3},{18,10,35,1},{13,11,35,1},{20,12,35,1},{17,13,35,1},{24,14,35,1},{7,15,35,1},{18,16,35,1},{1,17,35,1},{10,18,35,1},{9,19,35,15},{10,34,35,1},{23,35,35,2},{10,37,35,6},{23,43,35,4},{22,47,35,4},{21,51,35,1},
    {6,0,36,6},{23,6,36,1},{1,7,36,2},{23,9,36,1},{18,10,36,1},{13,11,36,1},{17,12,36,1},{24,13,36,1},{17,14,36,1},{20,15,36,1},{7,16,36,1},{18,17,36,1},{12,18,36,1},{8,19,36,2},{11,21,36,2},{8,23,36,2},{11,25,36,2},{8,27,36,2},{11,29,36,1},{21,30,36,1},{11,31,36,2},{12,33,36,1},{7,34,36,1},{18,35,36,1},{5,36,36,1},{10,37,36,1},{23,38,36,3},{1,41,36,6},{23,47,36,1},{5,48,36,1},{22,49,36,3},
    {6,0,37,1},{16,1,37,2},{6,3,37,2},{18,5,37,1},{23,6,37,1},{12,7,37,1},{1,8,37,1},{23,9,37,1},{5,10,37,1},{16,11,37,1},{24,12,37,3},{17,15,37,1},{20,16,37,2},{12,18,37,1},{11,19,37,1},{8,20,37,2},{11,22,37,1},{8,23,37,2},{11,25,37,2},{8,27,37,2},{11,29,37,2},{8,31,37,2},{11,33,37,1},{8,34,37,2},{11,36,37,1},{21,37,37,1},{7,38,37,3},{20,41,37,3},{24,44,37,1},{10,45,37,1},{23,46,37,1},{1,47,37,1},{23,48,37,1},{5,49,37,1},{22,50,37,2},
    {6,0,38,2},{16,2,38,1},{6,3,38,2},{18,5,38,1},{6,6,38,1},{7,7,38,1},{1,8,38,1},{23,9,38,2},{20,11,38,1},{13,12,38,1},{24,13,38,3},{17,16,38,1},{20,17,38,3},{12,20,38,2},{21,22,38,1},{8,23,38,2},{11,25,38,1},{8,26,38,3},{11,29,38,2},{8,31,38,2},{11,33,38,2},{21,35,38,1},{12,36,38,1},{20,37,38,1},{24,38,38,1},{13,39,38,5},{17,44,38,1},{10,45,38,1},{23,46,38,2},{1,48,38,1},{23,49,38,1},{5,50,38,2},
    {6,0,39,3},{12,3,39,1},{7,4,39,1},{12,5,39,1},{6,6,39,1},{23,7,39,1},{1,8,39,1},{23,9,39,2},{10,11,39,1},{13,12,39,1},{24,13,39,3},{17,16,39,1},{13,17,39,1},{20,18,39,1},{7,19,39,1},{20,20,39,3},{12,23,39,1},{21,24,39,1},{12,25,39,1},{21,26,39,1},{11,27,39,2},{21,29,39,3},{12,32,39,2},{24,34,39,1},{20,35,39,1},{18,36,39,2},{24,38,39,1},{17,39,39,1},{24,40,39,3},{13,43,39,1},{20,44,39,1},{23,45,39,3},{1,48,39,3},{23,51,39,1},
    {6,0,40,1},{16,1,40,1},{12,2,40,2},{5,4,40,3},{1,7,40,1},{23,8,40,1},{5,9,40,1},{23,10,40,2},{18,12,40,1},{13,13,40,1},{24,14,40,3},{17,17,40,2},{24,19,40,1},{20,20,40,12},{7,32,40,2},{5,34,40,1},{10,35,40,1},{5,36,40,1},{17,37,40,2},{24,39,40,3},{17,42,40,1},{16,43,40,1},{5,44,40,1},{23,45,40,3},{1,48,40,4},
    {18,0,41,1},{5,1,41,4},{18,5,41,1},{10,6,41,1},{1,7,41,1},{23,8,41,1},{16,9,41,1},{10,10,41,1},{23,11,41,2},{20,13,41,1},{13,14,41,1},{24,15,41,4},{17,19,41,1},{13,20,41,1},{17,21,41,1},{20,22,41,6},{7,28,41,1},{18,29,41,2},{5,31,41,4},{20,35,41,1},{13,36,41,1},{17,37,41,1},{24,38,41,3},{17,41,41,1},{13,42,41,1},{5,43,41,1},{23,44,41,4},{1,48,41,4},
    {5,0,42,5},{18,5,42,1},{23,6,42,1},{1,7,42,1},{10,8,42,1},{16,9,42,1},{24,10,42,1},{10,11,42,1},{23,12,42,1},{10,13,42,1},{17,14,42,2},{24,16,42,4},{17,20,42,12},{13,32,42,4},{24,36,42,4},{13,40,42,1},{17,41,42,1},{5,42,42,1},{23,43,42,5},{1,48,42,4},
    {5,0,43,6},{23,6,43,1},{10,7,43,1},{5,8,43,1},{13,9,43,2},{24,11,43,1},{10,12,43,1},{23,13,43,1},{5,14,43,1},{13,15,43,1},{24,16,43,7},{17,23,43,5},{24,28,43,11},{13,39,43,1},{24,40,43,1},{10,41,43,1},{23,42,43,6},{1,48,43,4},
    {5,0,44,7},{10,7,44,1},{18,8,44,1},{13,9,44,1},{24,10,44,1},{13,11,44,1},{20,12,44,1},{10,13,44,1},{23,14,44,1},{7,15,44,1},{13,16,44,1},{24,17,44,9},{17,26,44,1},{24,27,44,11},{13,38,44,1},{7,39,44,1},{23,40,44,7},{18,47,44,1},{23,48,44,1},{1,49,44,1},{23,50,44,1},{1,51,44,1},
    {5,0,45,7},{10,7,45,1},{7,8,45,1},{13,9,45,1},{24,10,45,2},{13,12,45,1},{20,13,45,1},{10,14,45,1},{23,15,45,1},{20,16,45,1},{13,17,45,1},{24,18,45,7},{17,25,45,2},{24,27,45,9},{17,36,45,1},{13,37,45,1},{18,38,45,1},{23,39,45,7},{10,46,45,1},{16,47,45,1},{23,48,45,1},{1,49,45,1},{23,50,45,2},
    {5,0,46,7},{10,7,46,1},{20,8,46,1},{17,9,46,1},{24,10,46,3},{13,13,46,1},{24,14,46,1},{10,15,46,1},{23,16,46,1},{24,17,46,1},{13,18,46,1},{24,19,46,1},{17,20,46,8},{24,28,46,7},{13,35,46,2},{5,37,46,1},{23,38,46,4},{18,42,46,1},{5,43,46,1},{23,44,46,1},{10,45,46,1},{24,46,46,1},{16,47,46,1},{10,48,46,1},{1,49,46,1},{23,50,46,1},{18,51,46,1},
    {5,0,47,8},{24,8,47,4},{17,12,47,1},{20,13,47,1},{17,14,47,1},{24,15,47,1},{10,16,47,2},{24,18,47,1},{16,19,47,1},{13,20,47,1},{17,21,47,10},{24,31,47,3},{13,34,47,1},{24,35,47,1},{10,36,47,1},{23,37,47,3},{5,40,47,1},{20,41,47,1},{17,42,47,1},{23,43,47,2},{20,45,47,1},{13,46,47,1},{16,47,47,1},{18,48,47,1},{1,49,47,2},{5,51,47,1},
    {5,0,48,7},{18,7,48,1},{17,8,48,1},{24,9,48,3},{17,12,48,1},{7,13,48,1},{20,14,48,1},{13,15,48,1},{17,16,48,1},{5,17,48,1},{23,18,48,1},{18,19,48,1},{20,20,48,1},{17,21,48,1},{13,22,48,2},{16,24,48,2},{13,26,48,7},{16,33,48,1},{7,34,48,1},{23,35,48,3},{10,38,48,1},{18,39,48,1},{13,40,48,1},{16,41,48,1},{18,42,48,1},{23,43,48,1},{7,44,48,1},{13,45,48,1},{24,46,48,1},{13,47,48,1},{7,48,48,1},{1,49,48,2},{10,51,48,1},
    {5,0,49,7},{18,7,49,1},{17,8,49,1},{24,9,49,3},{17,12,49,1},{20,13,49,2},{17,15,49,2},{13,17,49,1},{18,18,49,1},{23,19,49,2},{10,21,49,2},{5,23,49,2},{18,25,49,8},{5,33,49,1},{23,34,49,3},{5,37,49,1},{24,38,49,1},{13,39,49,1},{17,40,49,2},{10,42,49,1},{7,43,49,1},{13,44,49,1},{24,45,49,2},{17,47,49,1},{24,48,49,1},{1,49,49,1},{23,50,49,2},
    {5,0,50,7},{7,7,50,1},{13,8,50,1},{17,9,50,2},{13,11,50,2},{24,13,50,1},{20,14,50,1},{13,15,50,1},{17,16,50,1},{13,17,50,1},{16,18,50,1},{20,19,50,1},{10,20,50,1},{23,21,50,14},{10,35,50,1},{20,36,50,1},{16,37,50,1},{13,38,50,1},{17,39,50,1},{13,40,50,1},{20,41,50,1},{7,42,50,1},{16,43,50,1},{17,44,50,2},{13,46,50,2},{16,48,50,1},{23,49,50,1},{10,50,50,1},{5,51,50,1},
    {5,0,51,7},{20,7,51,1},{17,8,51,1},{24,9,51,5},{7,14,51,1},{24,15,51,4},{13,19,51,1},{24,20,51,1},{5,21,51,1},{23,22,51,12},{18,34,51,1},{17,35,51,1},{13,36,51,1},{24,37,51,3},{17,40,51,1},{7,41,51,1},{24,42,51,6},{16,48,51,1},{10,49,51,1},{23,50,51,1},{5,51,51,1}
}

local function decodeBase64(data)
    if type(crypt) == "table" then
        if type(crypt.base64decode) == "function" then
            local ok, res = pcall(crypt.base64decode, data)
            if ok and type(res) == "string" and #res > 100 then return res end
        elseif type(crypt.base64) == "table" and type(crypt.base64.decode) == "function" then
            local ok, res = pcall(crypt.base64.decode, data)
            if ok and type(res) == "string" and #res > 100 then return res end
        end
    end
    if type(base64_decode) == "function" then
        local ok, res = pcall(base64_decode, data)
        if ok and type(res) == "string" and #res > 100 then return res end
    end
    if type(base64) == "table" and type(base64.decode) == "function" then
        local ok, res = pcall(base64.decode, data)
        if ok and type(res) == "string" and #res > 100 then return res end
    end
    local b = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
    local map = {}
    for i = 1, 64 do
        map[string.sub(b, i, i)] = i - 1
    end
    data = string.gsub(data, "[^" .. b .. "=]", "")
    local out = {}
    for i = 1, #data, 4 do
        local c1 = string.sub(data, i, i)
        local c2 = string.sub(data, i + 1, i + 1)
        local c3 = string.sub(data, i + 2, i + 2)
        local c4 = string.sub(data, i + 3, i + 3)
        local n1 = map[c1] or 0
        local n2 = map[c2] or 0
        local n3 = (c3 ~= "=" and map[c3]) or 0
        local n4 = (c4 ~= "=" and map[c4]) or 0
        local val = n1 * 262144 + n2 * 4096 + n3 * 64 + n4
        local b1 = math.floor(val / 65536) % 256
        local b2 = math.floor(val / 256) % 256
        local b3 = val % 256
        if c3 == "=" then
            table.insert(out, string.char(b1))
        elseif c4 == "=" then
            table.insert(out, string.char(b1, b2))
        else
            table.insert(out, string.char(b1, b2, b3))
        end
    end
    return table.concat(out)
end

local cachedPortraitAsset = nil
local triedPortraitAsset = false
local function getPortraitAsset()
    if triedPortraitAsset then
        return cachedPortraitAsset
    end
    triedPortraitAsset = true
    local assetFn = getcustomasset or getsynasset or (syn and syn.getsynasset)
    if type(assetFn) == "function" and type(writefile) == "function" then
        local ok, assetId = pcall(function()
            ensureConfigFolder()
            local rawBytes = decodeBase64(PORTRAIT_B64)
            local folderPath = CONFIG_FOLDER .. "/logo_v2.jpg"
            pcall(writefile, folderPath, rawBytes)
            local okGet, res = pcall(assetFn, folderPath)
            if okGet and type(res) == "string" and res ~= "" then
                return res
            end
            local flatPath = "EspadaScriptZ_logo_v2.jpg"
            pcall(writefile, flatPath, rawBytes)
            local okFlat, resFlat = pcall(assetFn, flatPath)
            if okFlat and type(resFlat) == "string" and resFlat ~= "" then
                return resFlat
            end
            return nil
        end)
        if ok and type(assetId) == "string" and assetId ~= "" then
            cachedPortraitAsset = assetId
        end
    end
    return cachedPortraitAsset
end

-- Clean HD portrait logo builder with subtle cyber glitch bursts & menu-matching scanlines
local function createAnimatedLogo(parent, pos, sizePx)
    local s = sizePx / 36
    local function sz(n)
        return math.max(1, math.floor(n * s + 0.5))
    end

    local tile = Instance.new("Frame")
    tile.Size = UDim2.fromOffset(sizePx, sizePx)
    tile.Position = pos
    tile.BackgroundColor3 = Color3.fromRGB(10, 8, 16)
    tile.BorderSizePixel = 0
    tile.ClipsDescendants = true
    tile.Parent = parent
    addCorner(tile, sz(6))
    local tileStroke = addStroke(tile, Color3.new(1, 1, 1), 1.3)
    local tileStrokeGrad = Instance.new("UIGradient")
    tileStrokeGrad.Rotation = 45
    tileStrokeGrad.Color = ColorSequence.new({
        ColorSequenceKeypoint.new(0, Color3.fromRGB(98, 56, 175)),
        ColorSequenceKeypoint.new(0.5, Color3.fromRGB(214, 168, 255)),
        ColorSequenceKeypoint.new(1, Color3.fromRGB(98, 56, 175)),
    })
    tileStrokeGrad.Parent = tileStroke

    local baseHolder = Instance.new("Frame")
    baseHolder.Position = UDim2.fromOffset(0, 0)
    baseHolder.Size = UDim2.fromScale(1, 1)
    baseHolder.BackgroundTransparency = 1
    baseHolder.ZIndex = 1
    baseHolder.Parent = tile

    local portraitAsset = getPortraitAsset()
    if portraitAsset then
        local img = Instance.new("ImageLabel")
        img.Size = UDim2.fromScale(1, 1)
        img.BackgroundTransparency = 1
        img.Image = portraitAsset
        img.ScaleType = Enum.ScaleType.Crop
        pcall(function()
            img.ResampleMode = Enum.ResamplerMode.Default
        end)
        img.ZIndex = 1
        img.Parent = baseHolder
        addCorner(img, sz(5))
    else
        local portraitLayer = Instance.new("Frame")
        portraitLayer.Size = UDim2.fromScale(1, 1)
        portraitLayer.BackgroundTransparency = 1
        portraitLayer.ZIndex = 1
        portraitLayer.Parent = baseHolder

        local inv = 1 / PORTRAIT_GRID_SIZE
        local bleed = 0.004
        for _, run in ipairs(PORTRAIT_RUNS) do
            local px = Instance.new("Frame")
            px.Position = UDim2.fromScale(run[2] * inv, run[3] * inv)
            px.Size = UDim2.fromScale((run[4] * inv) + bleed, inv + bleed)
            px.BackgroundColor3 = PORTRAIT_PALETTE[run[1]]
            px.BorderSizePixel = 0
            px.ZIndex = 1
            px.Parent = portraitLayer
        end
    end

    local function makeGlitchSlice(sliceY, sliceH, tintColor)
        local clip = Instance.new("Frame")
        clip.Position = UDim2.fromOffset(0, sliceY)
        clip.Size = UDim2.new(1, 0, 0, sliceH)
        clip.BackgroundTransparency = 1
        clip.ClipsDescendants = true
        clip.Visible = false
        clip.ZIndex = 2
        clip.Parent = tile

        local inner
        if portraitAsset then
            inner = Instance.new("ImageLabel")
            inner.Position = UDim2.fromOffset(0, -sliceY)
            inner.Size = UDim2.fromOffset(sizePx, sizePx)
            inner.BackgroundTransparency = 1
            inner.Image = portraitAsset
            inner.ImageColor3 = tintColor
            inner.ImageTransparency = 0.16
            inner.ScaleType = Enum.ScaleType.Crop
            pcall(function()
                inner.ResampleMode = Enum.ResamplerMode.Default
            end)
            inner.Parent = clip
        else
            inner = Instance.new("Frame")
            inner.Position = UDim2.fromOffset(0, 0)
            inner.Size = UDim2.fromScale(1, 1)
            inner.BackgroundColor3 = tintColor
            inner.BackgroundTransparency = 0.48
            inner.BorderSizePixel = 0
            inner.Parent = clip
        end

        return clip, inner
    end

    local s1Y = math.max(3, math.floor(sizePx * 0.22))
    local s2Y = math.max(8, math.floor(sizePx * 0.62))
    local sliceH = math.max(3, math.floor(sizePx * 0.16))
    local s1Clip, s1Inner = makeGlitchSlice(s1Y, sliceH, Theme.PurpleGlow)
    local s2Clip, s2Inner = makeGlitchSlice(s2Y, sliceH, Color3.fromRGB(205, 165, 255))

    -- Subtle horizontal lines every 3px matching the menu background texture
    local lineOverlay = Instance.new("Frame")
    lineOverlay.Size = UDim2.fromScale(1, 1)
    lineOverlay.BackgroundTransparency = 1
    lineOverlay.ZIndex = 3
    lineOverlay.Parent = tile

    for sy = 0, sizePx - 1, 3 do
        local line = Instance.new("Frame")
        line.Position = UDim2.fromOffset(0, sy)
        line.Size = UDim2.new(1, 0, 0, 1)
        line.BackgroundColor3 = Color3.fromRGB(16, 10, 26)
        line.BackgroundTransparency = 0.80
        line.BorderSizePixel = 0
        line.Parent = lineOverlay
    end

    return {
        Tile = tile,
        BaseHolder = baseHolder,
        IsAsset = (portraitAsset ~= nil),
        SizePx = sizePx,
        Scale = s,
        S1Clip = s1Clip,
        S1Inner = s1Inner,
        S1Y = s1Y,
        S2Clip = s2Clip,
        S2Inner = s2Inner,
        S2Y = s2Y,
    }
end

local function updateAnimatedLogo(logo, now)
    if not logo or not logo.BaseHolder then return end

    local cycle = now % 3.8
    local isGlitch = (cycle < 0.24) or (cycle >= 1.90 and cycle < 2.04)

    if not isGlitch then
        logo.BaseHolder.Position = UDim2.fromOffset(0, 0)
        logo.S1Clip.Visible = false
        logo.S2Clip.Visible = false
        return
    end

    local f = math.floor(now * 42)
    local unit = math.max(1, math.floor(1.4 * logo.Scale + 0.5))
    local jx = ((f % 2 == 0) and 1 or -1) * unit
    logo.BaseHolder.Position = UDim2.fromOffset(jx, 0)

    local s1On = (f % 3 ~= 1)
    local s2On = (f % 2 == 0)
    logo.S1Clip.Visible = s1On
    logo.S2Clip.Visible = s2On

    local shift1 = ((f % 3) - 1) * unit * 2
    local shift2 = -((f % 2 == 0) and 2 or 1) * unit

    if logo.IsAsset then
        if s1On then
            logo.S1Inner.Position = UDim2.fromOffset(shift1, -logo.S1Y)
        end
        if s2On then
            logo.S2Inner.Position = UDim2.fromOffset(shift2, -logo.S2Y)
        end
    else
        if s1On then
            logo.S1Inner.Position = UDim2.fromOffset(shift1, 0)
        end
        if s2On then
            logo.S2Inner.Position = UDim2.fromOffset(shift2, 0)
        end
    end
end

-- Reusable glitch title builder for Loader, Login, and Main windows
local function createGlitchTitle(parent, pos, size, textSize)
    local container = Instance.new("Frame")
    container.Position = pos
    container.Size = size
    container.BackgroundTransparency = 1
    container.Parent = parent

    local function makeText(holder, color, yOff)
        local lbl = Instance.new("TextLabel")
        lbl.Position = UDim2.fromOffset(0, yOff or 0)
        lbl.Size = UDim2.new(1, 0, 0, size.Y.Offset)
        lbl.BackgroundTransparency = 1
        lbl.Text = "ESPADA SCRIPTZ"
        lbl.TextColor3 = color
        lbl.TextSize = textSize
        lbl.TextXAlignment = Enum.TextXAlignment.Left
        lbl.Parent = holder
        applySciFiFont(lbl, Enum.FontWeight.Heavy)
        return lbl
    end

    local mainLbl = makeText(container, Theme.TextWhite, 0)

    local function makeSlice(sliceY, sliceH, color)
        local clip = Instance.new("Frame")
        clip.Position = UDim2.fromOffset(0, sliceY)
        clip.Size = UDim2.new(1, 0, 0, sliceH)
        clip.BackgroundTransparency = 1
        clip.ClipsDescendants = true
        clip.Visible = false
        clip.Parent = container
        return clip, makeText(clip, color, -sliceY)
    end

    local s1Y = math.max(3, math.floor(size.Y.Offset * 0.18))
    local s2Y = math.max(10, math.floor(size.Y.Offset * 0.57))
    local sliceH = math.max(4, math.floor(size.Y.Offset * 0.18))

    local s1Clip, s1Lbl = makeSlice(s1Y, sliceH, Theme.PurpleGlow)
    local s2Clip, s2Lbl = makeSlice(s2Y, sliceH, Color3.fromRGB(214, 175, 255))

    return {
        Main = mainLbl,
        S1Clip = s1Clip,
        S1Lbl = s1Lbl,
        S1Y = s1Y,
        S2Clip = s2Clip,
        S2Lbl = s2Lbl,
        S2Y = s2Y,
    }
end

local function updateGlitchTitle(gt, tx, transp, shift1, shift2, step)
    gt.Main.Position = UDim2.fromOffset(tx, 0)
    gt.Main.TextTransparency = transp
    gt.S1Clip.Visible = (step % 3 == 0)
    gt.S1Lbl.Position = UDim2.fromOffset(shift1, -gt.S1Y)
    gt.S2Clip.Visible = (step % 4 == 2)
    gt.S2Lbl.Position = UDim2.fromOffset(shift2, -gt.S2Y)
end

local function attachDrag(dragHandle, targetFrame)
    local dragging, dragStart, startPos
    dragHandle.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1
            or input.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            dragStart = input.Position
            startPos = targetFrame.Position
        end
    end)
    trackConn(UserInputService.InputChanged:Connect(function(input)
        if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement
            or input.UserInputType == Enum.UserInputType.Touch) then
            local delta = input.Position - dragStart
            targetFrame.Position = UDim2.new(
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

local function maskUsername(name)
    local len = #name
    if len <= 1 then
        return name
    end
    local maskCount = math.min(3, len - 1)
    return string.sub(name, 1, 1) .. string.rep("*", maskCount) .. string.sub(name, 2 + maskCount)
end

-- ── GUI ROOT ───────────────────────────────────────────────────────────────
local Gui = Instance.new("ScreenGui")
Gui.Name = "Espada ScriptZ"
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
Main.AnchorPoint = Vector2.new(0.5, 0.5)
Main.Size = UDim2.fromOffset(720, 480)
Main.Position = UDim2.fromScale(0.5, 0.5)
Main.BackgroundColor3 = Color3.new(1, 1, 1)
Main.BorderSizePixel = 0
Main.ClipsDescendants = true
Main.Active = true
Main.Visible = false
Main.ZIndex = 10
Main.Parent = Gui
addCorner(Main, 8)
applyObsidianGradient(Main, Color3.fromRGB(14, 9, 26), Color3.fromRGB(5, 4, 9), 135)
local MainShimmer = addShimmerBorder(Main, 1.3)
local MainStroke = MainShimmer.Stroke

local MainScale = Instance.new("UIScale")
MainScale.Scale = 0.86
MainScale.Parent = Main

-- CRT scan sweep used when opening/closing the main menu
local ShutterSweep = Instance.new("Frame")
ShutterSweep.Name = "ShutterSweep"
ShutterSweep.Size = UDim2.new(1, 0, 0, 26)
ShutterSweep.Position = UDim2.fromOffset(0, -26)
ShutterSweep.BackgroundColor3 = Theme.PurpleGlow
ShutterSweep.BackgroundTransparency = 0.65
ShutterSweep.BorderSizePixel = 0
ShutterSweep.Visible = false
ShutterSweep.ZIndex = 22
ShutterSweep.Parent = Main

local shutterGrad = Instance.new("UIGradient")
shutterGrad.Rotation = 90
shutterGrad.Transparency = NumberSequence.new({
    NumberSequenceKeypoint.new(0, 1),
    NumberSequenceKeypoint.new(0.5, 0),
    NumberSequenceKeypoint.new(1, 1),
})
shutterGrad.Parent = ShutterSweep

-- ── LOADING SCREEN (MATCHES MENU THEME) ────────────────────────────────────
local Loader = Instance.new("Frame")
Loader.Name = "LoadingWindow"
Loader.AnchorPoint = Vector2.new(0.5, 0.5)
Loader.Size = UDim2.fromOffset(400, 214)
Loader.Position = UDim2.fromScale(0.5, 0.5)
Loader.BackgroundColor3 = Color3.new(1, 1, 1)
Loader.BorderSizePixel = 0
Loader.ClipsDescendants = true
Loader.ZIndex = 30
Loader.Parent = Gui
addCorner(Loader, 8)
applyObsidianGradient(Loader, Color3.fromRGB(15, 10, 28), Color3.fromRGB(5, 4, 9), 135)
local LoaderShimmer = addShimmerBorder(Loader, 1.2)

local LoaderScale = Instance.new("UIScale")
LoaderScale.Scale = 0.94
LoaderScale.Parent = Loader

local LoaderTop = Instance.new("Frame")
LoaderTop.Size = UDim2.new(1, 0, 0, 32)
LoaderTop.BackgroundColor3 = Color3.new(1, 1, 1)
LoaderTop.BorderSizePixel = 0
LoaderTop.Parent = Loader
applyObsidianGradient(LoaderTop, Color3.fromRGB(22, 13, 38), Color3.fromRGB(11, 8, 18), 90)
addTopHairline(LoaderTop, 36)
makeDivider(Loader, UDim2.fromOffset(0, 32), UDim2.new(1, 0, 0, 1), Theme.BorderSub)

local LoaderBootTag = Instance.new("TextLabel")
LoaderBootTag.Position = UDim2.fromOffset(12, 0)
LoaderBootTag.Size = UDim2.new(0.6, -12, 1, 0)
LoaderBootTag.BackgroundTransparency = 1
LoaderBootTag.Text = "// boot_sequence"
LoaderBootTag.TextColor3 = Theme.TextDim
LoaderBootTag.Font = Enum.Font.RobotoMono
LoaderBootTag.TextSize = 10
LoaderBootTag.TextXAlignment = Enum.TextXAlignment.Left
LoaderBootTag.Parent = LoaderTop

local LoaderVersionPill = Instance.new("TextLabel")
LoaderVersionPill.AnchorPoint = Vector2.new(1, 0.5)
LoaderVersionPill.Position = UDim2.new(1, -12, 0.5, 0)
LoaderVersionPill.Size = UDim2.fromOffset(34, 16)
LoaderVersionPill.BackgroundColor3 = Theme.Accent
LoaderVersionPill.Text = "v1.0"
LoaderVersionPill.TextColor3 = Theme.AccentDark
LoaderVersionPill.Font = Enum.Font.RobotoMono
LoaderVersionPill.TextSize = 10
LoaderVersionPill.Parent = LoaderTop
addCorner(LoaderVersionPill, 3)

local LoaderBody = Instance.new("Frame")
LoaderBody.Position = UDim2.fromOffset(0, 33)
LoaderBody.Size = UDim2.new(1, 0, 1, -60)
LoaderBody.BackgroundTransparency = 1
LoaderBody.Parent = Loader

local LoaderLogo = createAnimatedLogo(LoaderBody, UDim2.fromOffset(18, 19), 50)
local LoaderGlitchTitle = createGlitchTitle(
    LoaderBody,
    UDim2.fromOffset(80, 21),
    UDim2.new(1, -94, 0, 28),
    15
)

local LoaderCreditLabel = Instance.new("TextLabel")
LoaderCreditLabel.Position = UDim2.fromOffset(80, 50)
LoaderCreditLabel.Size = UDim2.new(1, -94, 0, 18)
LoaderCreditLabel.BackgroundTransparency = 1
LoaderCreditLabel.Text = "Made By Vyper"
LoaderCreditLabel.TextColor3 = Theme.TextMuted
LoaderCreditLabel.TextSize = 11
LoaderCreditLabel.TextXAlignment = Enum.TextXAlignment.Left
LoaderCreditLabel.Parent = LoaderBody
applySciFiFont(LoaderCreditLabel, Enum.FontWeight.Bold)

makeDivider(LoaderBody, UDim2.fromOffset(18, 86), UDim2.new(1, -36, 0, 1), Theme.Divider)

local LoaderStepLabel = Instance.new("TextLabel")
LoaderStepLabel.Position = UDim2.fromOffset(18, 98)
LoaderStepLabel.Size = UDim2.new(0.75, -18, 0, 16)
LoaderStepLabel.BackgroundTransparency = 1
LoaderStepLabel.Text = "// initializing..."
LoaderStepLabel.TextColor3 = Theme.TextMuted
LoaderStepLabel.Font = Enum.Font.RobotoMono
LoaderStepLabel.TextSize = 11
LoaderStepLabel.TextXAlignment = Enum.TextXAlignment.Left
LoaderStepLabel.Parent = LoaderBody

local LoaderPercentLabel = Instance.new("TextLabel")
LoaderPercentLabel.Position = UDim2.new(0.75, 0, 0, 98)
LoaderPercentLabel.Size = UDim2.new(0.25, -18, 0, 16)
LoaderPercentLabel.BackgroundTransparency = 1
LoaderPercentLabel.Text = "0%"
LoaderPercentLabel.TextColor3 = Theme.TextWhite
LoaderPercentLabel.Font = Enum.Font.RobotoMono
LoaderPercentLabel.TextSize = 11
LoaderPercentLabel.TextXAlignment = Enum.TextXAlignment.Right
LoaderPercentLabel.Parent = LoaderBody

local LoaderTrack = Instance.new("Frame")
LoaderTrack.Position = UDim2.fromOffset(18, 122)
LoaderTrack.Size = UDim2.new(1, -36, 0, 6)
LoaderTrack.BackgroundColor3 = Theme.Track
LoaderTrack.BorderSizePixel = 0
LoaderTrack.ClipsDescendants = true
LoaderTrack.Parent = LoaderBody
addCorner(LoaderTrack, 99)
addStroke(LoaderTrack, Theme.BorderSub, 1)

local LoaderFill = Instance.new("Frame")
LoaderFill.Size = UDim2.fromScale(0, 1)
LoaderFill.BackgroundColor3 = Color3.new(1, 1, 1)
LoaderFill.BorderSizePixel = 0
LoaderFill.Parent = LoaderTrack
addCorner(LoaderFill, 99)
applyAccentGradient(LoaderFill, 0)

local LoaderFillCap = Instance.new("Frame")
LoaderFillCap.AnchorPoint = Vector2.new(1, 0)
LoaderFillCap.Position = UDim2.fromScale(1, 0)
LoaderFillCap.Size = UDim2.new(0, 4, 1, 0)
LoaderFillCap.BackgroundColor3 = Theme.TextWhite
LoaderFillCap.BorderSizePixel = 0
LoaderFillCap.Parent = LoaderFill

makeDivider(Loader, UDim2.new(0, 0, 1, -27), UDim2.new(1, 0, 0, 1), Theme.BorderSub)

local LoaderFooter = Instance.new("Frame")
LoaderFooter.Position = UDim2.new(0, 0, 1, -26)
LoaderFooter.Size = UDim2.new(1, 0, 0, 26)
LoaderFooter.BackgroundColor3 = Theme.BgTopFoot
LoaderFooter.BorderSizePixel = 0
LoaderFooter.Parent = Loader

local LoaderStatusText = Instance.new("TextLabel")
LoaderStatusText.Position = UDim2.fromOffset(12, 0)
LoaderStatusText.Size = UDim2.new(0.5, -12, 1, 0)
LoaderStatusText.BackgroundTransparency = 1
LoaderStatusText.Text = "status: loading"
LoaderStatusText.TextColor3 = Theme.TextDim
LoaderStatusText.Font = Enum.Font.RobotoMono
LoaderStatusText.TextSize = 10
LoaderStatusText.TextXAlignment = Enum.TextXAlignment.Left
LoaderStatusText.Parent = LoaderFooter

local LoaderBrandFooter = Instance.new("TextLabel")
LoaderBrandFooter.Position = UDim2.new(0.5, 0, 0, 0)
LoaderBrandFooter.Size = UDim2.new(0.5, -12, 1, 0)
LoaderBrandFooter.BackgroundTransparency = 1
LoaderBrandFooter.Text = "espada scriptz"
LoaderBrandFooter.TextColor3 = Theme.TextDim
LoaderBrandFooter.Font = Enum.Font.RobotoMono
LoaderBrandFooter.TextSize = 10
LoaderBrandFooter.TextXAlignment = Enum.TextXAlignment.Right
LoaderBrandFooter.Parent = LoaderFooter

addScanlineOverlay(Loader, 214, 35)

-- ── LOGIN WINDOW (SMALL MENU MATCHING MAIN MENU) ───────────────────────────
local LoginWindow = Instance.new("Frame")
LoginWindow.Name = "LoginWindow"
LoginWindow.AnchorPoint = Vector2.new(0.5, 0.5)
LoginWindow.Size = UDim2.fromOffset(360, 266)
LoginWindow.Position = UDim2.fromScale(0.5, 0.5)
LoginWindow.BackgroundColor3 = Color3.new(1, 1, 1)
LoginWindow.BorderSizePixel = 0
LoginWindow.ClipsDescendants = true
LoginWindow.Active = true
LoginWindow.Visible = false
LoginWindow.ZIndex = 25
LoginWindow.Parent = Gui
addCorner(LoginWindow, 8)
applyObsidianGradient(LoginWindow, Color3.fromRGB(15, 10, 28), Color3.fromRGB(5, 4, 9), 135)
local LoginShimmer = addShimmerBorder(LoginWindow, 1.2)

local LoginScale = Instance.new("UIScale")
LoginScale.Scale = 0.94
LoginScale.Parent = LoginWindow

local LoginTop = Instance.new("Frame")
LoginTop.Size = UDim2.new(1, 0, 0, 32)
LoginTop.BackgroundColor3 = Color3.new(1, 1, 1)
LoginTop.BorderSizePixel = 0
LoginTop.Parent = LoginWindow
applyObsidianGradient(LoginTop, Color3.fromRGB(22, 13, 38), Color3.fromRGB(11, 8, 18), 90)
addTopHairline(LoginTop, 29)
makeDivider(LoginWindow, UDim2.fromOffset(0, 32), UDim2.new(1, 0, 0, 1), Theme.BorderSub)

local LoginTag = Instance.new("TextLabel")
LoginTag.Position = UDim2.fromOffset(12, 0)
LoginTag.Size = UDim2.new(0.6, -12, 1, 0)
LoginTag.BackgroundTransparency = 1
LoginTag.Text = "// auth_required"
LoginTag.TextColor3 = Theme.TextDim
LoginTag.Font = Enum.Font.RobotoMono
LoginTag.TextSize = 10
LoginTag.TextXAlignment = Enum.TextXAlignment.Left
LoginTag.Parent = LoginTop

local LoginVersionPill = Instance.new("TextLabel")
LoginVersionPill.AnchorPoint = Vector2.new(1, 0.5)
LoginVersionPill.Position = UDim2.new(1, -12, 0.5, 0)
LoginVersionPill.Size = UDim2.fromOffset(34, 16)
LoginVersionPill.BackgroundColor3 = Theme.Accent
LoginVersionPill.Text = "v1.0"
LoginVersionPill.TextColor3 = Theme.AccentDark
LoginVersionPill.Font = Enum.Font.RobotoMono
LoginVersionPill.TextSize = 10
LoginVersionPill.Parent = LoginTop
addCorner(LoginVersionPill, 3)

attachDrag(LoginTop, LoginWindow)

local LoginBody = Instance.new("Frame")
LoginBody.Position = UDim2.fromOffset(0, 33)
LoginBody.Size = UDim2.new(1, 0, 1, -60)
LoginBody.BackgroundTransparency = 1
LoginBody.Parent = LoginWindow

local LoginLogo = createAnimatedLogo(LoginBody, UDim2.fromOffset(16, 13), 38)
local LoginGlitchTitle = createGlitchTitle(
    LoginBody,
    UDim2.fromOffset(64, 13),
    UDim2.new(1, -78, 0, 24),
    14
)

local LoginSubLabel = Instance.new("TextLabel")
LoginSubLabel.Position = UDim2.fromOffset(64, 36)
LoginSubLabel.Size = UDim2.new(1, -78, 0, 14)
LoginSubLabel.BackgroundTransparency = 1
LoginSubLabel.Text = "Made By Vyper"
LoginSubLabel.TextColor3 = Theme.TextMuted
LoginSubLabel.TextSize = 10
LoginSubLabel.TextXAlignment = Enum.TextXAlignment.Left
LoginSubLabel.Parent = LoginBody
applySciFiFont(LoginSubLabel, Enum.FontWeight.Bold)

makeDivider(LoginBody, UDim2.fromOffset(16, 60), UDim2.new(1, -32, 0, 1), Theme.Divider)

-- Username field (auto-typed with masked Roblox username)
local UserComment = Instance.new("TextLabel")
UserComment.Position = UDim2.fromOffset(16, 68)
UserComment.Size = UDim2.new(1, -32, 0, 14)
UserComment.BackgroundTransparency = 1
UserComment.Text = "// username"
UserComment.TextColor3 = Theme.TextDim
UserComment.Font = Enum.Font.RobotoMono
UserComment.TextSize = 10
UserComment.TextXAlignment = Enum.TextXAlignment.Left
UserComment.Parent = LoginBody

local UserBoxFrame = Instance.new("Frame")
UserBoxFrame.Position = UDim2.fromOffset(16, 84)
UserBoxFrame.Size = UDim2.new(1, -32, 0, 28)
UserBoxFrame.BackgroundColor3 = Theme.BgElevated
UserBoxFrame.BorderSizePixel = 0
UserBoxFrame.Parent = LoginBody
addCorner(UserBoxFrame, 4)
local UserStroke = addStroke(UserBoxFrame, Theme.BorderSub, 1)

local UsernameBox = Instance.new("TextBox")
UsernameBox.Position = UDim2.fromOffset(10, 0)
UsernameBox.Size = UDim2.new(1, -20, 1, 0)
UsernameBox.BackgroundTransparency = 1
UsernameBox.Text = ""
UsernameBox.PlaceholderText = "username..."
UsernameBox.PlaceholderColor3 = Theme.TextDim
UsernameBox.TextColor3 = Theme.Text
UsernameBox.Font = Enum.Font.RobotoMono
UsernameBox.TextSize = 12
UsernameBox.TextXAlignment = Enum.TextXAlignment.Left
UsernameBox.ClearTextOnFocus = false
UsernameBox.TextEditable = false
UsernameBox.Parent = UserBoxFrame

-- Password field (masked with * via display overlay)
local PassComment = Instance.new("TextLabel")
PassComment.Position = UDim2.fromOffset(16, 118)
PassComment.Size = UDim2.new(1, -32, 0, 14)
PassComment.BackgroundTransparency = 1
PassComment.Text = "// password"
PassComment.TextColor3 = Theme.TextDim
PassComment.Font = Enum.Font.RobotoMono
PassComment.TextSize = 10
PassComment.TextXAlignment = Enum.TextXAlignment.Left
PassComment.Parent = LoginBody

local PassBoxFrame = Instance.new("Frame")
PassBoxFrame.Position = UDim2.fromOffset(16, 134)
PassBoxFrame.Size = UDim2.new(1, -32, 0, 28)
PassBoxFrame.BackgroundColor3 = Theme.BgElevated
PassBoxFrame.BorderSizePixel = 0
PassBoxFrame.Parent = LoginBody
addCorner(PassBoxFrame, 4)
local PassStroke = addStroke(PassBoxFrame, Theme.BorderSub, 1)

local PasswordDisplay = Instance.new("TextLabel")
PasswordDisplay.Position = UDim2.fromOffset(10, 0)
PasswordDisplay.Size = UDim2.new(1, -20, 1, 0)
PasswordDisplay.BackgroundTransparency = 1
PasswordDisplay.Text = "enter password..."
PasswordDisplay.TextColor3 = Theme.TextDim
PasswordDisplay.Font = Enum.Font.RobotoMono
PasswordDisplay.TextSize = 12
PasswordDisplay.TextXAlignment = Enum.TextXAlignment.Left
PasswordDisplay.ClipsDescendants = true
PasswordDisplay.ZIndex = 2
PasswordDisplay.Parent = PassBoxFrame

local PasswordBox = Instance.new("TextBox")
PasswordBox.Position = UDim2.fromOffset(10, 0)
PasswordBox.Size = UDim2.new(1, -20, 1, 0)
PasswordBox.BackgroundTransparency = 1
PasswordBox.Text = ""
PasswordBox.PlaceholderText = ""
PasswordBox.TextTransparency = 1
PasswordBox.TextColor3 = Theme.TextWhite
PasswordBox.Font = Enum.Font.RobotoMono
PasswordBox.TextSize = 12
PasswordBox.TextXAlignment = Enum.TextXAlignment.Left
PasswordBox.ClearTextOnFocus = false
PasswordBox.ZIndex = 3
PasswordBox.Parent = PassBoxFrame

local function refreshPasswordDisplay()
    local text = PasswordBox.Text
    if #text == 0 then
        PasswordDisplay.Text = "enter password..."
        PasswordDisplay.TextColor3 = Theme.TextDim
    else
        local charCount = utf8.len(text) or #text
        PasswordDisplay.Text = string.rep("*", charCount)
        PasswordDisplay.TextColor3 = Theme.TextWhite
    end
end

PasswordBox:GetPropertyChangedSignal("Text"):Connect(refreshPasswordDisplay)
PasswordBox.Focused:Connect(function()
    if not isAuthenticated then
        PassStroke.Color = Theme.Accent
    end
end)
PasswordBox.FocusLost:Connect(function()
    if not isAuthenticated then
        PassStroke.Color = Theme.BorderSub
    end
end)

-- Login button
local LoginBtn = Instance.new("TextButton")
LoginBtn.Position = UDim2.fromOffset(16, 170)
LoginBtn.Size = UDim2.new(1, -32, 0, 28)
LoginBtn.BackgroundColor3 = Color3.new(1, 1, 1)
LoginBtn.Text = "LOGIN"
LoginBtn.TextColor3 = Theme.AccentDark
LoginBtn.Font = Enum.Font.RobotoMono
LoginBtn.TextSize = 12
LoginBtn.AutoButtonColor = false
LoginBtn.Parent = LoginBody
addCorner(LoginBtn, 5)
local LoginBtnGrad = applyAccentGradient(LoginBtn, 0)
local LoginBtnStroke = addStroke(LoginBtn, Theme.AccentHover, 1)

LoginBtn.MouseEnter:Connect(function()
    if LoginBtn.Active then
        TweenService:Create(LoginBtnStroke, TweenInfo.new(0.12), { Color = Theme.TextWhite }):Play()
        LoginBtnGrad.Rotation = 15
    end
end)
LoginBtn.MouseLeave:Connect(function()
    TweenService:Create(LoginBtnStroke, TweenInfo.new(0.12), { Color = Theme.AccentHover }):Play()
    LoginBtnGrad.Rotation = 0
end)

-- Login Footer Bar
makeDivider(LoginWindow, UDim2.new(0, 0, 1, -27), UDim2.new(1, 0, 0, 1), Theme.BorderSub)

local LoginFooter = Instance.new("Frame")
LoginFooter.Position = UDim2.new(0, 0, 1, -26)
LoginFooter.Size = UDim2.new(1, 0, 0, 26)
LoginFooter.BackgroundColor3 = Theme.BgTopFoot
LoginFooter.BorderSizePixel = 0
LoginFooter.Parent = LoginWindow

local LoginStatusText = Instance.new("TextLabel")
LoginStatusText.Position = UDim2.fromOffset(12, 0)
LoginStatusText.Size = UDim2.new(0.55, -12, 1, 0)
LoginStatusText.BackgroundTransparency = 1
LoginStatusText.Text = "status: awaiting auth"
LoginStatusText.TextColor3 = Theme.TextDim
LoginStatusText.Font = Enum.Font.RobotoMono
LoginStatusText.TextSize = 10
LoginStatusText.TextXAlignment = Enum.TextXAlignment.Left
LoginStatusText.Parent = LoginFooter

local LoginBrandFooter = Instance.new("TextLabel")
LoginBrandFooter.Position = UDim2.new(0.55, 0, 0, 0)
LoginBrandFooter.Size = UDim2.new(0.45, -12, 1, 0)
LoginBrandFooter.BackgroundTransparency = 1
LoginBrandFooter.Text = "espada scriptz"
LoginBrandFooter.TextColor3 = Theme.TextDim
LoginBrandFooter.Font = Enum.Font.RobotoMono
LoginBrandFooter.TextSize = 10
LoginBrandFooter.TextXAlignment = Enum.TextXAlignment.Right
LoginBrandFooter.Parent = LoginFooter

addScanlineOverlay(LoginWindow, 266, 28)

-- ── TOP SECTION (.top: brand + meta) ───────────────────────────────────────
local TopSection = Instance.new("Frame")
TopSection.Size = UDim2.new(1, 0, 0, 82)
TopSection.BackgroundColor3 = Color3.new(1, 1, 1)
TopSection.BorderSizePixel = 0
TopSection.Parent = Main
applyObsidianGradient(TopSection, Color3.fromRGB(24, 14, 42), Color3.fromRGB(11, 8, 18), 90)
addTopHairline(TopSection, 21)
makeDivider(Main, UDim2.fromOffset(0, 82), UDim2.new(1, 0, 0, 1), Theme.BorderSub)

-- Clean Portrait Logo Tile in the main cheats menu (60x60)
local MenuLogo = createAnimatedLogo(TopSection, UDim2.fromOffset(12, 11), 60)

-- Glitching Script Name (Michroma / SciFi font)
local MenuGlitchTitle = createGlitchTitle(
    TopSection,
    UDim2.fromOffset(84, 12),
    UDim2.new(1, -96, 0, 30),
    19
)

-- Meta row inside TopSection (Active title + v1.0 chip + right credit)
local MetaLeft = Instance.new("Frame")
MetaLeft.Position = UDim2.fromOffset(84, 47)
MetaLeft.Size = UDim2.new(0.55, 0, 0, 24)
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
VersionPill.Size = UDim2.fromOffset(38, 17)
VersionPill.BackgroundColor3 = Color3.new(1, 1, 1)
VersionPill.Text = "v1.0"
VersionPill.TextColor3 = Theme.AccentDark
VersionPill.Font = Enum.Font.RobotoMono
VersionPill.TextSize = 10
VersionPill.LayoutOrder = 2
VersionPill.Parent = MetaLeft
addCorner(VersionPill, 4)
applyAccentGradient(VersionPill, 0)

local OnlinePill = Instance.new("Frame")
OnlinePill.Size = UDim2.fromOffset(58, 17)
OnlinePill.BackgroundColor3 = Theme.BgElevated
OnlinePill.BorderSizePixel = 0
OnlinePill.LayoutOrder = 3
OnlinePill.Parent = MetaLeft
addCorner(OnlinePill, 99)
addStroke(OnlinePill, Theme.Border, 1)

local HeaderDot = Instance.new("Frame")
HeaderDot.AnchorPoint = Vector2.new(0, 0.5)
HeaderDot.Position = UDim2.new(0, 6, 0.5, 0)
HeaderDot.Size = UDim2.fromOffset(5, 5)
HeaderDot.BackgroundColor3 = Theme.AccentHover
HeaderDot.BorderSizePixel = 0
HeaderDot.Parent = OnlinePill
addCorner(HeaderDot, 99)

local OnlineText = Instance.new("TextLabel")
OnlineText.Position = UDim2.fromOffset(14, 0)
OnlineText.Size = UDim2.new(1, -16, 1, 0)
OnlineText.BackgroundTransparency = 1
OnlineText.Text = "ACTIVE"
OnlineText.TextColor3 = Theme.Text
OnlineText.Font = Enum.Font.RobotoMono
OnlineText.TextSize = 9
OnlineText.TextXAlignment = Enum.TextXAlignment.Left
OnlineText.Parent = OnlinePill

-- Glitching Credit ("Made By Vyper", same Michroma/SciFi font & glitch slices)
local CreditContainer = Instance.new("Frame")
CreditContainer.AnchorPoint = Vector2.new(1, 0)
CreditContainer.Position = UDim2.new(1, -12, 0, 49)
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

local c1Clip, c1Lbl = makeCreditSlice(4, 4, Theme.PurpleGlow)
local c2Clip, c2Lbl = makeCreditSlice(12, 4, Color3.fromRGB(214, 175, 255))

-- Title, credit & Name ESP glitch loop (shared 0.14s cadence)
task.spawn(function()
    local sliceShifts = { -3, 2, -2, 3, 0 }
    local nameShifts = { -2, 2, -1, 2, 0 }
    local step = 0
    while not isShutdown and Gui.Parent do
        local loaderVisible = Loader and Loader.Parent and Loader.Visible
        local loginVisible = LoginWindow and LoginWindow.Parent and LoginWindow.Visible
        local espNamesActive = isLoaded and isAuthenticated and Settings.ESP and Settings.Names

        if Main.Visible or loaderVisible or loginVisible or espNamesActive then
            step += 1
            local tx = (step % 9 == 0) and -1 or ((step % 11 == 0) and 2 or 0)
            local transp = (step % 10 == 0) and 0.2 or 0
            local shift1 = sliceShifts[(step % #sliceShifts) + 1]
            local shift2 = -sliceShifts[((step + 2) % #sliceShifts) + 1]

            if loaderVisible then
                updateGlitchTitle(LoaderGlitchTitle, tx, transp, shift1, shift2, step)
            end

            if loginVisible then
                updateGlitchTitle(LoginGlitchTitle, tx, transp, shift1, shift2, step)
            end

            if Main.Visible then
                updateGlitchTitle(MenuGlitchTitle, tx, transp, shift1, shift2, step)

                CreditLabel.Position = UDim2.fromOffset(tx, 0)
                CreditLabel.TextTransparency = transp
                c1Clip.Visible = (step % 3 == 0)
                c1Lbl.Position = UDim2.fromOffset(shift1, -4)
                c2Clip.Visible = (step % 4 == 2)
                c2Lbl.Position = UDim2.fromOffset(shift2, -12)
            end

            if espNamesActive then
                for _, obj in pairs(Objects) do
                    if obj.Billboard and obj.Billboard.Enabled and obj.NameBox.Visible then
                        local pStep = step + obj.GlitchOffset
                        local smallGlitch = (pStep % 7 == 0) or (pStep % 11 == 0)
                        local pTx = smallGlitch and ((pStep % 2 == 0) and 1 or -1) or 0
                        local pShift = nameShifts[(pStep % #nameShifts) + 1]

                        obj.NameMain.Position = UDim2.fromOffset(pTx, 0)
                        obj.NameMain.TextTransparency = (pStep % 11 == 0) and 0.15 or 0

                        obj.NameGhost.Visible = smallGlitch
                        if smallGlitch then
                            obj.NameGhost.Position = UDim2.fromOffset(-pTx * 2, (pStep % 2 == 0) and 1 or -1)
                        end

                        obj.NameSliceClip.Visible = (pStep % 7 == 0)
                        if obj.NameSliceClip.Visible then
                            obj.NameSliceLbl.Position = UDim2.fromOffset(pShift, -5)
                        end
                    end
                end
            end
        end
        task.wait(0.14)
    end
end)

-- Smooth dragging on TopSection
attachDrag(TopSection, Main)

-- ── BODY LAYOUT (2 COLUMNS: SIDEBAR + CONTENT) ─────────────────────────────
local BodyTop = 83
local FooterHeight = 26
local BodyHeight = -(BodyTop + FooterHeight + 1)

local Sidebar = Instance.new("Frame")
Sidebar.Position = UDim2.fromOffset(0, BodyTop)
Sidebar.Size = UDim2.new(0, 114, 1, BodyHeight)
Sidebar.BackgroundColor3 = Color3.new(1, 1, 1)
Sidebar.BorderSizePixel = 0
Sidebar.Parent = Main
applyObsidianGradient(Sidebar, Color3.fromRGB(13, 9, 23), Color3.fromRGB(7, 5, 11), 180)
makeDivider(Main, UDim2.fromOffset(114, BodyTop), UDim2.new(0, 1, 1, BodyHeight), Theme.BorderSub)

local SidebarHint = Instance.new("Frame")
SidebarHint.AnchorPoint = Vector2.new(0, 1)
SidebarHint.Position = UDim2.new(0, 6, 1, -8)
SidebarHint.Size = UDim2.new(1, -12, 0, 38)
SidebarHint.BackgroundColor3 = Theme.BgElevated
SidebarHint.BackgroundTransparency = 0.35
SidebarHint.BorderSizePixel = 0
SidebarHint.Parent = Sidebar
addCorner(SidebarHint, 6)
addStroke(SidebarHint, Theme.Divider, 1)

local SidebarHintText = Instance.new("TextLabel")
SidebarHintText.Position = UDim2.fromOffset(8, 2)
SidebarHintText.Size = UDim2.new(1, -16, 1, -4)
SidebarHintText.BackgroundTransparency = 1
SidebarHintText.Text = "[F1]  MENU\n[END] EXIT"
SidebarHintText.TextColor3 = Theme.TextDim
SidebarHintText.Font = Enum.Font.RobotoMono
SidebarHintText.TextSize = 9
SidebarHintText.TextXAlignment = Enum.TextXAlignment.Left
SidebarHintText.TextYAlignment = Enum.TextYAlignment.Center
SidebarHintText.Parent = SidebarHint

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
ContentHost.Position = UDim2.fromOffset(115, BodyTop)
ContentHost.Size = UDim2.new(1, -115, 1, BodyHeight)
ContentHost.BackgroundColor3 = Theme.Bg
ContentHost.BorderSizePixel = 0
ContentHost.ClipsDescendants = true
ContentHost.Parent = Main

-- ── FOOTER STATUS BAR (.ft) ────────────────────────────────────────────────
makeDivider(Main, UDim2.new(0, 0, 1, -(FooterHeight + 1)), UDim2.new(1, 0, 0, 1), Theme.BorderSub)

local Footer = Instance.new("Frame")
Footer.Position = UDim2.new(0, 0, 1, -FooterHeight)
Footer.Size = UDim2.new(1, 0, 0, FooterHeight)
Footer.BackgroundColor3 = Color3.new(1, 1, 1)
Footer.BorderSizePixel = 0
Footer.Parent = Main
applyObsidianGradient(Footer, Color3.fromRGB(14, 10, 24), Color3.fromRGB(8, 6, 13), 90)

local StatusDot = Instance.new("Frame")
StatusDot.AnchorPoint = Vector2.new(0, 0.5)
StatusDot.Position = UDim2.new(0, 12, 0.5, 0)
StatusDot.Size = UDim2.fromOffset(6, 6)
StatusDot.BackgroundColor3 = Theme.TextDim
StatusDot.BorderSizePixel = 0
StatusDot.Parent = Footer
addCorner(StatusDot, 99)

local StatusLabel = Instance.new("TextLabel")
StatusLabel.Position = UDim2.fromOffset(24, 0)
StatusLabel.Size = UDim2.new(0.5, -24, 1, 0)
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
BrandFooter.Text = "espada scriptz"
BrandFooter.TextColor3 = Theme.TextDim
BrandFooter.Font = Enum.Font.RobotoMono
BrandFooter.TextSize = 10
BrandFooter.TextXAlignment = Enum.TextXAlignment.Right
BrandFooter.Parent = Footer

-- Subtle scanlines across the whole menu window (.w::after)
addScanlineOverlay(Main, 480, 20)

-- ── MENU OPEN / CLOSE ANIMATION ────────────────────────────────────────────
local menuOpen = false
local menuAnimToken = 0
local activeMenuScaleTween = nil
local activeMenuStrokeTween = nil
local activeShutterTween = nil
local activeContentTween = nil

local syncMusicPlayer = nil
local pauseMusicPlayer = nil
local stopMusicPlayer = nil

local function cancelMenuTweens()
    if activeMenuScaleTween then activeMenuScaleTween:Cancel(); activeMenuScaleTween = nil end
    if activeMenuStrokeTween then activeMenuStrokeTween:Cancel(); activeMenuStrokeTween = nil end
    if activeShutterTween then activeShutterTween:Cancel(); activeShutterTween = nil end
    if activeContentTween then activeContentTween:Cancel(); activeContentTween = nil end
end

local function setMenuOpen(open)
    if isShutdown or not Main.Parent then return end
    menuOpen = open
    menuAnimToken += 1
    local myToken = menuAnimToken

    cancelMenuTweens()

    if open then
        if not Main.Visible then
            MainScale.Scale = 0.86
            Main.Visible = true
        end

        MainStroke.Color = Theme.AccentHover
        ShutterSweep.Position = UDim2.fromOffset(0, -26)
        ShutterSweep.BackgroundTransparency = 0.55
        ShutterSweep.Visible = true

        ContentHost.Position = UDim2.fromOffset(108, BodyTop)
        activeContentTween = TweenService:Create(
            ContentHost,
            TweenInfo.new(0.22, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
            { Position = UDim2.fromOffset(115, BodyTop) }
        )
        activeContentTween:Play()

        activeMenuScaleTween = TweenService:Create(
            MainScale,
            TweenInfo.new(0.26, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
            { Scale = 1 }
        )
        activeMenuScaleTween:Play()

        activeMenuStrokeTween = TweenService:Create(
            MainStroke,
            TweenInfo.new(0.32, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
            { Color = Color3.new(1, 1, 1) }
        )
        activeMenuStrokeTween:Play()

        activeShutterTween = TweenService:Create(
            ShutterSweep,
            TweenInfo.new(0.28, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
            { Position = UDim2.fromOffset(0, 480), BackgroundTransparency = 1 }
        )
        activeShutterTween:Play()
        activeShutterTween.Completed:Connect(function()
            if not isShutdown and myToken == menuAnimToken and menuOpen then
                ShutterSweep.Visible = false
            end
        end)

        if syncMusicPlayer then
            syncMusicPlayer()
        end
    else
        if activeKeybindPicker then
            activeKeybindPicker.Cancel()
        end
        if pauseMusicPlayer then
            pauseMusicPlayer()
        end
        MainStroke.Color = Theme.PurpleGlow
        ShutterSweep.Position = UDim2.fromOffset(0, 480)
        ShutterSweep.BackgroundTransparency = 0.65
        ShutterSweep.Visible = true

        activeMenuScaleTween = TweenService:Create(
            MainScale,
            TweenInfo.new(0.17, Enum.EasingStyle.Quint, Enum.EasingDirection.In),
            { Scale = 0.86 }
        )
        activeMenuScaleTween:Play()

        activeMenuStrokeTween = TweenService:Create(
            MainStroke,
            TweenInfo.new(0.17, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
            { Color = Theme.BorderSub }
        )
        activeMenuStrokeTween:Play()

        activeShutterTween = TweenService:Create(
            ShutterSweep,
            TweenInfo.new(0.17, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
            { Position = UDim2.fromOffset(0, -26), BackgroundTransparency = 1 }
        )
        activeShutterTween:Play()

        activeMenuScaleTween.Completed:Connect(function()
            if not isShutdown and myToken == menuAnimToken and not menuOpen then
                Main.Visible = false
                ShutterSweep.Visible = false
                MainStroke.Color = Color3.new(1, 1, 1)
            end
        end)
    end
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
    scroll.ScrollBarThickness = 3
    scroll.ScrollBarImageColor3 = Theme.PurpleGlow
    scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
    scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
    scroll.Visible = false
    scroll.Parent = ContentHost

    local pad = Instance.new("UIPadding")
    pad.PaddingLeft = UDim.new(0, 12)
    pad.PaddingRight = UDim.new(0, 14)
    pad.PaddingTop = UDim.new(0, 10)
    pad.PaddingBottom = UDim.new(0, 12)
    pad.Parent = scroll

    local list = Instance.new("UIListLayout")
    list.SortOrder = Enum.SortOrder.LayoutOrder
    list.Padding = UDim.new(0, 5)
    list.Parent = scroll

    local headerRow = Instance.new("Frame")
    headerRow.Size = UDim2.new(1, 0, 0, 20)
    headerRow.BackgroundTransparency = 1
    headerRow.LayoutOrder = 1
    headerRow.Parent = scroll

    local headerPip = Instance.new("Frame")
    headerPip.AnchorPoint = Vector2.new(0, 0.5)
    headerPip.Position = UDim2.new(0, 0, 0.5, 0)
    headerPip.Size = UDim2.fromOffset(3, 10)
    headerPip.BackgroundColor3 = Theme.Accent
    headerPip.BorderSizePixel = 0
    headerPip.Parent = headerRow
    addCorner(headerPip, 99)

    local header = Instance.new("TextLabel")
    header.Position = UDim2.fromOffset(8, 0)
    header.Size = UDim2.new(1, -8, 1, 0)
    header.BackgroundTransparency = 1
    header.Text = sectionComment
    header.TextColor3 = Theme.TextMuted
    header.Font = Enum.Font.RobotoMono
    header.TextSize = 10
    header.TextXAlignment = Enum.TextXAlignment.Left
    header.Parent = headerRow

    return scroll
end

local function addRowDivider(_parent, _order)
    -- Spacing and borders are handled cleanly by card rows and UIListLayout padding
end

local toggleRefreshers = {}
local activeKeybindPicker = nil
local keybindRefreshers = {}

local function syncToggleUI(settingKey)
    local list = toggleRefreshers[settingKey]
    if list then
        for _, refreshFn in ipairs(list) do
            refreshFn(false)
        end
    end
end

local BIND_DISPLAY_NAMES = {
    None = "NONE",
    MouseButton3 = "MMB",
    MouseButton4 = "MB4",
    MouseButton5 = "MB5",
    LeftShift = "LSHIFT",
    RightShift = "RSHIFT",
    LeftControl = "LCTRL",
    RightControl = "RCTRL",
    LeftAlt = "LALT",
    RightAlt = "RALT",
    Space = "SPACE",
    Return = "ENTER",
    Backquote = "`",
    Minus = "-",
    Equals = "=",
    LeftBracket = "[",
    RightBracket = "]",
    BackSlash = "\\",
    Semicolon = ";",
    Quote = "'",
    Comma = ",",
    Period = ".",
    Slash = "/",
}

local function formatBindName(bindStr)
    if type(bindStr) ~= "string" or bindStr == "" or bindStr == "None" then
        return "NONE"
    end
    return BIND_DISPLAY_NAMES[bindStr] or string.upper(bindStr)
end

local function inputMatchesBind(input, bindStr)
    if type(bindStr) ~= "string" or bindStr == "" or bindStr == "None" then
        return false
    end
    if input.UserInputType == Enum.UserInputType.Keyboard then
        return input.KeyCode ~= Enum.KeyCode.Unknown and input.KeyCode.Name == bindStr
    end
    return input.UserInputType.Name == bindStr
end

local function addToggle(parent, order, labelText, settingKey, onChange)
    local row = styleRowCard(parent, order, 36)

    local label = Instance.new("TextLabel")
    label.Size = UDim2.new(1, -48, 1, 0)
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
    switch.Size = UDim2.fromOffset(34, 18)
    switch.BackgroundColor3 = Theme.ToggleOff
    switch.Text = ""
    switch.AutoButtonColor = false
    switch.Parent = row
    addCorner(switch, 99)
    local switchStroke = addStroke(switch, Theme.ToggleBdr, 1)

    local knob = Instance.new("Frame")
    knob.AnchorPoint = Vector2.new(0, 0.5)
    knob.Size = UDim2.fromOffset(12, 12)
    knob.Position = UDim2.new(0, 3, 0.5, 0)
    knob.BackgroundColor3 = Theme.TextHex
    knob.BorderSizePixel = 0
    knob.Parent = switch
    addCorner(knob, 99)

    local function refresh(instant)
        local state = Settings[settingKey] == true
        local targetPos = state and UDim2.new(0, 19, 0.5, 0) or UDim2.new(0, 3, 0.5, 0)
        local targetKnob = state and Theme.TextWhite or Theme.TextHex
        local targetStroke = state and Theme.AccentHover or Theme.ToggleBdr
        local targetBg = state and Theme.Accent or Theme.ToggleOff

        if instant then
            knob.Position = targetPos
            knob.BackgroundColor3 = targetKnob
            switchStroke.Color = targetStroke
            switch.BackgroundColor3 = targetBg
        else
            local info = TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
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
    toggleRefreshers[settingKey] = toggleRefreshers[settingKey] or {}
    table.insert(toggleRefreshers[settingKey], refresh)
    return row
end

local function addSlider(parent, order, labelText, settingKey, minVal, maxVal, step, formatFn, onChange)
    local row = styleRowCard(parent, order, 48)

    local label = Instance.new("TextLabel")
    label.Position = UDim2.fromOffset(0, 6)
    label.Size = UDim2.new(0.7, 0, 0, 16)
    label.BackgroundTransparency = 1
    label.Text = labelText
    label.TextColor3 = Theme.Text
    label.Font = Enum.Font.Gotham
    label.TextSize = 13
    label.TextXAlignment = Enum.TextXAlignment.Left
    label.Parent = row

    local valueLabel = Instance.new("TextLabel")
    valueLabel.Position = UDim2.new(0.7, 0, 0, 6)
    valueLabel.Size = UDim2.new(0.3, 0, 0, 16)
    valueLabel.BackgroundTransparency = 1
    valueLabel.TextColor3 = Theme.AccentHover
    valueLabel.Font = Enum.Font.RobotoMono
    valueLabel.TextSize = 12
    valueLabel.TextXAlignment = Enum.TextXAlignment.Right
    valueLabel.Parent = row

    local track = Instance.new("TextButton")
    track.Position = UDim2.fromOffset(0, 30)
    track.Size = UDim2.new(1, 0, 0, 6)
    track.BackgroundColor3 = Theme.Track
    track.Text = ""
    track.AutoButtonColor = false
    track.Parent = row
    addCorner(track, 99)

    local fill = Instance.new("Frame")
    fill.Size = UDim2.fromScale(0, 1)
    fill.BackgroundColor3 = Color3.new(1, 1, 1)
    fill.BorderSizePixel = 0
    fill.Parent = track
    addCorner(fill, 99)
    applyAccentGradient(fill, 0)

    local thumb = Instance.new("Frame")
    thumb.AnchorPoint = Vector2.new(0.5, 0.5)
    thumb.Position = UDim2.fromScale(0, 0.5)
    thumb.Size = UDim2.fromOffset(12, 12)
    thumb.BackgroundColor3 = Theme.TextWhite
    thumb.BorderSizePixel = 0
    thumb.Parent = track
    addCorner(thumb, 99)
    addStroke(thumb, Theme.Accent, 1.5)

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

    track.MouseEnter:Connect(function()
        TweenService:Create(thumb, TweenInfo.new(0.12), { Size = UDim2.fromOffset(14, 14) }):Play()
    end)
    track.MouseLeave:Connect(function()
        TweenService:Create(thumb, TweenInfo.new(0.12), { Size = UDim2.fromOffset(12, 12) }):Play()
    end)

    track.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1
            or input.UserInputType == Enum.UserInputType.Touch then
            activeSlider = applyInputX
            applyInputX(input.Position.X)
        end
    end)

    updateDisplay()
    return row
end

local function addDropdown(parent, order, commentText, settingKey, options)
    local row = styleRowCard(parent, order, 60)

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
    box.Position = UDim2.fromOffset(0, 23)
    box.Size = UDim2.new(1, 0, 0, 28)
    box.BackgroundColor3 = Color3.fromRGB(10, 7, 16)
    box.Text = ""
    box.AutoButtonColor = false
    box.Parent = row
    addCorner(box, 5)
    local boxStroke = addStroke(box, Theme.BorderSub, 1)

    local valueText = Instance.new("TextLabel")
    valueText.Position = UDim2.fromOffset(10, 0)
    valueText.Size = UDim2.new(1, -34, 1, 0)
    valueText.BackgroundTransparency = 1
    valueText.Text = tostring(Settings[settingKey])
    valueText.TextColor3 = Theme.TextWhite
    valueText.Font = Enum.Font.Gotham
    valueText.TextSize = 12
    valueText.TextXAlignment = Enum.TextXAlignment.Left
    valueText.Parent = box

    local chevron = Instance.new("TextLabel")
    chevron.AnchorPoint = Vector2.new(1, 0.5)
    chevron.Position = UDim2.new(1, -10, 0.5, 0)
    chevron.Size = UDim2.fromOffset(16, 14)
    chevron.BackgroundTransparency = 1
    chevron.Text = "<>"
    chevron.TextColor3 = Theme.AccentHover
    chevron.Font = Enum.Font.RobotoMono
    chevron.TextSize = 10
    chevron.Parent = box

    box.MouseEnter:Connect(function()
        TweenService:Create(boxStroke, TweenInfo.new(0.12), { Color = Theme.Accent }):Play()
    end)
    box.MouseLeave:Connect(function()
        TweenService:Create(boxStroke, TweenInfo.new(0.12), { Color = Theme.BorderSub }):Play()
    end)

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

    return row
end

local function addColorPicker(parent, order, labelText, settingKey, onChange)
    local row = styleRowCard(parent, order, 36)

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
    btn.Size = UDim2.fromOffset(108, 22)
    btn.BackgroundTransparency = 1
    btn.Text = ""
    btn.Parent = row

    local hexLabel = Instance.new("TextLabel")
    hexLabel.Size = UDim2.new(1, -22, 1, 0)
    hexLabel.BackgroundTransparency = 1
    hexLabel.TextColor3 = Theme.TextHex
    hexLabel.Font = Enum.Font.RobotoMono
    hexLabel.TextSize = 11
    hexLabel.TextXAlignment = Enum.TextXAlignment.Right
    hexLabel.Parent = btn

    local swatch = Instance.new("Frame")
    swatch.AnchorPoint = Vector2.new(1, 0.5)
    swatch.Position = UDim2.new(1, 0, 0.5, 0)
    swatch.Size = UDim2.fromOffset(15, 15)
    swatch.BorderSizePixel = 0
    swatch.Parent = btn
    addCorner(swatch, 4)
    local swatchStroke = addStroke(swatch, Theme.Border, 1)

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

    btn.MouseEnter:Connect(function()
        TweenService:Create(swatchStroke, TweenInfo.new(0.12), { Color = Theme.TextWhite }):Play()
    end)
    btn.MouseLeave:Connect(function()
        TweenService:Create(swatchStroke, TweenInfo.new(0.12), { Color = Theme.Border }):Play()
    end)

    btn.MouseButton1Click:Connect(function()
        idx = (idx % #ColorPalette) + 1
        Settings[settingKey] = ColorPalette[idx]
        refresh()
        scheduleSave()
        if onChange then onChange(Settings[settingKey]) end
    end)

    refresh()
    return row
end

local function addInfoRow(parent, order, leftText, rightText)
    local row = styleRowCard(parent, order, 32, 0.68)

    local l = Instance.new("TextLabel")
    l.Size = UDim2.new(0.6, 0, 1, 0)
    l.BackgroundTransparency = 1
    l.Text = leftText
    l.TextColor3 = Theme.TextMuted
    l.Font = Enum.Font.Gotham
    l.TextSize = 12
    l.TextXAlignment = Enum.TextXAlignment.Left
    l.Parent = row

    local r = Instance.new("TextLabel")
    r.Size = UDim2.new(0.4, 0, 1, 0)
    r.Position = UDim2.fromScale(0.6, 0)
    r.BackgroundTransparency = 1
    r.Text = rightText
    r.TextColor3 = Theme.TextWhite
    r.Font = Enum.Font.RobotoMono
    r.TextSize = 11
    r.TextXAlignment = Enum.TextXAlignment.Right
    r.Parent = row

    return r
end

local function addTextInput(parent, order, commentText, settingKey, placeholderText, onCommit)
    local row = styleRowCard(parent, order, 60)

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

    local boxFrame = Instance.new("Frame")
    boxFrame.Position = UDim2.fromOffset(0, 23)
    boxFrame.Size = UDim2.new(1, 0, 0, 28)
    boxFrame.BackgroundColor3 = Color3.fromRGB(10, 7, 16)
    boxFrame.BorderSizePixel = 0
    boxFrame.Parent = row
    addCorner(boxFrame, 5)
    local boxStroke = addStroke(boxFrame, Theme.BorderSub, 1)

    local tb = Instance.new("TextBox")
    tb.Position = UDim2.fromOffset(10, 0)
    tb.Size = UDim2.new(1, -20, 1, 0)
    tb.BackgroundTransparency = 1
    tb.Text = tostring(Settings[settingKey] or "")
    tb.PlaceholderText = placeholderText or ""
    tb.PlaceholderColor3 = Theme.TextDim
    tb.TextColor3 = Theme.TextWhite
    tb.Font = Enum.Font.RobotoMono
    tb.TextSize = 11
    tb.TextXAlignment = Enum.TextXAlignment.Left
    tb.ClearTextOnFocus = false
    tb.ClipsDescendants = true
    tb.Parent = boxFrame

    tb.Focused:Connect(function()
        TweenService:Create(boxStroke, TweenInfo.new(0.12), { Color = Theme.Accent }):Play()
    end)
    tb.FocusLost:Connect(function()
        TweenService:Create(boxStroke, TweenInfo.new(0.12), { Color = Theme.BorderSub }):Play()
        local cleaned = string.gsub(tb.Text or "", "^%s*(.-)%s*$", "%1")
        tb.Text = cleaned
        if Settings[settingKey] ~= cleaned then
            Settings[settingKey] = cleaned
            scheduleSave()
            if onCommit then onCommit(cleaned) end
        end
    end)

    return row
end

local function addKeybind(parent, order, labelText, settingKey, onChange)
    local row = styleRowCard(parent, order, 36)

    local label = Instance.new("TextLabel")
    label.Size = UDim2.new(1, -110, 1, 0)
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
    btn.Size = UDim2.fromOffset(96, 22)
    btn.BackgroundColor3 = Theme.ToggleOff
    btn.Text = formatBindName(Settings[settingKey])
    btn.TextColor3 = Theme.TextWhite
    btn.Font = Enum.Font.RobotoMono
    btn.TextSize = 11
    btn.AutoButtonColor = false
    btn.Parent = row
    addCorner(btn, 5)
    local btnStroke = addStroke(btn, Theme.ToggleBdr, 1)

    local function refresh()
        local isListening = (activeKeybindPicker and activeKeybindPicker.SettingKey == settingKey)
        if isListening then
            btn.Text = "PRESS KEY"
            btn.TextColor3 = Theme.AccentDark
            btn.BackgroundColor3 = Theme.Accent
            btnStroke.Color = Theme.AccentHover
        else
            local val = Settings[settingKey]
            local hasBind = (type(val) == "string" and val ~= "" and val ~= "None")
            btn.Text = formatBindName(val)
            btn.TextColor3 = hasBind and Theme.TextWhite or Theme.TextDim
            btn.BackgroundColor3 = Theme.ToggleOff
            btnStroke.Color = hasBind and Theme.Border or Theme.ToggleBdr
        end
    end

    btn.MouseButton1Click:Connect(function()
        if activeKeybindPicker and activeKeybindPicker.SettingKey == settingKey then
            activeKeybindPicker = nil
            refresh()
            return
        end
        if activeKeybindPicker then
            local prev = activeKeybindPicker
            activeKeybindPicker = nil
            prev.Refresh()
        end
        task.defer(function()
            if isShutdown or not btn.Parent then return end
            activeKeybindPicker = {
                SettingKey = settingKey,
                Refresh = refresh,
                Set = function(bindName)
                    Settings[settingKey] = bindName
                    activeKeybindPicker = nil
                    refresh()
                    scheduleSave()
                    if onChange then onChange(bindName) end
                end,
                Cancel = function()
                    activeKeybindPicker = nil
                    refresh()
                end,
            }
            refresh()
        end)
    end)

    refresh()
    keybindRefreshers[settingKey] = refresh
    addRowDivider(parent, order + 1)
    return row
end

-- ── BUILD TABS & PAGES (ALL FEATURES PRESERVED) ────────────────────────────
local AimbotPage  = createPage("// aimbot")
local TriggerPage = createPage("// triggerbot")
local ESPPage     = createPage("// players")
local VisualsPage = createPage("// visuals")
local MiscPage    = createPage("// menu")

-- Aimbot Page
addToggle(AimbotPage, 10, "Enabled", "Aimbot")
local AimbotToggleInfo
addKeybind(AimbotPage, 12, "Toggle key", "AimbotToggleKey", function(bindName)
    if AimbotToggleInfo then
        AimbotToggleInfo.Text = formatBindName(bindName)
    end
end)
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
addToggle(AimbotPage, 65, "FOV fill", "FOVFill")
addSlider(AimbotPage, 68, "FOV fill opacity", "FOVFillOpacity", 0, 1, 0.05, function(v)
    return math.floor(v * 100 + 0.5) .. "%"
end)
addColorPicker(AimbotPage, 70, "FOV color", "FOVColor")

-- Triggerbot Page
addToggle(TriggerPage, 10, "Enabled", "TriggerBot")
local TriggerToggleInfo
addKeybind(TriggerPage, 12, "Toggle key", "TriggerToggleKey", function(bindName)
    if TriggerToggleInfo then
        TriggerToggleInfo.Text = formatBindName(bindName)
    end
end)
addToggle(TriggerPage, 15, "Team check", "TriggerTeamCheck")
addDropdown(TriggerPage, 20, "// activation mode", "TriggerMode", { "Always", "Hold (Alt)", "Hold (RMB)" })
addDropdown(TriggerPage, 30, "// target hitbox", "TriggerTarget", { "Any", "Head", "Torso" })
addSlider(TriggerPage, 40, "Reaction delay", "TriggerDelay", 0, 0.5, 0.01, function(v)
    return math.floor(v * 1000 + 0.5) .. " ms"
end)
addSlider(TriggerPage, 50, "Fire cooldown", "TriggerCooldown", 0.02, 1, 0.02, function(v)
    return math.floor(v * 1000 + 0.5) .. " ms"
end)
addSlider(TriggerPage, 60, "Max distance", "TriggerMaxDistance", 25, 2000, 25, function(v)
    return v .. " studs"
end)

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

-- Misc Page (Menu Theme Song: pause/resume on menu close/open + Utility)
local DEFAULT_THEME_SONG_ID = "1843270078" -- Safe fallback ID if no local Douchebag audio or custom ID is provided
local musicSound = nil
local musicActiveSource = nil
local musicPausedPosition = 0
local musicPlayToken = 0
local MusicStatusInfo = nil

pauseMusicPlayer = function()
    musicPlayToken += 1
    if musicSound and musicSound.Parent then
        pcall(function()
            if musicSound.TimePosition and musicSound.TimePosition > 0 then
                musicPausedPosition = musicSound.TimePosition
            end
            musicSound:Pause()
        end)
    end
    if MusicStatusInfo then
        MusicStatusInfo.Text = Settings.ThemeSongEnabled and "paused (menu closed)" or "off"
        MusicStatusInfo.TextColor3 = Theme.TextMuted
    end
end

stopMusicPlayer = function()
    musicPlayToken += 1
    musicPausedPosition = 0
    if musicSound then
        pcall(function()
            musicSound:Stop()
            musicSound:Destroy()
        end)
        musicSound = nil
    end
    musicActiveSource = nil
    if MusicStatusInfo then
        MusicStatusInfo.Text = Settings.ThemeSongEnabled and "standby (menu closed)" or "off"
        MusicStatusInfo.TextColor3 = Theme.TextMuted
    end
end

local function findLocalMusicAsset()
    local assetFn = getcustomasset or getsynasset or (syn and syn.getsynasset)
    if type(assetFn) == "function" and type(isfile) == "function" then
        local candidates = {
            { Path = CONFIG_FOLDER .. "/douchebag.mp3", Label = "Douchebag" },
            { Path = CONFIG_FOLDER .. "/douchebag.ogg", Label = "Douchebag" },
            { Path = CONFIG_FOLDER .. "/music.mp3",     Label = "local" },
            { Path = CONFIG_FOLDER .. "/music.ogg",     Label = "local" },
            { Path = CONFIG_FOLDER .. "/music.wav",     Label = "local" },
            { Path = "douchebag.mp3",                   Label = "Douchebag" },
            { Path = "EspadaScriptZ_music.mp3",         Label = "local" },
            { Path = "EspadaScriptZ_music.ogg",         Label = "local" },
        }
        for _, entry in ipairs(candidates) do
            local okExists, exists = pcall(isfile, entry.Path)
            if okExists and exists then
                local okAsset, assetUrl = pcall(assetFn, entry.Path)
                if okAsset and type(assetUrl) == "string" and assetUrl ~= "" then
                    return assetUrl, entry.Label
                end
            end
        end
    end
    return nil, nil
end

local function resolveMusicAsset()
    local rawId = tostring(Settings.MusicSoundId or "")
    local digits = string.match(rawId, "%d+")
    if digits and #digits >= 4 and digits ~= DEFAULT_THEME_SONG_ID then
        return "rbxassetid://" .. digits, "id"
    end

    local localUrl, localLabel = findLocalMusicAsset()
    if localUrl then
        return localUrl, localLabel
    end

    if digits == DEFAULT_THEME_SONG_ID then
        return "rbxassetid://" .. DEFAULT_THEME_SONG_ID, "fallback"
    end

    return "rbxassetid://" .. DEFAULT_THEME_SONG_ID, "fallback"
end

syncMusicPlayer = function(forceReload)
    if isShutdown or not isAuthenticated or not Settings.ThemeSongEnabled then
        stopMusicPlayer()
        return
    end
    if not menuOpen then
        pauseMusicPlayer()
        return
    end

    local assetUrl, sourceKind = resolveMusicAsset()
    if not musicSound or not musicSound.Parent then
        musicSound = Instance.new("Sound")
        musicSound.Name = "EspadaScriptZTheme"
        musicSound.Looped = true
        musicSound.Parent = SoundService
        forceReload = true
    end

    musicSound.Volume = math.clamp(tonumber(Settings.MusicVolume) or 0.5, 0, 1)
    if forceReload or musicActiveSource ~= assetUrl then
        musicPausedPosition = 0
        musicActiveSource = assetUrl
        musicSound.SoundId = assetUrl
        pcall(function()
            musicSound:Play()
        end)

        musicPlayToken += 1
        local myToken = musicPlayToken
        if MusicStatusInfo then
            MusicStatusInfo.Text = "loading (" .. sourceKind .. ")..."
            MusicStatusInfo.TextColor3 = Theme.TextMuted
        end

        task.spawn(function()
            pcall(function()
                game:GetService("ContentProvider"):PreloadAsync({ musicSound })
            end)
            if isShutdown or not isAuthenticated or not menuOpen or not Settings.ThemeSongEnabled or myToken ~= musicPlayToken then
                return
            end
            if musicSound and musicSound.Parent then
                if not musicSound.IsPlaying then
                    pcall(function() musicSound:Play() end)
                end
                if musicSound.IsLoaded or musicSound.TimeLength > 0 then
                    if MusicStatusInfo then
                        MusicStatusInfo.Text = "playing (" .. sourceKind .. ")"
                        MusicStatusInfo.TextColor3 = Theme.AccentHover
                    end
                    return
                end
            end
        end)

        task.spawn(function()
            local waited = 0
            while waited < 8 do
                if isShutdown or not isAuthenticated or not menuOpen or not Settings.ThemeSongEnabled or myToken ~= musicPlayToken then
                    return
                end
                if musicSound and musicSound.Parent and (musicSound.IsLoaded or musicSound.TimeLength > 0) then
                    if not musicSound.IsPlaying then
                        pcall(function() musicSound:Play() end)
                    end
                    if MusicStatusInfo then
                        MusicStatusInfo.Text = "playing (" .. sourceKind .. ")"
                        MusicStatusInfo.TextColor3 = Theme.AccentHover
                    end
                    return
                end
                waited += 0.25
                task.wait(0.25)
            end
            if not isShutdown and isAuthenticated and menuOpen and Settings.ThemeSongEnabled and myToken == musicPlayToken then
                if MusicStatusInfo then
                    MusicStatusInfo.Text = "audio blocked in game"
                    MusicStatusInfo.TextColor3 = Theme.Error
                end
            end
        end)
    else
        pcall(function()
            if musicPausedPosition > 0 and math.abs(musicSound.TimePosition - musicPausedPosition) > 0.25 then
                musicSound.TimePosition = musicPausedPosition
            end
            musicSound:Resume()
            if not musicSound.IsPlaying then
                musicSound:Play()
            end
        end)
        if MusicStatusInfo then
            local ready = (musicSound.IsLoaded or musicSound.TimeLength > 0)
            MusicStatusInfo.Text = ready and ("playing (" .. sourceKind .. ")") or ("loading (" .. sourceKind .. ")...")
            MusicStatusInfo.TextColor3 = ready and Theme.AccentHover or Theme.TextMuted
        end
    end
end

addToggle(MiscPage, 10, "Menu theme song", "ThemeSongEnabled", function()
    if isAuthenticated then
        syncMusicPlayer()
    end
end)
addSlider(MiscPage, 12, "Theme song volume", "MusicVolume", 0, 1, 0.05, function(v)
    return math.floor(v * 100 + 0.5) .. "%"
end, function(v)
    if musicSound then
        musicSound.Volume = math.clamp(v, 0, 1)
    end
end)
addTextInput(MiscPage, 14, "// theme song id (or drop douchebag.mp3 in EspadaScriptZ/)", "MusicSoundId", "paste roblox audio id...", function()
    if isAuthenticated and Settings.ThemeSongEnabled and menuOpen then
        syncMusicPlayer(true)
    end
end)
MusicStatusInfo = addInfoRow(MiscPage, 16, "Theme status", Settings.ThemeSongEnabled and "ready" or "off")
addToggle(MiscPage, 25, "Potato graphics", "PotatoGraphics", function(enabled)
    if isAuthenticated then
        setPotatoGraphics(enabled)
    end
end)
addInfoRow(MiscPage, 30, "Menu key", "F1")
AimbotToggleInfo = addInfoRow(MiscPage, 35, "Aimbot toggle", formatBindName(Settings.AimbotToggleKey))
addInfoRow(MiscPage, 40, "Aim hold key", "RMB")
TriggerToggleInfo = addInfoRow(MiscPage, 42, "Trigger toggle", formatBindName(Settings.TriggerToggleKey))
addInfoRow(MiscPage, 44, "Trigger hold key", "ALT / AUTO")
addInfoRow(MiscPage, 45, "Shutdown key", "END")
addInfoRow(MiscPage, 50, "Auto save", hasFileIO and "File" or "Session")
local SessionInfoLabel = addInfoRow(MiscPage, 55, "Session", "locked")

-- ── NAVIGATION (FLAT SIDEBAR) ──────────────────────────────────────────────
local Tabs = {
    { Name = "Aimbot",  Section = "// combat",  Page = AimbotPage },
    { Name = "Trigger", Section = "// combat",  Page = TriggerPage },
    { Name = "ESP",     Section = "// combat",  Page = ESPPage },
    { Name = "Visuals", Section = "// render",  Page = VisualsPage },
    { Name = "Misc",    Section = "// utility", Page = MiscPage },
}

local tabWidgets = {}

local currentTabIndex = 1
local function selectTab(index)
    currentTabIndex = index
    for i, tab in ipairs(Tabs) do
        local isCurrent = (i == index)
        tab.Page.Visible = isCurrent

        local w = tabWidgets[i]
        TweenService:Create(w.Label, TweenInfo.new(0.14), {
            TextColor3 = isCurrent and Theme.TextWhite or Theme.TextMuted,
        }):Play()
        w.AccentBar.Visible = isCurrent
        TweenService:Create(w.Btn, TweenInfo.new(0.14), {
            BackgroundColor3 = isCurrent and Theme.BgTabOn or Theme.BgSub,
            BackgroundTransparency = isCurrent and 0 or 1,
        }):Play()
        TweenService:Create(w.Stroke, TweenInfo.new(0.14), {
            Transparency = isCurrent and 0.25 or 1,
        }):Play()
    end

    local active = Tabs[index]
    ActiveSectionTitle.Text = active.Name
    SidebarComment.Text = active.Section

    task.spawn(function()
        ContentHost.Position = UDim2.fromOffset(112, BodyTop)
        task.wait(0.03)
        if isShutdown or not ContentHost.Parent then return end
        ContentHost.Position = UDim2.fromOffset(118, BodyTop)
        task.wait(0.03)
        if isShutdown or not ContentHost.Parent then return end
        ContentHost.Position = UDim2.fromOffset(115, BodyTop)
    end)
end

for i, tab in ipairs(Tabs) do
    local sBtn = Instance.new("TextButton")
    sBtn.Size = UDim2.new(1, -12, 0, 32)
    sBtn.Position = UDim2.fromOffset(6, 28 + (i - 1) * 35)
    sBtn.BackgroundColor3 = Theme.BgSub
    sBtn.BackgroundTransparency = 1
    sBtn.Text = ""
    sBtn.AutoButtonColor = false
    sBtn.ClipsDescendants = true
    sBtn.Parent = Sidebar
    addCorner(sBtn, 6)

    local sStroke = addStroke(sBtn, Theme.Border, 1)
    sStroke.Transparency = 1

    local accentBar = Instance.new("Frame")
    accentBar.Position = UDim2.fromOffset(0, 5)
    accentBar.Size = UDim2.new(0, 3, 1, -10)
    accentBar.BackgroundColor3 = Color3.new(1, 1, 1)
    accentBar.BorderSizePixel = 0
    accentBar.Visible = false
    accentBar.Parent = sBtn
    addCorner(accentBar, 99)
    applyAccentGradient(accentBar, 90)

    local sLabel = Instance.new("TextLabel")
    sLabel.Position = UDim2.fromOffset(11, 0)
    sLabel.Size = UDim2.new(1, -14, 1, 0)
    sLabel.BackgroundTransparency = 1
    sLabel.Text = tab.Name
    sLabel.TextColor3 = Theme.TextMuted
    sLabel.Font = Enum.Font.GothamMedium
    sLabel.TextSize = 12
    sLabel.TextXAlignment = Enum.TextXAlignment.Left
    sLabel.Parent = sBtn

    sBtn.MouseEnter:Connect(function()
        if currentTabIndex ~= i then
            TweenService:Create(sBtn, TweenInfo.new(0.12), {
                BackgroundColor3 = Theme.BgElevated,
                BackgroundTransparency = 0.45,
            }):Play()
            TweenService:Create(sLabel, TweenInfo.new(0.12), { TextColor3 = Theme.TextWhite }):Play()
        end
    end)
    sBtn.MouseLeave:Connect(function()
        if currentTabIndex ~= i then
            TweenService:Create(sBtn, TweenInfo.new(0.14), {
                BackgroundColor3 = Theme.BgSub,
                BackgroundTransparency = 1,
            }):Play()
            TweenService:Create(sLabel, TweenInfo.new(0.14), { TextColor3 = Theme.TextMuted }):Play()
        end
    end)

    sBtn.MouseButton1Click:Connect(function()
        selectTab(i)
    end)

    tabWidgets[i] = { Btn = sBtn, Stroke = sStroke, AccentBar = accentBar, Label = sLabel }
end

selectTab(1)

-- ── SPINNING FOV CIRCLE (FILL + 3 PURPLE SPINNING CIRCLES) ──────────────────
local FOVCircle = Instance.new("Frame")
FOVCircle.Name = "FOVCircle"
FOVCircle.AnchorPoint = Vector2.new(0.5, 0.5)
FOVCircle.BackgroundColor3 = Settings.FOVColor
FOVCircle.BackgroundTransparency = Settings.FOVFill and (1 - Settings.FOVFillOpacity) or 1
FOVCircle.BorderSizePixel = 0
FOVCircle.Visible = false
FOVCircle.ZIndex = 2
FOVCircle.Parent = Gui
Instance.new("UICorner", FOVCircle).CornerRadius = UDim.new(1, 0)

local circleStroke = Instance.new("UIStroke")
circleStroke.Color = Settings.FOVColor
circleStroke.Thickness = 1.5
circleStroke.Parent = FOVCircle

local fovSweepGradient = Instance.new("UIGradient")
fovSweepGradient.Transparency = NumberSequence.new({
    NumberSequenceKeypoint.new(0.00, 0.00),
    NumberSequenceKeypoint.new(0.20, 0.78),
    NumberSequenceKeypoint.new(0.45, 0.15),
    NumberSequenceKeypoint.new(0.50, 0.00),
    NumberSequenceKeypoint.new(0.70, 0.78),
    NumberSequenceKeypoint.new(0.95, 0.15),
    NumberSequenceKeypoint.new(1.00, 0.00),
})
fovSweepGradient.Parent = circleStroke

-- 3 glowing purple circles evenly spaced (0, 120, 240 deg) spinning around the FOV ring
local fovOrbitGradients = {}
for i = 1, 3 do
    local ang = math.rad((i - 1) * 120)

    local orb = Instance.new("Frame")
    orb.AnchorPoint = Vector2.new(0.5, 0.5)
    orb.Position = UDim2.fromScale(0.5 + 0.5 * math.cos(ang), 0.5 + 0.5 * math.sin(ang))
    orb.Size = UDim2.fromOffset(13, 13)
    orb.BackgroundColor3 = Color3.fromRGB(10, 6, 18)
    orb.BackgroundTransparency = 0.2
    orb.BorderSizePixel = 0
    orb.ZIndex = 3
    orb.Parent = FOVCircle
    Instance.new("UICorner", orb).CornerRadius = UDim.new(1, 0)

    local orbStroke = addStroke(orb, Theme.PurpleGlow, 1.75)
    local orbGrad = Instance.new("UIGradient")
    orbGrad.Transparency = NumberSequence.new({
        NumberSequenceKeypoint.new(0.00, 0.00),
        NumberSequenceKeypoint.new(0.35, 0.75),
        NumberSequenceKeypoint.new(0.50, 0.00),
        NumberSequenceKeypoint.new(0.85, 0.75),
        NumberSequenceKeypoint.new(1.00, 0.00),
    })
    orbGrad.Parent = orbStroke
    table.insert(fovOrbitGradients, orbGrad)

    local orbCore = Instance.new("Frame")
    orbCore.AnchorPoint = Vector2.new(0.5, 0.5)
    orbCore.Position = UDim2.fromScale(0.5, 0.5)
    orbCore.Size = UDim2.fromOffset(5, 5)
    orbCore.BackgroundColor3 = Theme.PurpleGlow
    orbCore.BorderSizePixel = 0
    orbCore.ZIndex = 4
    orbCore.Parent = orb
    Instance.new("UICorner", orbCore).CornerRadius = UDim.new(1, 0)

    local orbSpark = Instance.new("Frame")
    orbSpark.AnchorPoint = Vector2.new(0.5, 0.5)
    orbSpark.Position = UDim2.fromScale(0.5, 0.5)
    orbSpark.Size = UDim2.fromOffset(2, 2)
    orbSpark.BackgroundColor3 = Color3.fromRGB(238, 220, 255)
    orbSpark.BorderSizePixel = 0
    orbSpark.ZIndex = 5
    orbSpark.Parent = orbCore
    Instance.new("UICorner", orbSpark).CornerRadius = UDim.new(1, 0)
end

-- ── ESP OBJECTS (2D BOX + SIDE HP BAR + SKELETON + STYLED GLITCH NAME + TRACER)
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
    if isShutdown or not isAuthenticated or player == LocalPlayer or Objects[player] then return end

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

    -- Vertical HP bar beside the character (purple & black)
    local healthBg = Instance.new("Frame")
    healthBg.BackgroundColor3 = Color3.fromRGB(8, 6, 12)
    healthBg.BackgroundTransparency = 0.2
    healthBg.BorderSizePixel = 0
    healthBg.Visible = false
    healthBg.Parent = ESPContainer
    addStroke(healthBg, Color3.new(0, 0, 0), 1)

    local healthFill = Instance.new("Frame")
    healthFill.AnchorPoint = Vector2.new(0, 1)
    healthFill.Position = UDim2.fromScale(0, 1)
    healthFill.Size = UDim2.fromScale(1, 1)
    healthFill.BackgroundColor3 = Color3.new(1, 1, 1)
    healthFill.BorderSizePixel = 0
    healthFill.Parent = healthBg
    applyAccentGradient(healthFill, 90)

    local skeletonLines = {}
    for i = 1, MAX_SKELETON_LINES do
        skeletonLines[i] = createLineFrame(ESPContainer)
    end

    -- Menu-styled Name + Distance ESP Pill inside BillboardGui
    local billboard = Instance.new("BillboardGui")
    billboard.Size = UDim2.fromOffset(280, 40)
    billboard.StudsOffset = Vector3.new(0, 3.1, 0)
    billboard.AlwaysOnTop = true
    billboard.LightInfluence = 0
    billboard.ResetOnSpawn = false
    billboard.Enabled = false
    billboard.Parent = Gui

    local initialName = player.DisplayName

    -- Hidden sizer outside the pill so NameBox keeps an exact non-jittering width
    local nameSizer = Instance.new("TextLabel")
    nameSizer.Size = UDim2.fromOffset(260, 16)
    nameSizer.BackgroundTransparency = 1
    nameSizer.Text = initialName
    nameSizer.TextTransparency = 1
    nameSizer.TextSize = 11
    nameSizer.TextXAlignment = Enum.TextXAlignment.Left
    nameSizer.Parent = billboard
    applySciFiFont(nameSizer, Enum.FontWeight.Bold)

    local pill = Instance.new("Frame")
    pill.AnchorPoint = Vector2.new(0.5, 0.5)
    pill.Position = UDim2.fromScale(0.5, 0.5)
    pill.Size = UDim2.fromOffset(0, 22)
    pill.AutomaticSize = Enum.AutomaticSize.X
    pill.BackgroundColor3 = Theme.BgTopFoot
    pill.BackgroundTransparency = 0.14
    pill.BorderSizePixel = 0
    pill.Parent = billboard
    addCorner(pill, 4)
    addStroke(pill, Theme.Border, 1)

    local pillLayout = Instance.new("UIListLayout")
    pillLayout.FillDirection = Enum.FillDirection.Horizontal
    pillLayout.VerticalAlignment = Enum.VerticalAlignment.Center
    pillLayout.Padding = UDim.new(0, 6)
    pillLayout.SortOrder = Enum.SortOrder.LayoutOrder
    pillLayout.Parent = pill

    local pillPad = Instance.new("UIPadding")
    pillPad.PaddingLeft = UDim.new(0, 6)
    pillPad.PaddingRight = UDim.new(0, 6)
    pillPad.Parent = pill

    local accentBar = Instance.new("Frame")
    accentBar.Size = UDim2.fromOffset(2, 12)
    accentBar.BackgroundColor3 = Theme.PurpleGlow
    accentBar.BorderSizePixel = 0
    accentBar.LayoutOrder = 1
    accentBar.Parent = pill
    addCorner(accentBar, 99)

    local nameBox = Instance.new("Frame")
    nameBox.Size = UDim2.fromOffset(math.max(24, math.ceil(nameSizer.TextBounds.X) + 4), 16)
    nameBox.BackgroundTransparency = 1
    nameBox.LayoutOrder = 2
    nameBox.Parent = pill

    local function makeNameText(textParent, color, yOff, strokeAlpha, zIdx)
        local lbl = Instance.new("TextLabel")
        lbl.Position = UDim2.fromOffset(0, yOff or 0)
        lbl.Size = UDim2.new(1, 0, 0, 16)
        lbl.BackgroundTransparency = 1
        lbl.Text = initialName
        lbl.TextColor3 = color
        lbl.TextStrokeColor3 = Color3.new(0, 0, 0)
        lbl.TextStrokeTransparency = strokeAlpha
        lbl.TextSize = 11
        lbl.TextXAlignment = Enum.TextXAlignment.Left
        lbl.ZIndex = zIdx
        lbl.Parent = textParent
        applySciFiFont(lbl, Enum.FontWeight.Bold)
        return lbl
    end

    local nameGhost = makeNameText(nameBox, Theme.PurpleGlow, 0, 1, 1)
    nameGhost.TextTransparency = 0.35
    nameGhost.Visible = false

    local nameMain = makeNameText(nameBox, Theme.TextWhite, 0, 0.4, 2)

    local nameSliceClip = Instance.new("Frame")
    nameSliceClip.Position = UDim2.fromOffset(0, 5)
    nameSliceClip.Size = UDim2.new(1, 0, 0, 4)
    nameSliceClip.BackgroundTransparency = 1
    nameSliceClip.ClipsDescendants = true
    nameSliceClip.Visible = false
    nameSliceClip.ZIndex = 3
    nameSliceClip.Parent = nameBox
    local nameSliceLbl = makeNameText(nameSliceClip, Color3.fromRGB(195, 110, 255), -5, 1, 3)

    local sep = Instance.new("Frame")
    sep.Size = UDim2.fromOffset(1, 10)
    sep.BackgroundColor3 = Theme.Border
    sep.BorderSizePixel = 0
    sep.LayoutOrder = 3
    sep.Parent = pill

    local distLabel = Instance.new("TextLabel")
    distLabel.Size = UDim2.fromOffset(0, 15)
    distLabel.AutomaticSize = Enum.AutomaticSize.X
    distLabel.BackgroundColor3 = Theme.BgElevated
    distLabel.BorderSizePixel = 0
    distLabel.Text = ""
    distLabel.TextColor3 = Theme.TextMuted
    distLabel.Font = Enum.Font.RobotoMono
    distLabel.TextSize = 10
    distLabel.LayoutOrder = 4
    distLabel.Parent = pill
    addCorner(distLabel, 3)
    addStroke(distLabel, Theme.BorderSub, 1)

    local distPad = Instance.new("UIPadding")
    distPad.PaddingLeft = UDim.new(0, 4)
    distPad.PaddingRight = UDim.new(0, 4)
    distPad.Parent = distLabel

    local tracer = createLineFrame(ESPContainer)

    Objects[player] = {
        Box = box,
        BoxStroke = boxStroke,
        HealthBg = healthBg,
        HealthFill = healthFill,
        SkeletonLines = skeletonLines,
        Billboard = billboard,
        NameSizer = nameSizer,
        NameBox = nameBox,
        NameMain = nameMain,
        NameGhost = nameGhost,
        NameSliceClip = nameSliceClip,
        NameSliceLbl = nameSliceLbl,
        Sep = sep,
        DistLabel = distLabel,
        LastName = initialName,
        GlitchOffset = math.random(0, 12),
        Tracer = tracer
    }
end

local function hidePlayerESP(obj)
    obj.Box.Visible = false
    obj.HealthBg.Visible = false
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
    obj.HealthBg:Destroy()
    obj.Billboard:Destroy()
    obj.Tracer:Destroy()
    for _, line in ipairs(obj.SkeletonLines) do
        line:Destroy()
    end
    Objects[player] = nil
end

-- ── SHUTDOWN ───────────────────────────────────────────────────────────────
local function shutdownCheat()
    if isShutdown then return end
    isShutdown = true
    Aiming = false
    TriggerKeyHeld = false
    triggerHoverStart = nil
    if triggerClickActive and releaseMouse1 then
        triggerClickActive = false
        pcall(releaseMouse1)
    end
    activeSlider = nil
    cancelMenuTweens()

    if pendingSave then
        saveToken += 1
        pendingSave = false
        saveSettings()
    end

    if featuresActivated and Settings.PotatoGraphics then
        setPotatoGraphics(false)
    end
    stopMusicPlayer()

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

-- ── TARGET FILTER & TRIGGERBOT HELPERS ─────────────────────────────────────
local TEAM_ATTR_KEYS = { "Team", "TeamId", "TeamID", "TeamName", "Faction", "Squad", "Side" }

local function isValidTeamValue(val)
    local t = typeof(val)
    if t == "string" then
        return val ~= ""
    end
    return t == "number" or t == "Instance" or t == "BrickColor" or t == "Color3"
end

local function getCustomTeamValue(player)
    if not player then return nil end

    for _, key in ipairs(TEAM_ATTR_KEYS) do
        local attr = player:GetAttribute(key)
        if isValidTeamValue(attr) then
            return attr
        end
    end

    local char = player.Character
    if char then
        for _, key in ipairs(TEAM_ATTR_KEYS) do
            local attr = char:GetAttribute(key)
            if isValidTeamValue(attr) then
                return attr
            end
        end
    end

    for _, key in ipairs(TEAM_ATTR_KEYS) do
        local valObj = player:FindFirstChild(key)
        if valObj and valObj:IsA("ValueBase") and isValidTeamValue(valObj.Value) then
            return valObj.Value
        end
        if char then
            local charValObj = char:FindFirstChild(key)
            if charValObj and charValObj:IsA("ValueBase") and isValidTeamValue(charValObj.Value) then
                return charValObj.Value
            end
        end
    end

    return nil
end

local function isTeammate(player)
    if not player or player == LocalPlayer then return false end

    -- 1. Standard Roblox Team object comparison (reference, name, or TeamColor)
    if LocalPlayer.Team ~= nil and player.Team ~= nil then
        if player.Team == LocalPlayer.Team then
            return true
        end
        if player.Team.Name == LocalPlayer.Team.Name
            or player.Team.TeamColor == LocalPlayer.Team.TeamColor then
            return true
        end
    end

    -- 2. Non-neutral TeamColor comparison (for games that skip Team objects)
    if not LocalPlayer.Neutral and not player.Neutral then
        if player.TeamColor == LocalPlayer.TeamColor then
            return true
        end
    end

    -- 3. Custom team attributes / ValueBase objects on Player or Character
    local myCustomTeam = getCustomTeamValue(LocalPlayer)
    local theirCustomTeam = getCustomTeamValue(player)
    if myCustomTeam ~= nil and theirCustomTeam ~= nil and myCustomTeam == theirCustomTeam then
        return true
    end

    return false
end

local function isEnemy(player, checkTeam)
    if not player or player == LocalPlayer then return false end
    local shouldCheckTeam = (checkTeam ~= nil) and checkTeam or Settings.TeamCheck
    if shouldCheckTeam and isTeammate(player) then
        return false
    end
    return true
end

local function isValidTarget(player)
    if not isEnemy(player, Settings.TeamCheck) then return false end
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

local function getPlayerFromHit(hit)
    local current = hit
    while current and current ~= workspace do
        local player = Players:GetPlayerFromCharacter(current)
        if player then
            return player, current
        end
        current = current.Parent
    end
    return nil, nil
end

local function isValidTriggerPart(hit)
    local mode = Settings.TriggerTarget
    if mode == "Head" then
        return hit.Name == "Head"
    elseif mode == "Torso" then
        return hit.Name == "Torso"
            or hit.Name == "UpperTorso"
            or hit.Name == "LowerTorso"
    end
    return true
end

local function raycastTriggerTarget(camera, mousePosition)
    local unitRay = camera:ViewportPointToRay(mousePosition.X, mousePosition.Y)
    local direction = unitRay.Direction * Settings.TriggerMaxDistance

    local ignoreList = {}
    if LocalPlayer.Character then
        table.insert(ignoreList, LocalPlayer.Character)
    end

    local rayParams = RaycastParams.new()
    rayParams.FilterType = Enum.RaycastFilterType.Exclude
    rayParams.IgnoreWater = true

    for _ = 1, 5 do
        rayParams.FilterDescendantsInstances = ignoreList
        local result = workspace:Raycast(unitRay.Origin, direction, rayParams)
        if not result then
            return nil
        end

        local hit = result.Instance
        local targetPlayer, targetChar = getPlayerFromHit(hit)
        if targetPlayer and targetChar then
            if isEnemy(targetPlayer, Settings.TriggerTeamCheck) then
                local humanoid = targetChar:FindFirstChildOfClass("Humanoid")
                if humanoid and humanoid.Health > 0 and isValidTriggerPart(hit) then
                    return targetPlayer
                end
            end
            return nil
        end

        if not hit.CanCollide and hit.Transparency >= 0.95 then
            table.insert(ignoreList, hit)
        else
            return nil
        end
    end

    return nil
end

local function fireTriggerShot(mousePosition, myCharacter)
    if triggerClickActive then return end

    if pressMouse1 and releaseMouse1 then
        triggerClickActive = true
        pcall(pressMouse1)
        local holdDuration = math.min(0.02, Settings.TriggerCooldown * 0.5)
        task.delay(holdDuration, function()
            triggerClickActive = false
            if not isShutdown then
                pcall(releaseMouse1)
            end
        end)
        return
    end

    if clickMouse1 then
        pcall(clickMouse1)
        return
    end

    local tool = myCharacter and myCharacter:FindFirstChildOfClass("Tool")
    if tool then
        pcall(function()
            tool:Activate()
        end)
        return
    end

    if VirtualInputManager then
        triggerClickActive = true
        pcall(function()
            VirtualInputManager:SendMouseButtonEvent(mousePosition.X, mousePosition.Y, 0, true, game, 1)
        end)
        local holdDuration = math.min(0.02, Settings.TriggerCooldown * 0.5)
        task.delay(holdDuration, function()
            triggerClickActive = false
            if not isShutdown then
                pcall(function()
                    VirtualInputManager:SendMouseButtonEvent(mousePosition.X, mousePosition.Y, 0, false, game, 1)
                end)
            end
        end)
    end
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

    if activeKeybindPicker then
        if input.UserInputType == Enum.UserInputType.MouseMovement
            or input.UserInputType == Enum.UserInputType.MouseWheel
            or input.UserInputType == Enum.UserInputType.Touch then
            return
        end
        if input.KeyCode == Enum.KeyCode.Escape then
            activeKeybindPicker.Cancel()
            return
        elseif input.KeyCode == Enum.KeyCode.Backspace or input.KeyCode == Enum.KeyCode.Delete then
            activeKeybindPicker.Set("None")
            return
        elseif input.KeyCode == Enum.KeyCode.F1 or input.KeyCode == Enum.KeyCode.End then
            return
        elseif input.UserInputType == Enum.UserInputType.Keyboard and input.KeyCode ~= Enum.KeyCode.Unknown then
            activeKeybindPicker.Set(input.KeyCode.Name)
            return
        elseif input.UserInputType == Enum.UserInputType.MouseButton3
            or input.UserInputType == Enum.UserInputType.MouseButton4
            or input.UserInputType == Enum.UserInputType.MouseButton5 then
            activeKeybindPicker.Set(input.UserInputType.Name)
            return
        end
        return
    end

    if input.UserInputType == Enum.UserInputType.MouseButton2 then
        if isLoaded and isAuthenticated then
            Aiming = true
        end
    end
    if processed then return end
    if (input.KeyCode == Enum.KeyCode.LeftAlt or input.KeyCode == Enum.KeyCode.RightAlt)
        and isLoaded and isAuthenticated then
        TriggerKeyHeld = true
    end
    if isLoaded and isAuthenticated then
        if inputMatchesBind(input, Settings.AimbotToggleKey) then
            Settings.Aimbot = not Settings.Aimbot
            syncToggleUI("Aimbot")
            scheduleSave()
        end
        if inputMatchesBind(input, Settings.TriggerToggleKey) then
            Settings.TriggerBot = not Settings.TriggerBot
            syncToggleUI("TriggerBot")
            scheduleSave()
        end
    end
    if input.KeyCode == Enum.KeyCode.F1 and isLoaded and isAuthenticated then
        setMenuOpen(not menuOpen)
    elseif input.KeyCode == Enum.KeyCode.End then
        shutdownCheat()
    end
end))

trackConn(UserInputService.InputEnded:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton2 then
        Aiming = false
    elseif input.KeyCode == Enum.KeyCode.LeftAlt or input.KeyCode == Enum.KeyCode.RightAlt then
        TriggerKeyHeld = false
    end
end))

trackConn(UserInputService.WindowFocusReleased:Connect(function()
    Aiming = false
    TriggerKeyHeld = false
    triggerHoverStart = nil
    if activeKeybindPicker then
        activeKeybindPicker.Cancel()
    end
end))

-- ── POST-LOGIN FEATURE ACTIVATION ──────────────────────────────────────────
local function activateFeatures()
    if isShutdown then return end

    pcall(function()
        LocalPlayer.CameraMode = Enum.CameraMode.Classic
    end)

    if Settings.PotatoGraphics then
        setPotatoGraphics(true)
    end
    syncMusicPlayer()

    if not featuresActivated then
        featuresActivated = true
        for _, player in ipairs(Players:GetPlayers()) do
            createPlayer(player)
        end
        trackConn(Players.PlayerAdded:Connect(createPlayer))
        trackConn(Players.PlayerRemoving:Connect(removePlayer))
    end
end

-- ── LOGIN HANDLERS ─────────────────────────────────────────────────────────
local REQUIRED_PASSWORD = "VypersCheatz"
local maskedTargetUser = maskUsername(LocalPlayer.Name)
local isAutoTypingUser = false
local isAuthBusy = false

local function showLoginWindow(statusMsg)
    if isShutdown or not Gui.Parent or not LoginWindow.Parent then return end

    isAuthBusy = false
    isAutoTypingUser = false
    LoginBtn.Active = true
    LoginBtn.Text = "LOGIN"
    LoginBtn.BackgroundColor3 = Color3.new(1, 1, 1)
    UserStroke.Color = Theme.BorderSub
    PassStroke.Color = Theme.BorderSub
    PasswordBox.Text = ""
    refreshPasswordDisplay()
    LoginStatusText.Text = statusMsg or "status: awaiting auth"
    LoginStatusText.TextColor3 = Theme.TextDim
    SessionInfoLabel.Text = "locked"

    LoginScale.Scale = 0.94
    LoginWindow.Position = UDim2.fromScale(0.5, 0.5)
    LoginWindow.Visible = true
    TweenService:Create(
        LoginScale,
        TweenInfo.new(0.22, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
        { Scale = 1 }
    ):Play()

    -- Auto-type the masked Roblox username (first 3 letters after first char as *)
    task.spawn(function()
        isAutoTypingUser = true
        UsernameBox.Text = ""
        for i = 1, #maskedTargetUser do
            if isShutdown or not LoginWindow.Parent or not isAutoTypingUser then return end
            UsernameBox.Text = string.sub(maskedTargetUser, 1, i)
            task.wait(0.025)
        end
        isAutoTypingUser = false
        if not isShutdown and PasswordBox.Parent and LoginWindow.Visible then
            PasswordBox:CaptureFocus()
        end
    end)
end

local function expireAuthSession()
    if isShutdown or not isAuthenticated then return end
    isAuthenticated = false
    isLoaded = false
    authExpiresAt = nil
    Aiming = false
    TriggerKeyHeld = false
    triggerHoverStart = nil
    if triggerClickActive and releaseMouse1 then
        triggerClickActive = false
        pcall(releaseMouse1)
    end

    FOVCircle.Visible = false
    for _, obj in pairs(Objects) do
        hidePlayerESP(obj)
    end

    if Settings.PotatoGraphics then
        setPotatoGraphics(false)
    end
    stopMusicPlayer()

    cancelMenuTweens()
    menuOpen = false
    Main.Visible = false
    ShutterSweep.Visible = false
    MainStroke.Color = Color3.new(1, 1, 1)

    clearAuthSession()
    showLoginWindow("status: session expired")
end

local function shakeLoginWindow()
    local basePos = LoginWindow.Position
    local offsets = { -7, 7, -5, 5, -2, 0 }
    for _, dx in ipairs(offsets) do
        if isShutdown or not LoginWindow.Parent then return end
        LoginWindow.Position = UDim2.new(
            basePos.X.Scale, basePos.X.Offset + dx,
            basePos.Y.Scale, basePos.Y.Offset
        )
        task.wait(0.025)
    end
end

local function attemptLogin()
    if isShutdown or isAuthBusy or isAuthenticated then return end
    if isAutoTypingUser then
        isAutoTypingUser = false
        UsernameBox.Text = maskedTargetUser
    end

    local userOk = (UsernameBox.Text == maskedTargetUser)
    local passOk = (PasswordBox.Text == REQUIRED_PASSWORD)

    if userOk and passOk then
        isAuthBusy = true
        LoginBtn.Active = false
        UserStroke.Color = Theme.Success
        PassStroke.Color = Theme.Success
        LoginStatusText.Text = "status: authenticated"
        LoginStatusText.TextColor3 = Theme.Success
        LoginBtn.Text = "UNLOCKED"

        local nowUnix = os.time()
        authExpiresAt = nowUnix + AUTH_DURATION_SECONDS
        saveAuthSession(authExpiresAt, nowUnix)

        task.wait(0.22)
        if isShutdown or not Gui.Parent then return end

        local closeTween = TweenService:Create(
            LoginScale,
            TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
            { Scale = 0.92 }
        )
        closeTween:Play()
        closeTween.Completed:Wait()
        if isShutdown or not Gui.Parent then return end

        if LoginWindow and LoginWindow.Parent then
            LoginWindow.Visible = false
        end
        isAuthBusy = false

        isAuthenticated = true
        isLoaded = true
        activateFeatures()
        setMenuOpen(true)
    else
        isAuthBusy = true
        if not userOk then
            UserStroke.Color = Theme.Error
        end
        if not passOk then
            PassStroke.Color = Theme.Error
        end
        LoginStatusText.Text = not userOk and "status: invalid username" or "status: invalid password"
        LoginStatusText.TextColor3 = Theme.Error

        shakeLoginWindow()
        task.delay(0.8, function()
            if not isShutdown and LoginWindow and LoginWindow.Parent and not isAuthenticated then
                UserStroke.Color = Theme.BorderSub
                PassStroke.Color = PasswordBox:IsFocused() and Theme.Accent or Theme.BorderSub
                LoginStatusText.Text = "status: awaiting auth"
                LoginStatusText.TextColor3 = Theme.TextDim
            end
        end)
        isAuthBusy = false
    end
end

LoginBtn.MouseButton1Click:Connect(attemptLogin)
PasswordBox.FocusLost:Connect(function(enterPressed)
    if enterPressed then
        attemptLogin()
    end
end)

-- ── LOADING SEQUENCE ───────────────────────────────────────────────────────
task.spawn(function()
    TweenService:Create(
        LoaderScale,
        TweenInfo.new(0.22, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
        { Scale = 1 }
    ):Play()

    local hasSavedSession, savedExpiresAt = loadAuthSession()

    local stages = {
        { target = 0.25, duration = 0.30, text = "// loading saved config..." },
        { target = 0.58, duration = 0.35, text = "// preparing menu modules..." },
        {
            target = 0.88,
            duration = 0.40,
            text = hasSavedSession and "// restoring active session..." or "// initializing auth gate...",
        },
        { target = 1.00, duration = 0.30, text = "// ready" },
    }

    local progress = 0
    for _, stage in ipairs(stages) do
        if isShutdown or not Gui.Parent or not Loader.Parent then return end
        LoaderStepLabel.Text = stage.text

        local startVal = progress
        local elapsed = 0
        while elapsed < stage.duration do
            if isShutdown or not Gui.Parent or not Loader.Parent then return end
            local dt = RunService.RenderStepped:Wait()
            elapsed += dt
            local t = math.clamp(elapsed / stage.duration, 0, 1)
            local eased = 1 - math.pow(1 - t, 3)
            progress = startVal + (stage.target - startVal) * eased
            LoaderFill.Size = UDim2.fromScale(progress, 1)
            LoaderPercentLabel.Text = math.floor(progress * 100 + 0.5) .. "%"
        end

        progress = stage.target
        LoaderFill.Size = UDim2.fromScale(progress, 1)
        LoaderPercentLabel.Text = math.floor(progress * 100 + 0.5) .. "%"
    end

    LoaderStatusText.Text = hasSavedSession and "status: session valid" or "status: ready"
    task.wait(0.22)
    if isShutdown or not Gui.Parent or not Loader.Parent then return end

    local closeTween = TweenService:Create(
        LoaderScale,
        TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
        { Scale = 0.92 }
    )
    closeTween:Play()
    closeTween.Completed:Wait()
    if isShutdown or not Gui.Parent then return end

    if Loader and Loader.Parent then
        Loader:Destroy()
    end

    -- Re-check expiry right before opening in case the 1h mark elapsed during boot
    local stillValid, validExpiresAt = loadAuthSession()
    if stillValid and validExpiresAt then
        authExpiresAt = validExpiresAt
        isAuthenticated = true
        isLoaded = true
        activateFeatures()
        setMenuOpen(true)
    else
        showLoginWindow("status: awaiting auth")
    end
end)

-- ── MAIN LOOP ──────────────────────────────────────────────────────────────
local fovOuterAngle = 0
local fovSweepAngle = 0
local fovNodeAngle = 0
local lastFrameTime = os.clock()
local lastSessionLabelText = ""

trackConn(RunService.RenderStepped:Connect(function()
    if isShutdown then return end

    local now = os.clock()
    local dt = math.clamp(now - lastFrameTime, 0, 0.1)
    lastFrameTime = now

    if Loader and Loader.Parent and Loader.Visible then
        updateAnimatedLogo(LoaderLogo, now)
        LoaderShimmer.Grad.Rotation = (now * 28) % 360
    end
    if LoginWindow and LoginWindow.Parent and LoginWindow.Visible then
        updateAnimatedLogo(LoginLogo, now)
        LoginShimmer.Grad.Rotation = (now * 28) % 360
    end
    if Main.Visible then
        updateAnimatedLogo(MenuLogo, now)
        MainShimmer.Grad.Rotation = (now * 22) % 360
        HeaderDot.BackgroundTransparency = 0.15 + 0.35 * (0.5 + 0.5 * math.sin(now * 4))
    end

    if not isLoaded or not isAuthenticated then return end

    -- Enforce 1-hour session expiration while running
    if authExpiresAt then
        local remaining = authExpiresAt - os.time()
        if remaining <= 0 then
            expireAuthSession()
            return
        end
        if Main.Visible then
            local mins = math.floor(remaining / 60)
            local secs = remaining % 60
            local text = string.format("%dm %02ds", mins, secs)
            if text ~= lastSessionLabelText then
                lastSessionLabelText = text
                SessionInfoLabel.Text = text
            end
        end
    end

    local camera = workspace.CurrentCamera
    if not camera then return end

    local mousePosition = UserInputService:GetMouseLocation()

    -- Spinning FOV Circle (fill + 3 spinning purple ringed circles)
    FOVCircle.Visible = Settings.ShowFOV
    if Settings.ShowFOV then
        local spinMult = (Settings.Aimbot and Aiming) and 1.85 or 1.0
        fovOuterAngle = (fovOuterAngle + 115 * spinMult * dt) % 360
        fovSweepAngle = (fovSweepAngle - 190 * spinMult * dt) % 360
        fovNodeAngle = (fovNodeAngle - 270 * spinMult * dt) % 360

        circleStroke.Color = Settings.FOVColor
        fovSweepGradient.Rotation = fovSweepAngle
        FOVCircle.BackgroundColor3 = Settings.FOVColor
        FOVCircle.BackgroundTransparency = Settings.FOVFill and (1 - Settings.FOVFillOpacity) or 1
        FOVCircle.Rotation = fovOuterAngle
        FOVCircle.Position = UDim2.fromOffset(mousePosition.X, mousePosition.Y)
        FOVCircle.Size = UDim2.fromOffset(Settings.FOV * 2, Settings.FOV * 2)

        for _, grad in ipairs(fovOrbitGradients) do
            grad.Rotation = fovNodeAngle
        end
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
            and isEnemy(player, Settings.TeamCheck)

        if not active then
            hidePlayerESP(obj)
        else
            obj.Billboard.Adornee = root
            obj.Billboard.Enabled = (Settings.Names or Settings.Distance)

            if obj.Billboard.Enabled then
                obj.NameBox.Visible = Settings.Names
                obj.DistLabel.Visible = Settings.Distance
                obj.Sep.Visible = (Settings.Names and Settings.Distance)

                if Settings.Names then
                    local displayName = player.DisplayName
                    if obj.LastName ~= displayName then
                        obj.LastName = displayName
                        obj.NameSizer.Text = displayName
                        obj.NameMain.Text = displayName
                        obj.NameGhost.Text = displayName
                        obj.NameSliceLbl.Text = displayName
                    end

                    local measuredW = math.ceil(obj.NameSizer.TextBounds.X)
                    if measuredW > 0 and obj.NameBox.Size.X.Offset ~= measuredW + 4 then
                        obj.NameBox.Size = UDim2.fromOffset(measuredW + 4, 16)
                    end
                end

                if Settings.Distance then
                    obj.DistLabel.Text = math.floor(playerDistance) .. " studs"
                end
            end

            local rootScreen, rootOnScreen = camera:WorldToViewportPoint(root.Position)

            -- Tight 2D Bounding Box + Side Health Bar
            local minX, minY, maxX, maxY = nil, nil, nil, nil
            local boundsOnScreen = false
            if (Settings.Boxes or Settings.Health) and rootScreen.Z > 0 then
                minX, minY, maxX, maxY = getCharacterScreenBounds(camera, character)
                if minX
                    and maxX > 0 and minX < screenSize.X
                    and maxY > 0 and minY < screenSize.Y then
                    boundsOnScreen = true
                end
            end

            if Settings.Boxes and boundsOnScreen then
                obj.Box.Position = UDim2.fromOffset(minX, minY)
                obj.Box.Size = UDim2.fromOffset(math.max(2, maxX - minX), math.max(2, maxY - minY))
                obj.Box.BackgroundColor3 = Settings.BoxColor
                obj.Box.BackgroundTransparency = 1 - Settings.BoxFillOpacity
                obj.BoxStroke.Color = Settings.BoxColor
                obj.Box.Visible = true
            else
                obj.Box.Visible = false
            end

            if Settings.Health and boundsOnScreen then
                local barHeight = math.max(2, maxY - minY)
                local barWidth = 3
                local hpRatio = math.clamp(humanoid.Health / math.max(humanoid.MaxHealth, 1), 0, 1)
                local hpColor
                if hpRatio >= 0.5 then
                    hpColor = Color3.fromRGB(135, 62, 225):Lerp(Color3.fromRGB(190, 130, 255), (hpRatio - 0.5) * 2)
                else
                    hpColor = Color3.fromRGB(95, 28, 115):Lerp(Color3.fromRGB(135, 62, 225), hpRatio * 2)
                end

                obj.HealthBg.Position = UDim2.fromOffset(minX - 7, minY)
                obj.HealthBg.Size = UDim2.fromOffset(barWidth, barHeight)
                obj.HealthFill.Size = UDim2.fromScale(1, hpRatio)
                obj.HealthFill.BackgroundColor3 = hpColor
                obj.HealthBg.Visible = true
            else
                obj.HealthBg.Visible = false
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
    local aimbotMouseError = false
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
                    aimbotMouseError = true
                end
            else
                local targetCF = CFrame.new(cameraCF.Position, bestTarget.Position)
                camera.CFrame = cameraCF:Lerp(targetCF, alpha)
            end
        end
    end

    -- TRIGGERBOT
    local triggerReady = false
    if Settings.TriggerBot and not menuOpen and not UserInputService:GetFocusedTextBox() then
        local mode = Settings.TriggerMode
        if mode == "Always" then
            triggerReady = true
        elseif mode == "Hold (Alt)" then
            triggerReady = TriggerKeyHeld
        elseif mode == "Hold (RMB)" then
            triggerReady = Aiming
        end
    end

    local triggerTarget = nil
    if triggerReady then
        triggerTarget = raycastTriggerTarget(camera, mousePosition)
        if triggerTarget then
            if not triggerHoverStart then
                triggerHoverStart = now
            end
            if (now - triggerHoverStart) >= Settings.TriggerDelay
                and (now - lastTriggerShot) >= Settings.TriggerCooldown then
                lastTriggerShot = now
                fireTriggerShot(mousePosition, myCharacter)
            end
        else
            triggerHoverStart = nil
        end
    else
        triggerHoverStart = nil
    end

    -- FOOTER STATUS
    if aimbotMouseError then
        StatusLabel.Text = "status: mousemoverel n/a"
        StatusDot.BackgroundColor3 = Theme.Error
    elseif triggerTarget then
        StatusLabel.Text = "status: triggerbot"
        StatusDot.BackgroundColor3 = Theme.AccentHover
    elseif Settings.Aimbot and Aiming then
        StatusLabel.Text = "status: aiming (" .. string.lower(Settings.AimMethod) .. ")"
        StatusDot.BackgroundColor3 = Theme.AccentHover
    elseif Settings.ESP or Settings.Aimbot or Settings.TriggerBot or Settings.PotatoGraphics then
        StatusLabel.Text = "status: active"
        StatusDot.BackgroundColor3 = Theme.Accent
    else
        StatusLabel.Text = "status: idle"
        StatusDot.BackgroundColor3 = Theme.TextDim
    end
end))

print("Espada ScriptZ")
