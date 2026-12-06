-- PLAYER ESP (BOXES + SKELETONS) + AIMBOT + TRIGGERBOT + POTATO GRAPHICS
-- LocalScript | StarterPlayerScripts (or executor autoexec)
-- F1 = menu | END = shutdown | Hold RIGHT CLICK = aim at nearest visible target in FOV

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local HttpService = game:GetService("HttpService")
local Lighting = game:GetService("Lighting")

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
    TriggerTeamCheck = true,
    TriggerMode = "Always",     -- "Always", "Hold (Alt)", or "Hold (RMB)"
    TriggerTarget = "Any",      -- "Any", "Head", or "Torso"
    TriggerDelay = 0.04,        -- seconds before firing once target is under crosshair
    TriggerCooldown = 0.12,     -- seconds between shots
    TriggerMaxDistance = 500,   -- studs

    PotatoGraphics = false,

    FOV = 120,
    Smoothness = 10
}

-- ── AUTO-SAVE / AUTO-LOAD CONFIG & AUTH SESSION ────────────────────────────
local CONFIG_FOLDER = "HiddenMistScriptz"
local CONFIG_FILE = CONFIG_FOLDER .. "/config.json"
local CONFIG_FLAT_FILE = "HiddenMistScriptz_config.json"
local CONFIG_ATTR = "HiddenMistConfig"

local AUTH_FILE = CONFIG_FOLDER .. "/auth.json"
local AUTH_FLAT_FILE = "HiddenMistScriptz_auth.json"
local AUTH_ATTR = "HiddenMistAuth"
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

-- Shared animated logo builder (purple slit-eyes + moving mist bars + scan sweep)
local function createAnimatedLogo(parent, pos, sizePx)
    local s = sizePx / 36

    local tile = Instance.new("Frame")
    tile.Size = UDim2.fromOffset(sizePx, sizePx)
    tile.Position = pos
    tile.BackgroundColor3 = Color3.fromRGB(8, 6, 12)
    tile.BorderSizePixel = 0
    tile.ClipsDescendants = true
    tile.Parent = parent
    addCorner(tile, math.max(4, math.floor(6 * s + 0.5)))
    addStroke(tile, Theme.Border, 1)

    local sweepH = math.max(2, math.floor(3 * s + 0.5))
    local scanSweep = Instance.new("Frame")
    scanSweep.Position = UDim2.fromOffset(0, 0)
    scanSweep.Size = UDim2.new(1, 0, 0, sweepH)
    scanSweep.BackgroundColor3 = Theme.PurpleGlow
    scanSweep.BackgroundTransparency = 0.82
    scanSweep.BorderSizePixel = 0
    scanSweep.ZIndex = 1
    scanSweep.Parent = tile

    local eyeW = math.floor(10 * s + 0.5)
    local eyeH = math.floor(7 * s + 0.5)
    local eyeBlinkH = math.max(2, math.floor(2 * s + 0.5))
    local pupilW = math.max(2, math.floor(2 * s + 0.5))
    local pupilH = math.floor(5 * s + 0.5)
    local pupilBlinkH = math.max(1, math.floor(1 * s + 0.5))

    local function createEye(centerX, centerY, tiltDeg, pupilOffsetX)
        local cx = math.floor(centerX * s + 0.5)
        local cy = math.floor(centerY * s + 0.5)

        local holder = Instance.new("Frame")
        holder.AnchorPoint = Vector2.new(0.5, 0.5)
        holder.Position = UDim2.fromOffset(cx, cy)
        holder.Size = UDim2.fromOffset(eyeW, eyeH)
        holder.Rotation = tiltDeg
        holder.BackgroundTransparency = 1
        holder.ZIndex = 2
        holder.Parent = tile

        local shadowGhost = Instance.new("Frame")
        shadowGhost.Position = UDim2.fromOffset(-math.max(1, math.floor(1 * s + 0.5)), math.max(1, math.floor(1 * s + 0.5)))
        shadowGhost.Size = UDim2.fromScale(1, 1)
        shadowGhost.BackgroundColor3 = Color3.fromRGB(92, 34, 178)
        shadowGhost.BorderSizePixel = 0
        shadowGhost.Parent = holder
        addCorner(shadowGhost, math.max(1, math.floor(2 * s + 0.5)))

        local purpleBody = Instance.new("Frame")
        purpleBody.Size = UDim2.fromScale(1, 1)
        purpleBody.BackgroundColor3 = Color3.fromRGB(168, 102, 255)
        purpleBody.BorderSizePixel = 0
        purpleBody.Parent = holder
        addCorner(purpleBody, math.max(1, math.floor(2 * s + 0.5)))

        local pupil = Instance.new("Frame")
        pupil.AnchorPoint = Vector2.new(0.5, 0.5)
        pupil.Position = UDim2.fromScale(pupilOffsetX, 0.5)
        pupil.Size = UDim2.fromOffset(pupilW, pupilH)
        pupil.BackgroundColor3 = Color3.fromRGB(7, 5, 10)
        pupil.BorderSizePixel = 0
        pupil.Parent = purpleBody

        return {
            Holder = holder,
            ShadowGhost = shadowGhost,
            Pupil = pupil,
            BaseX = cx,
            BaseY = cy,
        }
    end

    local leftEye  = createEye(11, 11, 13, 0.56)
    local rightEye = createEye(25, 11, -13, 0.44)

    local mistBars = {}
    local barH = math.max(2, math.floor(2 * s + 0.5))
    local mistConfigs = {
        { y = 19, w = 18, baseX = 4,  amp = 4, speed = 1.6, phase = 0.0 },
        { y = 23, w = 22, baseX = 11, amp = 5, speed = 2.0, phase = 1.5 },
        { y = 27, w = 20, baseX = 5,  amp = 4, speed = 1.8, phase = 3.1 },
        { y = 31, w = 14, baseX = 10, amp = 4, speed = 1.5, phase = 4.6 },
    }

    for _, cfg in ipairs(mistConfigs) do
        local scaledCfg = {
            y = math.floor(cfg.y * s + 0.5),
            w = math.floor(cfg.w * s + 0.5),
            baseX = math.floor(cfg.baseX * s + 0.5),
            amp = cfg.amp * s,
            speed = cfg.speed,
            phase = cfg.phase,
        }

        local barHolder = Instance.new("Frame")
        barHolder.Position = UDim2.fromOffset(scaledCfg.baseX, scaledCfg.y)
        barHolder.Size = UDim2.fromOffset(scaledCfg.w, barH)
        barHolder.BackgroundTransparency = 1
        barHolder.ZIndex = 2
        barHolder.Parent = tile

        local violetEdge = Instance.new("Frame")
        violetEdge.Position = UDim2.fromOffset(-math.max(1, math.floor(1 * s + 0.5)), 0)
        violetEdge.Size = UDim2.fromScale(1, 1)
        violetEdge.BackgroundColor3 = Color3.fromRGB(108, 44, 204)
        violetEdge.BorderSizePixel = 0
        violetEdge.Parent = barHolder
        addCorner(violetEdge, 99)

        local lavenderBar = Instance.new("Frame")
        lavenderBar.Size = UDim2.fromScale(1, 1)
        lavenderBar.BackgroundColor3 = Color3.fromRGB(205, 165, 255)
        lavenderBar.BorderSizePixel = 0
        lavenderBar.Parent = barHolder
        addCorner(lavenderBar, 99)

        table.insert(mistBars, {
            Holder = barHolder,
            VioletEdge = violetEdge,
            Cfg = scaledCfg,
        })
    end

    for sy = 1, sizePx - 1, 2 do
        local scan = Instance.new("Frame")
        scan.Position = UDim2.fromOffset(0, sy)
        scan.Size = UDim2.new(1, 0, 0, 1)
        scan.BackgroundColor3 = Color3.fromRGB(6, 4, 10)
        scan.BackgroundTransparency = 0.65
        scan.BorderSizePixel = 0
        scan.ZIndex = 4
        scan.Parent = tile
    end

    return {
        Tile = tile,
        ScanSweep = scanSweep,
        SweepH = sweepH,
        SizePx = sizePx,
        Scale = s,
        EyeW = eyeW,
        EyeH = eyeH,
        EyeBlinkH = eyeBlinkH,
        PupilW = pupilW,
        PupilH = pupilH,
        PupilBlinkH = pupilBlinkH,
        Eyes = { leftEye, rightEye },
        MistBars = mistBars,
    }
end

local function updateAnimatedLogo(logo, now)
    local s = logo.Scale
    local cycle = now % 6.0
    local isGlitch = (cycle < 0.22)
    local isBlink = (cycle >= 1.40 and cycle < 1.56) or (cycle >= 4.10 and cycle < 4.26)

    logo.ScanSweep.Position = UDim2.fromOffset(
        0,
        ((now * 16 * s) % (logo.SizePx + logo.SweepH)) - logo.SweepH
    )

    local eyeH = isBlink and logo.EyeBlinkH or logo.EyeH
    local pupilH = isBlink and logo.PupilBlinkH or logo.PupilH
    local glitchUnit = math.max(2, math.floor(2 * s + 0.5))
    local glitchX = isGlitch and ((math.floor(now * 60) % 2 == 0) and glitchUnit or -glitchUnit) or 0
    local shadowShift = isGlitch and -glitchUnit or -math.max(1, math.floor(1 * s + 0.5))
    local shadowDrop = math.max(1, math.floor(1 * s + 0.5))

    for idx, eye in ipairs(logo.Eyes) do
        local dir = (idx == 1) and 1 or -1
        eye.Holder.Position = UDim2.fromOffset(eye.BaseX + glitchX * dir, eye.BaseY)
        eye.Holder.Size = UDim2.fromOffset(logo.EyeW, eyeH)
        eye.ShadowGhost.Position = UDim2.fromOffset(shadowShift, shadowDrop)
        eye.Pupil.Size = UDim2.fromOffset(logo.PupilW, pupilH)
    end

    for i, bar in ipairs(logo.MistBars) do
        local cfg = bar.Cfg
        local sway = math.sin(now * cfg.speed + cfg.phase) * cfg.amp
        local jx = isGlitch and (((i % 2 == 0) and glitchUnit or -glitchUnit)) or 0
        bar.Holder.Position = UDim2.fromOffset(cfg.baseX + sway + jx, cfg.y)
        bar.VioletEdge.Position = UDim2.fromOffset(shadowShift, 0)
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
        lbl.Text = "HIDDENMIST SCRIPTZ"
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
Main.AnchorPoint = Vector2.new(0.5, 0.5)
Main.Size = UDim2.fromOffset(720, 480)
Main.Position = UDim2.fromScale(0.5, 0.5)
Main.BackgroundColor3 = Theme.Bg
Main.BorderSizePixel = 0
Main.ClipsDescendants = true
Main.Active = true
Main.Visible = false
Main.ZIndex = 10
Main.Parent = Gui
addCorner(Main, 6)
local MainStroke = addStroke(Main, Theme.Border, 1)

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
Loader.BackgroundColor3 = Theme.Bg
Loader.BorderSizePixel = 0
Loader.ClipsDescendants = true
Loader.ZIndex = 30
Loader.Parent = Gui
addCorner(Loader, 6)
addStroke(Loader, Theme.Border, 1)

local LoaderScale = Instance.new("UIScale")
LoaderScale.Scale = 0.94
LoaderScale.Parent = Loader

local LoaderTop = Instance.new("Frame")
LoaderTop.Size = UDim2.new(1, 0, 0, 32)
LoaderTop.BackgroundColor3 = Theme.BgTopFoot
LoaderTop.BorderSizePixel = 0
LoaderTop.Parent = Loader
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

local LoaderLogo = createAnimatedLogo(LoaderBody, UDim2.fromOffset(18, 18), 54)
local LoaderGlitchTitle = createGlitchTitle(
    LoaderBody,
    UDim2.fromOffset(84, 21),
    UDim2.new(1, -98, 0, 28),
    16
)

local LoaderCreditLabel = Instance.new("TextLabel")
LoaderCreditLabel.Position = UDim2.fromOffset(84, 51)
LoaderCreditLabel.Size = UDim2.new(1, -98, 0, 18)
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
addCorner(LoaderTrack, 3)

local LoaderFill = Instance.new("Frame")
LoaderFill.Size = UDim2.fromScale(0, 1)
LoaderFill.BackgroundColor3 = Theme.Accent
LoaderFill.BorderSizePixel = 0
LoaderFill.Parent = LoaderTrack
addCorner(LoaderFill, 3)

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
LoaderBrandFooter.Text = "hiddenmist scriptz"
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
LoginWindow.BackgroundColor3 = Theme.Bg
LoginWindow.BorderSizePixel = 0
LoginWindow.ClipsDescendants = true
LoginWindow.Active = true
LoginWindow.Visible = false
LoginWindow.ZIndex = 25
LoginWindow.Parent = Gui
addCorner(LoginWindow, 6)
addStroke(LoginWindow, Theme.Border, 1)

local LoginScale = Instance.new("UIScale")
LoginScale.Scale = 0.94
LoginScale.Parent = LoginWindow

local LoginTop = Instance.new("Frame")
LoginTop.Size = UDim2.new(1, 0, 0, 32)
LoginTop.BackgroundColor3 = Theme.BgTopFoot
LoginTop.BorderSizePixel = 0
LoginTop.Parent = LoginWindow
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

local LoginLogo = createAnimatedLogo(LoginBody, UDim2.fromOffset(16, 14), 36)
local LoginGlitchTitle = createGlitchTitle(
    LoginBody,
    UDim2.fromOffset(62, 13),
    UDim2.new(1, -76, 0, 24),
    15
)

local LoginSubLabel = Instance.new("TextLabel")
LoginSubLabel.Position = UDim2.fromOffset(62, 36)
LoginSubLabel.Size = UDim2.new(1, -76, 0, 14)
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
LoginBtn.BackgroundColor3 = Theme.Accent
LoginBtn.Text = "LOGIN"
LoginBtn.TextColor3 = Theme.AccentDark
LoginBtn.Font = Enum.Font.RobotoMono
LoginBtn.TextSize = 12
LoginBtn.AutoButtonColor = false
LoginBtn.Parent = LoginBody
addCorner(LoginBtn, 4)

LoginBtn.MouseEnter:Connect(function()
    if LoginBtn.Active then
        LoginBtn.BackgroundColor3 = Theme.AccentHover
    end
end)
LoginBtn.MouseLeave:Connect(function()
    LoginBtn.BackgroundColor3 = Theme.Accent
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
LoginBrandFooter.Text = "hiddenmist scriptz"
LoginBrandFooter.TextColor3 = Theme.TextDim
LoginBrandFooter.Font = Enum.Font.RobotoMono
LoginBrandFooter.TextSize = 10
LoginBrandFooter.TextXAlignment = Enum.TextXAlignment.Right
LoginBrandFooter.Parent = LoginFooter

addScanlineOverlay(LoginWindow, 266, 28)

-- ── TOP SECTION (.top: brand + meta) ───────────────────────────────────────
local TopSection = Instance.new("Frame")
TopSection.Size = UDim2.new(1, 0, 0, 82)
TopSection.BackgroundColor3 = Theme.BgTopFoot
TopSection.BorderSizePixel = 0
TopSection.Parent = Main
makeDivider(Main, UDim2.fromOffset(0, 82), UDim2.new(1, 0, 0, 1), Theme.BorderSub)

-- Animated Logo Tile (purple slit-eyes + moving mist bars + scan sweep)
local MenuLogo = createAnimatedLogo(TopSection, UDim2.fromOffset(12, 7), 36)

-- Glitching Script Name (Michroma / SciFi font)
local MenuGlitchTitle = createGlitchTitle(
    TopSection,
    UDim2.fromOffset(58, 11),
    UDim2.new(1, -72, 0, 28),
    17
)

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
addScanlineOverlay(Main, 480, 20)

-- ── MENU OPEN / CLOSE ANIMATION ────────────────────────────────────────────
local menuOpen = false
local menuAnimToken = 0
local activeMenuScaleTween = nil
local activeMenuStrokeTween = nil
local activeShutterTween = nil
local activeContentTween = nil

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

        ContentHost.Position = UDim2.fromOffset(134, BodyTop)
        activeContentTween = TweenService:Create(
            ContentHost,
            TweenInfo.new(0.22, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
            { Position = UDim2.fromOffset(142, BodyTop) }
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
            { Color = Theme.Border }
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
    else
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
                MainStroke.Color = Theme.Border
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
    scroll.ScrollBarThickness = 2
    scroll.ScrollBarImageColor3 = Theme.PurpleGlow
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
    addStroke(swatch, Theme.Border, 1)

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
    return r
end

-- ── BUILD TABS & PAGES (ALL FEATURES PRESERVED) ────────────────────────────
local AimbotPage  = createPage("// aimbot")
local TriggerPage = createPage("// triggerbot")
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
addToggle(AimbotPage, 65, "FOV fill", "FOVFill")
addSlider(AimbotPage, 68, "FOV fill opacity", "FOVFillOpacity", 0, 1, 0.05, function(v)
    return math.floor(v * 100 + 0.5) .. "%"
end)
addColorPicker(AimbotPage, 70, "FOV color", "FOVColor")

-- Triggerbot Page
addToggle(TriggerPage, 10, "Enabled", "TriggerBot")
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

-- Misc Page
addToggle(MiscPage, 25, "Potato graphics", "PotatoGraphics", function(enabled)
    if isAuthenticated then
        setPotatoGraphics(enabled)
    end
end)
addInfoRow(MiscPage, 30, "Menu key", "F1")
addInfoRow(MiscPage, 40, "Aim key", "RMB")
addInfoRow(MiscPage, 42, "Trigger key", "ALT / AUTO")
addInfoRow(MiscPage, 45, "Shutdown key", "END")
addInfoRow(MiscPage, 50, "Auto save", hasFileIO and "File" or "Session")
local SessionInfoLabel = addInfoRow(MiscPage, 55, "Session", "locked")

-- ── NAVIGATION (ICON RAIL + FLAT SIDEBAR) ──────────────────────────────────
local Tabs = {
    { Name = "Aimbot",  Section = "// combat",  Page = AimbotPage,  Glyph = "+" },
    { Name = "Trigger", Section = "// combat",  Page = TriggerPage, Glyph = ">>" },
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
    accentBar.BackgroundColor3 = Theme.PurpleGlow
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
    selectTab(#Tabs)
end)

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
    healthFill.BackgroundColor3 = Theme.PurpleGlow
    healthFill.BorderSizePixel = 0
    healthFill.Parent = healthBg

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
    if input.UserInputType == Enum.UserInputType.MouseButton2 then
        if isLoaded and isAuthenticated then
            Aiming = true
        end
    end
    if processed then return end
    if (input.KeyCode == Enum.KeyCode.LeftAlt or input.KeyCode == Enum.KeyCode.RightAlt)
        and isLoaded and isAuthenticated then
        TriggerKeyHeld = true
    elseif input.KeyCode == Enum.KeyCode.F1 and isLoaded and isAuthenticated then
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
    LoginBtn.BackgroundColor3 = Theme.Accent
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

    cancelMenuTweens()
    menuOpen = false
    Main.Visible = false
    ShutterSweep.Visible = false
    MainStroke.Color = Theme.Border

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
    end
    if LoginWindow and LoginWindow.Parent and LoginWindow.Visible then
        updateAnimatedLogo(LoginLogo, now)
    end
    if Main.Visible then
        updateAnimatedLogo(MenuLogo, now)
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
    elseif triggerTarget then
        StatusLabel.Text = "status: triggerbot"
    elseif Settings.Aimbot and Aiming then
        StatusLabel.Text = "status: aiming (" .. string.lower(Settings.AimMethod) .. ")"
    elseif Settings.ESP or Settings.Aimbot or Settings.TriggerBot or Settings.PotatoGraphics then
        StatusLabel.Text = "status: active"
    else
        StatusLabel.Text = "status: idle"
    end
end))

print("HiddenMist Scriptz")
