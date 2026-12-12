--// ============================================================
--// ANIME PIXEL LEGEND — Home & Settings Tab (games/apl/home.lua)
--// ============================================================

local Ctx = ...
local Window      = Ctx.Window
local HomeTab     = Ctx.Tabs.Home
local SetTab      = Ctx.Tabs.Settings
local LocalPlayer = Ctx.LocalPlayer
local VirtualUser = Ctx.Services.VirtualUser
local HttpService = game:GetService("HttpService")

-- Ganti dengan link invite Discord komunitas kamu sendiri
local DISCORD_INVITE = "https://discord.gg/aetherhub"
local WORKER_BASE    = "https://aether-hub.xxsocrxx.workers.dev/"

--// ============================================================
--// HOME TAB (Clean Status + Live Auto-Update Notifier)
--// ============================================================
local AboutBox = HomeTab:CreateBox("Aether Hub", "Left", {
    Collapsible = false,
    DefaultOpen = true,
    Status = "ONLINE",
    SubStatus = "v3.0",
})

local versionCard = AboutBox:CreateStatus(
    "Script Version",
    "Checking latest version..."
)

-- Generation token so reloading script cleanly stops old update pollers
local myUpdateGen = (tonumber(_G.__AetherUpdateGen) or 0) + 1
_G.__AetherUpdateGen = myUpdateGen

local loadedSha = nil
local lastNotifiedSha = nil

local function fetchRemoteVersion()
    local okHttp, body = pcall(function()
        return game:HttpGet(WORKER_BASE .. "version?t=" .. tostring(os.time()))
    end)
    if not okHttp or type(body) ~= "string" or #body < 5 then
        return nil
    end
    local okJson, parsed = pcall(function()
        return HttpService:JSONDecode(body)
    end)
    if okJson and type(parsed) == "table" and parsed.ok == true and type(parsed.sha) == "string" and #parsed.sha >= 4 then
        return parsed
    end
    return nil
end

local MONTHS_SHORT = { "Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec" }
local function formatIsoDateOnly(isoStr)
    if type(isoStr) ~= "string" then return nil, nil end
    local y, mo, d, hh, mm = string.match(isoStr, "^(%d%d%d%d)%-(%d%d)%-(%d%d)T(%d%d):(%d%d)")
    if not y then return nil, nil end
    local ts = os.time({
        year = tonumber(y),
        month = tonumber(mo),
        day = tonumber(d),
        hour = tonumber(hh),
        min = tonumber(mm),
        sec = 0,
    })
    local t = os.date("!*t", ts + (7 * 3600))
    if type(t) ~= "table" then return nil, nil end
    local mName = MONTHS_SHORT[t.month] or tostring(t.month)
    local shortTag = string.format("%02d %s", t.day, mName)
    local fullDate = string.format("%02d %s %d", t.day, mName, t.year)
    return fullDate, shortTag
end

local function checkForScriptUpdate(isManual)
    local info = fetchRemoteVersion()
    if not info then
        if isManual then
            Window:Notify({
                Title = "Update Check",
                Content = "Unable to reach update server right now.",
                Style = "Warning",
                Duration = 3,
            })
        elseif not loadedSha then
            versionCard:Set("Script Version", "Online • Unable to check update date", "Default")
        end
        return
    end

    local sha = tostring(info.sha)
    local dateFull, dateShort = formatIsoDateOnly(info.date)
    local dateLine = dateFull and ("Updated: " .. dateFull) or "Updated: Today"

    if not loadedSha then
        loadedSha = sha
        AboutBox:SetSubStatus(dateShort or "v3.0", "Accent")
        AboutBox:SetHeaderStatus("UP TO DATE", "Success")
        versionCard:Set("Up to Date", dateLine, "Success")
        if isManual then
            Window:Notify({
                Title = "Up to Date",
                Content = "You are running the latest version (" .. (dateFull or "latest") .. ").",
                Style = "Success",
                Duration = 2.5,
            })
        end
        return
    end

    if sha ~= loadedSha then
        AboutBox:SetSubStatus("NEW!", "Warning")
        AboutBox:SetHeaderStatus("UPDATE!", "Warning")
        versionCard:Set(
            "Update Available!",
            dateLine .. "\nClick 'Reload Script' below to apply!",
            "Warning"
        )
        if lastNotifiedSha ~= sha or isManual then
            lastNotifiedSha = sha
            Window:Notify({
                Title = "Script Update Available!",
                Content = "New update available (" .. (dateFull or "Today") .. ") — Click Reload Script in Home tab!",
                Style = "Warning",
                Duration = 6,
            })
        end
    else
        AboutBox:SetSubStatus(dateShort or "v3.0", "Accent")
        AboutBox:SetHeaderStatus("UP TO DATE", "Success")
        versionCard:Set("Up to Date", dateLine, "Success")
        if isManual then
            Window:Notify({
                Title = "Up to Date",
                Content = "No new updates yet (" .. (dateFull or "latest") .. ").",
                Style = "Success",
                Duration = 2.5,
            })
        end
    end
end

AboutBox:CreateButton({
    Name = "Reload Script (Apply Update)",
    Style = "Primary",
    Callback = function()
        Window:Notify({
            Title = "Reloading Aether Hub...",
            Content = "Downloading latest version from edge server...",
            Style = "Default",
            Duration = 2.5,
        })
        task.spawn(function()
            _G.__AetherSHA = nil
            local okL, src = pcall(function()
                if type(Ctx.fetchFile) == "function" then
                    return Ctx.fetchFile("loader1.lua")
                end
                return game:HttpGet(WORKER_BASE .. "loader1.lua?t=" .. tostring(os.time()))
            end)
            if okL and type(src) == "string" and #src > 50 then
                local fn, err = loadstring(src)
                if fn then
                    pcall(fn)
                else
                    warn("[Aether Hub] Reload compile error: " .. tostring(err))
                end
            end
        end)
    end,
})

AboutBox:CreateButton({
    Name = "Check for Updates",
    Style = "Default",
    Callback = function()
        task.spawn(function()
            checkForScriptUpdate(true)
        end)
    end,
})

AboutBox:CreateButton({
    Name = "Copy Discord Invite",
    Style = "Success",
    Callback = function()
        if type(setclipboard) == "function" then
            pcall(setclipboard, DISCORD_INVITE)
            Window:Notify({
                Title = "Discord Community",
                Content = "Discord invite link copied to clipboard!",
                Style = "Success",
                Duration = 3,
            })
        else
            Window:Notify({
                Title = "Discord Community",
                Content = DISCORD_INVITE,
                Style = "Default",
                Duration = 4,
            })
        end
    end,
})

-- Background Auto-Update Poller (checks every 60 seconds)
local isAlive = Ctx.isAlive or function() return true end

task.spawn(function()
    pcall(checkForScriptUpdate, false)
    while _G.__AetherUpdateGen == myUpdateGen and isAlive() do
        for _ = 1, 60 do
            if _G.__AetherUpdateGen ~= myUpdateGen or (not isAlive()) then return end
            task.wait(1)
        end
        if _G.__AetherUpdateGen ~= myUpdateGen or (not isAlive()) then return end
        pcall(checkForScriptUpdate, false)
    end
end)

local LogBox = HomeTab:CreateBox("Changelog", "Right", {
    Collapsible = false,
    DefaultOpen = true,
})
LogBox:CreateStatus(
    "Major Updates",
    "Major system & feature releases will be listed here."
)

--// ============================================================
--// SETTINGS TAB (Anti-AFK)
--// ============================================================
local SetBox = SetTab:CreateBox("Utilities", "Full", {
    Collapsible = true,
    DefaultOpen = false,
    Status = "ON",
    SubStatus = "AFK",
})

local antiAfkEnabled = true
local afkCard = SetBox:CreateStatus("Anti-AFK", "Active • Prevents idle disconnect automatically.")

local idledConn
idledConn = LocalPlayer.Idled:Connect(function()
    if not isAlive() then
        if idledConn then pcall(function() idledConn:Disconnect() end) end
        return
    end
    if not antiAfkEnabled then return end
    pcall(function()
        VirtualUser:CaptureController()
        VirtualUser:ClickButton2(Vector2.new())
    end)
end)

SetBox:CreateToggle({
    Name = "Anti-AFK",
    Default = true,
    FullWidth = true,
    Callback = function(v)
        antiAfkEnabled = v
        SetBox:SetHeaderStatus(v and "ON" or "OFF", v and "Success" or "Default")
        afkCard:Set(
            "Anti-AFK",
            v and "Active • Prevents idle disconnect automatically." or "Disabled.",
            v and "Success" or "Default"
        )
    end,
})

local CfgBox = SetTab:CreateBox("Config & Persistence", "Full", {
    Collapsible = false,
    DefaultOpen = true,
    Status = "AUTO-SAVE",
})
CfgBox:CreateStatus(
    "Auto-Save Config Active",
    "All dropdowns, sliders, inputs & active toggles auto-save and restore cleanly when reloading or rejoining."
)
CfgBox:CreateButton({
    Name = "Reset Saved Config",
    Style = "Danger",
    FullWidth = true,
    Callback = function()
        if type(Window.ResetConfig) == "function" then
            Window:ResetConfig()
        end
        Window:Notify({
            Title = "Config Reset",
            Content = "Saved config cleared! Click Reload Script in Home tab to apply defaults.",
            Style = "Warning",
            Duration = 4,
        })
    end,
})
