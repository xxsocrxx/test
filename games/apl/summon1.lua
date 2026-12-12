--// ============================================================
--// ANIME PIXEL LEGEND — Summon Tab (games/apl/summon.lua)
--// ============================================================

local Ctx = ...
local Window            = Ctx.Window
local SummonTab         = Ctx.Tabs.Summon
local Defs              = Ctx.Modules.Defs
local RollRemote        = Ctx.Remotes.Roll
local ReplicatedStorage = Ctx.Services.ReplicatedStorage
local RARITY_RANK       = Ctx.RARITY_RANK
local getLivePlayerData = Ctx.getLivePlayerData
local formatNum         = Ctx.formatNum
local formatDuration    = Ctx.formatDuration
local getServerNow      = Ctx.getServerNow
local getCharName       = Ctx.getCharName
local getCharRarityName = Ctx.getCharRarityName

--// Summon Helpers
local LUCK_INFO = {
    normal  = { id = "normal",  name = "Normal",  baseCost = 100,  pityMult = 1 },
    gold    = { id = "gold",    name = "Gold",    baseCost = 1500, pityMult = 15 },
    diamond = { id = "diamond", name = "Diamond", baseCost = 7500, pityMult = 75 },
}

local function getPullCost(tierId, count)
    if type(Defs.SummonCost) == "function" then
        local tierTbl = type(Defs.TierById) == "table" and Defs.TierById[tierId] or nil
        local ok, cost = pcall(Defs.SummonCost, nil, count, nil, tierTbl)
        if ok and type(cost) == "number" and cost > 0 then return cost end
    end
    local info = LUCK_INFO[tierId] or LUCK_INFO.normal
    return info.baseCost * count
end

local function getLiveLimitedBanner()
    if type(Defs.Banners) ~= "table" then return nil end
    local now = getServerNow()
    for _, bn in ipairs(Defs.Banners) do
        if type(bn) == "table" and not bn.themed then
            local live = true
            if type(Defs.BannerLive) == "function" then
                local ok, v = pcall(Defs.BannerLive, bn, now)
                live = ok and v == true
            end
            if live then return bn end
        end
    end
    return Defs.Banners[2] or Defs.Banners[1]
end

local BannerUIMod = nil
pcall(function()
    local c = ReplicatedStorage:FindFirstChild("Client")
    local b = c and c:FindFirstChild("BannerUI")
    if b then BannerUIMod = require(b) end
end)

local function getBannerNow()
    if type(BannerUIMod) == "table" and type(BannerUIMod.Now) == "function" then
        local okN, v = pcall(BannerUIMod.Now)
        if okN and type(v) == "number" and v > 0 then return v end
    end
    return getServerNow()
end

local function getStandardRotationInfo()
    local curKey = nil
    if type(BannerUIMod) == "table" and type(BannerUIMod.FeaturedNow) == "function" then
        local okF, fk = pcall(BannerUIMod.FeaturedNow)
        if okF and type(fk) == "string" and fk ~= "" then curKey = fk end
    end
    if not curKey then
        curKey = ReplicatedStorage:GetAttribute("FeaturedMythic")
    end
    local next1Key = ReplicatedStorage:GetAttribute("FeaturedNext")
    local endsAt = tonumber(ReplicatedStorage:GetAttribute("FeaturedEnds")) or 0
    local next2Key = ReplicatedStorage:GetAttribute("FeaturedNext2")
    local poolKeys = (type(Defs.FeaturedPool) == "table" and type(Defs.FeaturedPool.keys) == "table")
        and Defs.FeaturedPool.keys or {}

    if not curKey and #poolKeys > 0 then curKey = poolKeys[1] end
    if not next2Key and type(Defs.FeaturedRun) == "table" and #Defs.FeaturedRun > 0 then
        for i, k in ipairs(Defs.FeaturedRun) do
            if k == next1Key and Defs.FeaturedRun[i + 1] then
                next2Key = Defs.FeaturedRun[i + 1]
                break
            end
        end
    end

    local next2Text
    if next2Key then
        next2Text = getCharName(next2Key)
    elseif next1Key and #poolKeys > 0 then
        local idx = nil
        for i, k in ipairs(poolKeys) do
            if k == next1Key then idx = i break end
        end
        local cand = idx and poolKeys[(idx % #poolKeys) + 1] or poolKeys[1]
        if cand == next1Key then cand = poolKeys[((idx or 1) + 1) % #poolKeys + 1] end
        next2Text = "Pool Roll (e.g. " .. getCharName(cand) .. ")"
    else
        next2Text = "Server Roll (Every 20m)"
    end

    local remain = math.max(0, endsAt - getBannerNow())
    return getCharName(curKey), getCharName(next1Key), next2Text, remain, curKey
end

local cachedPity = nil
local cachedPityMax = (type(Defs.StandardPity) == "number" and Defs.StandardPity) or 5000

local function readLivePity()
    local data = getLivePlayerData()
    if type(data) == "table" and type(Defs.PityOf) == "function" then
        local okP, pity = pcall(Defs.PityOf, data)
        if okP and type(pity) == "number" then
            cachedPity = pity
            return pity, cachedPityMax
        end
    end
    return cachedPity, cachedPityMax
end


--// ============================================================
--// 2. SUMMON TAB
--// ============================================================
do
local selectedBanner = "Limited"
local selectedLuckId = "normal"
local selectedPullCount = 10
local selectedStopRarity = "None"
local skipAnimation = true
local summonInterval = 0.5
local autoSummonEnabled = false

local sessionPulls = 0
local sessionBestRarity = "None"
local sessionBestName = "-"

local SummonCtrlBox = SummonTab:CreateBox("Auto Summon", "Full", {
    Collapsible = false,
    DefaultOpen = true,
    Status = "IDLE",
    SubStatus = "LIMITED",
})
local updateRightPanel

SummonCtrlBox:CreateDropdown({
    Name = "Banner Type",
    Options = { "Limited", "Standard" },
    Default = "Limited",
    Callback = function(opt)
        selectedBanner = opt
        SummonCtrlBox:SetSubStatus(string.upper(opt), opt == "Limited" and "Accent" or "Success")
        if updateRightPanel then updateRightPanel() end
    end,
})

local luckNameToId = { ["Normal"] = "normal", ["Gold"] = "gold", ["Diamond"] = "diamond" }

SummonCtrlBox:CreateDropdown({
    Name = "Luck Tier",
    Options = { "Normal", "Gold", "Diamond" },
    Default = "Normal",
    Callback = function(opt)
        selectedLuckId = luckNameToId[opt] or "normal"
        if updateRightPanel then updateRightPanel() end
    end,
})

local pullLabelToNum = { ["x1"] = 1, ["x10"] = 10, ["x50"] = 50 }

SummonCtrlBox:CreateDropdown({
    Name = "Pull Amount",
    Options = { "x1", "x10", "x50" },
    Default = "x10",
    Callback = function(opt)
        selectedPullCount = pullLabelToNum[opt] or 10
        if updateRightPanel then updateRightPanel() end
    end,
})

SummonCtrlBox:CreateDropdown({
    Name = "Stop On Rarity",
    Options = { "None", "Rare", "Epic", "Legendary", "Mythic", "Secret" },
    Default = "None",
    Callback = function(opt)
        selectedStopRarity = opt or "None"
    end,
})

SummonCtrlBox:CreateToggle({
    Name = "Skip Summon Animation",
    Default = true,
    FullWidth = true,
    Callback = function(v)
        skipAnimation = v
    end,
})

SummonCtrlBox:CreateSlider({
    Name = "Summon Interval",
    Min = 0.1,
    Max = 5.0,
    Step = 0.1,
    Default = 0.5,
    Suffix = "s",
    FullWidth = true,
    Callback = function(v)
        summonInterval = v
    end,
})

local autoSummonToggleRef
local summonLogCard

local BannerInfoBox = SummonCtrlBox
local bannerFightersCard = BannerInfoBox:CreateStatus("Loading Banner...", "Reading live banner data...", "Left")
local pityAndCostCard    = BannerInfoBox:CreateStatus("Mythic Pity", "Reading live pity...", "Right")
local summonWalletCard   = BannerInfoBox:CreateStatus("Gems & Pulls", "Reading balance...", "Left")
summonLogCard            = BannerInfoBox:CreateStatus("Summon Activity", "Idle • Toggle Auto Summon to start.", "Right")

updateRightPanel = function()
    local luck = LUCK_INFO[selectedLuckId] or LUCK_INFO.normal
    local cost = getPullCost(selectedLuckId, selectedPullCount)
    local curPity, maxPity = readLivePity()
    local pityStr = curPity and (formatNum(curPity) .. " / " .. formatNum(maxPity)) or ("0 / " .. formatNum(maxPity))
    local liveData = getLivePlayerData()
    local curGems = (type(liveData) == "table" and tonumber(liveData.gems)) or 0
    local estBatches = (cost > 0) and math.floor(curGems / cost) or 0
    summonWalletCard:Set(
        "Gems: " .. formatNum(curGems),
        string.format("Pull Cost: %s Gems (x%d)\nCan Afford: %s batch(es)", formatNum(cost), selectedPullCount, formatNum(estBatches)),
        curGems >= cost and "Success" or "Warning"
    )

    if selectedBanner == "Limited" then
        local bn = getLiveLimitedBanner()
        if bn then
            local names = {}
            if type(bn.featured) == "table" then
                for _, k in ipairs(bn.featured) do table.insert(names, getCharName(k)) end
            end
            local endsIn = 0
            if type(Defs.BannerEnds) == "function" then
                local ok, endTs = pcall(Defs.BannerEnds, bn)
                if ok and type(endTs) == "number" then endsIn = math.max(0, endTs - getServerNow()) end
            elseif type(bn.ends) == "number" then
                endsIn = math.max(0, bn.ends - getServerNow())
            end
            local timerTxt = (endsIn > 0) and formatDuration(endsIn) or "Active"
            bannerFightersCard:Set(
                "Limited: " .. tostring(bn.name or "Active Banner"),
                "Featured: " .. (#names > 0 and table.concat(names, " & ") or "N/A") .. "\nEnds In: " .. timerTxt,
                "Default"
            )
        else
            bannerFightersCard:Set("Limited Banner", "No live Limited Banner found.", "Warning")
        end
    else
        local curName, next1Name, next2Name, remain = getStandardRotationInfo()
        bannerFightersCard:Set(
            "Standard Rotation (20m)",
            "Current: " .. curName .. "\nNext (+1): " .. next1Name .. "\nNext (+2): " .. next2Name .. "\nRotates In: " .. formatDuration(remain),
            "Success"
        )
    end

    pityAndCostCard:Set(
        "Mythic Guaranteed: " .. pityStr,
        string.format("Luck: %s\nCost: %s Gems", luck.name, formatNum(cost)),
        "Default"
    )
end

local function inspectPullResults(results)
    if type(results) ~= "table" then return nil, nil, nil, nil end
    local matchedName = nil
    local highestRank = 0
    local highestRarity = "Rare"
    local highestName = "-"

    for _, item in ipairs(results) do
        local key = (type(item) == "table" and (item.key or item.id or item.char)) or (type(item) == "string" and item) or nil
        local rName = getCharRarityName(key, item)
        local cName = getCharName(key)
        local rank = RARITY_RANK[rName] or 1

        if rank > highestRank then
            highestRank = rank
            highestRarity = rName
            highestName = cName
        end
        if selectedStopRarity ~= "None" and rName == selectedStopRarity then
            matchedName = cName
        end
    end

    return (matchedName ~= nil and selectedStopRarity or nil), matchedName, highestRarity, highestName
end

local function getSummonWaitGap(count)
    if type(Defs.SummonWait) == "function" then
        local ok, gap = pcall(Defs.SummonWait, count)
        if ok and type(gap) == "number" and gap > 0 then return gap end
    end
    if count >= 50 then return 1.1 end
    if count >= 10 then return 0.75 end
    return 0.55
end

autoSummonToggleRef = SummonCtrlBox:CreateToggle({
    Name = "Auto Summon",
    Default = false,
    FullWidth = true,
    Callback = function(enabled)
        autoSummonEnabled = enabled
        SummonCtrlBox:SetHeaderStatus(enabled and "ON" or "IDLE", enabled and "Success" or "Default")
        if not enabled then
            summonLogCard:Set("Summon Activity", "Stopped • Session pulls: " .. formatNum(sessionPulls), "Default")
            return
        end
        if not RollRemote then
            autoSummonEnabled = false
            autoSummonToggleRef:Set(false, true)
            summonLogCard:Set("Error", "Remotes.Roll not found!", "Danger")
            return
        end

        sessionPulls = 0
        sessionBestRarity = "None"
        sessionBestName = "-"
        summonLogCard:Set("Auto Summon ON", "Summoning " .. selectedBanner .. " x" .. selectedPullCount .. "...", "Success")

        task.spawn(function()
            while autoSummonEnabled do
                local bannerId = nil
                local featuredNow = nil
                if selectedBanner == "Limited" then
                    local bn = getLiveLimitedBanner()
                    if not bn then
                        autoSummonEnabled = false
                        autoSummonToggleRef:Set(false, true)
                        summonLogCard:Set("Banner Ended", "No active Limited Banner available.", "Warning")
                        break
                    end
                    bannerId = bn.id
                else
                    local _, _, _, _, curKey = getStandardRotationInfo()
                    featuredNow = curKey
                end

                local count = selectedPullCount
                local tierId = selectedLuckId
                local cost = getPullCost(tierId, count)
                local tStart = os.clock()

                local okCall, res = pcall(function()
                    return RollRemote:InvokeServer(count, bannerId, nil, featuredNow, tierId)
                end)

                if not autoSummonEnabled then break end

                if not okCall or type(res) ~= "table" then
                    summonLogCard:Set("Retrying...", "Server response error, retrying...", "Warning")
                    task.wait(0.5)
                elseif not res.ok then
                    local msg = tostring(res.msg or "Cannot summon right now")
                    local low = string.lower(msg)
                    if low:find("too fast") or low:find("wait") or low:find("cooldown") or low:find("busy") then
                        task.wait(0.15)
                    elseif low:find("mythic") or low:find("rotat") or low:find("pick") or low:find("chang") or low:find("sync") or low:find("new ") then
                        -- Standard Banner 20m Mythic rotated or clock drift -> retry cleanly with nil featuredNow!
                        summonLogCard:Set("Banner Rotated", "Syncing new featured Mythic & continuing...", "Warning")
                        pcall(function() RollRemote:InvokeServer(count, bannerId, nil, nil, tierId) end)
                        task.wait(0.6)
                    else
                        autoSummonEnabled = false
                        autoSummonToggleRef:Set(false, true)
                        summonLogCard:Set("Auto Summon Stopped", msg .. " (" .. formatNum(cost) .. " Gems)", "Warning")
                        Window:Notify({ Title = "Auto Summon Stopped", Content = msg, Style = "Warning", Duration = 4 })
                        break
                    end
                else
                    sessionPulls = sessionPulls + count
                    local matchedRarity, matchedName, bestR, bestN = inspectPullResults(res.results)
                    if bestR and (RARITY_RANK[bestR] or 0) >= (RARITY_RANK[sessionBestRarity] or 0) then
                        sessionBestRarity = bestR
                        sessionBestName = bestN
                    end

                    if matchedRarity then
                        autoSummonEnabled = false
                        autoSummonToggleRef:Set(false, true)
                        local hitTxt = "Pulled [" .. matchedRarity .. "] " .. tostring(matchedName) .. "!"
                        summonLogCard:Set("Target Rarity Found!", hitTxt .. "\nTotal Pulls: " .. formatNum(sessionPulls), "Success")
                        Window:Notify({ Title = "Target Rarity Pulled!", Content = hitTxt, Style = "Success", Duration = 5 })
                        updateRightPanel()
                        break
                    else
                        summonLogCard:Set(
                            "Summoning (" .. formatNum(sessionPulls) .. " pulls)",
                            "Best Pull: [" .. tostring(sessionBestRarity) .. "] " .. tostring(sessionBestName),
                            "Success"
                        )
                        updateRightPanel()
                    end

                    local targetWait = math.max(0.1, tonumber(summonInterval) or 0.5)
                    task.wait(skipAnimation and targetWait or (targetWait + 1.0))
                end
            end
        end)
    end,
})

task.spawn(function()
    local isAlive = Ctx.isAlive or function() return true end
    local shouldUpdateTab = Ctx.shouldUpdateTab or function() return true end
    while isAlive() do
        if shouldUpdateTab(SummonTab) then
            pcall(updateRightPanel)
        end
        task.wait(2.0)
    end
end)
if type(SummonTab.OnSelect) == "function" then SummonTab:OnSelect(updateRightPanel) end
pcall(updateRightPanel)
end

