--// ============================================================
--// ANIME PIXEL LEGEND — Modular Core (games/apl/apl.lua)
--// Loads per-tab modules from games/apl/
--// ============================================================

local AetherUI, GameInfo, fetchFile, splash = ...

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local MarketplaceService = game:GetService("MarketplaceService")
local VirtualUser = game:GetService("VirtualUser")

local LocalPlayer = Players.LocalPlayer

--// Safe Module Loader
local function safeRequire(parent, name)
    if not parent then return {} end
    local m = parent:FindFirstChild(name)
    if not m then return {} end
    local ok, res = pcall(require, m)
    return (ok and type(res) == "table") and res or {}
end

local SharedFolder  = ReplicatedStorage:WaitForChild("Shared")
local ClientFolder  = ReplicatedStorage:WaitForChild("Client")
local RemotesFolder = ReplicatedStorage:FindFirstChild("Remotes")

local Modules = {
    Defs      = safeRequire(SharedFolder, "Defs"),
    Meta      = safeRequire(SharedFolder, "Meta"),
    Balance   = safeRequire(SharedFolder, "Balance"),
    Story     = safeRequire(SharedFolder, "Story"),
    Raid      = safeRequire(SharedFolder, "Raid"),
    BossRush  = safeRequire(SharedFolder, "BossRush"),
    WorldBoss = safeRequire(SharedFolder, "WorldBoss"),
    ElemRush  = safeRequire(SharedFolder, "ElemRush"),
    Elements  = safeRequire(SharedFolder, "Elements"),
    Equip     = safeRequire(SharedFolder, "Equip"),
    Pets      = safeRequire(SharedFolder, "Pets"),
    Crests    = safeRequire(SharedFolder, "Crests"),
    Auction   = safeRequire(SharedFolder, "Auction"),
    Mail      = safeRequire(SharedFolder, "Mail"),
    ClientUI  = safeRequire(ClientFolder, "UI"),
}

local Remotes = {
    Roll      = RemotesFolder and RemotesFolder:FindFirstChild("Roll"),
    Claim     = RemotesFolder and RemotesFolder:FindFirstChild("Claim"),
    Code      = RemotesFolder and RemotesFolder:FindFirstChild("Code"),
    Story     = RemotesFolder and RemotesFolder:FindFirstChild("Story"),
    Raid      = RemotesFolder and RemotesFolder:FindFirstChild("Raid"),
    Rush      = RemotesFolder and RemotesFolder:FindFirstChild("Rush"),
    WorldBoss = RemotesFolder and RemotesFolder:FindFirstChild("WorldBoss"),
    Elem      = RemotesFolder and RemotesFolder:FindFirstChild("Elem"),
    Level     = RemotesFolder and RemotesFolder:FindFirstChild("Level"),
    Evolve    = RemotesFolder and RemotesFolder:FindFirstChild("Evolve"),
    Crest     = RemotesFolder and RemotesFolder:FindFirstChild("Crest"),
    Gear      = RemotesFolder and RemotesFolder:FindFirstChild("Gear"),
    Auction   = RemotesFolder and RemotesFolder:FindFirstChild("Auction"),
    Revive    = RemotesFolder and RemotesFolder:FindFirstChild("Revive"),
    Setting   = RemotesFolder and RemotesFolder:FindFirstChild("Setting"),
    TeamSlot  = RemotesFolder and RemotesFolder:FindFirstChild("TeamSlot"),
}

--// ============================================================
--// SHARED HELPERS (Passed to all tab modules via Ctx)
--// ============================================================
local function getLivePlayerData()
    if Modules.ClientUI and type(Modules.ClientUI.Data) == "function" then
        local okD, d = pcall(Modules.ClientUI.Data)
        if okD and type(d) == "table" then return d end
    end
    return nil
end

local function formatNum(n)
    n = math.floor(tonumber(n) or 0)
    local s = tostring(n)
    local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
    if out:sub(1, 1) == "," then out = out:sub(2) end
    return out
end

local function formatDuration(sec)
    sec = math.max(0, math.floor(tonumber(sec) or 0))
    if sec <= 0 then return "0s" end
    local d = math.floor(sec / 86400)
    local h = math.floor((sec % 86400) / 3600)
    local m = math.floor((sec % 3600) / 60)
    local s = sec % 60
    if d > 0 then
        return string.format("%dd %dh %dm", d, h, m)
    elseif h > 0 then
        return string.format("%dh %dm %ds", h, m, s)
    elseif m > 0 then
        return string.format("%dm %02ds", m, s)
    end
    return string.format("%ds", s)
end

local function formatRewardDesc(tbl)
    if type(tbl) ~= "table" then return "Reward" end
    local parts = {}
    if (tonumber(tbl.gems) or 0) > 0 then table.insert(parts, formatNum(tbl.gems) .. " Gems") end
    if (tonumber(tbl.paid) or 0) > 0 then table.insert(parts, formatNum(tbl.paid) .. " Paid Gems") end
    if (tonumber(tbl.eggs) or 0) > 0 then table.insert(parts, tbl.eggs .. " Pet Egg" .. (tbl.eggs == 1 and "" or "s")) end
    if (tonumber(tbl.beast) or 0) > 0 then table.insert(parts, tbl.beast .. " Beast Egg" .. (tbl.beast == 1 and "" or "s")) end
    if (tonumber(tbl.bag) or 0) > 0 then table.insert(parts, tbl.bag .. " Loot Bag" .. (tbl.bag == 1 and "" or "s")) end
    if (tonumber(tbl.ore) or 0) > 0 then table.insert(parts, formatNum(tbl.ore) .. " Ore") end
    if (tonumber(tbl.crest) or 0) > 0 then table.insert(parts, formatNum(tbl.crest) .. " Crest") end
    if #parts == 0 then return "Special Reward" end
    return table.concat(parts, " + ")
end

local function getServerNow()
    if type(Modules.Defs.ServerNow) == "function" then
        local ok, t = pcall(Modules.Defs.ServerNow)
        if ok and type(t) == "number" then return t end
    end
    return workspace:GetServerTimeNow()
end

local function getCharName(key)
    if not key then return "Unknown" end
    if type(Modules.Defs.Chars) == "table" and type(Modules.Defs.Chars[key]) == "table" and Modules.Defs.Chars[key].name then
        return tostring(Modules.Defs.Chars[key].name)
    end
    return tostring(key)
end

local function getTeamHeroesAndPower()
    local data = getLivePlayerData()
    local heroes = {}
    if type(data) == "table" and type(data.team) == "table" then
        for _, key in ipairs(data.team) do
            if type(key) == "string" and key ~= "" then
                table.insert(heroes, getCharName(key))
            end
        end
    end
    local power = 0
    if type(data) == "table" and type(Modules.Meta.TeamPower) == "function" then
        local okP, p = pcall(Modules.Meta.TeamPower, data)
        if okP and type(p) == "number" then power = p end
    end
    if power <= 0 and LocalPlayer then
        power = tonumber(LocalPlayer:GetAttribute("Power")) or 0
    end
    local heroStr = (#heroes > 0) and table.concat(heroes, ", ") or "No Heroes Equipped"
    local activeSlot = (type(data) == "table" and tonumber(data.teamSlot)) or 1
    return heroStr, power, activeSlot
end

local function getCharRarityName(key, entry)
    if type(entry) == "table" then
        if entry.secret or entry.isSecret then return "Secret" end
        if type(entry.rarity) == "string" then return entry.rarity end
    end
    if type(Modules.Defs.IsSecret) == "function" and key then
        local okS, isSec = pcall(Modules.Defs.IsSecret, key)
        if okS and isSec == true then return "Secret" end
    end
    local info = (type(Modules.Defs.Chars) == "table" and key) and Modules.Defs.Chars[key] or nil
    if type(info) == "table" then
        if info.secret or info.divine then return "Secret" end
        local r = info.rarity
        if type(r) == "number" then
            local map = { [1] = "Rare", [2] = "Epic", [3] = "Legendary", [4] = "Mythic", [5] = "Secret" }
            return map[r] or "Rare"
        elseif type(r) == "string" then
            local lr = string.lower(r)
            if lr:find("secret") or lr:find("divine") then return "Secret" end
            if lr:find("myth") then return "Mythic" end
            if lr:find("leg") then return "Legendary" end
            if lr:find("epic") then return "Epic" end
            return "Rare"
        end
    end
    return "Rare"
end

local function isGuiActuallyVisible(inst)
    local cur = inst
    while cur and not cur:IsA("ScreenGui") do
        if cur:IsA("GuiObject") and not cur.Visible then return false end
        cur = cur.Parent
    end
    return cur and cur:IsA("ScreenGui") and cur.Enabled
end

--// ============================================================
--// CREATE WINDOW & TABS
--// ============================================================
local safeAccName = tostring((LocalPlayer and LocalPlayer.Name) or "Default"):gsub("[^%w_%-]", "")
local Window = AetherUI:CreateWindow({
    Name = "Aether Hub",
    Version = (GameInfo and GameInfo.Name) or "Anime Pixel Legend",
    Credit = "MADE BY KENSHI G",
    ConfigFile = "AetherHub_APL1_" .. safeAccName .. ".json",
    ToggleKey = Enum.KeyCode.RightShift,
    StartHidden = true,
})

local Tabs = {}
Tabs.Home     = Window:CreateTab("Home",      "rbxassetid://10723407389") -- home
Tabs.Summon   = Window:CreateTab("Summon",    "rbxassetid://10734943448") -- scroll
Tabs.Farm     = Window:CreateTab("Auto Farm", "rbxassetid://10734975692") -- swords
Tabs.Heroes   = Window:CreateTab("Heroes",    "rbxassetid://10747373176") -- user
Tabs.Gear     = Window:CreateTab("Gear",      "rbxassetid://10723405360") -- hammer (blacksmith)
Tabs.Auction  = Window:CreateTab("Auction",   "rbxassetid://10723395896") -- gavel (auction)
Tabs.Reward   = Window:CreateTab("Reward",    "rbxassetid://10723396402") -- gift
-- Future tabs go right here (above Settings)
Tabs.Settings = Window:CreateTab("Settings",  "rbxassetid://10734950309") -- settings

local Ctx = {
    AetherUI = AetherUI,
    GameInfo = GameInfo,
    Window = Window,
    Tabs = Tabs,
    Modules = Modules,
    Remotes = Remotes,
    LocalPlayer = LocalPlayer,
    Services = {
        Players = Players,
        ReplicatedStorage = ReplicatedStorage,
        MarketplaceService = MarketplaceService,
        VirtualUser = VirtualUser,
    },
    RARITY_RANK = { Rare = 1, Epic = 2, Legendary = 3, Mythic = 4, Secret = 5 },
    getLivePlayerData = getLivePlayerData,
    formatNum = formatNum,
    formatDuration = formatDuration,
    formatRewardDesc = formatRewardDesc,
    getServerNow = getServerNow,
    getCharName = getCharName,
    getTeamHeroesAndPower = getTeamHeroesAndPower,
    getCharRarityName = getCharRarityName,
    isGuiActuallyVisible = isGuiActuallyVisible,
    isAlive = function() return not Window:IsDestroyed() end,
    fetchFile = fetchFile,
    shouldUpdateTab = function(tabObj)
        return Window:IsVisible() and (tabObj == nil or tabObj:IsActive())
    end,
}

--// ============================================================
--// LOAD MODULAR TAB SCRIPTS (OPTIMIZED TESTER v1)
--// ============================================================
local tabModules = {
    { path = "games/apl/home1.lua",     pct = 72 },
    { path = "games/apl/summon1.lua",   pct = 77 },
    { path = "games/apl/reward1.lua",   pct = 82 },
    { path = "games/apl/autofarm1.lua", pct = 87 },
    { path = "games/apl/heroes1.lua",   pct = 91 },
    { path = "games/apl/gear1.lua",     pct = 95 },
    { path = "games/apl/auction1.lua",  pct = 98 },
}

for _, mod in ipairs(tabModules) do
    if splash and type(splash.SetProgress) == "function" then
        splash:SetProgress(mod.pct, "Loading...")
    end
    local okFetch, src = pcall(fetchFile, mod.path)
    if not okFetch or type(src) ~= "string" or #src < 10 then
        warn("[Aether Hub] Failed to fetch " .. mod.path .. ": " .. tostring(src))
    else
        local fn, err = loadstring(src)
        if not fn then
            warn("[Aether Hub] Compile error in " .. mod.path .. ": " .. tostring(err))
        else
            local okExec, execErr = pcall(fn, Ctx)
            if not okExec then
                warn("[Aether Hub] Runtime error in " .. mod.path .. ": " .. tostring(execErr))
            end
        end
    end
end

if splash and type(splash.SetProgress) == "function" then
    splash:SetProgress(100, "Loading...", "Success")
    task.wait(0.25)
    splash:Close()
    task.wait(0.26)
end

if type(Window.Show) == "function" then
    Window:Show()
end

local detectedGameName = (GameInfo and GameInfo.Name) or "Game"
Window:Notify({
    Title = "Aether Hub",
    Content = detectedGameName .. " Ready To Run",
    Style = "Success",
    Duration = 3.5,
})

return "handled_splash"
