--// ============================================================
--// ANIME PIXEL LEGEND — Heroes Tab (games/apl/heroes.lua)
--// Auto Level Up | Auto Upgrade Duplicates | Auto Awakening | Auto Crests
--// ============================================================

local Ctx = ...
local Window            = Ctx.Window
local HeroesTab         = Ctx.Tabs.Heroes
local Defs              = Ctx.Modules.Defs
local BalanceMod        = Ctx.Modules.Balance
local CrestsMod         = Ctx.Modules.Crests
local LevelRemote       = Ctx.Remotes.Level
local EvolveRemote      = Ctx.Remotes.Evolve
local CrestRemote       = Ctx.Remotes.Crest
local SettingRemote     = Ctx.Remotes.Setting
local getLivePlayerData = Ctx.getLivePlayerData
local formatNum         = Ctx.formatNum
local getCharName       = Ctx.getCharName
local getCharRarityName = Ctx.getCharRarityName

--// ============================================================
--// 5. HEROES TAB (Auto Level Up | Upgrade Duplicates | Awakening)
--// ============================================================
local function getHeroLevel(data, key)
    if type(data) == "table" and type(data.lv) == "table" and tonumber(data.lv[key]) then
        return tonumber(data.lv[key])
    end
    return 1
end

local function isHeroAwakened(data, key)
    return type(data) == "table" and type(data.evo) == "table" and data.evo[key] == true
end

local function getHeroAwakenReqLv(key)
    if type(Defs.AwakenReq) == "function" then
        local ok, req = pcall(Defs.AwakenReq, key)
        if ok and type(req) == "number" and req > 0 then return req end
    end
    return 60
end

local function getHeroLevelCap(data, key)
    if isHeroAwakened(data, key) then
        return tonumber(BalanceMod.AwakenedMaxLevel) or 100
    end
    return getHeroAwakenReqLv(key)
end

local function canHeroAwakenNow(data, key)
    if isHeroAwakened(data, key) then return false, "Already Awakened" end
    if type(Defs.CanAwaken) == "function" then
        local ok, res, reason = pcall(Defs.CanAwaken, data, key)
        if ok then
            return (res == true), (reason and tostring(reason) or (res and "Ready" or "Requirements not met"))
        end
    end
    local lv = getHeroLevel(data, key)
    local req = getHeroAwakenReqLv(key)
    return (lv >= req), (lv >= req and "Ready" or ("Needs Lv." .. req))
end

local function getScrollDefs()
    local list = {}
    if type(BalanceMod.Scrolls) == "table" and #BalanceMod.Scrolls > 0 then
        for _, sc in ipairs(BalanceMod.Scrolls) do
            if type(sc) == "table" and sc.id then
                table.insert(list, {
                    id = tostring(sc.id),
                    name = tostring(sc.name or sc.id),
                    xp = tonumber(sc.xp) or 0,
                })
            end
        end
    end
    if #list == 0 then
        list = {
            { id = "s", name = "Small Scroll",  xp = 100 },
            { id = "m", name = "Medium Scroll", xp = 500 },
            { id = "l", name = "Large Scroll",  xp = 2500 },
        }
    end
    return list
end

local scrollDefs = getScrollDefs()
local HERO_RARITY_OPTS = { "All Rarities", "Rare", "Epic", "Legendary", "Mythic", "Secret" }

local function matchesHeroRarity(heroKey, filterVal)
    if not filterVal or filterVal == "All Rarities" then return true end
    return getCharRarityName(heroKey) == filterVal
end

local function parseMultiHeroSelection(selectedList, allLabel, labelToKeyMap)
    if type(selectedList) ~= "table" or #selectedList == 0 then
        return true, {}
    end
    local keysMap = {}
    local count = 0
    for _, lbl in ipairs(selectedList) do
        if lbl == allLabel then
            return true, {}
        end
        local k = labelToKeyMap[lbl]
        if k and k ~= "__ALL__" then
            keysMap[k] = true
            count = count + 1
        end
    end
    if count == 0 then return true, {} end
    return false, keysMap
end

--// ------------------------------------------------------------
--// HEROES 1: AUTO LEVEL UP
--// ------------------------------------------------------------
local LvBox = HeroesTab:CreateBox("Auto Level Up", "Full", {
    SubTab = "Level Up",
    Status = "IDLE",
    SubStatus = "XP",
})

local LV_ALL_LABEL = "Select All"
local LV_AMOUNT_MAP = {
    ["Max Level (Until Cap)"] = -1,
    ["x1 Scroll"]    = 1,
    ["x5 Scrolls"]   = 5,
    ["x10 Scrolls"]  = 10,
    ["x25 Scrolls"]  = 25,
    ["x50 Scrolls"]  = 50,
    ["x100 Scrolls"] = 100,
}

local lvHeroLabelToKey  = {}
local lvScrollLabelToId = {}
local lvRarityFilter    = "All Rarities"
local lvSelectedAll     = true
local lvSelectedKeys    = {}
local lvSelectedScroll  = "__ALL__"
local lvSelectedAmount  = "Max Level (Until Cap)"
local autoLvEnabled     = false
local lvUsedTotal       = 0

local lvHeroDropRef, lvScrollDropRef
local updateHeroesStatus

local function buildLvHeroOptions()
    local data = getLivePlayerData() or {}
    local owned = type(data.owned) == "table" and data.owned or {}
    local rows = {}
    for k, _ in pairs(owned) do
        if matchesHeroRarity(k, lvRarityFilter) then
            local lv = getHeroLevel(data, k)
            local cap = getHeroLevelCap(data, k)
            table.insert(rows, { key = k, name = getCharName(k), lv = lv, cap = cap })
        end
    end
    table.sort(rows, function(a, b)
        if a.lv ~= b.lv then return a.lv > b.lv end
        return a.name < b.name
    end)

    local opts = { LV_ALL_LABEL }
    lvHeroLabelToKey = { [LV_ALL_LABEL] = "__ALL__" }
    for _, r in ipairs(rows) do
        local lbl = string.format("%s (Lv.%d/%d)", r.name, r.lv, r.cap)
        table.insert(opts, lbl)
        lvHeroLabelToKey[lbl] = r.key
    end
    return opts
end

local function buildLvScrollOptions()
    local data = getLivePlayerData() or {}
    local scMap = type(data.scrolls) == "table" and data.scrolls or {}
    local opts = { "All Scrolls (Auto)" }
    lvScrollLabelToId = { ["All Scrolls (Auto)"] = "__ALL__" }
    for _, sc in ipairs(scrollDefs) do
        local cnt = tonumber(scMap[sc.id]) or 0
        local lbl = string.format("%s (%s)", sc.name, formatNum(cnt))
        table.insert(opts, lbl)
        lvScrollLabelToId[lbl] = sc.id
    end
    return opts
end

local function refreshLvDropdowns(resetSelection)
    local hOpts = buildLvHeroOptions()
    local defMulti = { LV_ALL_LABEL }
    if resetSelection or lvSelectedAll then
        lvSelectedAll = true
        lvSelectedKeys = {}
    else
        local kept = {}
        for _, lbl in ipairs(hOpts) do
            local k = lvHeroLabelToKey[lbl]
            if k and lvSelectedKeys[k] then table.insert(kept, lbl) end
        end
        if #kept > 0 then
            defMulti = kept
        else
            lvSelectedAll = true
            lvSelectedKeys = {}
        end
    end
    if lvHeroDropRef then lvHeroDropRef:Refresh(hOpts, defMulti) end

    local sOpts = buildLvScrollOptions()
    local chosenS = "All Scrolls (Auto)"
    if lvSelectedScroll ~= "__ALL__" then
        for _, lbl in ipairs(sOpts) do
            if lvScrollLabelToId[lbl] == lvSelectedScroll then chosenS = lbl break end
        end
    end
    if lvScrollDropRef then lvScrollDropRef:Refresh(sOpts, chosenS) end
end

local initLvHeroOpts = buildLvHeroOptions()
local initLvScrollOpts = buildLvScrollOptions()

LvBox:CreateDropdown({
    Name = "Filter Rarity",
    Options = HERO_RARITY_OPTS,
    Default = "All Rarities",
    Callback = function(opt)
        lvRarityFilter = opt or "All Rarities"
        refreshLvDropdowns(true)
        if updateHeroesStatus then updateHeroesStatus() end
    end,
})

lvHeroDropRef = LvBox:CreateDropdown({
    Name = "Select Heroes",
    Options = initLvHeroOpts,
    Multi = true,
    SelectAllOption = LV_ALL_LABEL,
    Default = { LV_ALL_LABEL },
    Callback = function(selectedList)
        lvSelectedAll, lvSelectedKeys = parseMultiHeroSelection(selectedList, LV_ALL_LABEL, lvHeroLabelToKey)
        if updateHeroesStatus then updateHeroesStatus() end
    end,
})

lvScrollDropRef = LvBox:CreateDropdown({
    Name = "XP Scroll",
    Options = initLvScrollOpts,
    Default = "All Scrolls (Auto)",
    Callback = function(opt)
        lvSelectedScroll = lvScrollLabelToId[opt] or "__ALL__"
        if updateHeroesStatus then updateHeroesStatus() end
    end,
})

LvBox:CreateDropdown({
    Name = "Scroll Amount",
    Options = {
        "Max Level (Until Cap)",
        "x1 Scroll",
        "x5 Scrolls",
        "x10 Scrolls",
        "x25 Scrolls",
        "x50 Scrolls",
        "x100 Scrolls",
    },
    Default = "Max Level (Until Cap)",
    Callback = function(opt)
        lvSelectedAmount = opt
        if updateHeroesStatus then updateHeroesStatus() end
    end,
})

LvBox:CreateButton({
    Name = "Refresh Heroes & Scrolls",
    Style = "Default",
    FullWidth = true,
    Callback = function()
        refreshLvDropdowns(false)
        if updateHeroesStatus then pcall(updateHeroesStatus) end
        Window:Notify({ Title = "Auto Level Up", Content = "Heroes & XP Scrolls refreshed!", Style = "Success", Duration = 2 })
    end,
})

local lvScrollsCard = LvBox:CreateStatus("XP Scrolls Inventory", "Scanning scrolls...", "Left")
local lvTargetCard  = LvBox:CreateStatus("Target Heroes", "Select All (All Rarities)", "Right")
local lvRunCard     = LvBox:CreateStatus("Level Up Activity", "Idle", "Full")

local lvToggleRef
lvToggleRef = LvBox:CreateToggle({
    Name = "Auto Level Up",
    Default = false,
    FullWidth = true,
    Callback = function(on)
        autoLvEnabled = on
        LvBox:SetHeaderStatus(on and "ON" or "IDLE", on and "Success" or "Default")
        if not on then
            lvRunCard:Set("Level Up Activity", "Stopped • Scrolls used: " .. formatNum(lvUsedTotal), "Default")
            return
        end
        if not LevelRemote then
            autoLvEnabled = false
            lvToggleRef:Set(false, true)
            LvBox:SetHeaderStatus("IDLE", "Default")
            lvRunCard:Set("Error", "Remotes.Level not found!", "Danger")
            return
        end

        lvUsedTotal = 0
        lvRunCard:Set("Leveling Up...", "Feeding XP scrolls...", "Success")

        task.spawn(function()
            local amtMode = LV_AMOUNT_MAP[lvSelectedAmount] or -1
            local fixedApplied = {}

            while autoLvEnabled do
                local data = getLivePlayerData() or {}
                local owned = type(data.owned) == "table" and data.owned or {}
                local scMap = type(data.scrolls) == "table" and data.scrolls or {}

                local targets = {}
                for k, _ in pairs(owned) do
                    local matchSel = lvSelectedAll and matchesHeroRarity(k, lvRarityFilter) or (lvSelectedKeys[k] == true)
                    if matchSel and (amtMode == -1 or not fixedApplied[k]) then
                        local lv = getHeroLevel(data, k)
                        local cap = getHeroLevelCap(data, k)
                        if lv < cap then table.insert(targets, k) end
                    end
                end

                if #targets == 0 then
                    autoLvEnabled = false
                    lvToggleRef:Set(false, true)
                    LvBox:SetHeaderStatus("DONE", "Success")
                    lvRunCard:Set("Level Up Complete!", "Selected hero(es) finished.\nScrolls used: " .. formatNum(lvUsedTotal), "Success")
                    Window:Notify({ Title = "Auto Level Up", Content = "Selected hero(es) finished leveling!", Style = "Success", Duration = 3 })
                    refreshLvDropdowns(false)
                    break
                end

                local scrollOrder = {}
                if lvSelectedScroll == "__ALL__" then
                    for i = #scrollDefs, 1, -1 do
                        local sid = scrollDefs[i].id
                        if (tonumber(scMap[sid]) or 0) > 0 then
                            table.insert(scrollOrder, sid)
                        end
                    end
                else
                    if (tonumber(scMap[lvSelectedScroll]) or 0) > 0 then
                        table.insert(scrollOrder, lvSelectedScroll)
                    end
                end

                if #scrollOrder == 0 then
                    autoLvEnabled = false
                    lvToggleRef:Set(false, true)
                    LvBox:SetHeaderStatus("IDLE", "Warning")
                    lvRunCard:Set("Out of Scrolls", "No matching XP Scrolls left!\nScrolls used: " .. formatNum(lvUsedTotal), "Warning")
                    Window:Notify({ Title = "Auto Level Up", Content = "Out of selected XP Scrolls!", Style = "Warning", Duration = 3 })
                    refreshLvDropdowns(false)
                    break
                end

                local heroKey = targets[1]
                local sid = scrollOrder[1]
                local have = tonumber(scMap[sid]) or 0
                local batch = (amtMode == -1) and math.min(have, 25) or math.min(have, amtMode)
                if batch < 1 then batch = 1 end

                local ok, res = pcall(function()
                    return LevelRemote:InvokeServer("scroll", heroKey, sid, batch)
                end)

                if ok and type(res) == "table" and res.ok ~= false then
                    local used = tonumber(res.used) or batch
                    lvUsedTotal = lvUsedTotal + used
                    if amtMode ~= -1 then fixedApplied[heroKey] = true end
                    lvRunCard:Set(
                        "Leveling " .. getCharName(heroKey),
                        string.format("Used %s scroll(s) • Total: %s", formatNum(used), formatNum(lvUsedTotal)),
                        "Success"
                    )
                else
                    task.wait(0.6)
                end

                if updateHeroesStatus then pcall(updateHeroesStatus) end
                task.wait(0.25)
            end
        end)
    end,
})

--// ------------------------------------------------------------
--// HEROES 2: AUTO UPGRADE DUPLICATE HEROES
--// ------------------------------------------------------------
local DupeBox = HeroesTab:CreateBox("Auto Upgrade Duplicates", "Full", {
    SubTab = "Duplicates",
    Status = "IDLE",
    SubStatus = "0 DUPES",
})

local DUPE_ALL_LABEL  = "Select All"
local DUPE_NONE_LABEL = "No Duplicate Heroes"
local dupeLabelToKey  = {}
local dupeRarityFilter = "All Rarities"
local dupeSelectedAll  = true
local dupeSelectedKeys = {}
local autoDupeEnabled  = false
local dupeAppliedTotal = 0
local dupeDropRef

local function getHeroesWithDupes(data, applyFilter)
    local dupes = type(data) == "table" and type(data.dupes) == "table" and data.dupes or {}
    local owned = type(data) == "table" and type(data.owned) == "table" and data.owned or {}
    local list = {}
    for k, cnt in pairs(dupes) do
        local n = tonumber(cnt) or 0
        if n > 0 and ((not applyFilter) or matchesHeroRarity(k, dupeRarityFilter)) then
            table.insert(list, {
                key = k,
                name = getCharName(k),
                count = n,
                stars = tonumber(owned[k]) or 0,
            })
        end
    end
    table.sort(list, function(a, b)
        if a.count ~= b.count then return a.count > b.count end
        return a.name < b.name
    end)
    return list
end

local function buildDupeOptions()
    local data = getLivePlayerData() or {}
    local list = getHeroesWithDupes(data, true)
    dupeLabelToKey = {}
    if #list == 0 then
        return { DUPE_NONE_LABEL }, list
    end
    local opts = { DUPE_ALL_LABEL }
    dupeLabelToKey[DUPE_ALL_LABEL] = "__ALL__"
    for _, item in ipairs(list) do
        local lbl = string.format("%s (x%d • +%d★)", item.name, item.count, item.stars)
        table.insert(opts, lbl)
        dupeLabelToKey[lbl] = item.key
    end
    return opts, list
end

local function refreshDupeDropdown(resetSelection)
    local opts = buildDupeOptions()
    local defMulti = { opts[1] }
    if resetSelection or dupeSelectedAll or opts[1] == DUPE_NONE_LABEL then
        dupeSelectedAll = true
        dupeSelectedKeys = {}
    else
        local kept = {}
        for _, lbl in ipairs(opts) do
            local k = dupeLabelToKey[lbl]
            if k and dupeSelectedKeys[k] then table.insert(kept, lbl) end
        end
        if #kept > 0 then
            defMulti = kept
        else
            dupeSelectedAll = true
            dupeSelectedKeys = {}
        end
    end
    if dupeDropRef then dupeDropRef:Refresh(opts, defMulti) end
end

local initDupeOpts = buildDupeOptions()

DupeBox:CreateDropdown({
    Name = "Filter Rarity",
    Options = HERO_RARITY_OPTS,
    Default = "All Rarities",
    Callback = function(opt)
        dupeRarityFilter = opt or "All Rarities"
        refreshDupeDropdown(true)
        if updateHeroesStatus then updateHeroesStatus() end
    end,
})

dupeDropRef = DupeBox:CreateDropdown({
    Name = "Select Heroes",
    Options = initDupeOpts,
    Multi = true,
    SelectAllOption = DUPE_ALL_LABEL,
    Default = { initDupeOpts[1] },
    Callback = function(selectedList)
        dupeSelectedAll, dupeSelectedKeys = parseMultiHeroSelection(selectedList, DUPE_ALL_LABEL, dupeLabelToKey)
        if updateHeroesStatus then updateHeroesStatus() end
    end,
})

DupeBox:CreateButton({
    Name = "Refresh Duplicates",
    Style = "Default",
    FullWidth = true,
    Callback = function()
        refreshDupeDropdown(false)
        if updateHeroesStatus then pcall(updateHeroesStatus) end
        Window:Notify({ Title = "Duplicates", Content = "Duplicate hero list refreshed!", Style = "Success", Duration = 2 })
    end,
})

local dupeListCard = DupeBox:CreateStatus("Duplicate Heroes Ready", "Scanning duplicates...")
local dupeRunCard  = DupeBox:CreateStatus("Upgrade Activity", "Idle")

local dupeToggleRef
dupeToggleRef = DupeBox:CreateToggle({
    Name = "Auto Upgrade Duplicates",
    Default = false,
    FullWidth = true,
    Callback = function(on)
        autoDupeEnabled = on
        DupeBox:SetHeaderStatus(on and "ON" or "IDLE", on and "Success" or "Default")
        if not on then
            dupeRunCard:Set("Upgrade Activity", "Stopped • Applied: " .. formatNum(dupeAppliedTotal), "Default")
            return
        end
        if not LevelRemote then
            autoDupeEnabled = false
            dupeToggleRef:Set(false, true)
            DupeBox:SetHeaderStatus("IDLE", "Default")
            dupeRunCard:Set("Error", "Remotes.Level not found!", "Danger")
            return
        end

        dupeAppliedTotal = 0
        dupeRunCard:Set("Upgrading Duplicates...", "Applying duplicate grades...", "Success")

        task.spawn(function()
            while autoDupeEnabled do
                local data = getLivePlayerData() or {}
                local list = getHeroesWithDupes(data, true)
                local targetList = {}

                for _, item in ipairs(list) do
                    if dupeSelectedAll or dupeSelectedKeys[item.key] then
                        table.insert(targetList, item.key)
                    end
                end

                if #targetList == 0 then
                    dupeRunCard:Set("All Dupes Applied", "Waiting for new duplicates...\nTotal applied: " .. formatNum(dupeAppliedTotal), "Success")
                    refreshDupeDropdown(false)
                    task.wait(2.5)
                else
                    for _, hKey in ipairs(targetList) do
                        if not autoDupeEnabled then break end
                        local ok, res = pcall(function()
                            return LevelRemote:InvokeServer("dupe", hKey)
                        end)
                        if ok and type(res) == "table" and res.ok ~= false then
                            dupeAppliedTotal = dupeAppliedTotal + 1
                            dupeRunCard:Set(
                                "Upgraded " .. getCharName(hKey),
                                "Total duplicates applied: " .. formatNum(dupeAppliedTotal),
                                "Success"
                            )
                        end
                        task.wait(0.25)
                    end
                    refreshDupeDropdown(false)
                    if updateHeroesStatus then pcall(updateHeroesStatus) end
                    task.wait(0.6)
                end
            end
        end)
    end,
})

--// ------------------------------------------------------------
--// HEROES 3: AUTO AWAKENING (Lv 60+ Ready Heroes)
--// ------------------------------------------------------------
local AwkBox = HeroesTab:CreateBox("Auto Awakening", "Full", {
    SubTab = "Awakening",
    Status = "IDLE",
    SubStatus = "0 READY",
})

local AWK_ALL_LABEL   = "Select All Ready"
local AWK_NONE_LABEL  = "No Heroes Ready (Lv 60+)"
local awkLabelToKey   = {}
local awkRarityFilter = "All Rarities"
local awkSelectedAll  = true
local awkSelectedKeys = {}
local autoAwkEnabled  = false
local awkDoneTotal    = 0
local awkDropRef

local function getAwakeningReadyHeroes(data, applyFilter)
    local owned = type(data) == "table" and type(data.owned) == "table" and data.owned or {}
    local list = {}
    for k, _ in pairs(owned) do
        if (not isHeroAwakened(data, k)) and ((not applyFilter) or matchesHeroRarity(k, awkRarityFilter)) then
            local lv = getHeroLevel(data, k)
            local reqLv = getHeroAwakenReqLv(k)
            if lv >= reqLv then
                local canNow, reason = canHeroAwakenNow(data, k)
                table.insert(list, {
                    key = k,
                    name = getCharName(k),
                    lv = lv,
                    reqLv = reqLv,
                    canNow = canNow,
                    reason = reason,
                })
            end
        end
    end
    table.sort(list, function(a, b)
        if a.canNow ~= b.canNow then return a.canNow end
        return a.name < b.name
    end)
    return list
end

local function buildAwkOptions()
    local data = getLivePlayerData() or {}
    local list = getAwakeningReadyHeroes(data, true)
    awkLabelToKey = {}
    if #list == 0 then
        return { AWK_NONE_LABEL }, list
    end
    local opts = { AWK_ALL_LABEL }
    awkLabelToKey[AWK_ALL_LABEL] = "__ALL__"
    for _, item in ipairs(list) do
        local tag = item.canNow and "Ready!" or "Needs Mats"
        local lbl = string.format("%s (Lv.%d • %s)", item.name, item.lv, tag)
        table.insert(opts, lbl)
        awkLabelToKey[lbl] = item.key
    end
    return opts, list
end

local function refreshAwkDropdown(resetSelection)
    local opts = buildAwkOptions()
    local defMulti = { opts[1] }
    if resetSelection or awkSelectedAll or opts[1] == AWK_NONE_LABEL then
        awkSelectedAll = true
        awkSelectedKeys = {}
    else
        local kept = {}
        for _, lbl in ipairs(opts) do
            local k = awkLabelToKey[lbl]
            if k and awkSelectedKeys[k] then table.insert(kept, lbl) end
        end
        if #kept > 0 then
            defMulti = kept
        else
            awkSelectedAll = true
            awkSelectedKeys = {}
        end
    end
    if awkDropRef then awkDropRef:Refresh(opts, defMulti) end
end

local initAwkOpts = buildAwkOptions()

AwkBox:CreateDropdown({
    Name = "Filter Rarity",
    Options = HERO_RARITY_OPTS,
    Default = "All Rarities",
    Callback = function(opt)
        awkRarityFilter = opt or "All Rarities"
        refreshAwkDropdown(true)
        if updateHeroesStatus then updateHeroesStatus() end
    end,
})

awkDropRef = AwkBox:CreateDropdown({
    Name = "Ready Heroes",
    Options = initAwkOpts,
    Multi = true,
    SelectAllOption = AWK_ALL_LABEL,
    Default = { initAwkOpts[1] },
    Callback = function(selectedList)
        awkSelectedAll, awkSelectedKeys = parseMultiHeroSelection(selectedList, AWK_ALL_LABEL, awkLabelToKey)
        if updateHeroesStatus then updateHeroesStatus() end
    end,
})

AwkBox:CreateButton({
    Name = "Refresh Ready Heroes",
    Style = "Default",
    FullWidth = true,
    Callback = function()
        refreshAwkDropdown(false)
        if updateHeroesStatus then pcall(updateHeroesStatus) end
        Window:Notify({ Title = "Awakening", Content = "Ready heroes list refreshed!", Style = "Success", Duration = 2 })
    end,
})

local awkReadyCard = AwkBox:CreateStatus("Awakening Ready (Lv 60+)", "Scanning heroes...")
local awkRunCard   = AwkBox:CreateStatus("Awakening Activity", "Idle")

local awkToggleRef
awkToggleRef = AwkBox:CreateToggle({
    Name = "Auto Awakening",
    Default = false,
    FullWidth = true,
    Callback = function(on)
        autoAwkEnabled = on
        AwkBox:SetHeaderStatus(on and "ON" or "IDLE", on and "Success" or "Default")
        if not on then
            awkRunCard:Set("Awakening Activity", "Stopped • Awakened: " .. formatNum(awkDoneTotal), "Default")
            return
        end
        if not EvolveRemote then
            autoAwkEnabled = false
            awkToggleRef:Set(false, true)
            AwkBox:SetHeaderStatus("IDLE", "Default")
            awkRunCard:Set("Error", "Remotes.Evolve not found!", "Danger")
            return
        end

        awkDoneTotal = 0
        awkRunCard:Set("Awakening...", "Checking ready Lv.60+ heroes...", "Success")

        task.spawn(function()
            while autoAwkEnabled do
                local data = getLivePlayerData() or {}
                local list = getAwakeningReadyHeroes(data, true)
                local readyToRun = {}

                for _, item in ipairs(list) do
                    if item.canNow and (awkSelectedAll or awkSelectedKeys[item.key]) then
                        table.insert(readyToRun, item)
                    end
                end

                if #readyToRun == 0 then
                    awkRunCard:Set("Waiting Ready Heroes", "No selected Lv.60+ heroes ready to awaken right now.\nAwakened: " .. formatNum(awkDoneTotal), "Default")
                    refreshAwkDropdown(false)
                    task.wait(3)
                else
                    for _, item in ipairs(readyToRun) do
                        if not autoAwkEnabled then break end
                        local ok, res = pcall(function()
                            return EvolveRemote:InvokeServer(item.key)
                        end)
                        if ok and type(res) == "table" and res.ok ~= false then
                            awkDoneTotal = awkDoneTotal + 1
                            awkRunCard:Set(
                                "Awakened " .. item.name .. "!",
                                "Total Awakened: " .. formatNum(awkDoneTotal),
                                "Success"
                            )
                            Window:Notify({
                                Title = "Hero Awakened!",
                                Content = item.name .. " has been Awakened!",
                                Style = "Success",
                                Duration = 3.5,
                            })
                        end
                        task.wait(0.5)
                    end
                    refreshAwkDropdown(false)
                    if updateHeroesStatus then pcall(updateHeroesStatus) end
                    task.wait(1)
                end
            end
        end)
    end,
})

-- Live Status Updater for all 3 Heroes Overviews
local lastDupeSig = ""
local lastAwkSig  = ""

updateHeroesStatus = function()
    local data = getLivePlayerData() or {}

    -- 1. Level Up Status
    local scMap = type(data.scrolls) == "table" and data.scrolls or {}
    local scParts = {}
    local totalScrolls = 0
    for _, sc in ipairs(scrollDefs) do
        local cnt = tonumber(scMap[sc.id]) or 0
        totalScrolls = totalScrolls + cnt
        table.insert(scParts, sc.name .. ": " .. formatNum(cnt))
    end
    LvBox:SetSubStatus(formatNum(totalScrolls) .. " XP", totalScrolls > 0 and "Accent" or "Warning")
    lvScrollsCard:Set("XP Scrolls (" .. formatNum(totalScrolls) .. ")", table.concat(scParts, "\n"), totalScrolls > 0 and "Success" or "Warning")

    if lvSelectedAll then
        lvTargetCard:Set("Target: All (" .. lvRarityFilter .. ")", "Mode: " .. lvSelectedAmount, "Default")
    else
        local names = {}
        for k, _ in pairs(lvSelectedKeys) do
            local lv = getHeroLevel(data, k)
            local cap = getHeroLevelCap(data, k)
            table.insert(names, string.format("%s (%d/%d)", getCharName(k), lv, cap))
        end
        lvTargetCard:Set(
            "Target (" .. #names .. " Hero" .. (#names == 1 and "" or "es") .. ")",
            table.concat(names, "\n") .. "\nMode: " .. lvSelectedAmount,
            "Default"
        )
    end

    -- 2. Duplicates Status
    local dupeList = getHeroesWithDupes(data, true)
    local totalDupes = 0
    local dupeLines = {}
    for i, item in ipairs(dupeList) do
        totalDupes = totalDupes + item.count
        if i <= 6 then
            table.insert(dupeLines, string.format("%s: x%d (+%d★)", item.name, item.count, item.stars))
        end
    end
    if #dupeList > 6 then
        table.insert(dupeLines, "... +" .. (#dupeList - 6) .. " more hero(es)")
    end
    DupeBox:SetSubStatus(formatNum(totalDupes) .. " DUPES", totalDupes > 0 and "Warning" or "Default")
    dupeListCard:Set(
        string.format("Dupes • %s (%d)", dupeRarityFilter, #dupeList),
        #dupeLines > 0 and table.concat(dupeLines, "\n") or "No duplicate heroes in this filter.",
        totalDupes > 0 and "Warning" or "Success"
    )
    local dSig = dupeRarityFilter .. ":" .. tostring(#dupeList) .. ":" .. tostring(totalDupes)
    if dSig ~= lastDupeSig then
        lastDupeSig = dSig
        refreshDupeDropdown(false)
    end

    -- 3. Awakening Status
    local awkList = getAwakeningReadyHeroes(data, true)
    local canCount = 0
    local awkLines = {}
    for i, item in ipairs(awkList) do
        if item.canNow then canCount = canCount + 1 end
        if i <= 6 then
            table.insert(awkLines, string.format("%s (Lv.%d) [%s]", item.name, item.lv, item.canNow and "READY" or "Mats Needed"))
        end
    end
    if #awkList > 6 then
        table.insert(awkLines, "... +" .. (#awkList - 6) .. " more")
    end
    AwkBox:SetSubStatus(canCount .. " READY", canCount > 0 and "Success" or "Default")
    awkReadyCard:Set(
        string.format("Awakening • %s (%d Ready)", awkRarityFilter, canCount),
        #awkLines > 0 and table.concat(awkLines, "\n") or "No unawakened Lv.60+ heroes in this filter.",
        canCount > 0 and "Success" or "Default"
    )
    local aSig = awkRarityFilter .. ":" .. tostring(#awkList) .. ":" .. tostring(canCount)
    if aSig ~= lastAwkSig then
        lastAwkSig = aSig
        refreshAwkDropdown(false)
    end
end

task.spawn(function()
    local isAlive = Ctx.isAlive or function() return true end
    local shouldUpdateTab = Ctx.shouldUpdateTab or function() return true end
    while isAlive() do
        if shouldUpdateTab(HeroesTab) then
            pcall(updateHeroesStatus)
        end
        task.wait(2.5)
    end
end)
if type(HeroesTab.OnSelect) == "function" then HeroesTab:OnSelect(updateHeroesStatus) end
pcall(updateHeroesStatus)

--// ------------------------------------------------------------
--// HEROES 4: AUTO CRESTS (Single Hero • By Rarity / By Specific Crest)
--// ------------------------------------------------------------
local function initAutoCrests()
    local CrestBox = HeroesTab:CreateBox("Auto Crests", "Full", {
        SubTab = "Crests",
        Status = "IDLE",
        SubStatus = "0 TOKENS",
    })

    local CREST_RARITY_NAMES = { [1] = "Common", [2] = "Rare", [3] = "Epic", [4] = "Legendary", [5] = "Mythic", [6] = "Secret" }
    local CREST_RARITY_TO_NUM = { Common = 1, Rare = 2, Epic = 3, Legendary = 4, Mythic = 5, Secret = 6 }
    if type(CrestsMod.Rarities) == "table" then
        for rNum, entry in pairs(CrestsMod.Rarities) do
            if type(rNum) == "number" then
                local nm = (type(entry) == "table" and entry.name) or (type(entry) == "string" and entry) or nil
                if nm then
                    local low = string.lower(tostring(nm))
                    if low:find("common") then CREST_RARITY_NAMES[rNum] = "Common"; CREST_RARITY_TO_NUM["Common"] = rNum
                    elseif low:find("rare") then CREST_RARITY_NAMES[rNum] = "Rare"; CREST_RARITY_TO_NUM["Rare"] = rNum
                    elseif low:find("epic") then CREST_RARITY_NAMES[rNum] = "Epic"; CREST_RARITY_TO_NUM["Epic"] = rNum
                    elseif low:find("leg") then CREST_RARITY_NAMES[rNum] = "Legendary"; CREST_RARITY_TO_NUM["Legendary"] = rNum
                    elseif low:find("myth") then CREST_RARITY_NAMES[rNum] = "Mythic"; CREST_RARITY_TO_NUM["Mythic"] = rNum
                    elseif low:find("sec") then CREST_RARITY_NAMES[rNum] = "Secret"; CREST_RARITY_TO_NUM["Secret"] = rNum
                    elseif low:find("div") then CREST_RARITY_NAMES[rNum] = "Divine"; CREST_RARITY_TO_NUM["Divine"] = rNum
                    end
                end
            end
        end
    end

    local function getCrestRarityName(rNum)
        if type(CrestsMod.Rarities) == "table" and CrestsMod.Rarities[rNum] then
            local entry = CrestsMod.Rarities[rNum]
            if type(entry) == "table" and entry.name then return tostring(entry.name) end
            if type(entry) == "string" then return entry end
        end
        return CREST_RARITY_NAMES[rNum] or "Common"
    end

    local function getCrestDef(cId)
        if not cId then return nil end
        if type(CrestsMod.Defs) == "table" and type(CrestsMod.Defs[cId]) == "table" then
            return CrestsMod.Defs[cId]
        end
        if type(CrestsMod.Def) == "function" then
            local ok, d = pcall(CrestsMod.Def, cId)
            if ok and type(d) == "table" then return d end
        end
        return nil
    end

    local function getCrestDisplay(cId)
        if not cId or cId == "" then return "No Crest", nil, 0 end
        local def = getCrestDef(cId)
        if not def then return tostring(cId), "Common", 1 end
        local rNum = tonumber(def.r) or 1
        return tostring(def.name or cId), getCrestRarityName(rNum), rNum
    end

    local function getCrestStatLines(cId)
        local def = getCrestDef(cId)
        if not def then return "" end
        if type(CrestsMod.Lines) == "function" then
            local ok, lines = pcall(CrestsMod.Lines, def)
            if ok and type(lines) == "table" and #lines > 0 then
                return table.concat(lines, " • ")
            end
        end
        if type(CrestsMod.Text) == "function" then
            local ok, txt = pcall(CrestsMod.Text, def)
            if ok and type(txt) == "string" then return txt end
        end
        return ""
    end

    -- Build all Crests list for "By Specific Crest" dropdown
    local allCrestOpts = {}
    local crestLabelToId = {}
    local crestIdToLabel = {}
    do
        local order = (type(CrestsMod.Order) == "table" and #CrestsMod.Order > 0) and CrestsMod.Order or {}
        if #order == 0 and type(CrestsMod.Defs) == "table" then
            for id, _ in pairs(CrestsMod.Defs) do table.insert(order, id) end
        end
        for _, cId in ipairs(order) do
            local cName, rName = getCrestDisplay(cId)
            local lbl = string.format("%s [%s]", cName, rName)
            table.insert(allCrestOpts, lbl)
            crestLabelToId[lbl] = cId
            crestIdToLabel[cId] = lbl
        end
        if #allCrestOpts == 0 then
            allCrestOpts = { "Eternal Dragon [Legendary]" }
            crestLabelToId[allCrestOpts[1]] = "crest_dragon"
        end
    end

    local defaultSpecificLbl = allCrestOpts[1]
    for _, lbl in ipairs(allCrestOpts) do
        if string.find(lbl, "%[Legendary%]") then
            defaultSpecificLbl = lbl
            break
        end
    end

    local crestHeroRarityFilter = "All Rarities"
    local crestHeroLabelToKey   = {}
    local crestSelectedHeroKey  = nil
    local crestTargetMode       = "By Rarity" -- "By Rarity" | "By Specific Crest"
    local crestTargetRarity     = "Legendary"
    local crestTargetIds        = {}
    if defaultSpecificLbl and crestLabelToId[defaultSpecificLbl] then
        crestTargetIds[crestLabelToId[defaultSpecificLbl]] = true
    end
    local autoCrestEnabled      = false
    local crestSessionRolls     = 0
    local crestLastRolledTxt    = "-"

    local function getSelectedCrestsSummary()
        local names = {}
        for id, on in pairs(crestTargetIds) do
            if on then
                local cName = getCrestDisplay(id)
                table.insert(names, tostring(cName))
            end
        end
        if #names == 0 then return "None Selected" end
        if #names == 1 then return names[1] end
        if #names <= 3 then return table.concat(names, ", ") end
        return tostring(#names) .. " Crests Selected"
    end

    local crestHeroDropRef, crestRarityDropRef, crestSpecificDropRef, crestTokenBtnRef
    local updateCrestStatus

    local function buildCrestHeroOptions()
        local data = getLivePlayerData() or {}
        local owned = type(data.owned) == "table" and data.owned or {}
        local crestsMap = type(data.crests) == "table" and data.crests or {}
        local rows = {}
        for k, _ in pairs(owned) do
            if matchesHeroRarity(k, crestHeroRarityFilter) then
                local cId = crestsMap[k]
                local cName = (cId and select(1, getCrestDisplay(cId))) or "No Crest"
                local lv = getHeroLevel(data, k)
                table.insert(rows, { key = k, name = getCharName(k), crest = cName, lv = lv })
            end
        end
        table.sort(rows, function(a, b)
            if a.lv ~= b.lv then return a.lv > b.lv end
            return a.name < b.name
        end)

        local opts = {}
        crestHeroLabelToKey = {}
        for _, r in ipairs(rows) do
            local lbl = string.format("%s [%s]", r.name, r.crest)
            table.insert(opts, lbl)
            crestHeroLabelToKey[lbl] = r.key
        end
        if #opts == 0 then
            opts = { "No Heroes in Filter" }
        end
        return opts
    end

    local function refreshCrestHeroDropdown(resetPick)
        local opts = buildCrestHeroOptions()
        local chosen = opts[1]
        if (not resetPick) and crestSelectedHeroKey then
            for _, lbl in ipairs(opts) do
                if crestHeroLabelToKey[lbl] == crestSelectedHeroKey then
                    chosen = lbl
                    break
                end
            end
        end
        crestSelectedHeroKey = crestHeroLabelToKey[chosen]
        if crestHeroDropRef then crestHeroDropRef:Refresh(opts, chosen) end
    end

    local function updateCrestModeVisibility()
        local isByRarity = (crestTargetMode == "By Rarity")
        if crestRarityDropRef and type(crestRarityDropRef.SetVisible) == "function" then
            crestRarityDropRef:SetVisible(isByRarity)
        end
        if crestSpecificDropRef and type(crestSpecificDropRef.SetVisible) == "function" then
            crestSpecificDropRef:SetVisible(not isByRarity)
        end
    end

    -- 1) Filter Hero Rarity
    CrestBox:CreateDropdown({
        Name = "Filter Hero Rarity",
        Options = HERO_RARITY_OPTS,
        Default = "All Rarities",
        Callback = function(opt)
            crestHeroRarityFilter = opt or "All Rarities"
            refreshCrestHeroDropdown(true)
            if updateCrestStatus then updateCrestStatus() end
        end,
    })

    -- 2) Select Hero (Single-Select 1 by 1, auto-closes!)
    local initCrestHeroOpts = buildCrestHeroOptions()
    crestSelectedHeroKey = crestHeroLabelToKey[initCrestHeroOpts[1]]

    crestHeroDropRef = CrestBox:CreateDropdown({
        Name = "Select Hero",
        Options = initCrestHeroOpts,
        Default = initCrestHeroOpts[1],
        Callback = function(opt)
            crestSelectedHeroKey = crestHeroLabelToKey[opt]
            if updateCrestStatus then updateCrestStatus() end
        end,
    })

    -- 3) Target Mode (Separate: By Rarity vs By Specific Crest)
    CrestBox:CreateDropdown({
        Name = "Target Mode",
        Options = { "By Rarity", "By Specific Crest" },
        Default = "By Rarity",
        Callback = function(opt)
            crestTargetMode = opt or "By Rarity"
            updateCrestModeVisibility()
            if updateCrestStatus then updateCrestStatus() end
        end,
    })

    -- 4a) Target Crest Rarity (Only visible when Target Mode == "By Rarity")
    crestRarityDropRef = CrestBox:CreateDropdown({
        Name = "Target Rarity",
        Options = { "Common", "Epic", "Legendary", "Mythic", "Secret" },
        Default = "Legendary",
        Column = "Right",
        Callback = function(opt)
            crestTargetRarity = opt or "Legendary"
            if updateCrestStatus then updateCrestStatus() end
        end,
    })

    -- 4b) Target Specific Crests (Multi-Select: replaces Target Rarity in Right slot!)
    crestSpecificDropRef = CrestBox:CreateDropdown({
        Name = "Target Crests",
        Options = allCrestOpts,
        Multi = true,
        Default = { defaultSpecificLbl },
        Column = "Right",
        Callback = function(selectedList)
            crestTargetIds = {}
            if type(selectedList) == "table" then
                for _, lbl in ipairs(selectedList) do
                    local cid = crestLabelToId[lbl]
                    if cid then crestTargetIds[cid] = true end
                end
            end
            if updateCrestStatus then updateCrestStatus() end
        end,
    })

    updateCrestModeVisibility()

    -- 4c) Auto Skip (Keep Old Crest) — synced directly with server Setting:FireServer("crestSkip", { rNum, bool })!
    local SKIP_RARITY_LIST = { "Common", "Epic", "Legendary", "Mythic" }
    local initSkipDefaults = {}
    do
        local d0 = getLivePlayerData()
        local cs = (type(d0) == "table" and type(d0.crestSkip) == "table") and d0.crestSkip or {}
        for _, rName in ipairs(SKIP_RARITY_LIST) do
            local rNum = CREST_RARITY_TO_NUM[rName]
            if rNum and cs[rNum] == true then
                table.insert(initSkipDefaults, rName)
            end
        end
        if #initSkipDefaults == 0 then
            initSkipDefaults = { "None" }
        end
    end

    local function syncCrestSkipToServer(selectedList)
        local selSet = {}
        if type(selectedList) == "table" then
            for _, v in ipairs(selectedList) do
                if v ~= "None" then selSet[v] = true end
            end
        end
        local liveD = getLivePlayerData()
        local skipTbl = {}
        if type(liveD) == "table" and type(liveD.crestSkip) == "table" then
            for k, v in pairs(liveD.crestSkip) do skipTbl[k] = (v == true) end
        end
        for _, rName in ipairs(SKIP_RARITY_LIST) do
            local rNum = CREST_RARITY_TO_NUM[rName]
            if rNum then
                local wantOn = (selSet[rName] == true)
                skipTbl[rNum] = wantOn
                if SettingRemote then
                    pcall(function() SettingRemote:FireServer("crestSkip", { rNum, wantOn }) end)
                end
            end
        end
        if type(liveD) == "table" then
            liveD.crestSkip = skipTbl
        end
    end

    CrestBox:CreateDropdown({
        Name = "Auto Skip (Keep Old)",
        FullWidth = true,
        Multi = true,
        SelectAllOption = "None",
        Options = { "None", "Common", "Epic", "Legendary", "Mythic" },
        Default = initSkipDefaults,
        Callback = function(selectedList)
            syncCrestSkipToServer(selectedList)
        end,
    })

    -- Live Crest Tokens Display + Refresh Button right inside the Feature Box
    crestTokenBtnRef = CrestBox:CreateButton({
        Name = "Crest Tokens: 0  •  Tap to Refresh",
        Style = "Default",
        FullWidth = true,
        Callback = function()
            refreshCrestHeroDropdown(false)
            if updateCrestStatus then pcall(updateCrestStatus) end
            Window:Notify({ Title = "Auto Crests", Content = "Hero list & Crest Tokens refreshed!", Style = "Success", Duration = 2 })
        end,
    })

    -- Inline Top Live Status Cards
    local crestTokenCard = CrestBox:CreateStatus("Crest Tokens & Pity", "Reading tokens...", "Left")
    local crestHeroCard  = CrestBox:CreateStatus("Selected Hero & Crest", "Select a hero...", "Right")
    local crestRunCard   = CrestBox:CreateStatus("Auto Crests Activity", "Idle", "Full")

    local function isRolledCrestMatch(rolledId)
        if not rolledId then return false end
        if crestTargetMode == "By Specific Crest" then
            return crestTargetIds[rolledId] == true
        else
            local _, _, rNum = getCrestDisplay(rolledId)
            local wantR = CREST_RARITY_TO_NUM[crestTargetRarity] or 3
            return rNum >= wantR
        end
    end

    -- 5) Toggle Auto Crests
    local crestToggleRef
    crestToggleRef = CrestBox:CreateToggle({
        Name = "Auto Crests",
        Default = false,
        FullWidth = true,
        Callback = function(on)
            autoCrestEnabled = on
            CrestBox:SetHeaderStatus(on and "ON" or "IDLE", on and "Success" or "Default")
            if not on then
                crestRunCard:Set("Auto Crests Activity", "Stopped • Session rolls: " .. formatNum(crestSessionRolls), "Default")
                return
            end
            if not CrestRemote then
                autoCrestEnabled = false
                crestToggleRef:Set(false, true)
                CrestBox:SetHeaderStatus("IDLE", "Default")
                crestRunCard:Set("Error", "Remotes.Crest not found!", "Danger")
                return
            end
            if not crestSelectedHeroKey then
                autoCrestEnabled = false
                crestToggleRef:Set(false, true)
                CrestBox:SetHeaderStatus("IDLE", "Default")
                Window:Notify({ Title = "Auto Crests", Content = "Please select a hero first!", Style = "Warning", Duration = 3 })
                return
            end
            if crestTargetMode == "By Specific Crest" and next(crestTargetIds) == nil then
                autoCrestEnabled = false
                crestToggleRef:Set(false, true)
                CrestBox:SetHeaderStatus("IDLE", "Default")
                Window:Notify({ Title = "Auto Crests", Content = "Please select at least 1 target crest!", Style = "Warning", Duration = 3 })
                return
            end

            crestSessionRolls = 0
            crestLastRolledTxt = "-"
            crestRunCard:Set("Rolling Crests...", "Target: " .. (crestTargetMode == "By Rarity" and (crestTargetRarity .. "+") or getSelectedCrestsSummary()), "Success")

            task.spawn(function()
                -- If there is a leftover pending crest choice on the server, safely keep old first
                local initData = getLivePlayerData() or {}
                if initData.crestPending ~= nil then
                    pcall(function() CrestRemote:InvokeServer("keep") end)
                    task.wait(0.2)
                end

                while autoCrestEnabled do
                    local data = getLivePlayerData() or {}
                    local tokens = tonumber(data.crestTokens) or 0
                    local cost = tonumber(CrestsMod.RollCost) or 1
                    if tokens < cost then
                        autoCrestEnabled = false
                        crestToggleRef:Set(false, true)
                        CrestBox:SetHeaderStatus("IDLE", "Warning")
                        crestRunCard:Set("Out of Crest Tokens!", "Session rolls: " .. formatNum(crestSessionRolls), "Warning")
                        Window:Notify({ Title = "Auto Crests Stopped", Content = "Not enough Crest Tokens!", Style = "Warning", Duration = 3.5 })
                        break
                    end

                    local okR, res = pcall(function()
                        return CrestRemote:InvokeServer("roll", crestSelectedHeroKey)
                    end)

                    if not autoCrestEnabled then break end

                    if not okR or type(res) ~= "table" then
                        task.wait(0.6)
                    elseif res.ok == false then
                        local msg = tostring(res.msg or "Cannot roll crest")
                        local low = string.lower(msg)
                        if low:find("pending") or low:find("choose") or low:find("decide") then
                            pcall(function() CrestRemote:InvokeServer("keep") end)
                            task.wait(0.25)
                        elseif low:find("fast") or low:find("wait") then
                            task.wait(0.4)
                        else
                            autoCrestEnabled = false
                            crestToggleRef:Set(false, true)
                            CrestBox:SetHeaderStatus("IDLE", "Warning")
                            crestRunCard:Set("Auto Crests Stopped", msg, "Warning")
                            Window:Notify({ Title = "Auto Crests", Content = msg, Style = "Warning", Duration = 3.5 })
                            break
                        end
                    else
                        crestSessionRolls = crestSessionRolls + 1
                        local payload = (type(res.res) == "table") and res.res or res
                        local rolledId = payload.crest or payload.id or payload.rolled
                        -- Exact game condition from Client.CrestsUI line 3092 & 2003
                        local isPending = (payload.pending == true)
                        local wasSkipped = (payload.skipped == true)
                        local rName, rRar = getCrestDisplay(rolledId)
                        crestLastRolledTxt = string.format("%s [%s]", rName, rRar)

                        if (not wasSkipped) and isRolledCrestMatch(rolledId) then
                            -- Exact game remote for EQUIP NEW is "replace" (retry up to 3x if pending, then sync local UI.Data() just like CrestsUI!)
                            local equipOk = not isPending
                            if isPending then
                                for _ = 1, 3 do
                                    local okRep, resRep = pcall(function()
                                        return CrestRemote:InvokeServer("replace")
                                    end)
                                    if okRep and type(resRep) == "table" and resRep.ok then
                                        equipOk = true
                                        break
                                    end
                                    task.wait(0.2)
                                end
                            end

                            -- Mirror Client.CrestsUI lines 1876-1882 so local UI.Data() reflects the new crest immediately
                            local liveD = getLivePlayerData()
                            if type(liveD) == "table" and equipOk then
                                liveD.crestPending = nil
                                if type(liveD.crests) ~= "table" then liveD.crests = {} end
                                liveD.crests[crestSelectedHeroKey] = rolledId
                            end

                            autoCrestEnabled = false
                            crestToggleRef:Set(false, true)
                            CrestBox:SetHeaderStatus("FOUND!", "Success")
                            local hitMsg = string.format("Rolled %s on %s! (%s rolls)", crestLastRolledTxt, getCharName(crestSelectedHeroKey), formatNum(crestSessionRolls))
                            crestRunCard:Set("Target Crest Found!", hitMsg, "Success")
                            Window:Notify({ Title = "Target Crest Found!", Content = hitMsg, Style = "Success", Duration = 5 })
                            refreshCrestHeroDropdown(false)
                            if updateCrestStatus then pcall(updateCrestStatus) end
                            break
                        else
                            -- Exact game remote for KEEP OLD is "keep"
                            if isPending then
                                local okK, resK = pcall(function()
                                    return CrestRemote:InvokeServer("keep")
                                end)
                                if okK and type(resK) == "table" and resK.ok then
                                    local liveD = getLivePlayerData()
                                    if type(liveD) == "table" then liveD.crestPending = nil end
                                end
                            end
                            -- Do NOT overwrite liveD.crests locally on non-match (respects in-game Auto Skip = Keep Old Crest!)
                            crestRunCard:Set(
                                "Rolling (" .. formatNum(crestSessionRolls) .. " rolls)",
                                "Last: " .. crestLastRolledTxt,
                                "Success"
                            )
                        end

                        if updateCrestStatus then pcall(updateCrestStatus) end
                        task.wait(0.2)
                    end
                end
            end)
        end,
    })

    updateCrestStatus = function()
        local data = getLivePlayerData() or {}
        local tokens = tonumber(data.crestTokens) or 0
        local pity = tonumber(data.crestPity) or 0
        if type(CrestsMod.PityOf) == "function" then
            local okP, p = pcall(CrestsMod.PityOf, data)
            if okP and type(p) == "number" then pity = p end
        end
        local maxPity = tonumber(CrestsMod.Pity) or 10000

        CrestBox:SetSubStatus(formatNum(tokens) .. " TOKENS", tokens > 0 and "Accent" or "Warning")
        if crestTokenBtnRef then
            pcall(function()
                crestTokenBtnRef.Text = "Crest Tokens: " .. formatNum(tokens) .. "  •  Refresh"
            end)
        end

        crestTokenCard:Set(
            "Crest Tokens: " .. formatNum(tokens),
            string.format("Secret Pity: %s / %s\nTarget: %s", formatNum(pity), formatNum(maxPity),
                crestTargetMode == "By Rarity" and (crestTargetRarity .. "+ Rarity") or getSelectedCrestsSummary()
            ),
            tokens > 0 and "Success" or "Warning"
        )

        if crestSelectedHeroKey then
            local cMap = type(data.crests) == "table" and data.crests or {}
            local curId = cMap[crestSelectedHeroKey]
            local cName, cRar = getCrestDisplay(curId)
            local statsTxt = getCrestStatLines(curId)
            crestHeroCard:Set(
                getCharName(crestSelectedHeroKey),
                (curId and (cName .. " [" .. cRar .. "]" .. (statsTxt ~= "" and ("\n" .. statsTxt) or "")) or "No Crest Equipped"),
                curId and "Success" or "Default"
            )
        else
            crestHeroCard:Set("Selected Hero", "No hero selected.", "Warning")
        end
    end

    task.spawn(function()
        local isAlive = Ctx.isAlive or function() return true end
        local shouldUpdateTab = Ctx.shouldUpdateTab or function() return true end
        while isAlive() do
            if shouldUpdateTab(HeroesTab) then
                pcall(updateCrestStatus)
            end
            task.wait(2.5)
        end
    end)
    if type(HeroesTab.OnSelect) == "function" then HeroesTab:OnSelect(updateCrestStatus) end
    pcall(updateCrestStatus)
end
initAutoCrests()

