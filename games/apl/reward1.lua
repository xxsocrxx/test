--// ============================================================
--// ANIME PIXEL LEGEND Ã¢â‚¬â€ Reward Tab (games/apl/reward.lua)
--// ============================================================

local Ctx = ...
local Window             = Ctx.Window
local RewardTab          = Ctx.Tabs.Reward
local Meta               = Ctx.Modules.Meta
local ClaimRemote        = Ctx.Remotes.Claim
local CodeRemote         = Ctx.Remotes.Code
local MarketplaceService = Ctx.Services.MarketplaceService
local getLivePlayerData  = Ctx.getLivePlayerData
local formatRewardDesc   = Ctx.formatRewardDesc

--// ============================================================
--// 3. REWARD TAB
--// ============================================================
do
local autoDailyEnabled = false
local autoQuestsEnabled = false
local autoAchEnabled = false
local autoCodeEnabled = false
local redeemedCodeCache = {}
local lastClaimedAchText = nil

local RewardCtrlBox = RewardTab:CreateBox("Auto Rewards", "Full", {
    Collapsible = false,
    DefaultOpen = true,
    Status = "IDLE",
    SubStatus = "REWARDS",
})
local RewardStatusBox = RewardCtrlBox

local function syncRewardHeader()
    local anyOn = autoDailyEnabled or autoQuestsEnabled or autoAchEnabled or autoCodeEnabled
    RewardCtrlBox:SetHeaderStatus(anyOn and "ON" or "IDLE", anyOn and "Success" or "Default")
end

local dailyStatusCard = RewardStatusBox:CreateStatus("Daily Reward", "Loading...")
local questStatusCard = RewardStatusBox:CreateStatus("Daily Quests", "Loading...")
local achStatusCard   = RewardStatusBox:CreateStatus("Achievements", "Loading...")
local codeStatusCard  = RewardStatusBox:CreateStatus("Redeem Codes", "Idle Ã¢â‚¬Â¢ Toggle Auto Redeem Codes to scan & claim.")

local function updateRewardStatus()
    syncRewardHeader()
    local data = getLivePlayerData()
    if type(data) ~= "table" then return end

    -- Daily
    local dailyTbl = type(Meta.Daily) == "table" and Meta.Daily or {}
    local dInfo = type(data.daily) == "table" and data.daily or {}
    local streak = tonumber(dInfo.streak) or 1
    local claimed = (dInfo.claimed == true)
    local dayCount = math.max(1, #dailyTbl)
    local curIdx = ((streak - 1) % dayCount) + 1
    local nextIdx = (streak % dayCount) + 1
    local curReward = formatRewardDesc(dailyTbl[curIdx])
    local nextReward = formatRewardDesc(dailyTbl[nextIdx])

    if claimed then
        dailyStatusCard:Set("Daily (Day " .. curIdx .. ") Ã¢â‚¬Â¢ Claimed", "Today: " .. curReward .. " [Claimed]\nNext Day: " .. nextReward, "Success")
    else
        dailyStatusCard:Set("Daily (Day " .. curIdx .. ") Ã¢â‚¬Â¢ Ready!", "Reward: " .. curReward .. " [Unclaimed]", "Warning")
    end

    -- Quests (Compact 2-line summary)
    local missions = type(Meta.Missions) == "table" and Meta.Missions or {}
    local qData = type(data.quest) == "table" and data.quest or {}
    local progMap = type(qData.prog) == "table" and qData.prog or {}
    local doneMap = type(qData.done) == "table" and qData.done or {}
    local doneCount = 0
    local readyCount = 0
    local nextQuestTxt = nil

    for _, m in ipairs(missions) do
        local p = tonumber(progMap[m.stat] or progMap[m.id]) or 0
        local g = tonumber(m.goal) or 1
        local isDone = (doneMap[m.id] == true)
        if isDone then
            doneCount = doneCount + 1
        elseif p >= g then
            readyCount = readyCount + 1
            if not nextQuestTxt then nextQuestTxt = "Ready: " .. tostring(m.text or m.id) end
        else
            if not nextQuestTxt then nextQuestTxt = string.format("%s (%d/%d)", tostring(m.text or m.id), math.min(p, g), g) end
        end
    end

    local bonusSt = qData.bonus == true and "Claimed" or (doneCount >= #missions and #missions > 0 and "Ready!" or "Locked")
    local qLine1 = nextQuestTxt or "All daily quests completed!"
    local qLine2 = "All-Done Bonus: " .. bonusSt
    questStatusCard:Set(
        string.format("Quests (%d/%d Claimed)", doneCount, #missions),
        qLine1 .. "\n" .. qLine2,
        (readyCount > 0 or bonusSt == "Ready!") and "Warning" or (doneCount >= #missions and "Success" or "Default")
    )

    -- Achievements (Compact)
    local achs = type(Meta.Achievements) == "table" and Meta.Achievements or {}
    local claimedMs = type(data.ms) == "table" and data.ms or {}
    local totalClaimed = 0
    local readyAch = nil
    local latestClaimedAch = nil

    for _, a in ipairs(achs) do
        if claimedMs[a.id] == true then
            totalClaimed = totalClaimed + 1
            latestClaimedAch = a
        elseif not readyAch then
            local prog = 0
            if type(Meta.MilestoneProgress) == "function" then
                local okP, v = pcall(Meta.MilestoneProgress, data, a)
                if okP and type(v) == "number" then prog = v end
            end
            if prog >= (tonumber(a.goal) or 1) then readyAch = a end
        end
    end

    if readyAch then
        achStatusCard:Set(string.format("Achievements (%d/%d) Ã¢â‚¬Â¢ Ready!", totalClaimed, #achs), "Ready: " .. tostring(readyAch.text or readyAch.id) .. " > " .. formatRewardDesc(readyAch), "Warning")
    elseif lastClaimedAchText then
        achStatusCard:Set(string.format("Achievements (%d/%d)", totalClaimed, #achs), "Last Claimed: " .. lastClaimedAchText, "Success")
    elseif latestClaimedAch then
        achStatusCard:Set(string.format("Achievements (%d/%d)", totalClaimed, #achs), "Last Claimed: " .. tostring(latestClaimedAch.text or latestClaimedAch.id) .. " (" .. formatRewardDesc(latestClaimedAch) .. ")", "Success")
    else
        achStatusCard:Set(string.format("Achievements (0/%d)", #achs), "No achievements claimed yet.", "Default")
    end
end

local BUILTIN_CODES = {
    "40KCCU",
    "50KCCU",
    "100KCCU",
    "150KCCU",
    "200KCCU",
    "310KCCU",
}

local function fetchDynamicCodes()
    local found = {}
    local seen = {}
    local function addCode(c)
        if type(c) ~= "string" then return end
        local clean = string.upper((c:gsub("^%s+", ""):gsub("%s+$", "")))
        if #clean >= 3 and #clean <= 24 and clean:match("^[A-Z0-9_%-]+$") and not seen[clean] then
            seen[clean] = true
            table.insert(found, clean)
        end
    end
    for _, c in ipairs(BUILTIN_CODES) do
        addCode(c)
    end
    local okGit, body = pcall(function()
        return game:HttpGet("https://aether-hub.xxsocrxx.workers.dev/codes.txt?t=" .. tostring(os.time()))
    end)
    if okGit and type(body) == "string" and not body:find("404", 1, true) and not body:find("Access Denied", 1, true) then
        for line in string.gmatch(body, "[^\r\n]+") do addCode(line) end
    end
    local okInfo, info = pcall(function() return MarketplaceService:GetProductInfo(game.PlaceId) end)
    if okInfo and type(info) == "table" and type(info.Description) == "string" then
        for code in string.gmatch(info.Description, "[Cc][Oo][Dd][Ee][Ss]?%s*[:%-]%s*([%w_%-]+)") do addCode(code) end
    end
    return found
end

RewardCtrlBox:CreateToggle({
    Name = "Auto Claim Daily",
    Default = false,
    Callback = function(on)
        autoDailyEnabled = on
        if not on then return end
        task.spawn(function()
            while autoDailyEnabled do
                local data = getLivePlayerData()
                if ClaimRemote and type(data) == "table" and type(data.daily) == "table" and data.daily.claimed ~= true then
                    local ok, res = pcall(function() return ClaimRemote:InvokeServer("daily") end)
                    if ok and type(res) == "table" and res.ok then
                        Window:Notify({ Title = "Daily Claimed!", Content = formatRewardDesc(res.reward), Style = "Success", Duration = 3 })
                    end
                end
                pcall(updateRewardStatus)
                task.wait(5)
            end
        end)
    end,
})

RewardCtrlBox:CreateToggle({
    Name = "Auto Claim Quests",
    Default = false,
    Callback = function(on)
        autoQuestsEnabled = on
        if not on then return end
        task.spawn(function()
            while autoQuestsEnabled do
                local data = getLivePlayerData()
                if ClaimRemote and type(data) == "table" and type(Meta.Missions) == "table" then
                    local qData = type(data.quest) == "table" and data.quest or {}
                    local progMap = type(qData.prog) == "table" and qData.prog or {}
                    local doneMap = type(qData.done) == "table" and qData.done or {}
                    local allDone = true
                    for _, m in ipairs(Meta.Missions) do
                        if not autoQuestsEnabled then break end
                        local p = tonumber(progMap[m.stat] or progMap[m.id]) or 0
                        local g = tonumber(m.goal) or 1
                        if doneMap[m.id] ~= true then
                            if p >= g then
                                local ok, res = pcall(function() return ClaimRemote:InvokeServer("mission", m.id) end)
                                if ok and type(res) == "table" and res.ok then
                                    Window:Notify({ Title = "Quest Claimed!", Content = tostring(m.text) .. " (" .. formatRewardDesc(res.reward) .. ")", Style = "Success", Duration = 3 })
                                    task.wait(0.35)
                                end
                            else
                                allDone = false
                            end
                        end
                    end
                    if allDone and qData.bonus ~= true and autoQuestsEnabled then
                        local ok, res = pcall(function() return ClaimRemote:InvokeServer("bonus") end)
                        if ok and type(res) == "table" and res.ok then
                            Window:Notify({ Title = "Quest Bonus Claimed!", Content = formatRewardDesc(res.reward), Style = "Success", Duration = 3 })
                        end
                    end
                end
                pcall(updateRewardStatus)
                task.wait(4)
            end
        end)
    end,
})

RewardCtrlBox:CreateToggle({
    Name = "Auto Claim Achievements",
    Default = false,
    Callback = function(on)
        autoAchEnabled = on
        if not on then return end
        task.spawn(function()
            while autoAchEnabled do
                local data = getLivePlayerData()
                if ClaimRemote and type(data) == "table" and type(Meta.Achievements) == "table" then
                    local claimedMs = type(data.ms) == "table" and data.ms or {}
                    for _, a in ipairs(Meta.Achievements) do
                        if not autoAchEnabled then break end
                        if claimedMs[a.id] ~= true then
                            local prog = 0
                            if type(Meta.MilestoneProgress) == "function" then
                                local okP, v = pcall(Meta.MilestoneProgress, data, a)
                                if okP and type(v) == "number" then prog = v end
                            end
                            if prog >= (tonumber(a.goal) or 1) then
                                local ok, res = pcall(function() return ClaimRemote:InvokeServer("milestone", a.id) end)
                                if ok and type(res) == "table" and res.ok then
                                    lastClaimedAchText = tostring(a.text or a.id) .. " (" .. formatRewardDesc(res.reward) .. ")"
                                    Window:Notify({ Title = "Achievement Claimed!", Content = lastClaimedAchText, Style = "Success", Duration = 3 })
                                    task.wait(0.35)
                                end
                            end
                        end
                    end
                end
                pcall(updateRewardStatus)
                task.wait(4)
            end
        end)
    end,
})

RewardCtrlBox:CreateToggle({
    Name = "Auto Redeem Codes",
    Default = false,
    Callback = function(on)
        autoCodeEnabled = on
        if not on then
            codeStatusCard:Set("Redeem Codes", "Stopped.", "Default")
            return
        end
        task.spawn(function()
            while autoCodeEnabled do
                codeStatusCard:Set("Redeem Codes", "Scanning for active codes...", "Default")
                local codes = fetchDynamicCodes()
                if #codes == 0 then
                    codeStatusCard:Set("Redeem Codes (0 Found)", "No codes found in game description or codes.txt.", "Warning")
                else
                    local newlyClaimed = 0
                    local levelLocked = 0
                    for _, code in ipairs(codes) do
                        if not autoCodeEnabled then break end
                        if not redeemedCodeCache[code] and CodeRemote then
                            local ok, res = pcall(function() return CodeRemote:InvokeServer(code) end)
                            if ok and type(res) == "table" and res.ok then
                                redeemedCodeCache[code] = true
                                newlyClaimed = newlyClaimed + 1
                                Window:Notify({ Title = "Code Redeemed: " .. code, Content = formatRewardDesc(res.reward), Style = "Success", Duration = 3.5 })
                            else
                                local msgL = string.lower(tostring(type(res) == "table" and (res.msg or res.err or res.error) or ""))
                                if msgL:find("level") or msgL:find("lv") or msgL:find("req") then
                                    levelLocked = levelLocked + 1
                                else
                                    redeemedCodeCache[code] = true
                                end
                            end
                            task.wait(0.45)
                        end
                    end
                    local summary = newlyClaimed > 0 and ("Claimed " .. newlyClaimed .. " new code(s)!") or "All eligible codes claimed / expired."
                    if levelLocked > 0 then
                        summary = summary .. "\n" .. tostring(levelLocked) .. " code(s) waiting for higher player level."
                    end
                    codeStatusCard:Set(
                        "Redeem Codes (" .. #codes .. " Checked)",
                        summary,
                        newlyClaimed > 0 and "Success" or (levelLocked > 0 and "Warning" or "Default")
                    )
                end
                for _ = 1, 60 do
                    if not autoCodeEnabled then break end
                    task.wait(1)
                end
            end
        end)
    end,
})

task.spawn(function()
    local isAlive = Ctx.isAlive or function() return true end
    local shouldUpdateTab = Ctx.shouldUpdateTab or function() return true end
    while isAlive() do
        if shouldUpdateTab(RewardTab) then
            pcall(updateRewardStatus)
        end
        task.wait(2.5)
    end
end)
if type(RewardTab.OnSelect) == "function" then RewardTab:OnSelect(updateRewardStatus) end
pcall(updateRewardStatus)
end

