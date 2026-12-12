--// ============================================================
--// AETHER UI v2.4 (Library Only) — Collapsible Bento Box
--// ============================================================

if type(_G.__AetherUICleanup) == "function" then
    pcall(_G.__AetherUICleanup)
end

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local Stats = game:GetService("Stats")
local CoreGui = game:GetService("CoreGui")
local HttpService = game:GetService("HttpService")

local LocalPlayer = Players.LocalPlayer

local function elevateIdentity()
    if type(setthreadidentity) == "function" then
        pcall(setthreadidentity, 8)
    elseif type(setidentity) == "function" then
        pcall(setidentity, 8)
    end
end

local function getGuiParent()
    elevateIdentity()
    -- Prefer PlayerGui so TextBox keyboard input works 100% natively & DisplayOrder blocks game clicks underneath
    local lp = LocalPlayer or Players.LocalPlayer
    if lp then
        local pg = lp:FindFirstChildOfClass("PlayerGui") or lp:WaitForChild("PlayerGui", 5)
        if pg then return pg end
    end
    if type(gethui) == "function" then
        local ok, hui = pcall(gethui)
        if ok and hui then return hui end
    end
    local ok, cg = pcall(function()
        local p = Instance.new("Folder")
        p.Parent = CoreGui
        p:Destroy()
        return CoreGui
    end)
    if ok and cg then return cg end
    return CoreGui
end

local FONT_BOLD = Enum.Font.SourceSansBold
local FONT_SEMI = Enum.Font.SourceSansSemibold

local Theme = {
    Bg = Color3.fromRGB(12, 14, 20),
    Sidebar = Color3.fromRGB(16, 19, 27),
    Topbar = Color3.fromRGB(15, 18, 26),
    Box = Color3.fromRGB(18, 22, 32),
    BoxHeader = Color3.fromRGB(27, 40, 62),
    Item = Color3.fromRGB(26, 31, 45),
    ItemHover = Color3.fromRGB(34, 41, 58),
    InputBg = Color3.fromRGB(14, 17, 25),
    Border = Color3.fromRGB(52, 62, 84),
    Divider = Color3.fromRGB(36, 43, 60),

    Accent = Color3.fromRGB(56, 189, 248),
    Accent2 = Color3.fromRGB(52, 211, 153),
    AccentSoft = Color3.fromRGB(20, 48, 68),

    Text = Color3.fromRGB(255, 255, 255),
    Subtext = Color3.fromRGB(192, 206, 226),
    Muted = Color3.fromRGB(134, 148, 172),

    Success = Color3.fromRGB(52, 211, 153),
    Warning = Color3.fromRGB(251, 191, 36),
    Danger = Color3.fromRGB(248, 113, 113),
}

local TWEEN_FAST = TweenInfo.new(0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local TWEEN_POP  = TweenInfo.new(0.42, Enum.EasingStyle.Back, Enum.EasingDirection.Out)

local activeTweens = setmetatable({}, { __mode = "k" })
local function tween(inst, info, props)
    local prev = activeTweens[inst]
    if prev then pcall(function() prev:Cancel() end) end
    local tw = TweenService:Create(inst, info, props)
    activeTweens[inst] = tw
    tw:Play()
    return tw
end

local function create(className, props, children)
    local inst = Instance.new(className)
    local targetParent = nil
    for k, v in pairs(props) do
        if k == "Parent" then
            targetParent = v
        else
            inst[k] = v
        end
    end
    if children then
        for _, child in ipairs(children) do
            child.Parent = inst
        end
    end
    if targetParent then
        inst.Parent = targetParent
    end
    return inst
end

local function addCorner(parent, r)
    return create("UICorner", { CornerRadius = UDim.new(0, r), Parent = parent })
end

local function addStroke(parent, color, trans, thick)
    return create("UIStroke", {
        Color = color or Theme.Border,
        Transparency = trans or 0.25,
        Thickness = thick or 1.2,
        ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
        Parent = parent,
    })
end

local function addPadding(parent, t, r, b, l)
    return create("UIPadding", {
        PaddingTop = UDim.new(0, t),
        PaddingRight = UDim.new(0, r or t),
        PaddingBottom = UDim.new(0, b or t),
        PaddingLeft = UDim.new(0, l or r or t),
        Parent = parent,
    })
end

local AetherUI = {}

function AetherUI:CreateWindow(cfg)
    cfg = cfg or {}
    local hubName = cfg.Name or "Aether Hub"
    local hubVersion = cfg.Version or "v2.4"
    local creditText = cfg.Credit or "MADE BY KENSHI G"
    local toggleKey = cfg.ToggleKey or Enum.KeyCode.RightShift
    local winSize = cfg.Size or UDim2.fromOffset(640, 410)
    local guiName = "AetherUI_" .. string.gsub(hubName, "%s+", "")

    local guiParent = getGuiParent()
    local function purgeOld(parentObj)
        if not parentObj then return end
        pcall(function()
            local o = parentObj:FindFirstChild(guiName)
            if o then o:Destroy() end
        end)
    end
    purgeOld(guiParent)
    if type(gethui) == "function" then
        local okH, hui = pcall(gethui)
        if okH and hui then purgeOld(hui) end
    end
    purgeOld(CoreGui)

    local destroyed = false
    local tearingDown = false
    local connections = {}
    local activeToggles = {}
    local pendingToggleRestores = {}
    local togglesRestored = false

    --// Auto-Save Config Persistence (survives Reload Script & Rejoin!)
    local configFile = cfg.ConfigFile or ("AetherHub_" .. string.gsub(hubName, "%s+", "") .. ".json")
    _G.__AetherConfigFallback = _G.__AetherConfigFallback or {}
    local configData = {}
    do
        local loaded = false
        if type(isfile) == "function" and type(readfile) == "function" then
            local okF, exists = pcall(isfile, configFile)
            if okF and exists then
                local okR, raw = pcall(readfile, configFile)
                if okR and type(raw) == "string" and #raw >= 2 then
                    local okJ, parsed = pcall(function() return HttpService:JSONDecode(raw) end)
                    if okJ and type(parsed) == "table" then
                        configData = parsed
                        loaded = true
                    end
                end
            end
        end
        if (not loaded) and type(_G.__AetherConfigFallback[configFile]) == "table" then
            for k, v in pairs(_G.__AetherConfigFallback[configFile]) do
                configData[k] = v
            end
        end
    end

    local savePending = false
    local function flushConfigNow()
        _G.__AetherConfigFallback[configFile] = configData
        if type(writefile) == "function" then
            pcall(function()
                writefile(configFile, HttpService:JSONEncode(configData))
            end)
        end
    end
    local function saveConfigValue(key, val)
        if tearingDown or destroyed or not key then return end
        configData[key] = val
        _G.__AetherConfigFallback[configFile] = configData
        if not savePending then
            savePending = true
            task.delay(0.35, function()
                savePending = false
                if not tearingDown then
                    flushConfigNow()
                end
            end)
        end
    end

    local function track(c)
        if c then table.insert(connections, c) end
        return c
    end

    local screenGui = create("ScreenGui", {
        Name = guiName,
        ResetOnSpawn = false,
        ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
        IgnoreGuiInset = true,
        DisplayOrder = 10000,
        Parent = guiParent,
    })

    local windowRoot = create("Frame", {
        Name = "WindowRoot",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = winSize,
        BackgroundTransparency = 1,
        Active = true,
        ClipsDescendants = false,
        Visible = not (cfg.StartHidden == true),
        Parent = screenGui,
    })

    local mainFrame = create("Frame", {
        Name = "MainWindow",
        Position = UDim2.fromOffset(0, 0),
        Size = UDim2.fromScale(1, 1),
        BackgroundColor3 = Theme.Bg,
        Active = true,
        ClipsDescendants = true,
        Parent = windowRoot,
    })
    addCorner(mainFrame, 13)
    addStroke(mainFrame, Theme.Border, 0.15, 1.3)

    -- Click-sink layer so clicks on Aether Hub NEVER pass through to game buttons behind it
    create("TextButton", {
        Name = "InputSink",
        Size = UDim2.fromScale(1, 1),
        BackgroundTransparency = 1,
        Text = "",
        AutoButtonColor = false,
        Active = true,
        ZIndex = 0,
        Parent = mainFrame,
    })

    -- Right Slide-Out Live Status Sidebar Drawer (compact floating companion panel)
    local drawerWidth = 204
    local statusDrawer = create("Frame", {
        Name = "LiveStatusDrawer",
        AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.new(1, 10, 0.5, 0),
        Size = UDim2.new(0, drawerWidth, 0.84, 0),
        BackgroundColor3 = Theme.Bg,
        ClipsDescendants = true,
        Visible = false,
        ZIndex = 10,
        Parent = windowRoot,
    })
    addCorner(statusDrawer, 13)
    addStroke(statusDrawer, Theme.Border, 0.15, 1.3)

    local drawerAccent = create("Frame", {
        Size = UDim2.new(1, 0, 0, 3),
        BorderSizePixel = 0,
        BackgroundColor3 = Color3.new(1, 1, 1),
        ZIndex = 12,
        Parent = statusDrawer,
    })
    create("UIGradient", {
        Color = ColorSequence.new({
            ColorSequenceKeypoint.new(0, Theme.Accent),
            ColorSequenceKeypoint.new(0.5, Theme.Accent2),
            ColorSequenceKeypoint.new(1, Theme.Bg),
        }),
        Parent = drawerAccent,
    })

    local drawerHead = create("Frame", {
        Size = UDim2.new(1, 0, 0, 46),
        BackgroundColor3 = Theme.Topbar,
        BorderSizePixel = 0,
        Parent = statusDrawer,
    })
    create("Frame", {
        Size = UDim2.new(1, 0, 0, 1),
        Position = UDim2.new(0, 0, 1, -1),
        BackgroundColor3 = Theme.Divider,
        BorderSizePixel = 0,
        Parent = drawerHead,
    })
    local drawerDot = create("Frame", {
        Size = UDim2.fromOffset(7, 7),
        Position = UDim2.fromOffset(11, 12),
        BackgroundColor3 = Theme.Accent,
        BorderSizePixel = 0,
        Parent = drawerHead,
    })
    addCorner(drawerDot, 99)

    local drawerTitleLbl = create("TextLabel", {
        Size = UDim2.new(1, -28, 0, 17),
        Position = UDim2.fromOffset(23, 7),
        BackgroundTransparency = 1,
        Text = "Live Status",
        Font = FONT_BOLD,
        TextSize = 14.5,
        TextColor3 = Theme.Text,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextTruncate = Enum.TextTruncate.AtEnd,
        Parent = drawerHead,
    })
    create("TextLabel", {
        Size = UDim2.new(1, -22, 0, 13),
        Position = UDim2.fromOffset(11, 26),
        BackgroundTransparency = 1,
        Text = "LIVE STATUS",
        Font = FONT_BOLD,
        TextSize = 10.5,
        TextColor3 = Theme.Accent,
        TextXAlignment = Enum.TextXAlignment.Left,
        Parent = drawerHead,
    })

    local drawerScroll = create("ScrollingFrame", {
        Name = "DrawerScroll",
        Position = UDim2.fromOffset(0, 46),
        Size = UDim2.new(1, 0, 1, -46),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ScrollBarThickness = 3,
        ScrollBarImageColor3 = Theme.Accent,
        CanvasSize = UDim2.fromOffset(0, 0),
        AutomaticCanvasSize = Enum.AutomaticSize.Y,
        VerticalScrollBarInset = Enum.ScrollBarInset.ScrollBar,
        Parent = statusDrawer,
    })

    local uiScale = create("UIScale", { Scale = 1, Parent = windowRoot })
    local baseW = math.max(winSize.X.Offset, 540)
    local baseH = math.max(winSize.Y.Offset, 360)
    local function updateScale()
        local cam = workspace.CurrentCamera
        if not cam then return end
        local vp = cam.ViewportSize
        if vp.X <= 0 or vp.Y <= 0 then return end

        local isMobile = (UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled)
            or (vp.X < 960 or vp.Y < 580)

        if isMobile then
            -- Mobile / Emulator: tetap compact seperti sebelumnya
            local s = math.min(0.84, (vp.X * 0.56) / baseW, (vp.Y * 0.56) / baseH)
            uiScale.Scale = math.clamp(s, 0.38, 0.84)
        else
            -- PC / Desktop: lebih besar & nyaman dilihat
            local s = math.min(1.05, (vp.X * 0.78) / baseW, (vp.Y * 0.78) / baseH)
            uiScale.Scale = math.clamp(s, 0.72, 1.05)
        end
    end
    updateScale()
    if workspace.CurrentCamera then
        track(workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(updateScale))
    end

    local accentLine = create("Frame", {
        Size = UDim2.new(1, 0, 0, 3),
        BorderSizePixel = 0,
        BackgroundColor3 = Color3.new(1, 1, 1),
        ZIndex = 12,
        Parent = mainFrame,
    })
    create("UIGradient", {
        Color = ColorSequence.new({
            ColorSequenceKeypoint.new(0, Theme.Accent),
            ColorSequenceKeypoint.new(0.5, Theme.Accent2),
            ColorSequenceKeypoint.new(1, Theme.Bg),
        }),
        Parent = accentLine,
    })

    -- Sidebar
    local sidebarWidth = 136
    local sidebar = create("Frame", {
        Name = "Sidebar",
        Size = UDim2.new(0, sidebarWidth, 1, 0),
        BackgroundColor3 = Theme.Sidebar,
        BorderSizePixel = 0,
        Parent = mainFrame,
    })
    create("Frame", {
        Size = UDim2.new(0, 1, 1, 0),
        Position = UDim2.new(1, -1, 0, 0),
        BackgroundColor3 = Theme.Divider,
        BorderSizePixel = 0,
        Parent = sidebar,
    })

    local brandArea = create("Frame", {
        Size = UDim2.new(1, 0, 0, 52),
        BackgroundTransparency = 1,
        Parent = sidebar,
    })

    -- Custom Vector Aether Crystal Emblem (matches worker.js Hex-Crystal Logo + Orbit Ring)
    local emblemWrap = create("Frame", {
        Size = UDim2.fromOffset(32, 32),
        Position = UDim2.fromOffset(8, 10),
        BackgroundTransparency = 1,
        Parent = brandArea,
    })
    local orbitRing = create("Frame", {
        Size = UDim2.fromScale(1, 1),
        BackgroundTransparency = 1,
        Parent = emblemWrap,
    })
    addCorner(orbitRing, 99)
    addStroke(orbitRing, Theme.Accent, 0.58, 1)
    local orbitDot = create("Frame", {
        Size = UDim2.fromOffset(4, 4),
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.5, 0, 0, 0),
        BackgroundColor3 = Color3.fromRGB(186, 230, 253),
        BorderSizePixel = 0,
        Parent = orbitRing,
    })
    addCorner(orbitDot, 99)

    local emblem = create("Frame", {
        Size = UDim2.fromOffset(22, 22),
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        BackgroundColor3 = Color3.fromRGB(10, 26, 44),
        BorderSizePixel = 0,
        Parent = emblemWrap,
    })
    addCorner(emblem, 5)
    local embStroke = addStroke(emblem, Color3.new(1, 1, 1), 0.05, 1.5)
    create("UIGradient", {
        Rotation = 45,
        Color = ColorSequence.new({
            ColorSequenceKeypoint.new(0, Color3.fromRGB(224, 242, 254)),
            ColorSequenceKeypoint.new(0.5, Color3.fromRGB(56, 189, 248)),
            ColorSequenceKeypoint.new(1, Color3.fromRGB(2, 132, 199)),
        }),
        Parent = embStroke,
    })

    local aLegGrad = ColorSequence.new({
        ColorSequenceKeypoint.new(0, Color3.fromRGB(224, 242, 254)),
        ColorSequenceKeypoint.new(0.55, Color3.fromRGB(56, 189, 248)),
        ColorSequenceKeypoint.new(1, Color3.fromRGB(2, 132, 199)),
    })
    local legL = create("Frame", {
        Size = UDim2.fromOffset(3, 13),
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.5, -3, 0.5, 0),
        Rotation = 22,
        BackgroundColor3 = Color3.new(1, 1, 1),
        BorderSizePixel = 0,
        Parent = emblem,
    })
    addCorner(legL, 1)
    create("UIGradient", { Rotation = 90, Color = aLegGrad, Parent = legL })

    local legR = create("Frame", {
        Size = UDim2.fromOffset(3, 13),
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.5, 3, 0.5, 0),
        Rotation = -22,
        BackgroundColor3 = Color3.new(1, 1, 1),
        BorderSizePixel = 0,
        Parent = emblem,
    })
    addCorner(legR, 1)
    create("UIGradient", { Rotation = 90, Color = aLegGrad, Parent = legR })

    create("Frame", {
        Size = UDim2.fromOffset(4, 4),
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.5, 0, 0.5, 3),
        Rotation = 45,
        BackgroundColor3 = Color3.fromRGB(186, 230, 253),
        BorderSizePixel = 0,
        Parent = emblem,
    })

    -- (orbitRing rotation merged into single visibility-gated animation loop below)

    create("TextLabel", {
        Size = UDim2.new(1, -46, 0, 18),
        Position = UDim2.fromOffset(44, 9),
        BackgroundTransparency = 1,
        Text = hubName,
        Font = FONT_BOLD,
        TextSize = 15,
        TextColor3 = Theme.Text,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextTruncate = Enum.TextTruncate.AtEnd,
        Parent = brandArea,
    })

    create("TextLabel", {
        Size = UDim2.new(1, -46, 0, 14),
        Position = UDim2.fromOffset(44, 27),
        BackgroundTransparency = 1,
        Text = hubVersion,
        Font = FONT_SEMI,
        TextSize = 12,
        TextColor3 = Theme.Accent,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextTruncate = Enum.TextTruncate.AtEnd,
        Parent = brandArea,
    })

    create("Frame", {
        Size = UDim2.new(1, -16, 0, 1),
        Position = UDim2.fromOffset(8, 51),
        BackgroundColor3 = Theme.Divider,
        BorderSizePixel = 0,
        Parent = sidebar,
    })

    local tabScroll = create("ScrollingFrame", {
        Size = UDim2.new(1, -1, 1, -112),
        Position = UDim2.fromOffset(0, 56),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ScrollBarThickness = 2,
        ScrollBarImageColor3 = Theme.Accent,
        CanvasSize = UDim2.fromOffset(0, 0),
        AutomaticCanvasSize = Enum.AutomaticSize.Y,
        Parent = sidebar,
    })
    addPadding(tabScroll, 4, 7, 6, 7)
    create("UIListLayout", {
        SortOrder = Enum.SortOrder.LayoutOrder,
        Padding = UDim.new(0, 5),
        Parent = tabScroll,
    })

    local profileCard = create("Frame", {
        Size = UDim2.new(1, -14, 0, 44),
        Position = UDim2.new(0, 7, 1, -51),
        BackgroundColor3 = Theme.Box,
        BorderSizePixel = 0,
        Parent = sidebar,
    })
    addCorner(profileCard, 9)
    addStroke(profileCard, Theme.Border, 0.35, 1)

    local avatarImg = create("ImageLabel", {
        Size = UDim2.fromOffset(28, 28),
        Position = UDim2.fromOffset(7, 8),
        BackgroundColor3 = Theme.Bg,
        BorderSizePixel = 0,
        Image = "",
        Parent = profileCard,
    })
    addCorner(avatarImg, 99)
    addStroke(avatarImg, Theme.Accent, 0.3, 1.2)

    task.spawn(function()
        if LocalPlayer then
            local ok, thumb = pcall(function()
                return Players:GetUserThumbnailAsync(LocalPlayer.UserId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size100x100)
            end)
            if ok and thumb and not destroyed then
                elevateIdentity()
                pcall(function() avatarImg.Image = thumb end)
            end
        end
    end)

    create("TextLabel", {
        Size = UDim2.new(1, -44, 0, 16),
        Position = UDim2.fromOffset(41, 6),
        BackgroundTransparency = 1,
        Text = LocalPlayer and LocalPlayer.DisplayName or "Player",
        Font = FONT_BOLD,
        TextSize = 13,
        TextColor3 = Theme.Text,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextTruncate = Enum.TextTruncate.AtEnd,
        Parent = profileCard,
    })
    create("TextLabel", {
        Size = UDim2.new(1, -44, 0, 14),
        Position = UDim2.fromOffset(41, 22),
        BackgroundTransparency = 1,
        Text = "@" .. (LocalPlayer and LocalPlayer.Name or "user"),
        Font = FONT_SEMI,
        TextSize = 11,
        TextColor3 = Theme.Subtext,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextTruncate = Enum.TextTruncate.AtEnd,
        Parent = profileCard,
    })

    -- Right Area
    local contentRoot = create("Frame", {
        Size = UDim2.new(1, -sidebarWidth, 1, 0),
        Position = UDim2.fromOffset(sidebarWidth, 0),
        BackgroundTransparency = 1,
        Parent = mainFrame,
    })

    local topbar = create("Frame", {
        Name = "Topbar",
        Size = UDim2.new(1, 0, 0, 52),
        BackgroundColor3 = Theme.Topbar,
        BorderSizePixel = 0,
        Parent = contentRoot,
    })
    create("Frame", {
        Size = UDim2.new(1, 0, 0, 1),
        Position = UDim2.new(0, 0, 1, -1),
        BackgroundColor3 = Theme.Divider,
        BorderSizePixel = 0,
        Parent = topbar,
    })

    local topLeftCluster = create("Frame", {
        Size = UDim2.new(1, -240, 1, 0),
        Position = UDim2.fromOffset(14, 0),
        BackgroundTransparency = 1,
        ClipsDescendants = false,
        Parent = topbar,
    })
    create("UIListLayout", {
        FillDirection = Enum.FillDirection.Horizontal,
        VerticalAlignment = Enum.VerticalAlignment.Center,
        SortOrder = Enum.SortOrder.LayoutOrder,
        Padding = UDim.new(0, 10),
        Parent = topLeftCluster,
    })

    local activeTabTitle = create("TextLabel", {
        AutomaticSize = Enum.AutomaticSize.X,
        Size = UDim2.new(0, 0, 0, 26),
        BackgroundTransparency = 1,
        Text = "Home",
        Font = FONT_BOLD,
        TextSize = 19,
        TextColor3 = Theme.Text,
        TextXAlignment = Enum.TextXAlignment.Left,
        LayoutOrder = 1,
        Parent = topLeftCluster,
    })

    local creditBadge = create("Frame", {
        Name = "CreditBadge",
        AutomaticSize = Enum.AutomaticSize.X,
        Size = UDim2.fromOffset(0, 26),
        BackgroundColor3 = Theme.Box,
        BackgroundTransparency = 0.08,
        LayoutOrder = 2,
        Parent = topLeftCluster,
    })
    addCorner(creditBadge, 8)
    addPadding(creditBadge, 0, 10, 0, 8)

    local creditScale = create("UIScale", { Scale = 0.6, Parent = creditBadge })
    local creditStroke = addStroke(creditBadge, Color3.new(1, 1, 1), 0.15, 1.3)
    local creditStrokeGrad = create("UIGradient", {
        Color = ColorSequence.new({
            ColorSequenceKeypoint.new(0, Theme.Accent),
            ColorSequenceKeypoint.new(0.5, Color3.fromRGB(255, 255, 255)),
            ColorSequenceKeypoint.new(1, Theme.Accent2),
        }),
        Offset = Vector2.new(-1, 0),
        Parent = creditStroke,
    })

    create("UIListLayout", {
        FillDirection = Enum.FillDirection.Horizontal,
        VerticalAlignment = Enum.VerticalAlignment.Center,
        SortOrder = Enum.SortOrder.LayoutOrder,
        Padding = UDim.new(0, 6),
        Parent = creditBadge,
    })

    local creditDot = create("Frame", {
        Size = UDim2.fromOffset(7, 7),
        BackgroundColor3 = Theme.Accent2,
        BorderSizePixel = 0,
        LayoutOrder = 1,
        Parent = creditBadge,
    })
    addCorner(creditDot, 99)

    local creditLabel = create("TextLabel", {
        AutomaticSize = Enum.AutomaticSize.X,
        Size = UDim2.new(0, 0, 1, 0),
        BackgroundTransparency = 1,
        Text = creditText,
        Font = FONT_BOLD,
        TextSize = 12,
        TextColor3 = Color3.new(1, 1, 1),
        TextXAlignment = Enum.TextXAlignment.Left,
        LayoutOrder = 2,
        Parent = creditBadge,
    })

    local creditTextGrad = create("UIGradient", {
        Color = ColorSequence.new({
            ColorSequenceKeypoint.new(0, Color3.fromRGB(165, 243, 252)),
            ColorSequenceKeypoint.new(0.35, Color3.fromRGB(255, 255, 255)),
            ColorSequenceKeypoint.new(0.7, Color3.fromRGB(110, 231, 183)),
            ColorSequenceKeypoint.new(1, Color3.fromRGB(165, 243, 252)),
        }),
        Offset = Vector2.new(-1, 0),
        Parent = creditLabel,
    })

    local function playCreditPop()
        if destroyed then return end
        elevateIdentity()
        creditScale.Scale = 0.72
        tween(creditScale, TWEEN_POP, { Scale = 1 })
    end

    task.delay(0.12, playCreditPop)

    -- Single merged UI animation loop (pauses completely when window is hidden/minimized -> 0% idle CPU!)
    task.spawn(function()
        local phase = -1
        local ang = 0
        while not destroyed do
            if windowRoot.Visible then
                phase = phase + 0.055
                if phase > 1.2 then phase = -1.2 end
                ang = (ang + 3.0) % 360
                pcall(function()
                    orbitRing.Rotation = ang
                    creditTextGrad.Offset = Vector2.new(phase, 0)
                    creditStrokeGrad.Offset = Vector2.new(-phase, 0)
                    local pulse = 0.5 + 0.5 * math.sin(os.clock() * 4.2)
                    creditDot.BackgroundColor3 = Theme.Accent:Lerp(Theme.Accent2, pulse)
                end)
                task.wait(0.065)
            else
                task.wait(0.5)
            end
        end
    end)

    local searchWrap = create("Frame", {
        Size = UDim2.fromOffset(136, 32),
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -82, 0.5, 0),
        BackgroundColor3 = Theme.InputBg,
        Parent = topbar,
    })
    addCorner(searchWrap, 8)
    local searchStroke = addStroke(searchWrap, Theme.Border, 0.25, 1.1)

    local searchBox = create("TextBox", {
        Size = UDim2.new(1, -14, 1, 0),
        Position = UDim2.fromOffset(8, 0),
        BackgroundTransparency = 1,
        Text = "",
        PlaceholderText = "Search...",
        PlaceholderColor3 = Theme.Muted,
        Font = FONT_SEMI,
        TextSize = 14,
        TextColor3 = Theme.Text,
        TextXAlignment = Enum.TextXAlignment.Left,
        ClearTextOnFocus = false,
        TextEditable = true,
        Active = true,
        Selectable = true,
        Parent = searchWrap,
    })

    searchBox.Focused:Connect(function() tween(searchStroke, TWEEN_FAST, { Color = Theme.Accent, Transparency = 0 }) end)
    searchBox.FocusLost:Connect(function() tween(searchStroke, TWEEN_FAST, { Color = Theme.Border, Transparency = 0.25 }) end)

    local function makeTopBtn(symbol, rightOffset, hoverCol)
        local btn = create("TextButton", {
            Size = UDim2.fromOffset(29, 29),
            AnchorPoint = Vector2.new(1, 0.5),
            Position = UDim2.new(1, rightOffset, 0.5, 0),
            BackgroundColor3 = Theme.Item,
            Text = symbol,
            Font = FONT_BOLD,
            TextSize = 16,
            TextColor3 = Theme.Text,
            AutoButtonColor = false,
            Parent = topbar,
        })
        addCorner(btn, 8)
        btn.MouseEnter:Connect(function() tween(btn, TWEEN_FAST, { BackgroundColor3 = Theme.ItemHover, TextColor3 = hoverCol }) end)
        btn.MouseLeave:Connect(function() tween(btn, TWEEN_FAST, { BackgroundColor3 = Theme.Item, TextColor3 = Theme.Text }) end)
        return btn
    end

    local minBtn = makeTopBtn("-", -45, Theme.Accent)
    local closeBtn = makeTopBtn("X", -10, Theme.Danger)

    local pagesHolder = create("Frame", {
        Size = UDim2.new(1, 0, 1, -52),
        Position = UDim2.fromOffset(0, 52),
        BackgroundTransparency = 1,
        ClipsDescendants = true,
        Parent = contentRoot,
    })

    -- Smart Compact Pop-Up Dropdown Modal
    local modalOverlay = create("TextButton", {
        Name = "DropdownModalOverlay",
        Size = UDim2.fromScale(1, 1),
        BackgroundColor3 = Color3.fromRGB(0, 0, 0),
        BackgroundTransparency = 0.45,
        Text = "",
        AutoButtonColor = false,
        Visible = false,
        ZIndex = 30,
        Parent = mainFrame,
    })

    local modalCard = create("Frame", {
        Name = "ModalCard",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.fromOffset(330, 220),
        BackgroundColor3 = Theme.Sidebar,
        ZIndex = 31,
        Parent = modalOverlay,
    })
    addCorner(modalCard, 12)
    addStroke(modalCard, Theme.Accent, 0.15, 1.5)

    local modalHeader = create("Frame", {
        Size = UDim2.new(1, 0, 0, 42),
        BackgroundColor3 = Theme.BoxHeader,
        BorderSizePixel = 0,
        ZIndex = 32,
        Parent = modalCard,
    })
    addCorner(modalHeader, 12)
    create("Frame", {
        Size = UDim2.new(1, 0, 0, 10),
        Position = UDim2.new(0, 0, 1, -10),
        BackgroundColor3 = Theme.BoxHeader,
        BorderSizePixel = 0,
        ZIndex = 32,
        Parent = modalHeader,
    })

    local modalTitle = create("TextLabel", {
        Size = UDim2.new(1, -50, 1, 0),
        Position = UDim2.fromOffset(14, 0),
        BackgroundTransparency = 1,
        Text = "Select Option",
        Font = FONT_BOLD,
        TextSize = 16,
        TextColor3 = Theme.Text,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextTruncate = Enum.TextTruncate.AtEnd,
        ZIndex = 33,
        Parent = modalHeader,
    })

    local modalCloseBtn = create("TextButton", {
        Size = UDim2.fromOffset(26, 26),
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -10, 0.5, 0),
        BackgroundColor3 = Theme.Item,
        Text = "X",
        Font = FONT_BOLD,
        TextSize = 14,
        TextColor3 = Theme.Text,
        AutoButtonColor = false,
        ZIndex = 33,
        Parent = modalHeader,
    })
    addCorner(modalCloseBtn, 7)

    local modalSearchWrap = create("Frame", {
        Size = UDim2.new(1, -22, 0, 32),
        Position = UDim2.fromOffset(11, 50),
        BackgroundColor3 = Theme.InputBg,
        Visible = false,
        ZIndex = 32,
        Parent = modalCard,
    })
    addCorner(modalSearchWrap, 8)
    addStroke(modalSearchWrap, Theme.Border, 0.25, 1)

    local modalSearchBox = create("TextBox", {
        Size = UDim2.new(1, -16, 1, 0),
        Position = UDim2.fromOffset(9, 0),
        BackgroundTransparency = 1,
        Text = "",
        PlaceholderText = "Search list...",
        PlaceholderColor3 = Theme.Muted,
        Font = FONT_SEMI,
        TextSize = 14,
        TextColor3 = Theme.Text,
        TextXAlignment = Enum.TextXAlignment.Left,
        ClearTextOnFocus = false,
        TextEditable = true,
        Active = true,
        Selectable = true,
        ZIndex = 33,
        Parent = modalSearchWrap,
    })

    local modalScroll = create("ScrollingFrame", {
        Size = UDim2.new(1, -22, 1, -62),
        Position = UDim2.fromOffset(11, 50),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ScrollBarThickness = 4,
        VerticalScrollBarInset = Enum.ScrollBarInset.ScrollBar,
        ScrollBarImageColor3 = Theme.Accent,
        CanvasSize = UDim2.fromOffset(0, 0),
        AutomaticCanvasSize = Enum.AutomaticSize.Y,
        ZIndex = 32,
        Parent = modalCard,
    })
    create("UIListLayout", { Padding = UDim.new(0, 5), SortOrder = Enum.SortOrder.LayoutOrder, Parent = modalScroll })

    local modalDoneBtn = create("TextButton", {
        Size = UDim2.new(1, -22, 0, 32),
        Position = UDim2.new(0, 11, 1, -40),
        BackgroundColor3 = Theme.AccentSoft,
        Text = "Done",
        Font = FONT_BOLD,
        TextSize = 15,
        TextColor3 = Theme.Accent,
        AutoButtonColor = false,
        Visible = false,
        ZIndex = 32,
        Parent = modalCard,
    })
    addCorner(modalDoneBtn, 8)
    addStroke(modalDoneBtn, Theme.Accent, 0.2, 1.2)

    local currentModalRenderer = nil
    local function closeModal()
        elevateIdentity()
        modalOverlay.Visible = false
        currentModalRenderer = nil
    end

    modalCloseBtn.MouseButton1Click:Connect(closeModal)
    modalDoneBtn.MouseButton1Click:Connect(closeModal)
    modalOverlay.MouseButton1Click:Connect(closeModal)

    track(modalSearchBox:GetPropertyChangedSignal("Text"):Connect(function()
        if currentModalRenderer then currentModalRenderer() end
    end))

    local function openDropdownModal(titleText, getOptions, isSelected, onPick, isMulti, forceSearch)
        elevateIdentity()
        local optsAll = getOptions()
        local showSearch = (forceSearch == true) or (#optsAll > 6)
        local showDone = (isMulti == true)

        modalTitle.Text = titleText
        modalSearchBox.Text = ""
        modalSearchWrap.Visible = showSearch
        modalDoneBtn.Visible = showDone

        local scrollTop = showSearch and 90 or 50
        local bottomSpace = showDone and 48 or 12
        local contentH = (#optsAll * 39) + 4
        local cardH = math.clamp(scrollTop + contentH + bottomSpace, 120, 320)

        modalCard.Size = UDim2.fromOffset(330, cardH)
        modalScroll.Position = UDim2.fromOffset(11, scrollTop)
        modalScroll.Size = UDim2.new(1, -22, 1, -(scrollTop + bottomSpace))

        local function render()
            elevateIdentity()
            for _, ch in ipairs(modalScroll:GetChildren()) do
                if ch:IsA("TextButton") or ch:IsA("TextLabel") then ch:Destroy() end
            end
            local q = showSearch and string.lower(modalSearchBox.Text or "") or ""
            local opts = getOptions()
            local shown = 0
            for idx, item in ipairs(opts) do
                local s = tostring(item)
                if q == "" or string.find(string.lower(s), q, 1, true) ~= nil then
                    shown = shown + 1
                    local sel = isSelected(item)
                    local row = create("TextButton", {
                        Size = UDim2.new(1, -4, 0, 34),
                        BackgroundColor3 = sel and Theme.AccentSoft or Theme.Item,
                        Text = (sel and "  [✓]  " or "  ") .. s,
                        Font = sel and FONT_BOLD or FONT_SEMI,
                        TextSize = 15,
                        TextColor3 = sel and Theme.Accent or Theme.Text,
                        TextXAlignment = Enum.TextXAlignment.Left,
                        TextTruncate = Enum.TextTruncate.AtEnd,
                        AutoButtonColor = false,
                        LayoutOrder = idx,
                        ZIndex = 33,
                        Parent = modalScroll,
                    })
                    addCorner(row, 8)
                    if sel then addStroke(row, Theme.Accent, 0.35, 1) end
                    row.MouseButton1Click:Connect(function()
                        onPick(item)
                        if isMulti then render() else closeModal() end
                    end)
                end
            end
            if shown == 0 then
                create("TextLabel", {
                    Size = UDim2.new(1, 0, 0, 32),
                    BackgroundTransparency = 1,
                    Text = "Not found.",
                    Font = FONT_SEMI,
                    TextSize = 14,
                    TextColor3 = Theme.Muted,
                    ZIndex = 33,
                    Parent = modalScroll,
                })
            end
        end

        currentModalRenderer = render
        render()
        modalOverlay.Visible = true
    end

    -- Dragging
    local savedMainPos = windowRoot.Position
    local function bindMainDrag(handle)
        local dragging, dragStart, startPos = false, nil, nil
        track(handle.InputBegan:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                dragging = true
                dragStart = input.Position
                startPos = windowRoot.Position
            end
        end))
        track(UserInputService.InputChanged:Connect(function(input)
            if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
                local delta = input.Position - dragStart
                savedMainPos = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
                windowRoot.Position = savedMainPos
            end
        end))
        track(UserInputService.InputEnded:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                dragging = false
            end
        end))
    end
    bindMainDrag(topbar)
    bindMainDrag(brandArea)

    -- Minimized Pill
    local savedPillPos = UDim2.new(0.5, 0, 0, 16)
    local pillBtn = create("TextButton", {
        Name = "MinimizedPill",
        AnchorPoint = Vector2.new(0.5, 0),
        Position = savedPillPos,
        AutomaticSize = Enum.AutomaticSize.X,
        Size = UDim2.fromOffset(0, 36),
        BackgroundColor3 = Theme.Sidebar,
        BackgroundTransparency = 0.03,
        Text = "",
        AutoButtonColor = false,
        Visible = false,
        ZIndex = 40,
        Parent = screenGui,
    })
    addCorner(pillBtn, 99)
    addPadding(pillBtn, 0, 14, 0, 14)
    local pillStroke = addStroke(pillBtn, Color3.new(1, 1, 1), 0.1, 1.4)
    create("UIGradient", { Color = ColorSequence.new(Theme.Accent, Theme.Accent2), Parent = pillStroke })
    create("UIListLayout", {
        FillDirection = Enum.FillDirection.Horizontal,
        VerticalAlignment = Enum.VerticalAlignment.Center,
        SortOrder = Enum.SortOrder.LayoutOrder,
        Padding = UDim.new(0, 9),
        Parent = pillBtn,
    })

    local pillDot = create("Frame", {
        Size = UDim2.fromOffset(8, 8),
        BackgroundColor3 = Theme.Accent2,
        BorderSizePixel = 0,
        LayoutOrder = 1,
        Parent = pillBtn,
    })
    addCorner(pillDot, 99)

    create("TextLabel", {
        BackgroundTransparency = 1,
        AutomaticSize = Enum.AutomaticSize.X,
        Size = UDim2.new(0, 0, 1, 0),
        Font = FONT_BOLD,
        Text = "Open " .. hubName,
        TextColor3 = Theme.Text,
        TextSize = 14,
        LayoutOrder = 2,
        Parent = pillBtn,
    })

    create("Frame", {
        Size = UDim2.fromOffset(1, 16),
        BackgroundColor3 = Theme.Border,
        BorderSizePixel = 0,
        LayoutOrder = 3,
        Parent = pillBtn,
    })

    local fpsLabel = create("TextLabel", {
        BackgroundTransparency = 1,
        AutomaticSize = Enum.AutomaticSize.X,
        Size = UDim2.new(0, 0, 1, 0),
        Font = FONT_BOLD,
        Text = "60 FPS",
        TextColor3 = Theme.Success,
        TextSize = 13,
        LayoutOrder = 4,
        Parent = pillBtn,
    })

    local pingLabel = create("TextLabel", {
        BackgroundTransparency = 1,
        AutomaticSize = Enum.AutomaticSize.X,
        Size = UDim2.new(0, 0, 1, 0),
        Font = FONT_BOLD,
        Text = "0 ms",
        TextColor3 = Theme.Accent,
        TextSize = 13,
        LayoutOrder = 5,
        Parent = pillBtn,
    })

    local pillDragging, pillDragged, pillDragStart, pillStartPos = false, false, nil, nil
    track(pillBtn.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            pillDragging = true
            pillDragged = false
            pillDragStart = input.Position
            pillStartPos = pillBtn.Position
        end
    end))
    track(UserInputService.InputChanged:Connect(function(input)
        if pillDragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
            local delta = input.Position - pillDragStart
            if math.abs(delta.X) > 6 or math.abs(delta.Y) > 6 then pillDragged = true end
            if pillDragged then
                savedPillPos = UDim2.new(pillStartPos.X.Scale, pillStartPos.X.Offset + delta.X, pillStartPos.Y.Scale, pillStartPos.Y.Offset + delta.Y)
                pillBtn.Position = savedPillPos
            end
        end
    end))
    track(UserInputService.InputEnded:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            pillDragging = false
        end
    end))

    local statsConn = nil
    local dataPingItem = nil
    pcall(function() dataPingItem = Stats.Network.ServerStatsItem["Data Ping"] end)

    local function stopStats()
        if statsConn then statsConn:Disconnect(); statsConn = nil end
    end
    local function startStats()
        if statsConn then return end
        local frames, lastT = 0, os.clock()
        statsConn = RunService.RenderStepped:Connect(function()
            frames = frames + 1
            local now = os.clock()
            local dt = now - lastT
            if dt >= 0.75 then
                local fps = math.floor((frames / dt) + 0.5)
                frames = 0
                lastT = now
                elevateIdentity()
                fpsLabel.Text = tostring(fps) .. " FPS"
                fpsLabel.TextColor3 = (fps >= 50 and Theme.Success) or (fps >= 30 and Theme.Warning) or Theme.Danger
                local pingMs = 0
                if dataPingItem then
                    local ok, v = pcall(function() return dataPingItem:GetValue() end)
                    if ok and type(v) == "number" then pingMs = math.floor(v + 0.5) end
                end
                pingLabel.Text = tostring(pingMs) .. " ms"
                pingLabel.TextColor3 = (pingMs <= 80 and Theme.Accent) or (pingMs <= 150 and Theme.Warning) or Theme.Danger
            end
        end)
    end

    -- Notifications
    local notifyHolder = create("Frame", {
        Name = "Notifications",
        BackgroundTransparency = 1,
        AnchorPoint = Vector2.new(1, 1),
        Position = UDim2.new(1, -16, 1, -16),
        Size = UDim2.new(0, 300, 1, -32),
        ZIndex = 60,
        Parent = screenGui,
    })
    create("UIListLayout", {
        SortOrder = Enum.SortOrder.LayoutOrder,
        VerticalAlignment = Enum.VerticalAlignment.Bottom,
        HorizontalAlignment = Enum.HorizontalAlignment.Right,
        Padding = UDim.new(0, 8),
        Parent = notifyHolder,
    })

    local Window = {}
    local tabs = {}
    local activeTab = nil
    local isMinimized = false

    local function applySearchFilter()
        if not activeTab then return end
        local q = string.lower(searchBox.Text or "")
        for _, boxObj in ipairs(activeTab.Boxes) do
            if q == "" then
                if boxObj.SubTabName ~= nil then
                    boxObj.Frame.Visible = (boxObj.SubTabName == activeTab.ActiveSubTab)
                else
                    boxObj.Frame.Visible = true
                end
                for _, item in ipairs(boxObj.Items) do
                    item.Frame.Visible = (item.Frame:GetAttribute("__AetherHidden") ~= true)
                end
            else
                local boxTitleMatch = (string.find(boxObj.Key, q, 1, true) ~= nil)
                local anyChild = false
                for _, item in ipairs(boxObj.Items) do
                    local isHidden = (item.Frame:GetAttribute("__AetherHidden") == true)
                    local match = (not isHidden) and (boxTitleMatch or (string.find(item.Key, q, 1, true) ~= nil))
                    item.Frame.Visible = match
                    if match then anyChild = true end
                end
                boxObj.Frame.Visible = boxTitleMatch or anyChild
            end
        end
    end
    track(searchBox:GetPropertyChangedSignal("Text"):Connect(applySearchFilter))

    local currentDrawerBox = nil
    local drawerVisible = false

    local function updateActiveDrawer(preferredBox)
        if destroyed then return end
        elevateIdentity()

        local chosen = nil
        if activeTab and activeTab.Page then
            local pageObj = activeTab.Page
            local viewTop = pageObj.AbsolutePosition.Y
            local viewBot = viewTop + pageObj.AbsoluteSize.Y
            local bestOverlap = -1

            -- Check all expanded Full boxes with a StatusPanel on the active tab
            local openBoxes = {}
            for _, b in ipairs(activeTab.Boxes) do
                if b.StatusPanel and b.HasStatus and b.IsOpen and b.IsOpen() and b.Frame.Visible then
                    table.insert(openBoxes, b)
                end
            end

            if #openBoxes == 1 then
                chosen = openBoxes[1]
            elseif #openBoxes > 1 then
                -- Scroll-spy: pick the open box with the largest visible area in the viewport
                for _, b in ipairs(openBoxes) do
                    local bTop = b.Frame.AbsolutePosition.Y
                    local bBot = bTop + b.Frame.AbsoluteSize.Y
                    local overlap = math.max(0, math.min(bBot, viewBot) - math.max(bTop, viewTop))
                    if overlap > bestOverlap then
                        bestOverlap = overlap
                        chosen = b
                    end
                end
                if (bestOverlap <= 0) and preferredBox and preferredBox.IsOpen and preferredBox.IsOpen() then
                    chosen = preferredBox
                end
            end
        end

        if chosen then
            if currentDrawerBox ~= chosen then
                if currentDrawerBox and currentDrawerBox.StatusPanel then
                    currentDrawerBox.StatusPanel.Visible = false
                end
                currentDrawerBox = chosen
                chosen.StatusPanel.Visible = true
                drawerTitleLbl.Text = tostring(chosen.Title or "Live Status")
                drawerScroll.CanvasPosition = Vector2.new(0, 0)
            end
            if not drawerVisible then
                drawerVisible = true
                statusDrawer.Position = UDim2.new(1, 0, 0.5, 0)
                statusDrawer.Visible = true
                tween(statusDrawer, TWEEN_FAST, { Position = UDim2.new(1, 10, 0.5, 0) })
            end
        else
            if currentDrawerBox and currentDrawerBox.StatusPanel then
                currentDrawerBox.StatusPanel.Visible = false
            end
            currentDrawerBox = nil
            if drawerVisible then
                drawerVisible = false
                tween(statusDrawer, TWEEN_FAST, { Position = UDim2.new(1, 0, 0.5, 0) })
                task.delay(0.18, function()
                    if not drawerVisible and not destroyed then
                        elevateIdentity()
                        pcall(function() statusDrawer.Visible = false end)
                    end
                end)
            end
        end
    end

    function Window:Show()
        if destroyed then return end
        elevateIdentity()
        isMinimized = false
        pillBtn.Visible = false
        windowRoot.Visible = true
        playCreditPop()
        updateActiveDrawer()
        -- Restore previously active toggles after dynamic dropdown lists finish populating
        if not togglesRestored then
            togglesRestored = true
            if #pendingToggleRestores > 0 then
                task.delay(1.15, function()
                    if destroyed or tearingDown then return end
                    for _, fn in ipairs(pendingToggleRestores) do
                        if destroyed or tearingDown then break end
                        pcall(fn)
                        task.wait(0.06)
                    end
                end)
            end
        end
    end

    function Window:IsDestroyed()
        return destroyed == true
    end

    function Window:IsVisible()
        return (not destroyed) and (not isMinimized) and (windowRoot.Visible == true)
    end

    function Window:GetConfigFileName()
        return configFile
    end

    function Window:GetConfigSnapshot()
        local copy = {}
        for k, v in pairs(configData) do
            if type(v) == "table" then
                local sub = {}
                for i, sv in ipairs(v) do sub[i] = sv end
                copy[k] = sub
            else
                copy[k] = v
            end
        end
        return copy
    end

    function Window:ApplyConfigSnapshot(newTbl)
        if type(newTbl) ~= "table" then return false end
        configData = {}
        for k, v in pairs(newTbl) do
            if type(v) == "table" then
                local sub = {}
                for i, sv in ipairs(v) do sub[i] = sv end
                configData[k] = sub
            else
                configData[k] = v
            end
        end
        flushConfigNow()
        return true
    end

    function Window:ResetConfig()
        configData = {}
        _G.__AetherConfigFallback[configFile] = {}
        if type(writefile) == "function" then
            pcall(function() writefile(configFile, "{}") end)
        end
    end

    function Window:SetMinimized(state)
        isMinimized = state == true
        elevateIdentity()
        if isMinimized then
            closeModal()
            windowRoot.Visible = false
            pillBtn.Visible = true
            startStats()
        else
            stopStats()
            pillBtn.Visible = false
            windowRoot.Visible = true
            playCreditPop()
            updateActiveDrawer()
            if activeTab and type(activeTab.SelectCallbacks) == "table" then
                for _, fn in ipairs(activeTab.SelectCallbacks) do
                    task.spawn(pcall, fn)
                end
            end
        end
    end

    minBtn.MouseButton1Click:Connect(function() Window:SetMinimized(true) end)
    pillBtn.MouseButton1Click:Connect(function()
        if not pillDragged then Window:SetMinimized(false) end
    end)

    track(UserInputService.InputBegan:Connect(function(input, gp)
        if gp or destroyed then return end
        if input.KeyCode == toggleKey then
            if isMinimized then
                Window:SetMinimized(false)
            else
                elevateIdentity()
                windowRoot.Visible = not windowRoot.Visible
                if windowRoot.Visible then
                    playCreditPop()
                    updateActiveDrawer()
                end
            end
        end
    end))

    function Window:Notify(ncfg)
        if destroyed then return end
        elevateIdentity()
        ncfg = ncfg or {}
        local title = ncfg.Title or hubName
        local content = ncfg.Content or ""
        local duration = ncfg.Duration or 3.5
        local style = ncfg.Style or "Default"

        local col = Theme.Accent
        if style == "Success" then col = Theme.Success
        elseif style == "Warning" then col = Theme.Warning
        elseif style == "Danger" then col = Theme.Danger end

        local toast = create("Frame", {
            Size = UDim2.new(1, 0, 0, 0),
            AutomaticSize = Enum.AutomaticSize.Y,
            BackgroundColor3 = Theme.Sidebar,
            BackgroundTransparency = 0.02,
            ClipsDescendants = true,
            Parent = notifyHolder,
        })
        addCorner(toast, 10)
        addStroke(toast, col, 0.25, 1.3)

        create("Frame", {
            Size = UDim2.new(0, 4, 1, -14),
            Position = UDim2.fromOffset(0, 7),
            BackgroundColor3 = col,
            BorderSizePixel = 0,
            Parent = toast,
        })

        local inner = create("Frame", {
            BackgroundTransparency = 1,
            Size = UDim2.new(1, 0, 0, 0),
            AutomaticSize = Enum.AutomaticSize.Y,
            Parent = toast,
        })
        addPadding(inner, 9, 12, 11, 14)
        create("UIListLayout", { Padding = UDim.new(0, 3), SortOrder = Enum.SortOrder.LayoutOrder, Parent = inner })

        create("TextLabel", {
            BackgroundTransparency = 1,
            Size = UDim2.new(1, 0, 0, 17),
            Font = FONT_BOLD,
            Text = title,
            TextColor3 = Theme.Text,
            TextSize = 15,
            TextXAlignment = Enum.TextXAlignment.Left,
            LayoutOrder = 1,
            Parent = inner,
        })

        create("TextLabel", {
            BackgroundTransparency = 1,
            Size = UDim2.new(1, 0, 0, 0),
            AutomaticSize = Enum.AutomaticSize.Y,
            Font = FONT_SEMI,
            Text = content,
            TextColor3 = Theme.Subtext,
            TextSize = 13.5,
            TextWrapped = true,
            TextXAlignment = Enum.TextXAlignment.Left,
            LayoutOrder = 2,
            Parent = inner,
        })

        local bar = create("Frame", {
            AnchorPoint = Vector2.new(0, 1),
            Position = UDim2.new(0, 0, 1, 0),
            Size = UDim2.new(1, 0, 0, 3),
            BackgroundColor3 = col,
            BorderSizePixel = 0,
            Parent = toast,
        })

        tween(bar, TweenInfo.new(duration, Enum.EasingStyle.Linear), { Size = UDim2.new(0, 0, 0, 3) })
        task.delay(duration, function()
            if toast and toast.Parent then
                elevateIdentity()
                pcall(function() toast:Destroy() end)
            end
        end)
    end

    function Window:Destroy()
        if destroyed then return end
        tearingDown = true
        _G.__AetherTeardown = true
        flushConfigNow()
        destroyed = true
        -- Cleanly stop every active toggle/loop from this script instance (zero ghost loops on reload!)
        for _, t in ipairs(activeToggles) do
            if type(t.get) == "function" and t.get() == true and type(t.stop) == "function" then
                pcall(t.stop)
            end
        end
        activeToggles = {}
        _G.__AetherTeardown = false
        stopStats()
        for _, c in ipairs(connections) do pcall(function() c:Disconnect() end) end
        connections = {}
        elevateIdentity()
        pcall(function() screenGui:Destroy() end)
    end

    closeBtn.MouseButton1Click:Connect(function() Window:Destroy() end)
    _G.__AetherUICleanup = function() Window:Destroy() end

    -- Tab & Collapsible 2-Column Bento Box System
    local tabCount = 0

    local function selectTab(tabObj)
        if activeTab == tabObj then return end
        elevateIdentity()
        closeModal()
        for _, t in ipairs(tabs) do
            local isCur = (t == tabObj)
            t.Page.Visible = isCur
            tween(t.Btn, TWEEN_FAST, {
                BackgroundColor3 = isCur and Theme.AccentSoft or Theme.Sidebar,
                BackgroundTransparency = isCur and 0 or 1,
            })
            tween(t.Label, TWEEN_FAST, { TextColor3 = isCur and Theme.Text or Theme.Subtext })
            if t.BadgeImg then
                tween(t.Badge, TWEEN_FAST, { BackgroundColor3 = isCur and Theme.Accent or Theme.Item })
                tween(t.BadgeImg, TWEEN_FAST, { ImageColor3 = isCur and Theme.Bg or Theme.Subtext })
            else
                tween(t.Badge, TWEEN_FAST, {
                    BackgroundColor3 = isCur and Theme.Accent or Theme.Item,
                    TextColor3 = isCur and Theme.Bg or Theme.Subtext,
                })
            end
            t.Indicator.Visible = isCur
        end
        activeTab = tabObj
        activeTabTitle.Text = tabObj.Name
        searchBox.Text = ""
        applySearchFilter()
        playCreditPop()
        updateActiveDrawer()
        if type(tabObj.SelectCallbacks) == "table" then
            for _, fn in ipairs(tabObj.SelectCallbacks) do
                task.spawn(pcall, fn)
            end
        end
    end

    function Window:CreateTab(tabName, iconBadge)
        tabCount = tabCount + 1
        local isImgIcon = (type(iconBadge) == "string" and string.sub(iconBadge, 1, 13) == "rbxassetid://")
        local badgeText = (not isImgIcon) and (iconBadge or string.upper(string.sub(tabName, 1, 1))) or ""

        local tabBtn = create("TextButton", {
            Size = UDim2.new(1, 0, 0, 34),
            BackgroundColor3 = Theme.Sidebar,
            BackgroundTransparency = 1,
            Text = "",
            AutoButtonColor = false,
            LayoutOrder = tabCount,
            Parent = tabScroll,
        })
        addCorner(tabBtn, 8)

        local indicator = create("Frame", {
            Size = UDim2.new(0, 3, 0, 18),
            Position = UDim2.new(0, 0, 0.5, -9),
            BackgroundColor3 = Theme.Accent,
            BorderSizePixel = 0,
            Visible = false,
            Parent = tabBtn,
        })
        addCorner(indicator, 99)

        local badge, badgeImg
        if isImgIcon then
            badge = create("Frame", {
                Size = UDim2.fromOffset(22, 22),
                Position = UDim2.fromOffset(7, 6),
                BackgroundColor3 = Theme.Item,
                BorderSizePixel = 0,
                Parent = tabBtn,
            })
            addCorner(badge, 6)
            badgeImg = create("ImageLabel", {
                Size = UDim2.fromOffset(14, 14),
                AnchorPoint = Vector2.new(0.5, 0.5),
                Position = UDim2.fromScale(0.5, 0.5),
                BackgroundTransparency = 1,
                Image = iconBadge,
                ImageColor3 = Theme.Subtext,
                ScaleType = Enum.ScaleType.Fit,
                Parent = badge,
            })
        else
            badge = create("TextLabel", {
                Size = UDim2.fromOffset(22, 22),
                Position = UDim2.fromOffset(7, 6),
                BackgroundColor3 = Theme.Item,
                Text = badgeText,
                Font = FONT_BOLD,
                TextSize = 12,
                TextColor3 = Theme.Subtext,
                Parent = tabBtn,
            })
            addCorner(badge, 6)
        end

        local label = create("TextLabel", {
            Size = UDim2.new(1, -38, 1, 0),
            Position = UDim2.fromOffset(34, 0),
            BackgroundTransparency = 1,
            Text = tabName,
            Font = FONT_BOLD,
            TextSize = 14,
            TextColor3 = Theme.Subtext,
            TextXAlignment = Enum.TextXAlignment.Left,
            TextTruncate = Enum.TextTruncate.AtEnd,
            Parent = tabBtn,
        })

        local page = create("ScrollingFrame", {
            Name = "Page_" .. tabName,
            Size = UDim2.fromScale(1, 1),
            BackgroundTransparency = 1,
            BorderSizePixel = 0,
            ScrollBarThickness = 4,
            VerticalScrollBarInset = Enum.ScrollBarInset.ScrollBar,
            ScrollBarImageColor3 = Theme.Border,
            CanvasSize = UDim2.fromOffset(0, 0),
            AutomaticCanvasSize = Enum.AutomaticSize.Y,
            Visible = false,
            Parent = pagesHolder,
        })

        local pageStack = create("Frame", {
            Name = "PageStack",
            Position = UDim2.fromOffset(12, 12),
            Size = UDim2.new(1, -24, 0, 0),
            AutomaticSize = Enum.AutomaticSize.Y,
            BackgroundTransparency = 1,
            Parent = page,
        })
        track(page:GetPropertyChangedSignal("CanvasPosition"):Connect(function()
            if activeTab and activeTab.Page == page then
                updateActiveDrawer()
            end
        end))
        addPadding(pageStack, 0, 0, 14, 0)
        create("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 10), Parent = pageStack })

        local subTabBar = create("Frame", {
            Name = "SubTabBar",
            Size = UDim2.new(1, 0, 0, 36),
            BackgroundColor3 = Theme.Sidebar,
            Visible = false,
            LayoutOrder = 0,
            Parent = pageStack,
        })
        addCorner(subTabBar, 10)
        addStroke(subTabBar, Theme.Border, 0.25, 1.1)
        addPadding(subTabBar, 4, 4, 4, 4)
        create("UIListLayout", {
            FillDirection = Enum.FillDirection.Horizontal,
            VerticalAlignment = Enum.VerticalAlignment.Center,
            SortOrder = Enum.SortOrder.LayoutOrder,
            Padding = UDim.new(0, 5),
            Parent = subTabBar,
        })

        local fullCol = create("Frame", {
            Name = "FullColumn",
            Size = UDim2.new(1, 0, 0, 0),
            AutomaticSize = Enum.AutomaticSize.Y,
            BackgroundTransparency = 1,
            Visible = false,
            LayoutOrder = 1,
            Parent = pageStack,
        })
        create("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 10), Parent = fullCol })

        local columnsWrap = create("Frame", {
            Name = "ColumnsWrap",
            Size = UDim2.new(1, 0, 0, 0),
            AutomaticSize = Enum.AutomaticSize.Y,
            BackgroundTransparency = 1,
            Visible = false,
            LayoutOrder = 2,
            Parent = pageStack,
        })

        local leftCol = create("Frame", {
            Name = "LeftColumn",
            Size = UDim2.new(0.5, -5, 0, 0),
            Position = UDim2.fromOffset(0, 0),
            AutomaticSize = Enum.AutomaticSize.Y,
            BackgroundTransparency = 1,
            Parent = columnsWrap,
        })
        create("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 10), Parent = leftCol })

        local rightCol = create("Frame", {
            Name = "RightColumn",
            Size = UDim2.new(0.5, -5, 0, 0),
            Position = UDim2.new(0.5, 5, 0, 0),
            AutomaticSize = Enum.AutomaticSize.Y,
            BackgroundTransparency = 1,
            Parent = columnsWrap,
        })
        create("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 10), Parent = rightCol })

        local tabObj = {
            Name = tabName,
            Btn = tabBtn,
            Label = label,
            Badge = badge,
            BadgeImg = badgeImg,
            Indicator = indicator,
            Page = page,
            Boxes = {},
            SubTabs = {},
            ActiveSubTab = nil,
            SelectCallbacks = {},
        }
        table.insert(tabs, tabObj)

        local function selectSubTab(subName)
            elevateIdentity()
            tabObj.ActiveSubTab = subName
            for _, st in ipairs(tabObj.SubTabs) do
                local isCur = (st.Name == subName)
                tween(st.Btn, TWEEN_FAST, {
                    BackgroundColor3 = isCur and Theme.AccentSoft or Theme.Item,
                    BackgroundTransparency = 0,
                })
                tween(st.Label, TWEEN_FAST, {
                    TextColor3 = isCur and Theme.Accent or Color3.fromRGB(205, 214, 228),
                })
                st.Stroke.Color = isCur and Theme.Accent or Theme.Border
                st.Stroke.Transparency = isCur and 0.05 or 0.2
            end
            for _, b in ipairs(tabObj.Boxes) do
                if b.SubTabName ~= nil then
                    b.Frame.Visible = (b.SubTabName == subName)
                end
            end
            page.CanvasPosition = Vector2.new(0, 0)
        end

        local function ensureSubTab(subName)
            for _, st in ipairs(tabObj.SubTabs) do
                if st.Name == subName then return st end
            end
            subTabBar.Visible = true
            local idx = #tabObj.SubTabs + 1
            local stBtn = create("TextButton", {
                Name = "SubTab_" .. tostring(subName),
                Size = UDim2.new(1, 0, 1, 0),
                BackgroundColor3 = Theme.Item,
                BackgroundTransparency = 0,
                Text = "",
                AutoButtonColor = false,
                LayoutOrder = idx,
                Parent = subTabBar,
            })
            addCorner(stBtn, 7)
            local stStroke = addStroke(stBtn, Theme.Border, 0.2, 1.2)

            local stDot = create("Frame", {
                Size = UDim2.fromOffset(6, 6),
                AnchorPoint = Vector2.new(0, 0.5),
                Position = UDim2.new(0, 8, 0.5, 0),
                BackgroundColor3 = Theme.Muted,
                BorderSizePixel = 0,
                Parent = stBtn,
            })
            addCorner(stDot, 99)

            local stLbl = create("TextLabel", {
                Size = UDim2.new(1, -20, 1, 0),
                Position = UDim2.fromOffset(18, 0),
                BackgroundTransparency = 1,
                Text = tostring(subName),
                Font = FONT_BOLD,
                TextSize = 13,
                TextColor3 = Color3.fromRGB(205, 214, 228),
                TextXAlignment = Enum.TextXAlignment.Left,
                TextTruncate = Enum.TextTruncate.AtEnd,
                Parent = stBtn,
            })

            local stObj = {
                Name = subName,
                Btn = stBtn,
                Label = stLbl,
                Dot = stDot,
                Stroke = stStroke,
            }
            table.insert(tabObj.SubTabs, stObj)

            -- Re-balance equal widths across all Sub-Tab buttons
            local n = #tabObj.SubTabs
            local gapOffset = ((n - 1) * 5) / n
            for _, s in ipairs(tabObj.SubTabs) do
                s.Btn.Size = UDim2.new(1 / n, -gapOffset, 1, 0)
            end

            stBtn.MouseEnter:Connect(function()
                if tabObj.ActiveSubTab ~= subName then
                    tween(stBtn, TWEEN_FAST, { BackgroundColor3 = Theme.ItemHover })
                    stStroke.Color = Theme.Accent
                    stStroke.Transparency = 0.5
                end
            end)
            stBtn.MouseLeave:Connect(function()
                if tabObj.ActiveSubTab ~= subName then
                    tween(stBtn, TWEEN_FAST, { BackgroundColor3 = Theme.Item })
                    stStroke.Color = Theme.Border
                    stStroke.Transparency = 0.2
                end
            end)
            stBtn.MouseButton1Click:Connect(function()
                selectSubTab(subName)
            end)

            if tabObj.ActiveSubTab == nil then
                selectSubTab(subName)
            end
            return stObj
        end

        tabBtn.MouseEnter:Connect(function()
            if activeTab ~= tabObj then tween(tabBtn, TWEEN_FAST, { BackgroundColor3 = Theme.Item, BackgroundTransparency = 0.25 }) end
        end)
        tabBtn.MouseLeave:Connect(function()
            if activeTab ~= tabObj then tween(tabBtn, TWEEN_FAST, { BackgroundColor3 = Theme.Sidebar, BackgroundTransparency = 1 }) end
        end)
        tabBtn.MouseButton1Click:Connect(function() selectTab(tabObj) end)

        local boxCount = 0
        local Tab = {}
        function Tab:IsActive()
            return (not destroyed) and (activeTab == tabObj)
        end
        function Tab:OnSelect(fn)
            if type(fn) == "function" then
                table.insert(tabObj.SelectCallbacks, fn)
            end
        end

        -- CreateBox(boxTitle, side, boxOpts)
        -- side = "Left" | "Right" | "Full"
        -- boxOpts = { Collapsible = true/false, DefaultOpen = true/false, Status = "IDLE", SubStatus = "W1" }
        function Tab:CreateBox(boxTitle, side, boxOpts)
            boxCount = boxCount + 1
            boxOpts = boxOpts or {}
            local subTabName = boxOpts.SubTab
            local subTabObj = nil
            if subTabName ~= nil then
                subTabObj = ensureSubTab(subTabName)
            end
            local collapsible = (subTabName == nil) and (boxOpts.Collapsible == true)
            local isOpen = (subTabName ~= nil) or (boxOpts.DefaultOpen ~= false)
            local isFullBox = (side == "Full")

            local targetCol
            if isFullBox then
                fullCol.Visible = true
                targetCol = fullCol
            else
                columnsWrap.Visible = true
                if side == "Right" then
                    targetCol = rightCol
                elseif side == "Left" then
                    targetCol = leftCol
                else
                    targetCol = (boxCount % 2 == 1) and leftCol or rightCol
                end
            end

            local boxFrame = create("Frame", {
                Name = "Box_" .. tostring(boxTitle),
                Size = UDim2.new(1, 0, 0, 0),
                AutomaticSize = Enum.AutomaticSize.Y,
                BackgroundColor3 = Theme.Box,
                Visible = (subTabName == nil) or (tabObj.ActiveSubTab == subTabName),
                LayoutOrder = boxCount,
                Parent = targetCol,
            })
            addCorner(boxFrame, 10)
            addStroke(boxFrame, Theme.Border, 0.25, 1.2)

            local boxHead = create("TextButton", {
                Size = UDim2.new(1, 0, 0, 34),
                BackgroundColor3 = Color3.new(1, 1, 1),
                BorderSizePixel = 0,
                Text = "",
                AutoButtonColor = false,
                Parent = boxFrame,
            })
            addCorner(boxHead, 10)
            create("UIGradient", {
                Color = ColorSequence.new({
                    ColorSequenceKeypoint.new(0, Color3.fromRGB(24, 46, 72)),
                    ColorSequenceKeypoint.new(0.55, Color3.fromRGB(26, 36, 56)),
                    ColorSequenceKeypoint.new(1, Color3.fromRGB(22, 29, 46)),
                }),
                Parent = boxHead,
            })
            local headBottomFix = create("Frame", {
                Size = UDim2.new(1, 0, 0, 10),
                Position = UDim2.new(0, 0, 1, -10),
                BackgroundColor3 = Color3.new(1, 1, 1),
                BorderSizePixel = 0,
                Visible = isOpen,
                Parent = boxHead,
            })
            create("UIGradient", {
                Color = ColorSequence.new({
                    ColorSequenceKeypoint.new(0, Color3.fromRGB(24, 46, 72)),
                    ColorSequenceKeypoint.new(0.55, Color3.fromRGB(26, 36, 56)),
                    ColorSequenceKeypoint.new(1, Color3.fromRGB(22, 29, 46)),
                }),
                Parent = headBottomFix,
            })
            local headDivider = create("Frame", {
                Size = UDim2.new(1, 0, 0, 1),
                Position = UDim2.new(0, 0, 1, -1),
                BackgroundColor3 = Theme.Accent,
                BackgroundTransparency = 0.65,
                BorderSizePixel = 0,
                Visible = isOpen,
                Parent = boxHead,
            })

            local dot = create("Frame", {
                Size = UDim2.fromOffset(7, 7),
                Position = UDim2.fromOffset(10, 13),
                BackgroundColor3 = Theme.Accent,
                BorderSizePixel = 0,
                Parent = boxHead,
            })
            addCorner(dot, 99)

            local titleRightPad = collapsible and (isFullBox and 170 or 92) or 26
            create("TextLabel", {
                Size = UDim2.new(1, -titleRightPad, 1, 0),
                Position = UDim2.fromOffset(22, 0),
                BackgroundTransparency = 1,
                Text = tostring(boxTitle or "Feature"),
                Font = FONT_BOLD,
                TextSize = 15,
                TextColor3 = Theme.Text,
                TextXAlignment = Enum.TextXAlignment.Left,
                TextTruncate = Enum.TextTruncate.AtEnd,
                Parent = boxHead,
            })

            -- Optional Header Status Pills (SubStatus + Main Status)
            local pillsWrap = create("Frame", {
                AutomaticSize = Enum.AutomaticSize.X,
                Size = UDim2.fromOffset(0, 20),
                AnchorPoint = Vector2.new(1, 0.5),
                Position = UDim2.new(1, collapsible and -26 or -10, 0.5, 0),
                BackgroundTransparency = 1,
                Parent = boxHead,
            })
            create("UIListLayout", {
                FillDirection = Enum.FillDirection.Horizontal,
                HorizontalAlignment = Enum.HorizontalAlignment.Right,
                VerticalAlignment = Enum.VerticalAlignment.Center,
                SortOrder = Enum.SortOrder.LayoutOrder,
                Padding = UDim.new(0, 5),
                Parent = pillsWrap,
            })

            local subStatusPill = create("TextLabel", {
                AutomaticSize = Enum.AutomaticSize.X,
                Size = UDim2.fromOffset(0, 18),
                BackgroundColor3 = Theme.InputBg,
                Text = tostring(boxOpts.SubStatus or ""),
                Font = FONT_BOLD,
                TextSize = 11,
                TextColor3 = Theme.Accent,
                Visible = (boxOpts.SubStatus ~= nil and boxOpts.SubStatus ~= ""),
                LayoutOrder = 1,
                Parent = pillsWrap,
            })
            addCorner(subStatusPill, 6)
            addPadding(subStatusPill, 0, 6, 0, 6)

            local statusPill = create("TextLabel", {
                AutomaticSize = Enum.AutomaticSize.X,
                Size = UDim2.fromOffset(0, 18),
                BackgroundColor3 = Theme.InputBg,
                Text = tostring(boxOpts.Status or ""),
                Font = FONT_BOLD,
                TextSize = 11,
                TextColor3 = Theme.Subtext,
                Visible = (boxOpts.Status ~= nil and boxOpts.Status ~= ""),
                LayoutOrder = 2,
                Parent = pillsWrap,
            })
            addCorner(statusPill, 6)
            addPadding(statusPill, 0, 6, 0, 6)

            local chevronLbl = nil
            if collapsible then
                chevronLbl = create("TextLabel", {
                    Size = UDim2.fromOffset(20, 34),
                    Position = UDim2.new(1, -24, 0, 0),
                    BackgroundTransparency = 1,
                    Text = isOpen and "▲" or "▼",
                    Font = FONT_BOLD,
                    TextSize = 11,
                    TextColor3 = Theme.Accent,
                    Parent = boxHead,
                })
            end

            local boxBody = create("Frame", {
                Size = UDim2.new(1, 0, 0, 0),
                Position = UDim2.fromOffset(0, 34),
                AutomaticSize = Enum.AutomaticSize.Y,
                BackgroundTransparency = 1,
                Visible = isOpen,
                Parent = boxFrame,
            })
            addPadding(boxBody, 9, 9, 9, 9)
            create("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 8), Parent = boxBody })

            -- Unified Full-Width Box Internal Layout (Compact Live Status Strip on Top + Controls Below):
            -- [1] Compact Unified Live Status Strip (full-width clean text rows, zero empty gaps!)
            -- [2] Subtle Divider (between Live Status and Controls)
            -- [3] 2-column Horizontal Controls Grid (middle)
            -- [4] Full-Width Controls Row (bottom, e.g. Main Toggle)
            local statusStrip, statusDivider
            local ctrlGrid, ctrlLeft, ctrlRight, ctrlBottom, statusPanel
            local currentStatusRow = nil
            local currentStatusPairCount = 0
            local statusRowLineCount = 0
            local ctrlGridCount = 0
            if isFullBox then
                statusStrip = create("Frame", {
                    Name = "LiveStatusStrip",
                    Size = UDim2.new(1, 0, 0, 0),
                    AutomaticSize = Enum.AutomaticSize.Y,
                    BackgroundColor3 = Theme.InputBg,
                    Visible = false,
                    LayoutOrder = 1,
                    Parent = boxBody,
                })
                addCorner(statusStrip, 8)
                addStroke(statusStrip, Theme.Border, 0.3, 1)
                addPadding(statusStrip, 7, 10, 7, 10)
                create("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 5), Parent = statusStrip })

                statusDivider = create("Frame", {
                    Name = "StatusDivider",
                    Size = UDim2.new(1, 0, 0, 1),
                    BackgroundColor3 = Theme.Border,
                    BackgroundTransparency = 0.4,
                    BorderSizePixel = 0,
                    Visible = false,
                    LayoutOrder = 2,
                    Parent = boxBody,
                })

                ctrlGrid = create("Frame", {
                    Name = "ControlsGrid",
                    Size = UDim2.new(1, 0, 0, 0),
                    AutomaticSize = Enum.AutomaticSize.Y,
                    BackgroundTransparency = 1,
                    Visible = false,
                    LayoutOrder = 3,
                    Parent = boxBody,
                })
                ctrlLeft = create("Frame", {
                    Name = "CtrlLeft",
                    Size = UDim2.new(0.5, -4, 0, 0),
                    Position = UDim2.fromOffset(0, 0),
                    AutomaticSize = Enum.AutomaticSize.Y,
                    BackgroundTransparency = 1,
                    Parent = ctrlGrid,
                })
                create("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 7), Parent = ctrlLeft })

                ctrlRight = create("Frame", {
                    Name = "CtrlRight",
                    Size = UDim2.new(0.5, -4, 0, 0),
                    Position = UDim2.new(0.5, 4, 0, 0),
                    AutomaticSize = Enum.AutomaticSize.Y,
                    BackgroundTransparency = 1,
                    Parent = ctrlGrid,
                })
                create("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 7), Parent = ctrlRight })

                ctrlBottom = create("Frame", {
                    Name = "ControlsFullRow",
                    Size = UDim2.new(1, 0, 0, 0),
                    AutomaticSize = Enum.AutomaticSize.Y,
                    BackgroundTransparency = 1,
                    Visible = false,
                    LayoutOrder = 4,
                    Parent = boxBody,
                })
                create("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 7), Parent = ctrlBottom })
            end

            local function updateStatusDividerVis()
                if statusDivider and statusStrip then
                    local hasCtrls = (ctrlGrid and ctrlGrid.Visible) or (ctrlBottom and ctrlBottom.Visible)
                    statusDivider.Visible = statusStrip.Visible and hasCtrls
                end
            end

            local function getCtrlParent(isFullWidth, colSide)
                if not isFullBox then return boxBody end
                if isFullWidth then
                    ctrlBottom.Visible = true
                    updateStatusDividerVis()
                    return ctrlBottom
                end
                ctrlGrid.Visible = true
                updateStatusDividerVis()
                if colSide == "Left" then return ctrlLeft end
                if colSide == "Right" then return ctrlRight end
                ctrlGridCount = ctrlGridCount + 1
                return (ctrlGridCount % 2 == 1) and ctrlLeft or ctrlRight
            end

            local boxObj = {
                Frame = boxFrame,
                Title = tostring(boxTitle or "Feature"),
                Key = string.lower(tostring(boxTitle or "")),
                SubTabName = subTabName,
                Items = {},
                StatusPanel = statusPanel,
                HasStatus = false,
                IsOpen = function() return isOpen end,
            }
            table.insert(tabObj.Boxes, boxObj)

            local function setExpanded(open)
                isOpen = open == true
                elevateIdentity()
                boxBody.Visible = isOpen
                headBottomFix.Visible = isOpen
                headDivider.Visible = isOpen
                if chevronLbl then chevronLbl.Text = isOpen and "▲" or "▼" end
                if isFullBox then
                    task.defer(function()
                        updateActiveDrawer(isOpen and boxObj or nil)
                    end)
                end
            end

            if collapsible then
                boxHead.MouseButton1Click:Connect(function()
                    setExpanded(not isOpen)
                end)
            end

            local elemOrder = 0
            local function nextOrder()
                elemOrder = elemOrder + 1
                return elemOrder
            end
            local function regItem(frame, keyText)
                table.insert(boxObj.Items, { Frame = frame, Key = string.lower(tostring(keyText or "")) })
            end

            local Box = {}

            function Box:SetExpanded(open)
                setExpanded(open)
            end

            function Box:SetHeaderStatus(text, style)
                if destroyed then return end
                elevateIdentity()
                local col = Theme.Subtext
                if style == "Success" then col = Theme.Success
                elseif style == "Warning" then col = Theme.Warning
                elseif style == "Danger" then col = Theme.Danger
                elseif style == "Accent" then col = Theme.Accent end
                pcall(function()
                    statusPill.Text = tostring(text or "")
                    statusPill.TextColor3 = col
                    statusPill.Visible = (statusPill.Text ~= "")
                    local dotCol = (style == "Success" and Theme.Success) or (style == "Warning" and Theme.Warning) or Theme.Accent
                    dot.BackgroundColor3 = dotCol
                    if subTabObj and subTabObj.Dot then
                        subTabObj.Dot.BackgroundColor3 = (style == "Success" and Theme.Success) or (style == "Warning" and Theme.Warning) or Theme.Muted
                    end
                end)
            end

            function Box:SetSubStatus(text, style)
                if destroyed then return end
                elevateIdentity()
                local col = Theme.Accent
                if style == "Success" then col = Theme.Success
                elseif style == "Warning" then col = Theme.Warning
                elseif style == "Danger" then col = Theme.Danger
                elseif style == "Default" then col = Theme.Subtext end
                pcall(function()
                    subStatusPill.Text = tostring(text or "")
                    subStatusPill.TextColor3 = col
                    subStatusPill.Visible = (subStatusPill.Text ~= "")
                end)
            end

            function Box:CreateStatus(titleText, detailText, colSide)
                if isFullBox and statusStrip then
                    statusStrip.Visible = true
                    updateStatusDividerVis()

                    local isFullRow = (colSide == "Full")
                    local targetRow
                    local isRightSlot = false

                    if isFullRow or currentStatusRow == nil or currentStatusPairCount >= 2 then
                        statusRowLineCount = statusRowLineCount + 1
                        if statusRowLineCount > 1 then
                            create("Frame", {
                                Size = UDim2.new(1, 0, 0, 1),
                                BackgroundColor3 = Theme.Border,
                                BackgroundTransparency = 0.62,
                                BorderSizePixel = 0,
                                LayoutOrder = nextOrder(),
                                Parent = statusStrip,
                            })
                        end
                        targetRow = create("Frame", {
                            Size = UDim2.new(1, 0, 0, 0),
                            AutomaticSize = Enum.AutomaticSize.Y,
                            BackgroundTransparency = 1,
                            LayoutOrder = nextOrder(),
                            Parent = statusStrip,
                        })
                        if isFullRow then
                            currentStatusRow = nil
                            currentStatusPairCount = 0
                        else
                            currentStatusRow = targetRow
                            currentStatusPairCount = 1
                        end
                    else
                        targetRow = currentStatusRow
                        currentStatusPairCount = 2
                        isRightSlot = true
                    end

                    local cell = create("Frame", {
                        Size = isFullRow and UDim2.new(1, 0, 0, 0) or UDim2.new(0.5, -6, 0, 0),
                        Position = isRightSlot and UDim2.new(0.5, 6, 0, 0) or UDim2.fromOffset(0, 0),
                        AutomaticSize = Enum.AutomaticSize.Y,
                        BackgroundTransparency = 1,
                        Parent = targetRow,
                    })
                    regItem(cell, tostring(titleText) .. " " .. tostring(detailText))

                    local accentBar = create("Frame", {
                        Size = UDim2.new(0, 3, 1, -2),
                        Position = UDim2.fromOffset(0, 1),
                        BackgroundColor3 = Theme.Accent,
                        BorderSizePixel = 0,
                        Parent = cell,
                    })
                    addCorner(accentBar, 99)

                    local textCol = create("Frame", {
                        Size = UDim2.new(1, -10, 0, 0),
                        Position = UDim2.fromOffset(10, 0),
                        AutomaticSize = Enum.AutomaticSize.Y,
                        BackgroundTransparency = 1,
                        Parent = cell,
                    })
                    create("UIListLayout", { Padding = UDim.new(0, 1), SortOrder = Enum.SortOrder.LayoutOrder, Parent = textCol })

                    local tLbl = create("TextLabel", {
                        Size = UDim2.new(1, 0, 0, 16),
                        BackgroundTransparency = 1,
                        Text = tostring(titleText or "Status"),
                        Font = FONT_BOLD,
                        TextSize = 13,
                        TextColor3 = Theme.Accent,
                        TextXAlignment = Enum.TextXAlignment.Left,
                        TextTruncate = Enum.TextTruncate.AtEnd,
                        LayoutOrder = 1,
                        Parent = textCol,
                    })
                    local dLbl = create("TextLabel", {
                        Size = UDim2.new(1, 0, 0, 0),
                        AutomaticSize = Enum.AutomaticSize.Y,
                        BackgroundTransparency = 1,
                        Text = tostring(detailText or ""),
                        Font = FONT_SEMI,
                        TextSize = 12,
                        TextColor3 = Color3.fromRGB(210, 220, 235),
                        TextWrapped = true,
                        TextXAlignment = Enum.TextXAlignment.Left,
                        LayoutOrder = 2,
                        Parent = textCol,
                    })

                    local lastT, lastD, lastS = nil, nil, nil
                    return {
                        Set = function(_, nt, nd, style)
                            if destroyed then return end
                            local tStr = tostring(nt or "")
                            local rawDetail = tostring(nd or "")
                            local sKey = style or "Default"
                            if tStr == lastT and rawDetail == lastD and sKey == lastS then
                                return
                            end
                            lastT, lastD, lastS = tStr, rawDetail, sKey
                            local col = Theme.Accent
                            if style == "Success" then col = Theme.Success
                            elseif style == "Warning" then col = Theme.Warning
                            elseif style == "Danger" then col = Theme.Danger end
                            -- Clamp to max 2 info lines so Live Status always stays ultra-compact
                            local lines = {}
                            for ln in string.gmatch(rawDetail, "[^\r\n]+") do
                                table.insert(lines, ln)
                                if #lines >= 2 then break end
                            end
                            local compactDetail = (#lines > 0) and table.concat(lines, "\n") or rawDetail
                            pcall(function()
                                tLbl.Text = tStr
                                tLbl.TextColor3 = col
                                dLbl.Text = compactDetail
                                accentBar.BackgroundColor3 = col
                            end)
                        end,
                    }
                end

                local wrap = create("Frame", {
                    Size = UDim2.new(1, 0, 0, 0),
                    AutomaticSize = Enum.AutomaticSize.Y,
                    BackgroundColor3 = Theme.InputBg,
                    LayoutOrder = nextOrder(),
                    Parent = boxBody,
                })
                addCorner(wrap, 8)
                local st = addStroke(wrap, Theme.Accent, 0.45, 1)
                addPadding(wrap, 8, 9, 8, 9)
                create("UIListLayout", { Padding = UDim.new(0, 2), SortOrder = Enum.SortOrder.LayoutOrder, Parent = wrap })
                regItem(wrap, tostring(titleText) .. " " .. tostring(detailText))

                local tLbl = create("TextLabel", {
                    Size = UDim2.new(1, 0, 0, 17),
                    BackgroundTransparency = 1,
                    Text = titleText or "Status",
                    Font = FONT_BOLD,
                    TextSize = 14.5,
                    TextColor3 = Theme.Accent,
                    TextXAlignment = Enum.TextXAlignment.Left,
                    LayoutOrder = 1,
                    Parent = wrap,
                })
                local dLbl = create("TextLabel", {
                    Size = UDim2.new(1, 0, 0, 0),
                    AutomaticSize = Enum.AutomaticSize.Y,
                    BackgroundTransparency = 1,
                    Text = detailText or "",
                    Font = FONT_SEMI,
                    TextSize = 13,
                    TextColor3 = Theme.Subtext,
                    TextWrapped = true,
                    TextXAlignment = Enum.TextXAlignment.Left,
                    LayoutOrder = 2,
                    Parent = wrap,
                })

                local lastT2, lastD2, lastS2 = nil, nil, nil
                return {
                    Set = function(_, nt, nd, style)
                        if destroyed then return end
                        local tStr = tostring(nt or "")
                        local dStr = tostring(nd or "")
                        local sKey = style or "Default"
                        if tStr == lastT2 and dStr == lastD2 and sKey == lastS2 then
                            return
                        end
                        lastT2, lastD2, lastS2 = tStr, dStr, sKey
                        local col = Theme.Accent
                        if style == "Success" then col = Theme.Success
                        elseif style == "Warning" then col = Theme.Warning
                        elseif style == "Danger" then col = Theme.Danger end
                        pcall(function()
                            tLbl.Text = tStr
                            tLbl.TextColor3 = col
                            dLbl.Text = dStr
                            st.Color = col
                        end)
                    end,
                }
            end

            function Box:CreateToggle(opt)
                opt = opt or {}
                local name = opt.Name or "Toggle"
                local state = opt.Default == true
                local cb = opt.Callback
                local saveEnabled = (opt.SaveConfig ~= false)
                local cfgKey = saveEnabled and (tostring(tabObj.Name) .. "|" .. tostring(boxTitle) .. "|T|" .. tostring(name)) or nil
                local savedVal = cfgKey and configData[cfgKey]
                if savedVal == false and state == true then
                    state = false
                end

                local row = create("TextButton", {
                    Size = UDim2.new(1, 0, 0, 34),
                    BackgroundColor3 = Theme.Item,
                    Text = "",
                    AutoButtonColor = false,
                    LayoutOrder = nextOrder(),
                    Parent = getCtrlParent(opt.FullWidth == true, opt.Column),
                })
                addCorner(row, 8)
                local st = addStroke(row, state and Theme.Accent or Theme.Border, 0.35, 1)
                regItem(row, name)

                create("TextLabel", {
                    Size = UDim2.new(1, -58, 1, 0),
                    Position = UDim2.fromOffset(9, 0),
                    BackgroundTransparency = 1,
                    Text = name,
                    Font = FONT_SEMI,
                    TextSize = 14.5,
                    TextColor3 = Theme.Text,
                    TextXAlignment = Enum.TextXAlignment.Left,
                    TextTruncate = Enum.TextTruncate.AtEnd,
                    Parent = row,
                })

                local trackFrame = create("Frame", {
                    Size = UDim2.fromOffset(40, 20),
                    AnchorPoint = Vector2.new(1, 0.5),
                    Position = UDim2.new(1, -8, 0.5, 0),
                    BackgroundColor3 = state and Theme.Accent or Theme.Divider,
                    BorderSizePixel = 0,
                    Parent = row,
                })
                addCorner(trackFrame, 99)

                local knob = create("Frame", {
                    Size = UDim2.fromOffset(14, 14),
                    Position = state and UDim2.fromOffset(23, 3) or UDim2.fromOffset(3, 3),
                    BackgroundColor3 = Theme.Text,
                    BorderSizePixel = 0,
                    Parent = trackFrame,
                })
                addCorner(knob, 99)

                local function setVal(v, silent)
                    state = v == true
                    if cfgKey then
                        saveConfigValue(cfgKey, state)
                    end
                    elevateIdentity()
                    tween(trackFrame, TWEEN_FAST, { BackgroundColor3 = state and Theme.Accent or Theme.Divider })
                    tween(knob, TWEEN_FAST, { Position = state and UDim2.fromOffset(23, 3) or UDim2.fromOffset(3, 3) })
                    tween(st, TWEEN_FAST, { Color = state and Theme.Accent or Theme.Border })
                    if not silent and cb then task.spawn(cb, state) end
                end

                row.MouseEnter:Connect(function() tween(row, TWEEN_FAST, { BackgroundColor3 = Theme.ItemHover }) end)
                row.MouseLeave:Connect(function() tween(row, TWEEN_FAST, { BackgroundColor3 = Theme.Item }) end)
                row.MouseButton1Click:Connect(function() setVal(not state, false) end)

                table.insert(activeToggles, {
                    get = function() return state end,
                    stop = function()
                        state = false
                        if cb then cb(false) end
                    end,
                })

                if savedVal == true and not (opt.Default == true) then
                    table.insert(pendingToggleRestores, function()
                        if not destroyed and not tearingDown and not state then
                            setVal(true, false)
                        end
                    end)
                elseif savedVal == false and (opt.Default == true) and cb then
                    task.defer(cb, false)
                end

                return {
                    Set = function(_, v, silent) setVal(v, silent) end,
                    Get = function() return state end,
                }
            end

            function Box:CreateButton(opt)
                opt = opt or {}
                local name = opt.Name or "Button"
                local cb = opt.Callback
                local style = opt.Style or "Default"

                local col = Theme.Accent
                if style == "Success" then col = Theme.Success
                elseif style == "Danger" then col = Theme.Danger end

                local btn = create("TextButton", {
                    Size = UDim2.new(1, 0, 0, 34),
                    BackgroundColor3 = Theme.AccentSoft,
                    Text = name,
                    Font = FONT_BOLD,
                    TextSize = 14.5,
                    TextColor3 = col,
                    AutoButtonColor = false,
                    LayoutOrder = nextOrder(),
                    Parent = getCtrlParent(opt.FullWidth == true, opt.Column),
                })
                addCorner(btn, 8)
                addStroke(btn, col, 0.3, 1.1)
                regItem(btn, name)

                btn.MouseEnter:Connect(function() tween(btn, TWEEN_FAST, { BackgroundColor3 = Theme.ItemHover }) end)
                btn.MouseLeave:Connect(function() tween(btn, TWEEN_FAST, { BackgroundColor3 = Theme.AccentSoft }) end)
                btn.MouseButton1Click:Connect(function()
                    if cb then task.spawn(cb) end
                end)
                return btn
            end

            function Box:CreateDropdown(opt)
                opt = opt or {}
                local name = opt.Name or "Select"
                local options = opt.Options or {}
                local multi = opt.Multi == true
                local selectAllOpt = opt.SelectAllOption
                local cb = opt.Callback
                local saveEnabled = (opt.SaveConfig ~= false)
                local cfgKey = saveEnabled and (tostring(tabObj.Name) .. "|" .. tostring(boxTitle) .. "|D|" .. tostring(name)) or nil
                local savedDropVal = cfgKey and configData[cfgKey] or nil
                local dropRestored = false

                local function optContains(list, target)
                    for _, o in ipairs(list) do
                        if o == target then return true end
                    end
                    return false
                end

                local selectedSingle = (not multi) and (opt.Default or options[1]) or nil
                local selectedMulti = {}
                if multi then
                    if type(opt.Default) == "table" then
                        for _, v in ipairs(opt.Default) do selectedMulti[v] = true end
                    elseif selectAllOpt then
                        selectedMulti[selectAllOpt] = true
                    end
                end

                local function tryRestoreDropdownFromConfig(curOpts)
                    if dropRestored or savedDropVal == nil or type(curOpts) ~= "table" or #curOpts == 0 then
                        return false
                    end
                    if not multi then
                        if type(savedDropVal) == "string" and optContains(curOpts, savedDropVal) then
                            selectedSingle = savedDropVal
                            dropRestored = true
                            return true
                        end
                    else
                        if type(savedDropVal) == "table" and #savedDropVal > 0 then
                            local matched = {}
                            for _, sv in ipairs(savedDropVal) do
                                if optContains(curOpts, sv) then
                                    matched[sv] = true
                                end
                            end
                            local anyMatched = false
                            for _ in pairs(matched) do anyMatched = true; break end
                            if anyMatched then
                                selectedMulti = matched
                                dropRestored = true
                                return true
                            end
                        end
                    end
                    return false
                end
                local initRestored = tryRestoreDropdownFromConfig(options)

                local wrap = create("Frame", {
                    Size = UDim2.new(1, 0, 0, 36),
                    BackgroundColor3 = Theme.Item,
                    LayoutOrder = nextOrder(),
                    Parent = getCtrlParent(opt.FullWidth == true, opt.Column),
                })
                addCorner(wrap, 8)
                addStroke(wrap, Theme.Border, 0.4, 1)
                regItem(wrap, name)

                create("TextLabel", {
                    Size = UDim2.new(0.44, -10, 1, 0),
                    Position = UDim2.fromOffset(9, 0),
                    BackgroundTransparency = 1,
                    Text = name,
                    Font = FONT_SEMI,
                    TextSize = 13.5,
                    TextColor3 = Theme.Subtext,
                    TextXAlignment = Enum.TextXAlignment.Left,
                    TextTruncate = Enum.TextTruncate.AtEnd,
                    Parent = wrap,
                })

                local btn = create("TextButton", {
                    Size = UDim2.new(0.56, -5, 0, 26),
                    AnchorPoint = Vector2.new(0, 0.5),
                    Position = UDim2.new(0.44, 0, 0.5, 0),
                    BackgroundColor3 = Theme.InputBg,
                    Text = "",
                    AutoButtonColor = false,
                    Parent = wrap,
                })
                addCorner(btn, 6)
                addStroke(btn, Theme.Border, 0.25, 1)

                local valLbl = create("TextLabel", {
                    Size = UDim2.new(1, -24, 1, 0),
                    Position = UDim2.fromOffset(8, 0),
                    BackgroundTransparency = 1,
                    Text = "",
                    Font = FONT_BOLD,
                    TextSize = 13.5,
                    TextColor3 = Theme.Text,
                    TextXAlignment = Enum.TextXAlignment.Left,
                    TextTruncate = Enum.TextTruncate.AtEnd,
                    Parent = btn,
                })

                create("TextLabel", {
                    Size = UDim2.fromOffset(18, 26),
                    Position = UDim2.new(1, -20, 0, 0),
                    BackgroundTransparency = 1,
                    Text = "▼",
                    Font = FONT_BOLD,
                    TextSize = 10,
                    TextColor3 = Theme.Accent,
                    Parent = btn,
                })

                local function getMultiList()
                    local out = {}
                    for _, o in ipairs(options) do
                        if selectedMulti[o] then table.insert(out, o) end
                    end
                    return out
                end

                local function updateValText()
                    elevateIdentity()
                    if multi then
                        local list = getMultiList()
                        if selectAllOpt and selectedMulti[selectAllOpt] then
                            valLbl.Text = tostring(selectAllOpt)
                        elseif #list == 0 then
                            valLbl.Text = "Select..."
                        elseif #list == 1 then
                            valLbl.Text = tostring(list[1])
                        else
                            valLbl.Text = #list .. " selected"
                        end
                    else
                        valLbl.Text = tostring(selectedSingle or "Select...")
                    end
                end
                updateValText()
                if initRestored and cb then
                    if multi then
                        task.defer(cb, getMultiList())
                    else
                        task.defer(cb, selectedSingle)
                    end
                end

                btn.MouseButton1Click:Connect(function()
                    openDropdownModal(
                        name,
                        function() return options end,
                        function(item)
                            if multi then return selectedMulti[item] == true end
                            return selectedSingle == item
                        end,
                        function(item)
                            if multi then
                                if selectAllOpt and item == selectAllOpt then
                                    selectedMulti = { [selectAllOpt] = true }
                                    updateValText()
                                    if cfgKey then saveConfigValue(cfgKey, getMultiList()) end
                                    if cb then task.spawn(cb, getMultiList()) end
                                    closeModal()
                                else
                                    if selectAllOpt then selectedMulti[selectAllOpt] = nil end
                                    selectedMulti[item] = not selectedMulti[item]
                                    if selectAllOpt and #getMultiList() == 0 then
                                        selectedMulti[selectAllOpt] = true
                                    end
                                    updateValText()
                                    if cfgKey then saveConfigValue(cfgKey, getMultiList()) end
                                    if cb then task.spawn(cb, getMultiList()) end
                                end
                            else
                                selectedSingle = item
                                updateValText()
                                if cfgKey then saveConfigValue(cfgKey, selectedSingle) end
                                if cb then task.spawn(cb, selectedSingle) end
                            end
                        end,
                        multi,
                        opt.Searchable == true
                    )
                end)

                return {
                    Set = function(_, newVal)
                        if not multi then
                            selectedSingle = newVal
                            updateValText()
                        elseif type(newVal) == "table" then
                            selectedMulti = {}
                            for _, v in ipairs(newVal) do selectedMulti[v] = true end
                            updateValText()
                        end
                    end,
                    Refresh = function(_, newOpts, newDefault)
                        options = newOpts or {}
                        if not multi and newDefault ~= nil then
                            selectedSingle = newDefault
                        elseif multi and type(newDefault) == "table" then
                            selectedMulti = {}
                            for _, v in ipairs(newDefault) do selectedMulti[v] = true end
                        end
                        local didRestore = tryRestoreDropdownFromConfig(options)
                        updateValText()
                        if didRestore and cb then
                            if multi then
                                task.defer(cb, getMultiList())
                            else
                                task.defer(cb, selectedSingle)
                            end
                        end
                    end,
                    Get = function()
                        return multi and getMultiList() or selectedSingle
                    end,
                    SetVisible = function(_, isVis)
                        elevateIdentity()
                        local vis = (isVis == true)
                        wrap:SetAttribute("__AetherHidden", not vis)
                        wrap.Visible = vis
                    end,
                }
            end

            function Box:CreateSlider(opt)
                opt = opt or {}
                local name = opt.Name or "Slider"
                local minV = opt.Min or 0
                local maxV = opt.Max or 100
                local step = opt.Step or 1
                local suffix = opt.Suffix or ""
                local val = math.clamp(opt.Default or minV, minV, maxV)
                local cb = opt.Callback
                local saveEnabled = (opt.SaveConfig ~= false)
                local cfgKey = saveEnabled and (tostring(tabObj.Name) .. "|" .. tostring(boxTitle) .. "|S|" .. tostring(name)) or nil
                if cfgKey and type(configData[cfgKey]) == "number" then
                    val = math.clamp(configData[cfgKey], minV, maxV)
                    if cb then task.defer(cb, val) end
                end

                local wrap = create("Frame", {
                    Size = UDim2.new(1, 0, 0, 36),
                    BackgroundColor3 = Theme.Item,
                    LayoutOrder = nextOrder(),
                    Parent = getCtrlParent(opt.FullWidth ~= false, opt.Column),
                })
                addCorner(wrap, 8)
                addStroke(wrap, Theme.Accent, 0.35, 1)
                regItem(wrap, name)

                create("TextLabel", {
                    Size = UDim2.fromOffset(132, 36),
                    Position = UDim2.fromOffset(9, 0),
                    BackgroundTransparency = 1,
                    Text = name,
                    Font = FONT_SEMI,
                    TextSize = 14,
                    TextColor3 = Theme.Text,
                    TextXAlignment = Enum.TextXAlignment.Left,
                    TextTruncate = Enum.TextTruncate.AtEnd,
                    Parent = wrap,
                })

                local function formatSliderVal(v)
                    if step < 1 then
                        return string.format("%.1f", v) .. suffix
                    end
                    return tostring(v) .. suffix
                end

                local valLbl = create("TextLabel", {
                    Size = UDim2.fromOffset(48, 36),
                    AnchorPoint = Vector2.new(1, 0),
                    Position = UDim2.new(1, -9, 0, 0),
                    BackgroundTransparency = 1,
                    Text = formatSliderVal(val),
                    Font = FONT_BOLD,
                    TextSize = 13.5,
                    TextColor3 = Theme.Accent,
                    TextXAlignment = Enum.TextXAlignment.Right,
                    Parent = wrap,
                })

                local barBg = create("TextButton", {
                    Size = UDim2.new(1, -206, 0, 8),
                    AnchorPoint = Vector2.new(0, 0.5),
                    Position = UDim2.new(0, 146, 0.5, 0),
                    BackgroundColor3 = Theme.Divider,
                    Text = "",
                    AutoButtonColor = false,
                    Parent = wrap,
                })
                addCorner(barBg, 99)

                local barFill = create("Frame", {
                    Size = UDim2.new((val - minV) / math.max(0.0001, maxV - minV), 0, 1, 0),
                    BackgroundColor3 = Theme.Accent,
                    BorderSizePixel = 0,
                    Parent = barBg,
                })
                addCorner(barFill, 99)

                local function setSlider(newV, silent)
                    local snapped = math.floor(((newV - minV) / step) + 0.5) * step + minV
                    val = math.clamp(snapped, minV, maxV)
                    if step < 1 then
                        val = math.floor(val * 10 + 0.5) / 10
                    end
                    local pct = (val - minV) / math.max(0.0001, maxV - minV)
                    elevateIdentity()
                    barFill.Size = UDim2.new(pct, 0, 1, 0)
                    valLbl.Text = formatSliderVal(val)
                    if cfgKey and not silent then saveConfigValue(cfgKey, val) end
                    if not silent and cb then task.spawn(cb, val) end
                end

                local sliding = false
                local function updateX(absX)
                    local rel = (absX - barBg.AbsolutePosition.X) / math.max(1, barBg.AbsoluteSize.X)
                    setSlider(minV + (maxV - minV) * math.clamp(rel, 0, 1), false)
                end

                track(barBg.InputBegan:Connect(function(input)
                    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                        sliding = true
                        updateX(input.Position.X)
                    end
                end))
                track(UserInputService.InputChanged:Connect(function(input)
                    if sliding and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
                        updateX(input.Position.X)
                    end
                end))
                track(UserInputService.InputEnded:Connect(function(input)
                    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                        sliding = false
                    end
                end))

                return {
                    Set = function(_, v, silent) setSlider(v, silent) end,
                    Get = function() return val end,
                }
            end

            function Box:CreateInput(opt)
                opt = opt or {}
                local name = opt.Name or "Input"
                local placeholder = opt.Placeholder or "Type..."
                local cb = opt.Callback

                local wrap = create("Frame", {
                    Size = UDim2.new(1, 0, 0, 52),
                    BackgroundTransparency = 1,
                    LayoutOrder = nextOrder(),
                    Parent = getCtrlParent(opt.FullWidth == true, opt.Column),
                })
                regItem(wrap, name)

                local titleLbl = create("TextLabel", {
                    Size = UDim2.new(1, 0, 0, 17),
                    BackgroundTransparency = 1,
                    Text = name,
                    Font = FONT_SEMI,
                    TextSize = 13.5,
                    TextColor3 = Theme.Subtext,
                    TextXAlignment = Enum.TextXAlignment.Left,
                    Parent = wrap,
                })

                local boxWrap = create("Frame", {
                    Size = UDim2.new(1, 0, 0, 32),
                    Position = UDim2.fromOffset(0, 20),
                    BackgroundColor3 = Theme.InputBg,
                    Active = true,
                    Parent = wrap,
                })
                addCorner(boxWrap, 8)
                local st = addStroke(boxWrap, Theme.Border, 0.25, 1.1)

                local currentText = tostring(opt.Default or "")
                local saveEnabled = (opt.SaveConfig ~= false)
                local cfgKey = saveEnabled and (tostring(tabObj.Name) .. "|" .. tostring(boxTitle) .. "|I|" .. tostring(name)) or nil
                if cfgKey and type(configData[cfgKey]) == "string" and configData[cfgKey] ~= "" then
                    currentText = configData[cfgKey]
                    if cb then task.defer(cb, currentText, false) end
                end
                local box = create("TextBox", {
                    Size = UDim2.new(1, -14, 1, 0),
                    Position = UDim2.fromOffset(7, 0),
                    BackgroundTransparency = 1,
                    Text = currentText,
                    PlaceholderText = placeholder,
                    PlaceholderColor3 = Theme.Muted,
                    Font = FONT_SEMI,
                    TextSize = 14,
                    TextColor3 = Theme.Text,
                    TextXAlignment = Enum.TextXAlignment.Left,
                    ClearTextOnFocus = false,
                    TextEditable = true,
                    Active = true,
                    Selectable = true,
                    ZIndex = 5,
                    Parent = boxWrap,
                })
                track(boxWrap.InputBegan:Connect(function(input)
                    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                        elevateIdentity()
                        pcall(function() box:CaptureFocus() end)
                    end
                end))
                track(box:GetPropertyChangedSignal("Text"):Connect(function()
                    elevateIdentity()
                    local okT, t = pcall(function() return box.Text end)
                    if okT and type(t) == "string" then currentText = t end
                end))
                box.Focused:Connect(function() elevateIdentity(); tween(st, TWEEN_FAST, { Color = Theme.Accent }) end)
                box.FocusLost:Connect(function(enter)
                    elevateIdentity()
                    local okT, t = pcall(function() return box.Text end)
                    if okT and type(t) == "string" then currentText = t end
                    if cfgKey then saveConfigValue(cfgKey, currentText) end
                    tween(st, TWEEN_FAST, { Color = Theme.Border })
                    if cb then task.spawn(cb, currentText, enter) end
                end)

                return {
                    Set = function(_, v)
                        currentText = tostring(v or "")
                        elevateIdentity()
                        pcall(function() box.Text = currentText end)
                    end,
                    Get = function()
                        elevateIdentity()
                        local okT, t = pcall(function() return box.Text end)
                        if okT and type(t) == "string" then currentText = t end
                        return currentText
                    end,
                    SetTitle = function(_, newTitle) elevateIdentity(); pcall(function() titleLbl.Text = tostring(newTitle or name) end) end,
                    SetVisible = function(_, isVis)
                        elevateIdentity()
                        local vis = (isVis == true)
                        pcall(function()
                            wrap:SetAttribute("__AetherHidden", not vis)
                            wrap.Visible = vis
                        end)
                    end,
                }
            end

            return Box
        end

        if #tabs == 1 then selectTab(tabObj) end
        return Tab
    end

    return Window
end

return AetherUI
