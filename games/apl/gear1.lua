--// ============================================================
--// ANIME PIXEL LEGEND — Gear Tab (games/apl/gear.lua)
--// Sub-Tabs: Auto Sell | Auto Salvage | Auto Reforge | Upgrade & LB
--// ============================================================

local Ctx = ...
local Window            = Ctx.Window
local GearTab           = Ctx.Tabs.Gear
local EquipMod          = Ctx.Modules.Equip or {}
local MetaMod           = Ctx.Modules.Meta or {}
local GearRemote        = Ctx.Remotes.Gear
local getLivePlayerData = Ctx.getLivePlayerData
local formatNum         = Ctx.formatNum

--// ============================================================
--// SHARED GEAR HELPERS
--// ============================================================
local TIER_ORDER = { "D", "C", "B", "A", "S", "X" }
local TIER_RANK  = { D = 1, C = 2, B = 3, A = 4, S = 5, X = 6 }
local TIER_FLOOR = { D = 0, C = 20, B = 45, A = 70, S = 90, X = 100 }

local RARITY_NUM_TO_NAME = {}
do
    local pairsMap = {
        { EquipMod.COMMON,    "Common" },
        { EquipMod.EPIC,      "Epic" },
        { EquipMod.LEGENDARY, "Legendary" },
        { EquipMod.MYTHIC,    "Mythic" },
        { EquipMod.LIMITED,   "Limited" },
        { EquipMod.SECRET,    "Secret" },
        { EquipMod.DIVINE,    "Divine" },
    }
    for _, p in ipairs(pairsMap) do
        if type(p[1]) == "number" then
            RARITY_NUM_TO_NAME[p[1]] = p[2]
        end
    end
    -- Safe fallbacks matching Equip.Rarities
    RARITY_NUM_TO_NAME[1] = RARITY_NUM_TO_NAME[1] or "Common"
    RARITY_NUM_TO_NAME[2] = RARITY_NUM_TO_NAME[2] or "Epic"
    RARITY_NUM_TO_NAME[3] = RARITY_NUM_TO_NAME[3] or "Epic"
    RARITY_NUM_TO_NAME[4] = RARITY_NUM_TO_NAME[4] or "Legendary"
    RARITY_NUM_TO_NAME[5] = RARITY_NUM_TO_NAME[5] or "Mythic"
    RARITY_NUM_TO_NAME[6] = RARITY_NUM_TO_NAME[6] or "Limited"
    RARITY_NUM_TO_NAME[7] = RARITY_NUM_TO_NAME[7] or "Secret"
    RARITY_NUM_TO_NAME[8] = RARITY_NUM_TO_NAME[8] or "Divine"
end

local SALVAGE_RARITY_OPTS = {
    "None",
    "Common",
    "Epic",
    "Legendary",
}

local SALVAGE_ALLOWED_RARITIES = {
    Common = true,
    Epic = true,
    Legendary = true,
}

local RARITY_SINGLE_OPTS = {
    "All Rarities",
    "Common",
    "Epic",
    "Legendary",
    "Mythic",
    "Limited",
    "Secret",
    "Divine",
}

local RARITY_NAME_TO_RANK = {
    None      = 99,
    Common    = 1,
    Epic      = 2,
    Legendary = 3,
    Mythic    = 4,
    Limited   = 5,
    Secret    = 6,
    Divine    = 7,
}

local PROTECT_RARITY_OPTS = {
    "None",
    "Common",
    "Epic",
    "Legendary",
    "Mythic",
    "Limited",
    "Secret",
    "Divine",
}

local TIER_MULTI_OPTS = {
    "None",
    "D",
    "C",
    "B",
    "A",
    "S",
    "X",
}

local function getGearRarityName(rawGear)
    local r = tonumber(type(rawGear) == "table" and rawGear.r)
    if not r then return "Unknown" end
    return RARITY_NUM_TO_NAME[r] or "Unknown"
end

local function getGearName(rawGear, fallbackId)
    if type(rawGear) == "table" and rawGear.t then
        if type(EquipMod.Def) == "function" then
            local okD, def = pcall(EquipMod.Def, rawGear.t)
            if okD and type(def) == "table" and def.name then
                return tostring(def.name)
            end
        end
        return tostring(rawGear.t)
    end
    return tostring(fallbackId or "Gear")
end

local function getGearTierAndPct(rawGear)
    local tier = "D"
    local pct = 0
    if type(rawGear) == "table" then
        if type(EquipMod.Grade) == "function" then
            local okG, gRes = pcall(EquipMod.Grade, rawGear)
            if okG then
                if type(gRes) == "table" and gRes.id then
                    tier = string.upper(tostring(gRes.id))
                elseif type(gRes) == "string" and gRes ~= "" then
                    tier = string.upper(gRes)
                end
            end
        end
        if type(EquipMod.Quality) == "function" then
            local okQ, qRes = pcall(EquipMod.Quality, rawGear)
            if okQ and type(qRes) == "number" then
                pct = (qRes <= 1.01 and qRes >= 0) and math.floor(qRes * 100 + 0.5) or math.floor(qRes + 0.5)
            end
        end
    end
    return tier, pct
end

local function isGearEquipped(data, gearId)
    if type(MetaMod.Wearer) == "function" then
        local okW, wearer = pcall(MetaMod.Wearer, data, gearId)
        if okW and wearer ~= nil and wearer ~= false then
            return true
        end
        return false
    end
    if type(EquipMod.Worn) == "function" then
        local okW2, worn = pcall(EquipMod.Worn, data)
        if okW2 and type(worn) == "table" then
            return worn[gearId] ~= nil and worn[gearId] ~= false
        end
    end
    return false
end

local function parseMultiSet(list, noneLabel, allLabel)
    local set = {}
    local isAll = false
    local isNone = true
    if type(list) == "table" then
        for _, v in ipairs(list) do
            if v == allLabel then
                isAll = true
                isNone = false
            elseif v ~= noneLabel then
                set[v] = true
                isNone = false
            end
        end
    end
    return isAll, isNone, set
end

local function scanBagGears(includeEquipped, includeLocked)
    local data = getLivePlayerData()
    local rows = {}
    if type(data) ~= "table" or type(data.gear) ~= "table" then
        return rows
    end
    for gearId, g in pairs(data.gear) do
        if type(g) == "table" then
            local eq = isGearEquipped(data, gearId)
            local lk = (g.lk == true)
            if (includeEquipped or not eq) and (includeLocked or not lk) then
                local tier, pct = getGearTierAndPct(g)
                local rarName = getGearRarityName(g)
                local gName = getGearName(g, gearId)
                local lv = tonumber(g.l) or 0
                local lvTag = lv > 0 and (" +" .. tostring(lv)) or ""
                local eqTag = eq and " [EQ]" or ""
                local isLim = false
                if type(EquipMod.IsLimited) == "function" then
                    local okLim, limVal = pcall(EquipMod.IsLimited, g)
                    if okLim and limVal == true then isLim = true end
                end
                table.insert(rows, {
                    id = tostring(gearId),
                    rawId = gearId,
                    template = tostring(g.t or ""),
                    name = gName,
                    rarity = rarName,
                    rarityNum = tonumber(g.r) or 99,
                    isLimited = isLim,
                    tier = tier,
                    tierRank = TIER_RANK[tier] or 1,
                    pct = pct,
                    level = lv,
                    equipped = eq,
                    locked = lk,
                    baseLabel = string.format("[%s %d%%] %s%s%s", tier, pct, gName, lvTag, eqTag),
                })
            end
        end
    end
    table.sort(rows, function(a, b)
        if a.rarityNum ~= b.rarityNum then return a.rarityNum > b.rarityNum end
        if a.tierRank ~= b.tierRank then return a.tierRank > b.tierRank end
        if a.pct ~= b.pct then return a.pct > b.pct end
        if a.name ~= b.name then return a.name < b.name end
        return a.id < b.id
    end)

    local counts = {}
    for _, r in ipairs(rows) do
        counts[r.baseLabel] = (counts[r.baseLabel] or 0) + 1
    end
    for _, r in ipairs(rows) do
        if counts[r.baseLabel] > 1 then
            r.label = r.baseLabel .. " (#" .. r.id .. ")"
        else
            r.label = r.baseLabel
        end
    end
    return rows
end

--// ============================================================
--// SUB-TAB 1: AUTO SALVAGE (Simple, Beginner-Friendly & 100% Safe!)
--// Hard-locked: Mythic, Limited, Secret, Divine, Equipped, Locked & +1..+10 NEVER salvaged!
--// ============================================================
local function initBulkGearAction(subTabTitle, boxTitle, actionVerb, preferSellRemote)
    local Box = GearTab:CreateBox(boxTitle, "Full", {
        SubTab = subTabTitle,
        Status = "IDLE",
        SubStatus = "0 DONE",
    })

    local stBag = Box:CreateStatus("Salvage Filter", "Pick Rarity, Tier & Target Gear below")
    local stRun = Box:CreateStatus("Salvage Status", "Idle • Mythic+, Equipped & +1..+10 are safe")

    local selRarNone, selRarSet = true, {}
    local selTierNone, selTierSet = true, {}
    local selGearAll, selGearNone, selGearTemplates = false, true, {}
    local keepLegendNone, keepLegendSet = false, { S = true, X = true }
    local maxPctLimit = 100
    local isRunning = false
    local totalProcessed = 0

    local gearLabelToTemplate = {}
    local ddGear, tgRun

    local ALL_DROP_LABEL = "All Drop Gear (Follow Filter)"

    local function buildUniqueGearNameOptions()
        local bag = scanBagGears(false, false)
        local bagCounts = {}
        local nameByTpl = {}

        for _, r in ipairs(bag) do
            if r.template ~= "" and SALVAGE_ALLOWED_RARITIES[r.rarity] == true then
                bagCounts[r.template] = (bagCounts[r.template] or 0) + 1
                nameByTpl[r.template] = r.name
            end
        end

        if type(EquipMod.Defs) == "table" then
            for tpl, def in pairs(EquipMod.Defs) do
                if type(def) == "table" and def.name and not nameByTpl[tostring(tpl)] then
                    nameByTpl[tostring(tpl)] = tostring(def.name)
                end
            end
        end

        local list = {}
        for tpl, nm in pairs(nameByTpl) do
            table.insert(list, { tpl = tpl, name = nm, cnt = bagCounts[tpl] or 0 })
        end
        table.sort(list, function(a, b)
            if (a.cnt > 0) ~= (b.cnt > 0) then return a.cnt > 0 end
            if a.name ~= b.name then return a.name < b.name end
            return a.tpl < b.tpl
        end)

        gearLabelToTemplate = {}
        local opts = { "None", ALL_DROP_LABEL }
        for _, item in ipairs(list) do
            local lbl = item.cnt > 0
                and string.format("%s (In Bag: %d)", item.name, item.cnt)
                or item.name
            table.insert(opts, lbl)
            gearLabelToTemplate[lbl] = item.tpl
        end
        return opts
    end

    local function getStrictMatchingRows()
        if selRarNone or selTierNone or selGearNone then
            return {}
        end
        local out = {}
        local mythicNum = tonumber(EquipMod.MYTHIC) or 5
        local all = scanBagGears(false, false) -- Always skip equipped & locked!
        for _, r in ipairs(all) do
            -- Always protect Legendary tiers selected in "Always Keep (Legend)"
            local isKeptLegend = (not keepLegendNone) and (r.rarity == "Legendary") and (keepLegendSet[r.tier] == true)
            local gearMatches = selGearAll or (selGearTemplates[r.template] == true)
            -- HARD-LOCK: Never allow Mythic, Limited, Secret, Divine, Unknown, or Upgraded (+1..+10) gear!
            if SALVAGE_ALLOWED_RARITIES[r.rarity] == true
                and r.rarityNum < mythicNum
                and (not r.isLimited)
                and (not isKeptLegend)
                and r.level == 0
                and selRarSet[r.rarity] == true
                and selTierSet[r.tier] == true
                and gearMatches
                and r.pct <= maxPctLimit then
                table.insert(out, r)
            end
        end
        return out
    end

    local function formatSetSummary(setTbl, orderList)
        local parts = {}
        for _, k in ipairs(orderList) do
            if setTbl[k] then table.insert(parts, k) end
        end
        return #parts > 0 and table.concat(parts, ",") or "None"
    end

    local function updateStatus()
        local data = getLivePlayerData() or {}
        local ore = tonumber(data.ore) or 0
        local matches = getStrictMatchingRows()
        local readyFilter = (not selRarNone) and (not selTierNone) and (not selGearNone)
        local keepTxt = keepLegendNone and "None" or formatSetSummary(keepLegendSet, TIER_ORDER)

        if not readyFilter then
            stBag:Set(
                "Select Filters First",
                "Pick Rarity, Tier & Target Gear below\nSafe: Mythic+ • Legend " .. keepTxt .. " • +1..+10",
                "Accent"
            )
        else
            local rarTxt = formatSetSummary(selRarSet, { "Common", "Epic", "Legendary" })
            local tierTxt = formatSetSummary(selTierSet, TIER_ORDER)
            stBag:Set(
                string.format("Filter Active (%d in Bag)", #matches),
                string.format("%s • Tiers: %s (Keep %s)\nOre: %s", rarTxt, tierTxt, keepTxt, formatNum(ore)),
                #matches > 0 and "Warning" or "Success"
            )
        end
        Box:SetSubStatus(tostring(totalProcessed) .. " DONE", totalProcessed > 0 and "Success" or "Default")
    end

    local function refreshGearList(silent)
        local opts = buildUniqueGearNameOptions()
        local defSel = {}
        if selGearAll then
            defSel = { ALL_DROP_LABEL }
        elseif not selGearNone then
            for _, lbl in ipairs(opts) do
                local tpl = gearLabelToTemplate[lbl]
                if tpl and selGearTemplates[tpl] then
                    table.insert(defSel, lbl)
                end
            end
        end
        if #defSel == 0 then
            selGearAll = false
            selGearNone = true
            selGearTemplates = {}
            defSel = { "None" }
        end
        if ddGear then ddGear:Refresh(opts, defSel) end
        updateStatus()
        if not silent then
            Window:Notify({
                Title = boxTitle,
                Content = "Gear list refreshed!",
                Style = "Success",
                Duration = 2,
            })
        end
    end

    --// LEFT COLUMN (2 clean dropdowns)
    Box:CreateDropdown({
        Name = "Salvage Rarities",
        Column = "Left",
        Multi = true,
        Searchable = true,
        SelectAllOption = "None",
        Options = SALVAGE_RARITY_OPTS,
        Default = { "None" },
        Callback = function(list)
            local _, isNone, set = parseMultiSet(list, "None", "__NO_ALL__")
            selRarNone = isNone
            selRarSet = set
            updateStatus()
        end,
    })

    ddGear = Box:CreateDropdown({
        Name = "Target Gear",
        Column = "Left",
        Multi = true,
        Searchable = true,
        SelectAllOption = "None",
        Options = { "None", ALL_DROP_LABEL },
        Default = { "None" },
        Callback = function(list)
            local isAll, isNone, lblSet = parseMultiSet(list, "None", ALL_DROP_LABEL)
            selGearAll = isAll
            selGearNone = isNone
            selGearTemplates = {}
            for lbl, _ in pairs(lblSet) do
                local tpl = gearLabelToTemplate[lbl]
                if tpl then selGearTemplates[tpl] = true end
            end
            updateStatus()
        end,
    })

    --// RIGHT COLUMN (2 clean dropdowns — exact 2 vs 2 symmetry!)
    Box:CreateDropdown({
        Name = "Salvage Tiers",
        Column = "Right",
        Multi = true,
        Searchable = true,
        SelectAllOption = "None",
        Options = TIER_MULTI_OPTS,
        Default = { "None" },
        Callback = function(list)
            local _, isNone, set = parseMultiSet(list, "None", "__NO_ALL__")
            selTierNone = isNone
            selTierSet = set
            updateStatus()
        end,
    })

    Box:CreateDropdown({
        Name = "Keep Legend Tiers",
        Column = "Right",
        Multi = true,
        Searchable = true,
        SelectAllOption = "None",
        Options = TIER_MULTI_OPTS,
        Default = { "S", "X" },
        Callback = function(list)
            local _, isNone, set = parseMultiSet(list, "None", "__NO_ALL__")
            keepLegendNone = isNone
            keepLegendSet = set
            updateStatus()
        end,
    })

    Box:CreateSlider({
        Name = "Max Roll %",
        Min = 0,
        Max = 100,
        Step = 1,
        Default = 100,
        Suffix = "%",
        FullWidth = true,
        Callback = function(v)
            maxPctLimit = v
            updateStatus()
        end,
    })

    tgRun = Box:CreateToggle({
        Name = boxTitle,
        FullWidth = true,
        Default = false,
        Callback = function(on)
            isRunning = on
            Box:SetHeaderStatus(on and "ON" or "IDLE", on and "Success" or "Default")
            if not on then
                stRun:Set(actionVerb .. " Activity", "Stopped • Total salvaged: " .. formatNum(totalProcessed), "Default")
                return
            end
            if not GearRemote then
                isRunning = false
                tgRun:Set(false, true)
                Box:SetHeaderStatus("IDLE", "Default")
                stRun:Set("Error", "Remotes.Gear not found!", "Danger")
                return
            end
            if selRarNone or selTierNone or selGearNone then
                isRunning = false
                tgRun:Set(false, true)
                Box:SetHeaderStatus("IDLE", "Default")
                Window:Notify({
                    Title = "Safe Mode Active",
                    Content = "Pick Salvage Rarities, Salvage Tiers, and Target Gear first!",
                    Style = "Warning",
                    Duration = 3.5,
                })
                return
            end

            stRun:Set("Auto Salvage: On", "Watching bag & new drops...\nTotal Salvaged: " .. formatNum(totalProcessed), "Success")
            task.spawn(function()
                while isRunning do
                    local matches = getStrictMatchingRows()
                    local batchIds = {}
                    for _, r in ipairs(matches) do
                        table.insert(batchIds, r.rawId)
                        if #batchIds >= 25 then break end
                    end

                    if #batchIds == 0 then
                        stRun:Set("Auto Salvage: On", "Waiting for matching drops...\nTotal Salvaged: " .. formatNum(totalProcessed), "Accent")
                        updateStatus()
                        for _ = 1, 8 do
                            if not isRunning then break end
                            task.wait(0.25)
                        end
                    else
                        local okCall, res = pcall(function() return GearRemote:InvokeServer("salvagemany", batchIds) end)
                        if okCall and type(res) == "table" and res.ok ~= false then
                            totalProcessed = totalProcessed + #batchIds
                            stRun:Set(
                                string.format("Salvaged %d Gear(s)", #batchIds),
                                "Total Salvaged: " .. formatNum(totalProcessed),
                                "Success"
                            )
                        else
                            for _, gId in ipairs(batchIds) do
                                if not isRunning then break end
                                local ok1, r1 = pcall(function() return GearRemote:InvokeServer("salvage", gId) end)
                                if ok1 and type(r1) == "table" and r1.ok ~= false then
                                    totalProcessed = totalProcessed + 1
                                end
                                task.wait(0.15)
                            end
                        end

                        task.wait(0.4)
                        refreshGearList(true)
                    end
                end
            end)
        end,
    })

    task.spawn(function()
        local isAlive = Ctx.isAlive or function() return true end
        local shouldUpdateTab = Ctx.shouldUpdateTab or function() return true end
        task.wait(0.8)
        refreshGearList(true)
        while isAlive() do
            task.wait(3)
            if shouldUpdateTab(GearTab) then
                updateStatus()
            end
        end
    end)
end

--// ============================================================
--// SUB-TAB 2: AUTO REFORGE (Target Tier or Better)
--// ============================================================
local function initAutoReforgeGear()
    local Box = GearTab:CreateBox("Auto Reforge", "Full", {
        SubTab = "Auto Reforge",
        Status = "IDLE",
        SubStatus = "0 ROLLS",
    })

    local stGear = Box:CreateStatus("Selected Gear", "Select a gear to reforge")
    local stRoll = Box:CreateStatus("Reforge Activity", "Idle • Stops on Target Tier or Better")

    local rarityFilter = "All Rarities"
    local selectedGearId = nil
    local selectedGearLabel = "None"
    local targetTier = "A"
    local isReforging = false
    local sessionRolls = 0
    local lastRollInfo = "-"

    local gearByLabel = {}
    local ddGear, tgReforge

    local function findGearRowById(gId)
        if not gId then return nil end
        local all = scanBagGears(true, true)
        for _, r in ipairs(all) do
            if r.id == tostring(gId) then return r end
        end
        return nil
    end

    local function updateStatus()
        local data = getLivePlayerData() or {}
        local ore = tonumber(data.ore) or 0
        local row = findGearRowById(selectedGearId)

        if row then
            stGear:Set(
                row.name .. (row.level > 0 and (" +" .. row.level) or ""),
                string.format("Current: Tier %s (%d%%) • %s\nTarget: Tier %s or Better", row.tier, row.pct, row.rarity, targetTier),
                "Accent"
            )
        else
            stGear:Set("Selected Gear", "Select a gear below to reforge\nTarget: Tier " .. targetTier .. " or Better", "Warning")
        end

        if isReforging then
            stRoll:Set(
                "Reforging... (" .. formatNum(sessionRolls) .. " rolls)",
                string.format("Last: %s\nOre Left: %s", lastRollInfo, formatNum(ore)),
                "Warning"
            )
        else
            stRoll:Set(
                "Reforge Status",
                string.format("Last: %s\nOre: %s | Session Rolls: %s", lastRollInfo, formatNum(ore), formatNum(sessionRolls)),
                "Accent"
            )
        end
        Box:SetSubStatus(formatNum(sessionRolls) .. " ROLLS", sessionRolls > 0 and "Accent" or "Default")
    end

    local function refreshReforgeList(silent)
        local all = scanBagGears(true, true) -- Equipped & locked gear CAN be reforged!
        gearByLabel = {}
        local opts = { "None" }
        local matchedLabel = nil
        for _, r in ipairs(all) do
            if rarityFilter == "All Rarities" or r.rarity == rarityFilter then
                table.insert(opts, r.label)
                gearByLabel[r.label] = r
                if selectedGearId and r.id == tostring(selectedGearId) then
                    matchedLabel = r.label
                end
            end
        end
        if matchedLabel then
            selectedGearLabel = matchedLabel
        elseif #opts > 1 and selectedGearLabel == "None" then
            selectedGearLabel = opts[2]
            selectedGearId = gearByLabel[selectedGearLabel].id
        elseif not gearByLabel[selectedGearLabel] then
            selectedGearLabel = "None"
            selectedGearId = nil
        end
        if ddGear then ddGear:Refresh(opts, selectedGearLabel) end
        updateStatus()
        if not silent then
            Window:Notify({
                Title = "Auto Reforge",
                Content = "Found " .. tostring(#opts - 1) .. " gear(s) in filter.",
                Style = (#opts > 1) and "Success" or "Warning",
                Duration = 2.5,
            })
        end
    end

    Box:CreateDropdown({
        Name = "Filter Rarity",
        Column = "Left",
        Searchable = true,
        Options = RARITY_SINGLE_OPTS,
        Default = "All Rarities",
        Callback = function(v)
            rarityFilter = v or "All Rarities"
            refreshReforgeList(true)
        end,
    })

    ddGear = Box:CreateDropdown({
        Name = "Select Gear",
        Column = "Left",
        Searchable = true,
        Options = { "None" },
        Default = "None",
        Callback = function(v)
            selectedGearLabel = v or "None"
            local r = gearByLabel[selectedGearLabel]
            selectedGearId = r and r.id or nil
            updateStatus()
        end,
    })

    Box:CreateDropdown({
        Name = "Target Tier (Or Better)",
        Column = "Right",
        Searchable = true,
        Options = TIER_ORDER,
        Default = "A",
        Callback = function(v)
            targetTier = v or "A"
            updateStatus()
        end,
    })

    Box:CreateButton({
        Name = "Refresh Gear List",
        Column = "Right",
        Callback = function()
            refreshReforgeList(false)
        end,
    })

    tgReforge = Box:CreateToggle({
        Name = "Auto Reforge",
        FullWidth = true,
        Default = false,
        Callback = function(on)
            isReforging = on
            Box:SetHeaderStatus(on and "ON" or "IDLE", on and "Success" or "Default")
            if not on then
                updateStatus()
                return
            end
            if not GearRemote then
                isReforging = false
                tgReforge:Set(false, true)
                Box:SetHeaderStatus("IDLE", "Default")
                Window:Notify({ Title = "Auto Reforge", Content = "Remotes.Gear not found!", Style = "Danger", Duration = 3 })
                return
            end

            local row = findGearRowById(selectedGearId)
            if not row then
                isReforging = false
                tgReforge:Set(false, true)
                Box:SetHeaderStatus("IDLE", "Default")
                Window:Notify({ Title = "Auto Reforge", Content = "Please select a gear first!", Style = "Warning", Duration = 3 })
                return
            end

            local wantRank = TIER_RANK[targetTier] or 4
            if row.tierRank >= wantRank then
                isReforging = false
                tgReforge:Set(false, true)
                Box:SetHeaderStatus("DONE", "Success")
                Window:Notify({
                    Title = "Target Already Met!",
                    Content = string.format("%s is already Tier %s (%d%%)!", row.name, row.tier, row.pct),
                    Style = "Success",
                    Duration = 3.5,
                })
                return
            end

            sessionRolls = 0
            lastRollInfo = "Starting..."
            updateStatus()

            task.spawn(function()
                local targetRawId = row.rawId
                local targetTemplate = row.template

                -- Clear any leftover pending reforge first
                local liveInit = getLivePlayerData()
                if type(liveInit) == "table" and liveInit.smithPending then
                    pcall(function() GearRemote:InvokeServer("keep") end)
                    task.wait(0.2)
                end

                while isReforging do
                    local okR, resR = pcall(function()
                        return GearRemote:InvokeServer("autoreforge", { targetRawId, targetTier })
                    end)
                    if not isReforging then break end

                    if not okR or type(resR) ~= "table" or resR.ok == false then
                        local errMsg = (okR and type(resR) == "table" and resR.msg) and tostring(resR.msg) or "Reforge failed"
                        local low = string.lower(errMsg)
                        if low:find("pending") then
                            pcall(function() GearRemote:InvokeServer("keep") end)
                            task.wait(0.2)
                        elseif low:find("fast") or low:find("wait") or low:find("busy") or low:find("at a time") then
                            task.wait(0.25)
                        else
                            lastRollInfo = "Stopped: " .. errMsg
                            isReforging = false
                            tgReforge:Set(false, true)
                            Box:SetHeaderStatus("IDLE", "Default")
                            Window:Notify({ Title = "Auto Reforge Stopped", Content = errMsg, Style = "Warning", Duration = 3.5 })
                            updateStatus()
                            break
                        end
                    else
                        sessionRolls = sessionRolls + 1
                        local extra = type(resR.extra) == "table" and resR.extra or {}
                        local rTier = string.upper(tostring(extra.grade or "D"))
                        local rPct = 0
                        if type(extra.s) == "table" and type(EquipMod.Quality) == "function" then
                            local okQ, qVal = pcall(EquipMod.Quality, { t = targetTemplate, s = extra.s })
                            if okQ and type(qVal) == "number" then
                                rPct = (qVal <= 1.01 and qVal >= 0) and math.floor(qVal * 100 + 0.5) or math.floor(qVal + 0.5)
                            end
                        end
                        local rRank = TIER_RANK[rTier] or 1
                        lastRollInfo = string.format("Tier %s (%d%%)%s", rTier, rPct, extra.better and " [Kept]" or "")

                        if rRank >= wantRank or extra.hit == true or extra.reached == true then
                            isReforging = false
                            tgReforge:Set(false, true)
                            Box:SetHeaderStatus("HIT!", "Success")
                            Window:Notify({
                                Title = "Reforge Target Hit!",
                                Content = string.format("Got Tier %s (%d%%) in %d roll(s)!", rTier, rPct, sessionRolls),
                                Style = "Success",
                                Duration = 5,
                            })
                            task.wait(0.35)
                            refreshReforgeList(true)
                            break
                        end
                        updateStatus()
                        task.wait(0.15)
                    end
                end
            end)
        end,
    })

    task.spawn(function()
        local isAlive = Ctx.isAlive or function() return true end
        local shouldUpdateTab = Ctx.shouldUpdateTab or function() return true end
        task.wait(0.8)
        refreshReforgeList(true)
        while isAlive() do
            task.wait(3)
            if shouldUpdateTab(GearTab) then
                updateStatus()
            end
        end
    end)
end

--// ============================================================
--// SUB-TAB 4: AUTO UPGRADE (+0->+5) & LIMIT BREAK (+5->+10)
--// ============================================================
local function initAutoUpgradeLimitBreak()
    local Box = GearTab:CreateBox("Auto Upgrade & Limit Break", "Full", {
        SubTab = "Upgrade & LB",
        Status = "IDLE",
        SubStatus = "+0/10",
    })

    local stTarget = Box:CreateStatus("Target Gear", "Select a gear to Upgrade / Limit Break")
    local stRun    = Box:CreateStatus("Upgrade & LB Status", "Idle • Uses only +0 copies in Material Tiers")

    local rarityFilter = "All Rarities"
    local selectedGearId = nil
    local selectedGearLabel = "None"
    local sacAll, sacNone, sacTierSet = false, false, { D = true, C = true, B = true, A = true }
    local doUpgrade = true
    local doLimitBreak = true
    local isRunning = false
    local sessionUpgrades = 0
    local sessionLBs = 0

    local gearByLabel = {}
    local ddGear, tgMaster

    local function findGearRowById(gId)
        if not gId then return nil end
        local all = scanBagGears(true, true)
        for _, r in ipairs(all) do
            if r.id == tostring(gId) then return r end
        end
        return nil
    end

    local function findSafeSacrificeCopies(targetRow)
        if not targetRow then return {} end
        local copies = {}
        -- Only unequipped, unlocked, UN-UPGRADED (+0 only!) copies of the EXACT SAME gear template, inside allowed Sacrifice Tiers!
        local bag = scanBagGears(false, false)
        for _, r in ipairs(bag) do
            if r.id ~= targetRow.id
                and r.level == 0
                and r.template == targetRow.template
                and r.rarityNum == targetRow.rarityNum then
                local tierAllowed = sacAll or ((not sacNone) and sacTierSet[r.tier] == true)
                if tierAllowed then
                    table.insert(copies, r)
                end
            end
        end
        -- Sacrifice lowest tier & lowest % first!
        table.sort(copies, function(a, b)
            if a.tierRank ~= b.tierRank then return a.tierRank < b.tierRank end
            if a.pct ~= b.pct then return a.pct < b.pct end
            return a.level < b.level
        end)
        return copies
    end

    local function updateStatus()
        local row = findGearRowById(selectedGearId)
        if row then
            local copies = findSafeSacrificeCopies(row)
            stTarget:Set(
                string.format("%s (+%d/10)", row.name, row.level),
                string.format("Tier %s (%d%%) • %s\nAvailable LB Copies (+0): %d", row.tier, row.pct, row.rarity, #copies),
                row.level >= 10 and "Success" or "Accent"
            )
            Box:SetSubStatus("+" .. tostring(row.level) .. "/10", row.level >= 10 and "Success" or "Accent")
        else
            stTarget:Set("Target Gear", "Select a gear below\nUpgrade (+0..+5) & Limit Break (+5..+10)", "Warning")
            Box:SetSubStatus("+0/10", "Default")
        end
    end

    local function refreshList(silent)
        local all = scanBagGears(true, true)
        gearByLabel = {}
        local opts = { "None" }
        local matchedLabel = nil
        for _, r in ipairs(all) do
            if rarityFilter == "All Rarities" or r.rarity == rarityFilter then
                table.insert(opts, r.label)
                gearByLabel[r.label] = r
                if selectedGearId and r.id == tostring(selectedGearId) then
                    matchedLabel = r.label
                end
            end
        end
        if matchedLabel then
            selectedGearLabel = matchedLabel
        elseif #opts > 1 and selectedGearLabel == "None" then
            selectedGearLabel = opts[2]
            selectedGearId = gearByLabel[selectedGearLabel].id
        elseif not gearByLabel[selectedGearLabel] then
            selectedGearLabel = "None"
            selectedGearId = nil
        end
        if ddGear then ddGear:Refresh(opts, selectedGearLabel) end
        updateStatus()
        if not silent then
            Window:Notify({
                Title = "Upgrade & LB",
                Content = "Found " .. tostring(#opts - 1) .. " gear(s) in filter.",
                Style = (#opts > 1) and "Success" or "Warning",
                Duration = 2.5,
            })
        end
    end

    Box:CreateDropdown({
        Name = "Filter Rarity",
        Column = "Left",
        Searchable = true,
        Options = RARITY_SINGLE_OPTS,
        Default = "All Rarities",
        Callback = function(v)
            rarityFilter = v or "All Rarities"
            refreshList(true)
        end,
    })

    ddGear = Box:CreateDropdown({
        Name = "Select Target Gear",
        Column = "Left",
        Searchable = true,
        Options = { "None" },
        Default = "None",
        Callback = function(v)
            selectedGearLabel = v or "None"
            local r = gearByLabel[selectedGearLabel]
            selectedGearId = r and r.id or nil
            updateStatus()
        end,
    })

    Box:CreateToggle({
        Name = "Enable Upgrade (+0 to +5)",
        Column = "Left",
        Default = true,
        Callback = function(v) doUpgrade = v end,
    })

    Box:CreateDropdown({
        Name = "Material Tiers (LB)",
        Column = "Right",
        Multi = true,
        Searchable = true,
        SelectAllOption = "None",
        Options = TIER_MULTI_OPTS,
        Default = { "D", "C", "B", "A" },
        Callback = function(list)
            sacAll, sacNone, sacTierSet = parseMultiSet(list, "None", "All Tiers")
            updateStatus()
        end,
    })

    Box:CreateButton({
        Name = "Refresh Gear List",
        Column = "Right",
        Callback = function()
            refreshList(false)
        end,
    })

    Box:CreateToggle({
        Name = "Enable Limit Break (+5 to +10)",
        Column = "Right",
        Default = true,
        Callback = function(v) doLimitBreak = v end,
    })

    tgMaster = Box:CreateToggle({
        Name = "Auto Upgrade & Limit Break",
        FullWidth = true,
        Default = false,
        Callback = function(on)
            isRunning = on
            Box:SetHeaderStatus(on and "ON" or "IDLE", on and "Success" or "Default")
            if not on then
                stRun:Set("Upgrade & LB Activity", string.format("Stopped • Upgrades: %d | Limit Breaks: %d", sessionUpgrades, sessionLBs), "Default")
                return
            end
            if not GearRemote then
                isRunning = false
                tgMaster:Set(false, true)
                Box:SetHeaderStatus("IDLE", "Default")
                stRun:Set("Error", "Remotes.Gear not found!", "Danger")
                return
            end
            if not findGearRowById(selectedGearId) then
                isRunning = false
                tgMaster:Set(false, true)
                Box:SetHeaderStatus("IDLE", "Default")
                Window:Notify({ Title = "Upgrade & LB", Content = "Please select a target gear first!", Style = "Warning", Duration = 3 })
                return
            end

            task.spawn(function()
                while isRunning do
                    local row = findGearRowById(selectedGearId)
                    if not row then
                        isRunning = false
                        tgMaster:Set(false, true)
                        Box:SetHeaderStatus("IDLE", "Default")
                        stRun:Set("Stopped", "Target gear not found in bag.", "Warning")
                        break
                    end

                    if row.level >= 10 then
                        isRunning = false
                        tgMaster:Set(false, true)
                        Box:SetHeaderStatus("MAX +10", "Success")
                        stRun:Set("Max Level Reached!", row.name .. " is now +10 MAX!", "Success")
                        Window:Notify({ Title = "Gear Maxed!", Content = row.name .. " reached +10!", Style = "Success", Duration = 4 })
                        break
                    end

                    -- Phase 1: Upgrade (+0 -> +5)
                    if row.level < 5 then
                        if not doUpgrade then
                            stRun:Set("Upgrade Disabled", "Enable Upgrade (+0 to +5) first!", "Warning")
                            task.wait(1.5)
                        else
                            local okU, resU = pcall(function()
                                return GearRemote:InvokeServer("upgrade", row.rawId)
                            end)
                            if okU and type(resU) == "table" and resU.ok ~= false then
                                sessionUpgrades = sessionUpgrades + 1
                                stRun:Set("Upgrading " .. row.name, string.format("Upgraded! Session: +%d | LB: %d", sessionUpgrades, sessionLBs), "Success")
                                updateStatus()
                                task.wait(0.45)
                            else
                                local msg = (okU and type(resU) == "table" and resU.msg) and tostring(resU.msg) or "Cannot upgrade"
                                local low = string.lower(msg)
                                if low:find("one level") or low:find("at a time") or low:find("fast") or low:find("wait") or low:find("busy") or low:find("cooldown") then
                                    stRun:Set("Upgrading " .. row.name, "Waiting server cooldown...", "Warning")
                                    task.wait(0.5)
                                else
                                    stRun:Set("Upgrade Paused", msg, "Warning")
                                    isRunning = false
                                    tgMaster:Set(false, true)
                                    Box:SetHeaderStatus("IDLE", "Default")
                                    Window:Notify({ Title = "Auto Upgrade", Content = msg, Style = "Warning", Duration = 3.5 })
                                    break
                                end
                            end
                        end
                    -- Phase 2: Limit Break (+5 -> +10) using ONLY safe sacrifice tiers!
                    else
                        if not doLimitBreak then
                            isRunning = false
                            tgMaster:Set(false, true)
                            Box:SetHeaderStatus("DONE +5", "Success")
                            stRun:Set("Upgrade Complete (+5)", "Enable Limit Break to continue to +10.", "Success")
                            break
                        end

                        local copies = findSafeSacrificeCopies(row)
                        if #copies == 0 then
                            stRun:Set("Waiting for Copies", "No +0 copies in Material Tiers yet...", "Warning")
                            updateStatus()
                            for _ = 1, 10 do
                                if not isRunning then break end
                                task.wait(0.3)
                            end
                        else
                            -- Try with 1 copy first; if server asks for N copies (e.g. "need 2"), automatically pass N copies!
                            local needCount = 1
                            local sacrificeIds = { copies[1].rawId }
                            local okL, resL = pcall(function()
                                return GearRemote:InvokeServer("limit", row.rawId, sacrificeIds)
                            end)

                            if okL and type(resL) == "table" and resL.ok == false and resL.msg then
                                local reqN = tonumber(string.match(tostring(resL.msg), "(%d+)"))
                                if reqN and reqN > 1 and reqN <= #copies then
                                    needCount = reqN
                                    sacrificeIds = {}
                                    for i = 1, needCount do
                                        table.insert(sacrificeIds, copies[i].rawId)
                                    end
                                    okL, resL = pcall(function()
                                        return GearRemote:InvokeServer("limit", row.rawId, sacrificeIds)
                                    end)
                                end
                            end

                            if okL and type(resL) == "table" and resL.ok ~= false then
                                sessionLBs = sessionLBs + 1
                                stRun:Set(
                                    "Limit Break Success!",
                                    string.format("%s LB #%d (Used %d copy)", row.name, sessionLBs, #sacrificeIds),
                                    "Success"
                                )
                                task.wait(0.4)
                                refreshList(true)
                            else
                                local msg = (okL and type(resL) == "table" and resL.msg) and tostring(resL.msg) or "Need more copies / mats"
                                stRun:Set("Limit Break Waiting", msg, "Warning")
                                task.wait(2.0)
                            end
                        end
                    end
                end
            end)
        end,
    })

    task.spawn(function()
        local isAlive = Ctx.isAlive or function() return true end
        local shouldUpdateTab = Ctx.shouldUpdateTab or function() return true end
        task.wait(0.8)
        refreshList(true)
        while isAlive() do
            task.wait(3)
            if shouldUpdateTab(GearTab) then
                updateStatus()
            end
        end
    end)
end

--// Initialize all 3 Gear Sub-Tabs
initBulkGearAction("Auto Salvage", "Auto Salvage Gear", "Salvage", false)
initAutoReforgeGear()
initAutoUpgradeLimitBreak()
