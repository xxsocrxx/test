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

local PROFILES_FILE = "AetherHub_APL_Profiles.json"
local function readProfilesMap()
    if type(isfile) == "function" and type(readfile) == "function" then
        local okF, ex = pcall(isfile, PROFILES_FILE)
        if okF and ex then
            local okR, raw = pcall(readfile, PROFILES_FILE)
            if okR and type(raw) == "string" and #raw >= 2 then
                local okJ, parsed = pcall(function() return HttpService:JSONDecode(raw) end)
                if okJ and type(parsed) == "table" then return parsed end
            end
        end
    end
    return _G.__AetherProfilesFallback or {}
end

local function writeProfilesMap(tbl)
    _G.__AetherProfilesFallback = tbl
    if type(writefile) == "function" then
        pcall(function() writefile(PROFILES_FILE, HttpService:JSONEncode(tbl)) end)
    end
end

local function reloadScriptNow()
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
            if fn then pcall(fn) else warn("[Aether Hub] Reload error: " .. tostring(err)) end
        end
    end)
end

local CfgBox = SetTab:CreateBox("Config Manager", "Full", {
    Collapsible = false,
    DefaultOpen = true,
    Status = "PER-ACCOUNT",
    SubStatus = tostring((LocalPlayer and LocalPlayer.Name) or "Account"),
})

local accFile = (type(Window.GetConfigFileName) == "function" and Window:GetConfigFileName()) or "Per-Account"
CfgBox:CreateStatus(
    "Per-Account Auto-Save",
    "Account: " .. tostring((LocalPlayer and LocalPlayer.Name) or "Unknown") .. "\nFile: " .. tostring(accFile),
    "Left"
)
local stProfiles = CfgBox:CreateStatus("Saved Profiles", "Loading profiles...", "Right")

local profileNameInput = ""
local selectedProfileName = "None"
local ddProfiles, inpProfileName

local function refreshProfilesDropdown(preferName)
    local map = readProfilesMap()
    local names = {}
    for k, v in pairs(map) do
        if type(k) == "string" and k ~= "" and type(v) == "table" then
            table.insert(names, k)
        end
    end
    table.sort(names)
    stProfiles:Set(
        "Saved Profiles (" .. tostring(#names) .. ")",
        #names > 0 and "Shared across all your accounts\nPick a profile & click Load Profile" or "No saved profiles yet\nType a name & click Save Profile",
        #names > 0 and "Success" or "Default"
    )
    local opts = (#names > 0) and names or { "None" }
    local chosen = preferName
    if not chosen or not map[chosen] then
        chosen = opts[1]
    end
    selectedProfileName = chosen
    if ddProfiles then ddProfiles:Refresh(opts, chosen) end
end

inpProfileName = CfgBox:CreateInput({
    Name = "Profile Name",
    FullWidth = true,
    Placeholder = "e.g. RaidFarm, Alt1",
    Default = "",
    SaveConfig = false,
    Callback = function(txt)
        profileNameInput = tostring(txt or "")
    end,
})

ddProfiles = CfgBox:CreateDropdown({
    Name = "Select Profile",
    FullWidth = true,
    Searchable = true,
    SaveConfig = false,
    Options = { "None" },
    Default = "None",
    Callback = function(v)
        selectedProfileName = tostring(v or "None")
    end,
})

CfgBox:CreateButton({
    Name = "Save Profile",
    Style = "Success",
    Column = "Left",
    Callback = function()
        local rawName = inpProfileName and inpProfileName:Get() or profileNameInput
        local clean = tostring(rawName or ""):gsub("^%s+", ""):gsub("%s+$", "")
        if clean == "" or clean == "None" then
            Window:Notify({ Title = "Config Manager", Content = "Enter a profile name first!", Style = "Warning", Duration = 3 })
            return
        end
        local snap = (type(Window.GetConfigSnapshot) == "function") and Window:GetConfigSnapshot() or {}
        local map = readProfilesMap()
        map[clean] = snap
        writeProfilesMap(map)
        refreshProfilesDropdown(clean)
        Window:Notify({ Title = "Profile Saved!", Content = "Saved current setup as '" .. clean .. "'!", Style = "Success", Duration = 3 })
    end,
})

CfgBox:CreateButton({
    Name = "Load Profile & Apply",
    Style = "Primary",
    Column = "Right",
    Callback = function()
        if not selectedProfileName or selectedProfileName == "None" then
            Window:Notify({ Title = "Config Manager", Content = "Select a saved profile first!", Style = "Warning", Duration = 3 })
            return
        end
        local map = readProfilesMap()
        local snap = map[selectedProfileName]
        if type(snap) ~= "table" then
            Window:Notify({ Title = "Config Manager", Content = "Profile '" .. selectedProfileName .. "' not found!", Style = "Danger", Duration = 3 })
            refreshProfilesDropdown()
            return
        end
        if type(Window.ApplyConfigSnapshot) == "function" then
            Window:ApplyConfigSnapshot(snap)
        end
        Window:Notify({ Title = "Loading Profile...", Content = "Applying '" .. selectedProfileName .. "' to this account...", Style = "Success", Duration = 2.5 })
        task.delay(0.35, reloadScriptNow)
    end,
})

CfgBox:CreateButton({
    Name = "Reset Account Config",
    Style = "Danger",
    Column = "Left",
    Callback = function()
        if type(Window.ResetConfig) == "function" then
            Window:ResetConfig()
        end
        Window:Notify({
            Title = "Account Config Reset",
            Content = "Cleared config for " .. tostring((LocalPlayer and LocalPlayer.Name) or "this account") .. "! Reloading...",
            Style = "Warning",
            Duration = 3,
        })
        task.delay(0.4, reloadScriptNow)
    end,
})

CfgBox:CreateButton({
    Name = "Delete Profile",
    Style = "Danger",
    Column = "Right",
    Callback = function()
        if not selectedProfileName or selectedProfileName == "None" then
            Window:Notify({ Title = "Config Manager", Content = "No profile selected to delete.", Style = "Warning", Duration = 2.5 })
            return
        end
        local map = readProfilesMap()
        local target = selectedProfileName
        map[target] = nil
        writeProfilesMap(map)
        refreshProfilesDropdown()
        Window:Notify({ Title = "Profile Deleted", Content = "Removed profile '" .. target .. "'.", Style = "Warning", Duration = 3 })
    end,
})

refreshProfilesDropdown()
