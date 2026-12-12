--// ============================================================
--// AETHER HUB (OPTIMIZED TESTER v1) — Zero-Cache Modular Loader
--// ============================================================

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local HttpService = game:GetService("HttpService")
local UserInputService = game:GetService("UserInputService")
local CoreGui = game:GetService("CoreGui")

local LocalPlayer = Players.LocalPlayer

--// Config (Ganti GITHUB_REPO sesuai nama repo baru tester kamu!)
local GITHUB_USER   = "xxsocrxx"
local GITHUB_REPO   = "uiroblox-v2-test"
local GITHUB_BRANCH = "main"

--// Whitelist Game yang Didukung
local SupportedGames = {
    [10774764208] = {
        Name = "Anime Pixel Legend",
        PlaceId = 127888232241302,
        Script = "games/apl/apl1.lua",
    },
}

--// ============================================================
--// SLEEK LIGHTWEIGHT LOADING SPLASH
--// ============================================================
local function elevateIdentity()
    if type(setthreadidentity) == "function" then
        pcall(setthreadidentity, 8)
    elseif type(setidentity) == "function" then
        pcall(setidentity, 8)
    end
end

local function getGuiParent()
    elevateIdentity()
    if type(gethui) == "function" then
        local ok, hui = pcall(gethui)
        if ok and hui then return hui end
    end
    local ok, cg = pcall(function()
        local f = Instance.new("Folder")
        f.Parent = CoreGui
        f:Destroy()
        return CoreGui
    end)
    if ok and cg then return cg end
    return LocalPlayer and LocalPlayer:WaitForChild("PlayerGui")
end

local function createLoaderSplash()
    elevateIdentity()
    local parent = getGuiParent()
    local old = parent and parent:FindFirstChild("AetherHubLoaderSplash")
    if old then pcall(function() old:Destroy() end) end

    local sg = Instance.new("ScreenGui")
    sg.Name = "AetherHubLoaderSplash"
    sg.ResetOnSpawn = false
    sg.IgnoreGuiInset = true
    sg.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
    sg.DisplayOrder = 999
    sg.Parent = parent

    local card = Instance.new("Frame")
    card.Name = "Card"
    card.AnchorPoint = Vector2.new(0.5, 0.5)
    card.Position = UDim2.fromScale(0.5, 0.5)
    card.Size = UDim2.fromOffset(330, 128)
    card.BackgroundColor3 = Color3.fromRGB(14, 17, 26)
    card.BackgroundTransparency = 1
    card.BorderSizePixel = 0
    card.Parent = sg

    local cardCorner = Instance.new("UICorner")
    cardCorner.CornerRadius = UDim.new(0, 14)
    cardCorner.Parent = card

    local cardScale = Instance.new("UIScale")
    local cam = workspace.CurrentCamera
    local vp = cam and cam.ViewportSize or Vector2.new(1280, 720)
    local isMobile = (UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled) or (vp.X < 960 or vp.Y < 580)
    local targetScale = isMobile and 0.86 or 1.0
    cardScale.Scale = targetScale * 0.88
    cardScale.Parent = card

    local stroke = Instance.new("UIStroke")
    stroke.Color = Color3.new(1, 1, 1)
    stroke.Thickness = 1.4
    stroke.Transparency = 1
    stroke.Parent = card

    local strokeGrad = Instance.new("UIGradient")
    strokeGrad.Color = ColorSequence.new({
        ColorSequenceKeypoint.new(0, Color3.fromRGB(56, 189, 248)),
        ColorSequenceKeypoint.new(0.5, Color3.fromRGB(168, 85, 247)),
        ColorSequenceKeypoint.new(1, Color3.fromRGB(56, 189, 248)),
    })
    strokeGrad.Parent = stroke

    -- Custom Vector Aether Crystal Emblem
    local emblem = Instance.new("Frame")
    emblem.Size = UDim2.fromOffset(36, 36)
    emblem.Position = UDim2.fromOffset(18, 18)
    emblem.BackgroundColor3 = Color3.fromRGB(10, 26, 44)
    emblem.BackgroundTransparency = 1
    emblem.BorderSizePixel = 0
    emblem.Parent = card

    local embCorner = Instance.new("UICorner")
    embCorner.CornerRadius = UDim.new(0, 8)
    embCorner.Parent = emblem

    local embStroke = Instance.new("UIStroke")
    embStroke.Color = Color3.new(1, 1, 1)
    embStroke.Thickness = 1.6
    embStroke.Transparency = 0.08
    embStroke.Parent = emblem

    local embGrad = Instance.new("UIGradient")
    embGrad.Rotation = 45
    embGrad.Color = ColorSequence.new({
        ColorSequenceKeypoint.new(0, Color3.fromRGB(224, 242, 254)),
        ColorSequenceKeypoint.new(0.5, Color3.fromRGB(56, 189, 248)),
        ColorSequenceKeypoint.new(1, Color3.fromRGB(2, 132, 199)),
    })
    embGrad.Parent = embStroke

    local function makeLeg(xOff, rot)
        local f = Instance.new("Frame")
        f.Size = UDim2.fromOffset(5, 20)
        f.AnchorPoint = Vector2.new(0.5, 0.5)
        f.Position = UDim2.new(0.5, xOff, 0.5, 0)
        f.Rotation = rot
        f.BackgroundColor3 = Color3.fromRGB(56, 189, 248)
        f.BorderSizePixel = 0
        f.Parent = emblem
        local c = Instance.new("UICorner")
        c.CornerRadius = UDim.new(0, 2)
        c.Parent = f
    end
    makeLeg(-4.5, 22)
    makeLeg(4.5, -22)

    local embDiamond = Instance.new("Frame")
    embDiamond.Size = UDim2.fromOffset(6, 6)
    embDiamond.AnchorPoint = Vector2.new(0.5, 0.5)
    embDiamond.Position = UDim2.new(0.5, 0, 0.5, 5)
    embDiamond.Rotation = 45
    embDiamond.BackgroundColor3 = Color3.fromRGB(186, 230, 253)
    embDiamond.BorderSizePixel = 0
    embDiamond.Parent = emblem

    local embTxt = Instance.new("TextLabel")
    embTxt.Size = UDim2.fromOffset(1, 1)
    embTxt.BackgroundTransparency = 1
    embTxt.Text = ""
    embTxt.TextTransparency = 1
    embTxt.Parent = emblem

    -- Title & Credit
    local titleLbl = Instance.new("TextLabel")
    titleLbl.Size = UDim2.new(1, -76, 0, 22)
    titleLbl.Position = UDim2.fromOffset(66, 17)
    titleLbl.BackgroundTransparency = 1
    titleLbl.Text = "AETHER HUB"
    titleLbl.Font = Enum.Font.SourceSansBold
    titleLbl.TextSize = 20
    titleLbl.TextColor3 = Color3.fromRGB(241, 245, 249)
    titleLbl.TextXAlignment = Enum.TextXAlignment.Left
    titleLbl.TextTransparency = 1
    titleLbl.Parent = card

    local subLbl = Instance.new("TextLabel")
    subLbl.Size = UDim2.new(1, -76, 0, 16)
    subLbl.Position = UDim2.fromOffset(66, 39)
    subLbl.BackgroundTransparency = 1
    subLbl.Text = "MADE BY KENSHI G"
    subLbl.Font = Enum.Font.SourceSansSemibold
    subLbl.TextSize = 13
    subLbl.TextColor3 = Color3.fromRGB(56, 189, 248)
    subLbl.TextXAlignment = Enum.TextXAlignment.Left
    subLbl.TextTransparency = 1
    subLbl.Parent = card

    -- Status + Percentage Row
    local statusLbl = Instance.new("TextLabel")
    statusLbl.Size = UDim2.new(1, -86, 0, 18)
    statusLbl.Position = UDim2.fromOffset(18, 76)
    statusLbl.BackgroundTransparency = 1
    statusLbl.Text = "Loading..."
    statusLbl.Font = Enum.Font.SourceSansSemibold
    statusLbl.TextSize = 14
    statusLbl.TextColor3 = Color3.fromRGB(186, 198, 218)
    statusLbl.TextXAlignment = Enum.TextXAlignment.Left
    statusLbl.TextTruncate = Enum.TextTruncate.AtEnd
    statusLbl.TextTransparency = 1
    statusLbl.Parent = card

    local pctLbl = Instance.new("TextLabel")
    pctLbl.Size = UDim2.fromOffset(52, 18)
    pctLbl.Position = UDim2.new(1, -70, 0, 76)
    pctLbl.BackgroundTransparency = 1
    pctLbl.Text = "0%"
    pctLbl.Font = Enum.Font.SourceSansBold
    pctLbl.TextSize = 14
    pctLbl.TextColor3 = Color3.fromRGB(56, 189, 248)
    pctLbl.TextXAlignment = Enum.TextXAlignment.Right
    pctLbl.TextTransparency = 1
    pctLbl.Parent = card

    -- Slim Progress Bar
    local barBg = Instance.new("Frame")
    barBg.Size = UDim2.new(1, -36, 0, 6)
    barBg.Position = UDim2.fromOffset(18, 102)
    barBg.BackgroundColor3 = Color3.fromRGB(28, 34, 50)
    barBg.BackgroundTransparency = 1
    barBg.BorderSizePixel = 0
    barBg.ClipsDescendants = true
    barBg.Parent = card

    local barBgCorner = Instance.new("UICorner")
    barBgCorner.CornerRadius = UDim.new(1, 0)
    barBgCorner.Parent = barBg

    local barFill = Instance.new("Frame")
    barFill.Size = UDim2.new(0, 0, 1, 0)
    barFill.BackgroundColor3 = Color3.new(1, 1, 1)
    barFill.BorderSizePixel = 0
    barFill.Parent = barBg

    local barFillCorner = Instance.new("UICorner")
    barFillCorner.CornerRadius = UDim.new(1, 0)
    barFillCorner.Parent = barFill

    local barGrad = Instance.new("UIGradient")
    barGrad.Color = ColorSequence.new(Color3.fromRGB(56, 189, 248), Color3.fromRGB(168, 85, 247))
    barGrad.Parent = barFill

    -- Smooth Entrance Tween
    local inInfo = TweenInfo.new(0.28, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
    TweenService:Create(cardScale, inInfo, { Scale = targetScale }):Play()
    TweenService:Create(card, inInfo, { BackgroundTransparency = 0.04 }):Play()
    TweenService:Create(stroke, inInfo, { Transparency = 0.2 }):Play()
    TweenService:Create(emblem, inInfo, { BackgroundTransparency = 0 }):Play()
    TweenService:Create(embTxt, inInfo, { TextTransparency = 0 }):Play()
    TweenService:Create(titleLbl, inInfo, { TextTransparency = 0 }):Play()
    TweenService:Create(subLbl, inInfo, { TextTransparency = 0 }):Play()
    TweenService:Create(statusLbl, inInfo, { TextTransparency = 0 }):Play()
    TweenService:Create(pctLbl, inInfo, { TextTransparency = 0 }):Play()
    TweenService:Create(barBg, inInfo, { BackgroundTransparency = 0 }):Play()

    local alive = true
    task.spawn(function()
        local rot = 0
        while alive and sg.Parent do
            rot = (rot + 4) % 360
            strokeGrad.Rotation = rot
            task.wait(0.04)
        end
    end)

    local splash = {}

    function splash:SetProgress(pct, text, style)
        elevateIdentity()
        pct = math.clamp(math.floor(tonumber(pct) or 0), 0, 100)
        if text then statusLbl.Text = tostring(text) end
        pctLbl.Text = tostring(pct) .. "%"

        if style == "Success" then
            pctLbl.TextColor3 = Color3.fromRGB(52, 211, 153)
            barGrad.Color = ColorSequence.new(Color3.fromRGB(16, 185, 129), Color3.fromRGB(56, 189, 248))
        elseif style == "Error" then
            pctLbl.TextColor3 = Color3.fromRGB(248, 113, 113)
            statusLbl.TextColor3 = Color3.fromRGB(248, 113, 113)
            barGrad.Color = ColorSequence.new(Color3.fromRGB(239, 68, 68), Color3.fromRGB(248, 113, 113))
        end

        TweenService:Create(
            barFill,
            TweenInfo.new(0.22, Enum.EasingStyle.Quart, Enum.EasingDirection.Out),
            { Size = UDim2.new(pct / 100, 0, 1, 0) }
        ):Play()
    end

    function splash:Close()
        if not alive then return end
        alive = false
        elevateIdentity()
        local outInfo = TweenInfo.new(0.24, Enum.EasingStyle.Quint, Enum.EasingDirection.In)
        TweenService:Create(cardScale, outInfo, { Scale = targetScale * 0.9 }):Play()
        TweenService:Create(card, outInfo, { BackgroundTransparency = 1 }):Play()
        TweenService:Create(stroke, outInfo, { Transparency = 1 }):Play()
        TweenService:Create(emblem, outInfo, { BackgroundTransparency = 1 }):Play()
        TweenService:Create(embTxt, outInfo, { TextTransparency = 1 }):Play()
        TweenService:Create(titleLbl, outInfo, { TextTransparency = 1 }):Play()
        TweenService:Create(subLbl, outInfo, { TextTransparency = 1 }):Play()
        TweenService:Create(statusLbl, outInfo, { TextTransparency = 1 }):Play()
        TweenService:Create(pctLbl, outInfo, { TextTransparency = 1 }):Play()
        TweenService:Create(barBg, outInfo, { BackgroundTransparency = 1 }):Play()
        TweenService:Create(barFill, outInfo, { BackgroundTransparency = 1 }):Play()
        task.delay(0.26, function()
            pcall(function() sg:Destroy() end)
        end)
    end

    return splash
end

--// ============================================================
--// LOAD SEQUENCE
--// ============================================================
local splash = createLoaderSplash()
task.wait(0.15)

-- Step 1: Game Whitelist Check
splash:SetProgress(15, "Loading...")
local gameInfo = SupportedGames[game.GameId]
if not gameInfo then
    for _, info in pairs(SupportedGames) do
        if info.PlaceId == game.PlaceId then
            gameInfo = info
            break
        end
    end
end

if not gameInfo then
    splash:SetProgress(100, "Unsupported Game!", "Error")
    task.wait(0.9)
    splash:Close()
    if LocalPlayer then
        LocalPlayer:Kick("[Aether Hub] Game ini tidak terdaftar dalam whitelist script.")
    end
    return
end

-- Step 2: Zero-Cache Commit SHA Fetch (supports new public GitHub tester repo)
splash:SetProgress(30, "Loading...")
local ref = GITHUB_BRANCH
if type(_G.__AetherSHA) == "string" and #_G.__AetherSHA >= 7 then
    ref = _G.__AetherSHA
else
    local okAtom, atomBody = pcall(function()
        return game:HttpGet(string.format("https://github.com/%s/%s/commits/%s.atom?t=%d", GITHUB_USER, GITHUB_REPO, GITHUB_BRANCH, os.time()))
    end)
    local sha = okAtom and type(atomBody) == "string" and string.match(atomBody, "Commit/([0-9a-f]+)") or nil
    if sha and #sha >= 7 then
        ref = sha
    end
end

local function fetchFile(path)
    local cleanPath = tostring(path):gsub("^/+", "")
    local url = string.format(
        "https://raw.githubusercontent.com/%s/%s/%s/%s?t=%d",
        GITHUB_USER, GITHUB_REPO, ref, cleanPath, os.time()
    )
    return game:HttpGet(url)
end

-- Step 3: Load Optimized Aether UI Library (ui1.lua)
splash:SetProgress(50, "Loading...")
local okUiSrc, uiSrc = pcall(fetchFile, "ui1.lua")
if not okUiSrc or type(uiSrc) ~= "string" or #uiSrc < 50 then
    splash:SetProgress(100, "Failed to download ui.lua!", "Error")
    task.wait(1.2)
    splash:Close()
    warn("[Aether Hub] Failed to fetch ui.lua: " .. tostring(uiSrc))
    return
end

local uiFn, uiErr = loadstring(uiSrc)
if not uiFn then
    splash:SetProgress(100, "UI Compile Error!", "Error")
    task.wait(1.2)
    splash:Close()
    warn("[Aether Hub] ui.lua compile error: " .. tostring(uiErr))
    return
end

local okUiRun, AetherUI = pcall(uiFn)
if not okUiRun or type(AetherUI) ~= "table" then
    splash:SetProgress(100, "UI Runtime Error!", "Error")
    task.wait(1.2)
    splash:Close()
    warn("[Aether Hub] ui.lua runtime error: " .. tostring(AetherUI))
    return
end

-- Step 4: Load Game Core Script
splash:SetProgress(68, "Loading...")
local okGameSrc, gameSrc = pcall(fetchFile, gameInfo.Script)
if not okGameSrc or type(gameSrc) ~= "string" or #gameSrc < 20 then
    splash:SetProgress(100, "Failed to download game core!", "Error")
    task.wait(1.2)
    splash:Close()
    warn("[Aether Hub] Failed to fetch " .. tostring(gameInfo.Script) .. ": " .. tostring(gameSrc))
    return
end

local gameFn, gameErr = loadstring(gameSrc)
if not gameFn then
    splash:SetProgress(100, "Game Core Compile Error!", "Error")
    task.wait(1.2)
    splash:Close()
    warn("[Aether Hub] Game core compile error: " .. tostring(gameErr))
    return
end

local okRun, runResult = pcall(gameFn, AetherUI, gameInfo, fetchFile, splash)
if not okRun then
    splash:SetProgress(100, "Runtime Error!", "Error")
    task.wait(1.2)
    splash:Close()
    warn("[Aether Hub] Runtime error: " .. tostring(runResult))
    return
end

if runResult ~= "handled_splash" then
    splash:SetProgress(100, "Ready! Launching Aether Hub...", "Success")
    task.wait(0.3)
    splash:Close()
end
