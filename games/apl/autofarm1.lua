--// ============================================================
--// ANIME PIXEL LEGEND â€” Auto Farm Tab (games/apl/autofarm.lua)
--// Modes: Story | Raids | Boss Rush | World Boss | Elemental Rush
--// ============================================================

local Ctx = ...
local Window                = Ctx.Window
local FarmTab               = Ctx.Tabs.Farm
local LocalPlayer           = Ctx.LocalPlayer
local Defs                  = Ctx.Modules.Defs
local Meta                  = Ctx.Modules.Meta
local StoryMod              = Ctx.Modules.Story
local RaidMod               = Ctx.Modules.Raid
local BossRushMod           = Ctx.Modules.BossRush
local WorldBossMod          = Ctx.Modules.WorldBoss
local ElemRushMod           = Ctx.Modules.ElemRush
local ElementsMod           = Ctx.Modules.Elements
local EquipMod              = Ctx.Modules.Equip
local ClientUI              = Ctx.Modules.ClientUI
local StoryRemote           = Ctx.Remotes.Story
local RaidRemote            = Ctx.Remotes.Raid
local RushRemote            = Ctx.Remotes.Rush
local WorldBossRemote       = Ctx.Remotes.WorldBoss
local ElemRemote            = Ctx.Remotes.Elem
local ReviveRemote          = Ctx.Remotes.Revive
local SettingRemote         = Ctx.Remotes.Setting
local TeamSlotRemote        = Ctx.Remotes.TeamSlot
local getLivePlayerData     = Ctx.getLivePlayerData
local formatNum             = Ctx.formatNum
local formatDuration        = Ctx.formatDuration
local formatRewardDesc      = Ctx.formatRewardDesc
local getServerNow          = Ctx.getServerNow
local getCharName           = Ctx.getCharName
local getTeamHeroesAndPower = Ctx.getTeamHeroesAndPower
local isAlive               = Ctx.isAlive or function() return true end
local shouldUpdateTab       = Ctx.shouldUpdateTab or function() return true end

--// ============================================================
--// OPTIMIZED VISIBLE-BRANCH SHARED GUI SCANNER (~50x faster than GetDescendants!)
--// Skips AetherUI, disabled ScreenGuis, and invisible GuiObject subtrees.
--// ============================================================
local _uiScanCache = nil
local _uiScanAt = 0

local function scanCombatUiCached(maxAge)
    local now = os.clock()
    if _uiScanCache and (now - _uiScanAt) < (maxAge or 0.08) then
        return _uiScanCache
    end

    local flags = {
        storyEnded = false,
        inStoryOrRaid = false,
        raidEnded = false,
        inRaidNow = false,
        raidWipedRevive = false,
        inBossRush = false,
        rushContinue = false,
        rushQuitBank = false,
        rushResult = false,
        rushBossNum = nil,
        wbResult = false,
        elemEnded = false,
    }

    local pg = LocalPlayer and LocalPlayer:FindFirstChild("PlayerGui")
    if not pg then
        _uiScanCache = flags
        _uiScanAt = now
        return flags
    end

    local sawTryAgain = false
    local sawRaidRevive = false
    local stack = {}
    local sp = 0

    for _, sg in ipairs(pg:GetChildren()) do
        if sg:IsA("ScreenGui") and sg.Enabled then
            local nm = sg.Name
            if string.sub(nm, 1, 9) ~= "AetherUI_" and nm ~= "AetherHubLoaderSplash" then
                sp = sp + 1
                stack[sp] = sg
            end
        end
    end

    while sp > 0 do
        local node = stack[sp]
        stack[sp] = nil
        sp = sp - 1

        local kids = node:GetChildren()
        for i = 1, #kids do
            local ch = kids[i]
            if ch:IsA("GuiObject") then
                if ch.Visible then
                    if ch:IsA("TextLabel") or ch:IsA("TextButton") then
                        local raw = ch.Text
                        if raw ~= "" then
                            local up = string.upper(raw)
                            if up == "STAGE CLEAR!" or up == "STAGE FAILED" or up == "STAGE FAILED!" then
                                flags.storyEnded = true
                                flags.inStoryOrRaid = true
                            elseif up == "RAID CLEARED!" or string.find(up, "THE RAID FAILED", 1, true) or string.find(up, "RAID DEFEAT", 1, true) then
                                flags.raidEnded = true
                                flags.inRaidNow = true
                                flags.inStoryOrRaid = true
                            elseif string.find(up, "LEAVE RAID", 1, true) or string.find(up, "AUTO RAID:", 1, true) then
                                flags.inRaidNow = true
                                flags.inStoryOrRaid = true
                            elseif string.find(up, "LEAVE STORY", 1, true) then
                                flags.inStoryOrRaid = true
                            end

                            if string.find(up, "TRY AGAIN", 1, true) then
                                sawTryAgain = true
                            end
                            if string.find(up, "REVIVES LEFT THIS RAID", 1, true) or up == "YOUR TEAM FELL!" then
                                sawRaidRevive = true
                            end

                            -- Boss Rush flags
                            local bNum = tonumber(string.match(up, "BOSS%s*(%d+)%s*/%s*%d+"))
                            if bNum then
                                flags.rushBossNum = bNum
                                flags.inBossRush = true
                            end
                            if string.find(up, "QUIT & BANK", 1, true) or string.find(up, "BANK LOOT", 1, true) or string.find(up, "BANK & QUIT", 1, true) then
                                flags.rushQuitBank = true
                                flags.inBossRush = true
                            elseif up == "CONTINUE" or string.find(up, "NEXT BOSS", 1, true) then
                                flags.rushContinue = true
                            elseif string.find(up, "RUSH CLEARED", 1, true) or string.find(up, "RUSH COMPLETE", 1, true)
                                or string.find(up, "RUSH OVER", 1, true) or string.find(up, "BANKED!", 1, true)
                                or string.find(up, "RUSH DEFEAT", 1, true) or string.find(up, "RUSH FAILED", 1, true) then
                                flags.rushResult = true
                                flags.inBossRush = true
                            elseif string.find(up, "LEAVE RUSH", 1, true) then
                                flags.inBossRush = true
                            end

                            -- World Boss & Elem Rush result flags
                            if up == "YOUR TEAM FELL" or up == "FIGHT AGAIN" or up == "TIME!" or up == "TIME UP" or string.find(up, "YOUR TEAM FELL", 1, true) then
                                flags.wbResult = true
                            end
                            if string.find(up, "ELEMENTAL VICTORY", 1, true) or string.find(up, "ELEMENTAL DEFEAT", 1, true) or up == "FIGHT AGAIN" then
                                flags.elemEnded = true
                            end
                        end
                    end
                    sp = sp + 1
                    stack[sp] = ch
                end
            elseif ch:IsA("Folder") then
                sp = sp + 1
                stack[sp] = ch
            end
        end
    end

    if sawRaidRevive and sawTryAgain then
        flags.raidWipedRevive = true
        flags.inRaidNow = true
        flags.inStoryOrRaid = true
    end

    _uiScanCache = flags
    _uiScanAt = now
    return flags
end

--// ============================================================
--// 4. AUTO FARM TAB â€” MODE 1: STORY MODE
--// Best Chapter + Best Stage + Refresh Heroes Team + Fast Clear
--// ============================================================
local StoryCtrlBox   = FarmTab:CreateBox("Story Mode", "Full", { SubTab = "Story", Status = "IDLE", SubStatus = "W1" })
local StoryStatusBox = StoryCtrlBox

local DIFF_NAME_TO_ID    = { ["Normal"] = 1, ["Hard"] = 2, ["Nightmare"] = 3 }
local DIFF_ID_TO_NAME    = { [1] = "Normal", [2] = "Hard", [3] = "Nightmare" }
local BEST_CHAPTER_LABEL = "Best Chapter (Auto Highest)"
local BEST_STAGE_LABEL   = "Best Stage (Auto Highest)"

local perChap        = tonumber(StoryMod.PerChapter) or 5
local chapters1Count = tonumber(StoryMod.Chapters1) or 9
local allChapters    = type(StoryMod.Chapters) == "table" and StoryMod.Chapters or {}
local allStages      = type(StoryMod.Stages) == "table" and StoryMod.Stages or {}

local storyWorld          = 1
local storyTeamSlot       = 1
local storyDiffId         = 1
local storyChapterIdx     = 1
local storyStageNum       = 1
local storyUseBestChapter = true
local storyUseBestStage   = true
local storyAutoMode       = "Auto Next" -- "Auto Next" | "Auto Repeat"
local combatSpeed         = 1           -- 1 | 2
local autoStoryEnabled    = false
local autoRaidEnabled     = false
local autoRushEnabled     = false

--// Unified Timed-Mode Priority Flags (World Boss > Boss Rush > Elemental Rush > Raids/Story)
local wbPriorityActive   = false
local wbPendingYield     = false
local rushPriorityActive = false
local rushPendingYield   = false
local rushYieldStartedAt = 0
local elemPriorityActive = false
local elemPendingYield   = false

local function isTimedModeHoldingCombat()
    return wbPriorityActive or rushPriorityActive or elemPriorityActive
end

local function isTimedModeRequestingYield()
    return wbPendingYield or rushPendingYield or elemPendingYield
end

local function clearAllPendingYields()
    wbPendingYield = false
    rushPendingYield = false
    elemPendingYield = false
end

local resumeBaseCombatMode -- forward declared, assigned after Raids/Story helpers exist
local enterAndStartRaid    -- forward declared, assigned in Raids section

local function getStoryProg(data, diffId)
    if type(StoryMod.Prog) == "function" then
        local ok, p = pcall(StoryMod.Prog, data, diffId)
        if ok and type(p) == "table" then return p end
    end
    if type(data) ~= "table" then return {} end
    if diffId == 2 then return data.storyHard or {}
    elseif diffId == 3 then return data.storyNight or {}
    elseif diffId == 4 then return data.storyAbyss or {} end
    return data.story or {}
end

local function isWorld2Open(data, diffId)
    if type(StoryMod.World2Open) == "function" then
        local ok, v = pcall(StoryMod.World2Open, data, diffId)
        if ok then return v == true end
    end
    return false
end

local function isDiffUnlocked(data, diffId)
    if diffId == 1 then return true end
    if type(StoryMod.DiffUnlocked) == "function" then
        local ok, v = pcall(StoryMod.DiffUnlocked, data, diffId)
        if ok then return v == true end
    end
    return false
end

local function isChapterUnlocked(data, chapIdx, diffId)
    if not isDiffUnlocked(data, diffId) then return false end
    local prog = getStoryProg(data, diffId)
    if type(StoryMod.ChapterUnlocked) == "function" then
        local ok, v = pcall(StoryMod.ChapterUnlocked, prog, chapIdx)
        if ok then return v == true end
    end
    return chapIdx == 1
end

local function isStageUnlocked(data, stageNum, diffId)
    if not isDiffUnlocked(data, diffId) then return false end
    local prog = getStoryProg(data, diffId)
    if type(StoryMod.Unlocked) == "function" then
        local ok, v = pcall(StoryMod.Unlocked, prog, stageNum)
        if ok then return v == true end
    end
    return stageNum == 1 or ((tonumber(prog[stageNum - 1]) or 0) > 0)
end

local function getStageStars(data, stageNum, diffId)
    local prog = getStoryProg(data, diffId)
    return tonumber(prog[stageNum]) or 0
end

local function getChapterStars(data, chapIdx, diffId)
    local prog = getStoryProg(data, diffId)
    local total = 0
    local firstStage = (chapIdx - 1) * perChap + 1
    for i = 0, perChap - 1 do
        total = total + (tonumber(prog[firstStage + i]) or 0)
    end
    return total, perChap * 3
end

local function getBestChapterInWorld(data, worldNum, diffId)
    local startC = (worldNum == 1) and 1 or (chapters1Count + 1)
    local endC = (worldNum == 1) and math.min(chapters1Count, #allChapters) or #allChapters
    if endC < startC then return startC end
    local best = startC
    for c = startC, endC do
        if isChapterUnlocked(data, c, diffId) then
            best = c
        end
    end
    return best
end

local function getBestStageInChapter(data, chapIdx, diffId)
    local firstStage = (chapIdx - 1) * perChap + 1
    local best = firstStage
    for i = 0, perChap - 1 do
        local sNum = firstStage + i
        if isStageUnlocked(data, sNum, diffId) then
            best = sNum
        end
    end
    return best
end

local function resolveActiveChapter(data)
    if storyUseBestChapter then
        return getBestChapterInWorld(data, storyWorld, storyDiffId)
    end
    return storyChapterIdx
end

local function resolveTargetStoryStage(data)
    local chap = resolveActiveChapter(data)
    if storyUseBestStage then
        return getBestStageInChapter(data, chap, storyDiffId), chap
    end
    return storyStageNum, chap
end

local function getStoryRecPower(stageNum, diffId)
    if type(StoryMod.RecPower) == "function" then
        local ok, v = pcall(StoryMod.RecPower, stageNum, diffId)
        if ok and type(v) == "number" then return v end
    end
    return 0
end

-- Live Team Slot Scanner (1, 2, 3, 4, PvP)
local teamLabelToSlot = {}
local function getSlotHeroCount(data, slotIdx)
    local teams = type(data) == "table" and type(data.teams) == "table" and data.teams or {}
    local list = type(teams[slotIdx]) == "table" and teams[slotIdx] or {}
    local count = 0
    for _, k in ipairs(list) do
        if type(k) == "string" and k ~= "" then count = count + 1 end
    end
    -- Jika slot adalah slot aktif saat ini, cek juga data.team
    if count == 0 and type(data) == "table" and tonumber(data.teamSlot) == slotIdx and type(data.team) == "table" then
        for _, k in ipairs(data.team) do
            if type(k) == "string" and k ~= "" then count = count + 1 end
        end
    end
    return count
end

local function buildTeamSlotOptions()
    local data = getLivePlayerData() or {}
    local opts = {}
    teamLabelToSlot = {}
    local slotNames = { [1] = "Team 1", [2] = "Team 2", [3] = "Team 3", [4] = "Team 4", [5] = "PvP Team" }
    local sigParts = {}

    for idx = 1, 5 do
        local count = getSlotHeroCount(data, idx)
        local lbl = string.format("%s (%s)", slotNames[idx], count > 0 and (count .. " Heroes") or "Empty")
        table.insert(opts, lbl)
        teamLabelToSlot[lbl] = { slot = idx, count = count }
        table.insert(sigParts, tostring(count))
    end
    return opts, table.concat(sigParts, ",")
end

-- (Unified priority flags wbPriorityActive / wbPendingYield declared at top of file)

local storySpeedDropRef, raidSpeedDropRef, rushSpeedDropRef, wbSpeedDropRef, elemSpeedDropRef
local raidTeamDropRef, rushTeamDropRef, wbTeamDropRef

local COMBAT_SPEED_OPTS = { "x1 (Normal)", "x2 (Fast)", "x3 (3x Pass)" }

local function speedLabelFromNum(spd)
    if spd == 3 then return "x3 (3x Pass)" end
    if spd == 2 then return "x2 (Fast)" end
    return "x1 (Normal)"
end

local function speedNumFromLabel(lbl)
    if lbl == "x3 (3x Pass)" then return 3 end
    if lbl == "x2 (Fast)" then return 2 end
    return 1
end

local function has3xSpeedPass()
    local data = getLivePlayerData()
    if type(data) ~= "table" then return false end
    if type(Defs.HasPass) == "function" then
        for _, key in ipairs({ "speed", "speed3", "3x", "fast" }) do
            local ok, owned = pcall(Defs.HasPass, data, key)
            if ok and owned == true then return true end
        end
    end
    for _, tbl in ipairs({ data.passOwn, data.passes }) do
        if type(tbl) == "table" then
            if tbl.speed == true or tbl.speed3 == true or tbl["3x"] == true then
                return true
            end
        end
    end
    return false
end

local function syncSpeedDropdowns()
    local lbl = speedLabelFromNum(combatSpeed)
    if storySpeedDropRef then storySpeedDropRef:Set(lbl) end
    if raidSpeedDropRef then raidSpeedDropRef:Set(lbl) end
    if rushSpeedDropRef then rushSpeedDropRef:Set(lbl) end
    if wbSpeedDropRef then wbSpeedDropRef:Set(lbl) end
    if elemSpeedDropRef then elemSpeedDropRef:Set(lbl) end
end

local function applyCombatSpeed(spd)
    if spd == 3 and not has3xSpeedPass() then
        syncSpeedDropdowns()
        Window:Notify({
            Title = "3x Speed Locked",
            Content = "You need the 3x Speed GamePass to use x3 combat speed!",
            Style = "Warning",
            Duration = 3.5,
        })
        return
    end
    combatSpeed = (spd == 3 and 3) or (spd == 2 and 2) or 1
    if SettingRemote then
        pcall(function() SettingRemote:FireServer("speed", combatSpeed) end)
    end
    syncSpeedDropdowns()
end

local chapterLabelToInfo = {}
local stageLabelToInfo = {}
local worldDropRef, teamDropRef, diffDropRef, chapDropRef, stageDropRef
local updateStoryStatus
local updateRaidStatus
local updateRushStatus
local updateWbStatus
local updateElemStatus

local function refreshTeamDropdown()
    local opts, sig = buildTeamSlotOptions()
    local data = getLivePlayerData() or {}
    local activeSlot = math.clamp(tonumber(data.teamSlot) or storyTeamSlot or 1, 1, 5)
    storyTeamSlot = activeSlot
    local chosen = opts[activeSlot] or opts[1]
    if teamDropRef then
        teamDropRef:Refresh(opts, chosen)
    end
    if raidTeamDropRef then
        raidTeamDropRef:Refresh(opts, chosen)
    end
    if rushTeamDropRef then
        rushTeamDropRef:Refresh(opts, chosen)
    end
    if wbTeamDropRef then
        wbTeamDropRef:Refresh(opts, chosen)
    end
    return sig
end

local function buildChapterOptions(worldNum, diffId)
    local data = getLivePlayerData() or {}
    local opts = { BEST_CHAPTER_LABEL }
    chapterLabelToInfo = {
        [BEST_CHAPTER_LABEL] = { best = true, unlocked = true },
    }

    local startC = (worldNum == 1) and 1 or (chapters1Count + 1)
    local endC = (worldNum == 1) and math.min(chapters1Count, #allChapters) or #allChapters
    if endC < startC then endC = startC end

    for c = startC, endC do
        local ch = allChapters[c]
        local cName = (type(ch) == "table" and (ch.name or ch.title)) or ("Chapter " .. c)
        local unlocked = isChapterUnlocked(data, c, diffId)
        local curStars, maxStars = getChapterStars(data, c, diffId)
        local tag = unlocked and string.format(" (%d/%dâ˜…)", curStars, maxStars) or " [Locked]"
        local lbl = string.format("Ch.%d: %s%s", c, tostring(cName), tag)
        table.insert(opts, lbl)
        chapterLabelToInfo[lbl] = { idx = c, unlocked = unlocked, name = tostring(cName) }
    end
    return opts
end

local function buildStageOptions(chapIdx, diffId)
    local data = getLivePlayerData() or {}
    local opts = { BEST_STAGE_LABEL }
    stageLabelToInfo = {
        [BEST_STAGE_LABEL] = { best = true, unlocked = true },
    }

    local firstStage = (chapIdx - 1) * perChap + 1
    for i = 1, perChap do
        local sNum = firstStage + i - 1
        local st = allStages[sNum]
        local sName = (type(st) == "table" and (st.name or st.title)) or ("Stage " .. i)
        local unlocked = isStageUnlocked(data, sNum, diffId)
        local stars = getStageStars(data, sNum, diffId)
        local tag = unlocked and (" (" .. stars .. "â˜…)") or " [Locked]"
        local lbl = string.format("%d-%d %s%s", chapIdx, i, tostring(sName), tag)
        table.insert(opts, lbl)
        stageLabelToInfo[lbl] = { num = sNum, unlocked = unlocked, name = tostring(sName), sub = i }
    end
    return opts
end

local function refreshChapterAndStageDropdowns(resetSelection)
    local data = getLivePlayerData() or {}
    local cOpts = buildChapterOptions(storyWorld, storyDiffId)
    local chosenChapLbl = BEST_CHAPTER_LABEL

    if resetSelection then
        storyUseBestChapter = true
        storyChapterIdx = getBestChapterInWorld(data, storyWorld, storyDiffId)
    elseif not storyUseBestChapter then
        for _, lbl in ipairs(cOpts) do
            if chapterLabelToInfo[lbl] and chapterLabelToInfo[lbl].idx == storyChapterIdx then
                chosenChapLbl = lbl
                break
            end
        end
    end
    if chapDropRef then chapDropRef:Refresh(cOpts, chosenChapLbl) end

    local activeChap = resolveActiveChapter(data)
    local sOpts = buildStageOptions(activeChap, storyDiffId)
    local chosenStageLbl = BEST_STAGE_LABEL

    if resetSelection then
        storyUseBestStage = true
        storyStageNum = getBestStageInChapter(data, activeChap, storyDiffId)
    elseif not storyUseBestStage then
        for _, lbl in ipairs(sOpts) do
            if stageLabelToInfo[lbl] and stageLabelToInfo[lbl].num == storyStageNum then
                chosenStageLbl = lbl
                break
            end
        end
    end
    if stageDropRef then stageDropRef:Refresh(sOpts, chosenStageLbl) end
end

-- 1) Select World (Left 1)
worldDropRef = StoryCtrlBox:CreateDropdown({
    Name = "Select World",
    Options = { "World 1", "World 2" },
    Default = "World 1",
    Column = "Left",
    Callback = function(opt)
        local data = getLivePlayerData() or {}
        if opt == "World 2" and not isWorld2Open(data, storyDiffId) then
            Window:Notify({ Title = "World 2 Locked", Content = "Clear World 1 first to unlock World 2!", Style = "Warning", Duration = 3 })
            worldDropRef:Set("World 1")
            return
        end
        storyWorld = (opt == "World 2") and 2 or 1
        StoryCtrlBox:SetSubStatus("W" .. storyWorld, "Accent")
        refreshChapterAndStageDropdowns(true)
        if updateStoryStatus then updateStoryStatus() end
    end,
})

-- 2) Heroes Team (Right 1) + Refresh Heroes Team directly underneath (Right 2)
local initTeamOpts, lastTeamSig = buildTeamSlotOptions()
local _, _, curSlotInit = getTeamHeroesAndPower()
storyTeamSlot = math.clamp(curSlotInit or 1, 1, 5)

teamDropRef = StoryCtrlBox:CreateDropdown({
    Name = "Heroes Team",
    Options = initTeamOpts,
    Default = initTeamOpts[storyTeamSlot] or initTeamOpts[1],
    Column = "Right",
    Callback = function(opt)
        local info = teamLabelToSlot[opt]
        if not info then return end
        local data = getLivePlayerData() or {}
        local liveCount = getSlotHeroCount(data, info.slot)
        if liveCount == 0 then
            Window:Notify({ Title = "Empty Team Slot", Content = "That team slot has no heroes equipped!", Style = "Warning", Duration = 3 })
            refreshTeamDropdown()
            return
        end
        storyTeamSlot = info.slot
        if ClientUI and type(ClientUI.UseTeamSlot) == "function" then
            pcall(ClientUI.UseTeamSlot, storyTeamSlot)
        elseif TeamSlotRemote then
            pcall(function() TeamSlotRemote:FireServer(storyTeamSlot) end)
        end
        task.delay(0.3, function()
            refreshTeamDropdown()
            if updateStoryStatus then pcall(updateStoryStatus) end
        end)
    end,
})

StoryCtrlBox:CreateButton({
    Name = "Refresh Heroes Team",
    Style = "Default",
    Column = "Right",
    Callback = function()
        lastTeamSig = refreshTeamDropdown()
        if updateStoryStatus then pcall(updateStoryStatus) end
        Window:Notify({ Title = "Heroes Team", Content = "Team slots refreshed!", Style = "Success", Duration = 2 })
    end,
})

-- 3) Difficulty (Left 2)
diffDropRef = StoryCtrlBox:CreateDropdown({
    Name = "Difficulty",
    Options = { "Normal", "Hard", "Nightmare" },
    Default = "Normal",
    Column = "Left",
    Callback = function(opt)
        local data = getLivePlayerData() or {}
        local wantId = DIFF_NAME_TO_ID[opt] or 1
        if not isDiffUnlocked(data, wantId) then
            Window:Notify({
                Title = "Difficulty Locked",
                Content = opt .. " difficulty is still locked! Clear previous difficulty first.",
                Style = "Warning",
                Duration = 3,
            })
            diffDropRef:Set(DIFF_ID_TO_NAME[storyDiffId] or "Normal")
            return
        end
        storyDiffId = wantId
        refreshChapterAndStageDropdowns(true)
        if updateStoryStatus then updateStoryStatus() end
    end,
})

-- 4) Chapter (Left 3)
local initChapOpts = buildChapterOptions(1, 1)
chapDropRef = StoryCtrlBox:CreateDropdown({
    Name = "Chapter",
    Options = initChapOpts,
    Default = BEST_CHAPTER_LABEL,
    Column = "Left",
    Callback = function(opt)
        local info = chapterLabelToInfo[opt]
        if not info then return end
        if info.best then
            storyUseBestChapter = true
            storyUseBestStage = true
            refreshChapterAndStageDropdowns(false)
            if updateStoryStatus then updateStoryStatus() end
            return
        end
        local data = getLivePlayerData() or {}
        if not isChapterUnlocked(data, info.idx, storyDiffId) then
            Window:Notify({
                Title = "Chapter Locked",
                Content = "Chapter " .. info.idx .. " is still locked! Clear previous chapter first.",
                Style = "Warning",
                Duration = 3,
            })
            refreshChapterAndStageDropdowns(false)
            return
        end
        storyUseBestChapter = false
        storyChapterIdx = info.idx
        storyUseBestStage = true
        refreshChapterAndStageDropdowns(false)
        if updateStoryStatus then updateStoryStatus() end
    end,
})

-- 5) Stage (Left 4)
local initStageOpts = buildStageOptions(resolveActiveChapter(getLivePlayerData() or {}), 1)
stageDropRef = StoryCtrlBox:CreateDropdown({
    Name = "Stage",
    Options = initStageOpts,
    Default = BEST_STAGE_LABEL,
    Column = "Left",
    Callback = function(opt)
        local info = stageLabelToInfo[opt]
        if not info then return end
        if info.best then
            storyUseBestStage = true
            if updateStoryStatus then updateStoryStatus() end
            return
        end
        local data = getLivePlayerData() or {}
        if not isStageUnlocked(data, info.num, storyDiffId) then
            Window:Notify({
                Title = "Stage Locked",
                Content = "Stage " .. resolveActiveChapter(data) .. "-" .. info.sub .. " is still locked!",
                Style = "Warning",
                Duration = 3,
            })
            refreshChapterAndStageDropdowns(false)
            return
        end
        storyUseBestStage = false
        storyStageNum = info.num
        if updateStoryStatus then updateStoryStatus() end
    end,
})

-- 6) Auto Repeat / Next (Right 3)
StoryCtrlBox:CreateDropdown({
    Name = "Auto Mode",
    Options = { "Auto Next", "Auto Repeat" },
    Default = "Auto Next",
    Column = "Right",
    Callback = function(opt)
        storyAutoMode = opt
        if autoStoryEnabled and SettingRemote then
            local val = (storyAutoMode == "Auto Repeat") and "repeat" or true
            pcall(function() SettingRemote:FireServer("storyAuto", val) end)
            if updateStoryStatus then updateStoryStatus() end
        end
    end,
})

-- 7) Combat Speed x1 / x2 / x3 Pass (Right 4)
storySpeedDropRef = StoryCtrlBox:CreateDropdown({
    Name = "Combat Speed",
    Options = COMBAT_SPEED_OPTS,
    Default = "x1 (Normal)",
    Column = "Right",
    Callback = function(opt)
        applyCombatSpeed(speedNumFromLabel(opt))
        if updateStoryStatus then updateStoryStatus() end
        if updateRaidStatus then updateRaidStatus() end
    end,
})

-- Right Box: Story Live Status Cards
local storyStageCard = StoryStatusBox:CreateStatus("Chapter & Power", "Loading Story...")
local storyTeamCard  = StoryStatusBox:CreateStatus("Team Heroes", "Scanning team...")
local storyRunCard   = StoryStatusBox:CreateStatus("Combat Status", "Idle")

-- 8) Toggle Auto Story Mode
local storyToggleRef
storyToggleRef = StoryCtrlBox:CreateToggle({
    Name = "Auto Story Mode",
    Default = false,
    FullWidth = true,
    Callback = function(on)
        autoStoryEnabled = on
        StoryCtrlBox:SetHeaderStatus(on and "ON" or "IDLE", on and "Success" or "Default")
        if not on then
            if SettingRemote then pcall(function() SettingRemote:FireServer("storyAuto", false) end) end
            storyRunCard:Set("Combat Status", "Stopped", "Default")
            return
        end

        local data = getLivePlayerData() or {}
        local targetStage = resolveTargetStoryStage(data)
        if not isDiffUnlocked(data, storyDiffId) or not isStageUnlocked(data, targetStage, storyDiffId) then
            autoStoryEnabled = false
            storyToggleRef:Set(false, true)
            StoryCtrlBox:SetHeaderStatus("IDLE", "Default")
            Window:Notify({ Title = "Locked!", Content = "Selected difficulty/stage is still locked!", Style = "Warning", Duration = 3 })
            return
        end

        applyCombatSpeed(combatSpeed)
        local modeVal = (storyAutoMode == "Auto Repeat") and "repeat" or true
        if SettingRemote then
            pcall(function() SettingRemote:FireServer("storyAuto", modeVal) end)
        end

        storyRunCard:Set("Running Story", storyAutoMode .. " â€¢ Speed x" .. combatSpeed, "Success")

        if isTimedModeHoldingCombat() then
            storyRunCard:Set("Story Standby", "Waiting for higher-priority timed mode to finish...", "Warning")
            return
        end

        task.spawn(function()
            if StoryRemote then
                local ok, res = pcall(function()
                    return StoryRemote:InvokeServer("start", targetStage, storyDiffId)
                end)
                if ok and type(res) == "table" and not res.ok and res.msg then
                    storyRunCard:Set("Story Info", tostring(res.msg), "Warning")
                    Window:Notify({ Title = "Story Mode", Content = tostring(res.msg), Style = "Warning", Duration = 3 })
                end
            end
        end)
    end,
})

local lastStoryProgSig = ""

updateStoryStatus = function()
    local data = getLivePlayerData() or {}
    local prog = getStoryProg(data, storyDiffId)
    local starSum = 0
    for i = 1, #allStages do
        starSum = starSum + (tonumber(prog[i]) or 0)
    end

    local sig = tostring(storyWorld) .. ":" .. tostring(storyDiffId) .. ":" .. tostring(starSum)
    if sig ~= lastStoryProgSig then
        lastStoryProgSig = sig
        refreshChapterAndStageDropdowns(false)
    end

    -- Auto-refresh Heroes Team dropdown kalau player ubah slot tim di dalam game
    local _, newTeamSig = buildTeamSlotOptions()
    local fullTeamSig = newTeamSig .. ":" .. tostring(data.teamSlot)
    if fullTeamSig ~= lastTeamSig then
        lastTeamSig = fullTeamSig
        refreshTeamDropdown()
    end

    local heroStr, myPower, activeSlot = getTeamHeroesAndPower()
    local diffName = DIFF_ID_TO_NAME[storyDiffId] or "Normal"
    local activeStage, activeChap = resolveTargetStoryStage(data)

    local chTbl = allChapters[activeChap]
    local chName = (type(chTbl) == "table" and (chTbl.name or chTbl.title)) or ("Chapter " .. activeChap)
    local stTbl = allStages[activeStage]
    local stSub = ((activeStage - 1) % perChap) + 1
    local stName = (type(stTbl) == "table" and (stTbl.name or stTbl.title)) or ("Stage " .. stSub)

    local recPwr = getStoryRecPower(activeStage, storyDiffId)
    local stars = getStageStars(data, activeStage, storyDiffId)
    local chapStars, chapMaxStars = getChapterStars(data, activeChap, storyDiffId)
    local pwrStatus = (myPower >= recPwr) and "Ready" or (formatNum(recPwr - myPower) .. " Power Short")
    local bestTag = (storyUseBestChapter or storyUseBestStage) and " [Best]" or ""

    storyStageCard:Set(
        string.format("Ch.%d: %s (%s)", activeChap, tostring(chName), diffName),
        string.format(
            "Stage %d-%d%s: %s (%dâ˜…) â€¢ Map %d/%dâ˜…\nRec Power: %s â€¢ Yours: %s (%s)",
            activeChap, stSub, bestTag, tostring(stName), stars, chapStars, chapMaxStars,
            formatNum(recPwr), formatNum(myPower), pwrStatus
        ),
        (myPower >= recPwr) and "Success" or "Warning"
    )

    local slotLabel = (activeSlot == 5) and "PvP Team" or ("Team " .. tostring(activeSlot))
    storyTeamCard:Set(
        "Heroes (" .. slotLabel .. " â€¢ Speed x" .. combatSpeed .. ")",
        heroStr,
        "Default"
    )

    if autoStoryEnabled then
        storyRunCard:Set("Running Story", storyAutoMode .. " â€¢ Speed x" .. combatSpeed, "Success")
    end
end

task.spawn(function()
    while isAlive() do
        if shouldUpdateTab(FarmTab) then
            pcall(updateStoryStatus)
        end
        task.wait(2.2)
    end
end)

-- Fast Stage Clear: begitu layar STAGE CLEAR! muncul, tunggu 0.6s lalu langsung Next / Retry
local function isGuiActuallyVisible(inst)
    local cur = inst
    while cur and not cur:IsA("ScreenGui") do
        if cur:IsA("GuiObject") and not cur.Visible then return false end
        cur = cur.Parent
    end
    return cur and cur:IsA("ScreenGui") and cur.Enabled
end

task.spawn(function()
    local lastFastAdvance = 0
    while isAlive() do
        local wantLeaveStoryForOther = (not autoStoryEnabled) and (autoRaidEnabled or autoRushEnabled or isTimedModeRequestingYield())
        if (autoStoryEnabled or wantLeaveStoryForOther) and StoryRemote and (os.clock() - lastFastAdvance) >= 2.0 then
            local ui = scanCombatUiCached(0.15)
            if ui.storyEnded then
                lastFastAdvance = os.clock()
                if wantLeaveStoryForOther then
                    local timedYielding = isTimedModeRequestingYield()
                    pcall(function() StoryRemote:InvokeServer("leave") end)
                    clearAllPendingYields()
                    if (not timedYielding) and autoRaidEnabled and (not isTimedModeHoldingCombat()) and enterAndStartRaid then
                        task.wait(0.15)
                        enterAndStartRaid()
                    end
                else
                    task.wait(0.6)
                    if isTimedModeRequestingYield() then
                        pcall(function() StoryRemote:InvokeServer("leave") end)
                        clearAllPendingYields()
                    elseif autoStoryEnabled and not isTimedModeHoldingCombat() then
                        local action = (storyAutoMode == "Auto Repeat") and "retry" or "next"
                        pcall(function() StoryRemote:InvokeServer(action) end)
                    end
                end
            end
            task.wait(0.25)
        else
            task.wait(0.5)
        end
    end
end)

--// ------------------------------------------------------------
--// MODE 2: RAIDS
--// ------------------------------------------------------------
local RaidCtrlBox = FarmTab:CreateBox("Raids", "Full", {
    SubTab = "Raids",
    Status = "IDLE",
    SubStatus = "NORMAL",
})
local RaidStatusBox = RaidCtrlBox

local RAID_BOSS_FALLBACK_NAMES = {
    raid_gun = "Gun Devil",
    rb_golem = "Siege Golem",
    rb_twin  = "Twin Devils",
    rb_void  = "Void Lord",
    rb_skull = "Skull Knight",
}

local RAID_DIFF_NAME_TO_ID = { Normal = 1, Nightmare = 2, Abyss = 3 }
local RAID_DIFF_ID_TO_NAME = { [1] = "Normal", [2] = "Nightmare", [3] = "Abyss" }
local RAID_SCROLL_FALLBACK = { [1] = "2 Medium", [2] = "2 Large", [3] = "3 Large" }

local raidMode        = "Solo" -- "Solo" | "Create Party" | "Find Party"
local raidBossList    = {}
local raidBossNameToKey = {}
local raidBossKeyToName = {}

local function getRaidBossDisplayName(bKey)
    local bTbl = type(RaidMod.Bosses) == "table" and RaidMod.Bosses[bKey]
    if type(bTbl) == "table" and type(bTbl.name) == "string" and bTbl.name ~= "" then
        return bTbl.name
    end
    return RAID_BOSS_FALLBACK_NAMES[bKey] or tostring(bKey)
end

do
    local srcList = (type(RaidMod.List) == "table" and #RaidMod.List > 0) and RaidMod.List or { "raid_gun", "rb_golem", "rb_twin" }
    for _, bKey in ipairs(srcList) do
        local keyStr = (type(bKey) == "table") and (bKey.key or bKey.id) or tostring(bKey)
        local dName = getRaidBossDisplayName(keyStr)
        table.insert(raidBossList, dName)
        raidBossNameToKey[dName] = keyStr
        raidBossKeyToName[keyStr] = dName
    end
end

local raidBossKey       = raidBossNameToKey[raidBossList[1]] or "raid_gun"
local raidDiffId        = 1
local selectedPartyId   = nil
local raidPartyLabelMap = {}
local NO_PARTY_LABEL    = "No parties available right now"

local function formatRaidScrolls(diffTbl, diffId)
    if type(diffTbl) == "table" then
        local sc = diffTbl.scrolls or diffTbl.xpScrolls or diffTbl.scroll
        if type(sc) == "string" and sc ~= "" then return sc end
        if type(sc) == "table" then
            local cnt = sc.count or sc.qty or sc.n or sc[1]
            local kind = sc.kind or sc.name or sc.tier or sc[2]
            if cnt and kind then
                return tostring(cnt) .. " " .. tostring(kind)
            end
        end
    end
    return RAID_SCROLL_FALLBACK[diffId] or "2 Medium"
end

local function getRaidGuaranteedText(bKey, diffId)
    local parts = {}
    if type(RaidMod.MedalsOf) == "function" then
        local okM, res = pcall(RaidMod.MedalsOf, bKey, diffId)
        if okM and res ~= nil then
            if type(res) == "number" and res > 0 then
                table.insert(parts, tostring(res) .. " Medal" .. (res == 1 and "" or "s") .. " Guaranteed")
            elseif type(res) == "table" then
                local cnt = tonumber(res.count or res.amount or res.qty or res.medals) or 0
                if cnt > 0 then
                    table.insert(parts, tostring(cnt) .. " Medal" .. (cnt == 1 and "" or "s") .. " Guaranteed")
                elseif type(res.text) == "string" and res.text ~= "" then
                    table.insert(parts, res.text)
                elseif #res > 0 then
                    table.insert(parts, tostring(#res) .. " Medal" .. (#res == 1 and "" or "s") .. " Guaranteed")
                end
            end
        end
    end
    if #parts == 0 then return nil end
    return table.concat(parts, " â€¢ ")
end

local function getRaidBestDropsText(bKey)
    local bTbl = type(RaidMod.Bosses) == "table" and RaidMod.Bosses[bKey]
    local dropSet = type(bTbl) == "table" and bTbl.drops or nil

    local rawItems = {}
    if dropSet then
        if type(EquipMod.DropList) == "function" then
            local okL, list = pcall(EquipMod.DropList, dropSet)
            if okL and type(list) == "table" then rawItems = list end
        end
        if #rawItems == 0 and type(EquipMod.Lists) == "table" and type(EquipMod.Lists[dropSet]) == "table" then
            rawItems = EquipMod.Lists[dropSet]
        end
    end

    local EPIC_VAL   = tonumber(EquipMod.EPIC)
    local LEG_VAL    = tonumber(EquipMod.LEGENDARY)
    local MYTH_VAL   = tonumber(EquipMod.MYTHIC)
    local SEC_VAL    = tonumber(EquipMod.SECRET)
    local LIM_VAL    = tonumber(EquipMod.LIMITED)

    local buckets = { Secret = {}, Limited = {}, Mythic = {}, Legendary = {} }
    local seen = {}

    local function classifyAndAdd(itemIdOrTbl, forceTag)
        local def = nil
        local idKey = nil
        if type(itemIdOrTbl) == "string" then
            idKey = itemIdOrTbl
            if type(EquipMod.Def) == "function" then
                local okD, d = pcall(EquipMod.Def, itemIdOrTbl)
                if okD and type(d) == "table" then def = d end
            end
        elseif type(itemIdOrTbl) == "table" then
            def = itemIdOrTbl
            idKey = tostring(def.id or def.key or def.name or "")
            if (not def.name) and idKey ~= "" and type(EquipMod.Def) == "function" then
                local okD, d = pcall(EquipMod.Def, idKey)
                if okD and type(d) == "table" then def = d end
            end
        end

        local itemName = (type(def) == "table" and (def.name or def.title)) or idKey
        if not itemName or itemName == "" then return end
        itemName = tostring(itemName)

        local tag = forceTag
        if not tag and type(def) == "table" then
            local r = def.rarity or def.r or def.tier
            local isLim = (def.limited == true) or (type(EquipMod.IsLimited) == "function" and select(2, pcall(EquipMod.IsLimited, idKey)) == true)
            if def.secret == true or (SEC_VAL and r == SEC_VAL) or (type(r) == "string" and string.lower(r) == "secret") then
                tag = "Secret"
            elseif isLim or (LIM_VAL and r == LIM_VAL) or (type(r) == "string" and string.lower(r) == "limited") then
                tag = "Limited"
            elseif (MYTH_VAL and r == MYTH_VAL) or (type(r) == "string" and string.lower(r) == "mythic") then
                tag = "Mythic"
            elseif (LEG_VAL and r == LEG_VAL) or (type(r) == "string" and string.lower(r) == "legendary") then
                tag = "Legendary"
            elseif (EPIC_VAL and r == EPIC_VAL) or (type(r) == "string" and (string.lower(r) == "epic" or string.lower(r) == "rare" or string.lower(r) == "common")) then
                return -- Exclude Epic and below
            elseif type(r) == "number" then
                -- Fallback numeric rarity mapping when constants aren't exported:
                -- Common=1, Rare=2, Epic=3, Legendary=4, Mythic=5, Secret=6 (or 1=Epic,2=Leg,3=Mythic)
                if EPIC_VAL then
                    if r <= EPIC_VAL then return end
                    if r == EPIC_VAL + 1 then tag = "Legendary"
                    elseif r == EPIC_VAL + 2 then tag = "Mythic"
                    else tag = "Secret" end
                else
                    if r <= 1 then return
                    elseif r == 2 or r == 4 then tag = "Legendary"
                    elseif r == 3 or r == 5 then tag = "Mythic"
                    else tag = "Secret" end
                end
            end
        end

        if tag and buckets[tag] and not seen[tag .. ":" .. itemName] then
            seen[tag .. ":" .. itemName] = true
            table.insert(buckets[tag], itemName)
        end
    end

    -- Collect from boss drop list
    for _, entry in ipairs(rawItems) do
        classifyAndAdd(entry, nil)
    end
    for k, v in pairs(rawItems) do
        if type(k) ~= "number" then
            if type(v) == "table" then
                for _, sub in ipairs(v) do classifyAndAdd(sub, nil) end
            else
                classifyAndAdd(v, nil)
            end
        end
    end

    -- Always include SecretPiece for this boss
    if type(RaidMod.SecretPiece) == "table" and RaidMod.SecretPiece[bKey] then
        classifyAndAdd(RaidMod.SecretPiece[bKey], "Secret")
    end

    local lines = {}
    if #buckets.Secret > 0 then
        table.insert(lines, "[Secret] " .. table.concat(buckets.Secret, ", "))
    end
    if #buckets.Limited > 0 then
        table.insert(lines, "[Limited] " .. table.concat(buckets.Limited, ", "))
    end
    if #buckets.Mythic > 0 then
        table.insert(lines, "[Mythic] " .. table.concat(buckets.Mythic, ", "))
    end
    if #buckets.Legendary > 0 then
        table.insert(lines, "[Legendary] " .. table.concat(buckets.Legendary, ", "))
    end

    if #lines == 0 then
        return "Legendary / Mythic / Secret Boss Gear"
    end
    return table.concat(lines, "\n")
end

local raidPartyDropRef
local raidRefreshPartyBtn

local function scanServerRaidParties(notifyIfEmpty)
    raidPartyLabelMap = {}
    selectedPartyId = nil

    local rawList = {}
    if RaidRemote then
        local ok, res = pcall(function()
            return RaidRemote:InvokeServer("list")
        end)
        if ok and type(res) == "table" then
            if type(res.list) == "table" then
                rawList = res.list
            elseif type(res.parties) == "table" then
                rawList = res.parties
            elseif #res > 0 then
                rawList = res
            end
        end
    end

    local opts = {}
    for _, p in ipairs(rawList) do
        if type(p) == "table" and p.id ~= nil then
            local hostName = tostring(p.host or p.ownerName or p.leader or p.owner or "Player")
            local bName = getRaidBossDisplayName(p.boss or p.bossKey or "raid_gun")
            local dName = RAID_DIFF_ID_TO_NAME[tonumber(p.diff) or 1] or "Normal"
            local members = tonumber(p.count or p.players) or (type(p.members) == "table" and #p.members) or 1
            local maxP = tonumber(p.max or RaidMod.MaxParty) or 4
            local lbl = string.format("%s â€¢ %s (%s) [%d/%d]", hostName, bName, dName, members, maxP)
            table.insert(opts, lbl)
            raidPartyLabelMap[lbl] = p.id
        end
    end

    if #opts == 0 then
        opts = { NO_PARTY_LABEL }
        if raidPartyDropRef then raidPartyDropRef:Refresh(opts, NO_PARTY_LABEL) end
        if notifyIfEmpty then
            Window:Notify({
                Title = "Find Party",
                Content = "No active raid parties on this server right now.",
                Style = "Warning",
                Duration = 3,
            })
        end
        return 0
    end

    selectedPartyId = raidPartyLabelMap[opts[1]]
    if raidPartyDropRef then raidPartyDropRef:Refresh(opts, opts[1]) end
    return #opts
end

local function updatePartyControlsVisibility()
    local showFind = (raidMode == "Find Party")
    if raidPartyDropRef and type(raidPartyDropRef.SetVisible) == "function" then
        raidPartyDropRef:SetVisible(showFind)
    end
    if raidRefreshPartyBtn then
        pcall(function() raidRefreshPartyBtn.Visible = showFind end)
    end
end

-- 1) Raid Mode (Left 1)
RaidCtrlBox:CreateDropdown({
    Name = "Raid Mode",
    Options = { "Solo", "Create Party", "Find Party" },
    Default = "Solo",
    Column = "Left",
    Callback = function(opt)
        raidMode = opt
        updatePartyControlsVisibility()
        if opt == "Create Party" then
            task.spawn(function()
                if RaidRemote then
                    local ok, res = pcall(function()
                        return RaidRemote:InvokeServer("create", raidDiffId, raidBossKey)
                    end)
                    if ok and type(res) == "table" and res.ok == false and res.msg then
                        Window:Notify({ Title = "Create Party", Content = tostring(res.msg), Style = "Warning", Duration = 3 })
                    else
                        Window:Notify({
                            Title = "Party Created",
                            Content = string.format("Lobby created: %s (%s)", getRaidBossDisplayName(raidBossKey), RAID_DIFF_ID_TO_NAME[raidDiffId] or "Normal"),
                            Style = "Success",
                            Duration = 3,
                        })
                    end
                end
            end)
        elseif opt == "Find Party" then
            task.spawn(function()
                scanServerRaidParties(true)
            end)
        end
        if updateRaidStatus then updateRaidStatus() end
    end,
})

-- 1b) Dynamic Server Parties Dropdown + Refresh (Only visible in Find Party mode)
raidPartyDropRef = RaidCtrlBox:CreateDropdown({
    Name = "Server Parties",
    Options = { NO_PARTY_LABEL },
    Default = NO_PARTY_LABEL,
    FullWidth = true,
    Callback = function(opt)
        local pId = raidPartyLabelMap[opt]
        if not pId then
            Window:Notify({ Title = "Find Party", Content = "No active raid parties on this server right now.", Style = "Warning", Duration = 2.5 })
            return
        end
        selectedPartyId = pId
        task.spawn(function()
            if RaidRemote then
                local ok, res = pcall(function()
                    return RaidRemote:InvokeServer("join", pId)
                end)
                if ok and type(res) == "table" and res.ok == false and res.msg then
                    Window:Notify({ Title = "Join Party", Content = tostring(res.msg), Style = "Warning", Duration = 3 })
                else
                    Window:Notify({ Title = "Joined Party", Content = "Joined: " .. tostring(opt), Style = "Success", Duration = 3 })
                end
            end
        end)
    end,
})

raidRefreshPartyBtn = RaidCtrlBox:CreateButton({
    Name = "Refresh Server Parties",
    Style = "Default",
    FullWidth = true,
    Callback = function()
        local found = scanServerRaidParties(true)
        if found > 0 then
            Window:Notify({ Title = "Find Party", Content = "Found " .. found .. " active raid party(s)!", Style = "Success", Duration = 2.5 })
        end
    end,
})

-- Hide Find Party controls initially (default mode is Solo)
updatePartyControlsVisibility()

-- 2) Select Raid Boss (Left 2)
RaidCtrlBox:CreateDropdown({
    Name = "Select Raid Boss",
    Options = raidBossList,
    Default = raidBossList[1],
    Column = "Left",
    Callback = function(opt)
        raidBossKey = raidBossNameToKey[opt] or "raid_gun"
        if updateRaidStatus then updateRaidStatus() end
    end,
})

-- 3) Difficulty (Left 3)
RaidCtrlBox:CreateDropdown({
    Name = "Difficulty",
    Options = { "Normal", "Nightmare", "Abyss" },
    Default = "Normal",
    Column = "Left",
    Callback = function(opt)
        raidDiffId = RAID_DIFF_NAME_TO_ID[opt] or 1
        RaidCtrlBox:SetSubStatus(string.upper(opt), (raidDiffId == 1 and "Success") or (raidDiffId == 2 and "Warning") or "Accent")
        if updateRaidStatus then updateRaidStatus() end
    end,
})

-- 4) Heroes Team (Right 1) + Refresh Heroes Team directly underneath (Right 2)
raidTeamDropRef = RaidCtrlBox:CreateDropdown({
    Name = "Heroes Team",
    Options = initTeamOpts,
    Default = initTeamOpts[storyTeamSlot] or initTeamOpts[1],
    Column = "Right",
    Callback = function(opt)
        local info = teamLabelToSlot[opt]
        if not info then return end
        local data = getLivePlayerData() or {}
        local liveCount = getSlotHeroCount(data, info.slot)
        if liveCount == 0 then
            Window:Notify({ Title = "Empty Team Slot", Content = "That team slot has no heroes equipped!", Style = "Warning", Duration = 3 })
            refreshTeamDropdown()
            return
        end
        storyTeamSlot = info.slot
        if ClientUI and type(ClientUI.UseTeamSlot) == "function" then
            pcall(ClientUI.UseTeamSlot, storyTeamSlot)
        elseif TeamSlotRemote then
            pcall(function() TeamSlotRemote:FireServer(storyTeamSlot) end)
        end
        task.delay(0.3, function()
            refreshTeamDropdown()
            if updateStoryStatus then pcall(updateStoryStatus) end
            if updateRaidStatus then pcall(updateRaidStatus) end
        end)
    end,
})

RaidCtrlBox:CreateButton({
    Name = "Refresh Heroes Team",
    Style = "Default",
    Column = "Right",
    Callback = function()
        lastTeamSig = refreshTeamDropdown()
        if updateStoryStatus then pcall(updateStoryStatus) end
        if updateRaidStatus then pcall(updateRaidStatus) end
        Window:Notify({ Title = "Heroes Team", Content = "Team slots refreshed!", Style = "Success", Duration = 2 })
    end,
})

-- 5) Combat Speed x1 / x2 / x3 Pass (Right 3)
raidSpeedDropRef = RaidCtrlBox:CreateDropdown({
    Name = "Combat Speed",
    Options = COMBAT_SPEED_OPTS,
    Default = "x1 (Normal)",
    Column = "Right",
    Callback = function(opt)
        applyCombatSpeed(speedNumFromLabel(opt))
        if updateStoryStatus then updateStoryStatus() end
        if updateRaidStatus then updateRaidStatus() end
    end,
})

-- Right Box: Raids Live Status Cards
local raidBossCard  = RaidStatusBox:CreateStatus("Boss & Rewards", "Loading Raid...")
local raidDropsCard = RaidStatusBox:CreateStatus("Best Drops (Legendary - Secret)", "Scanning drops...")
local raidTeamCard  = RaidStatusBox:CreateStatus("Team Heroes", "Scanning team...")
local raidRunCard   = RaidStatusBox:CreateStatus("Raid Status", "Idle")

-- 6) Toggle Auto Raids
local raidToggleRef
raidToggleRef = RaidCtrlBox:CreateToggle({
    Name = "Auto Raids",
    Default = false,
    FullWidth = true,
    Callback = function(on)
        autoRaidEnabled = on
        RaidCtrlBox:SetHeaderStatus(on and "ON" or "IDLE", on and "Success" or "Default")
        if not on then
            if SettingRemote then pcall(function() SettingRemote:FireServer("raidAuto", false) end) end
            raidRunCard:Set("Raid Status", "Stopped", "Default")
            return
        end

        applyCombatSpeed(combatSpeed)
        -- Matikan raidAuto bawaan agar tidak bentrok dengan Instant Back -> Create -> Start
        if SettingRemote then
            pcall(function() SettingRemote:FireServer("raidAuto", false) end)
        end

        raidRunCard:Set(
            "Running Raids (" .. raidMode .. ")",
            getRaidBossDisplayName(raidBossKey) .. " â€¢ " .. (RAID_DIFF_ID_TO_NAME[raidDiffId] or "Normal") .. " â€¢ Speed x" .. combatSpeed,
            "Success"
        )

        if isTimedModeHoldingCombat() then
            raidRunCard:Set("Raids Standby", "Waiting for higher-priority timed mode to finish...", "Warning")
            return
        end

        task.spawn(function()
            if not RaidRemote then return end
            if raidMode == "Solo" or raidMode == "Create Party" then
                local okC, resC = pcall(function()
                    return RaidRemote:InvokeServer("create", raidDiffId, raidBossKey)
                end)
                if okC and type(resC) == "table" and resC.ok == false and resC.msg then
                    -- Jika sudah berada di dalam party, tetap coba start
                    if not string.find(string.lower(tostring(resC.msg)), "already") then
                        raidRunCard:Set("Raid Info", tostring(resC.msg), "Warning")
                        Window:Notify({ Title = "Raids", Content = tostring(resC.msg), Style = "Warning", Duration = 3 })
                    end
                end
                task.wait(0.25)
                if autoRaidEnabled then
                    local okS, resS = pcall(function()
                        return RaidRemote:InvokeServer("start")
                    end)
                    if okS and type(resS) == "table" and resS.ok == false and resS.msg then
                        raidRunCard:Set("Raid Info", tostring(resS.msg), "Warning")
                    end
                end
            elseif raidMode == "Find Party" then
                if not selectedPartyId then
                    scanServerRaidParties(false)
                end
                if selectedPartyId then
                    local okJ, resJ = pcall(function()
                        return RaidRemote:InvokeServer("join", selectedPartyId)
                    end)
                    if okJ and type(resJ) == "table" and resJ.ok == false and resJ.msg then
                        raidRunCard:Set("Find Party", tostring(resJ.msg), "Warning")
                        Window:Notify({ Title = "Find Party", Content = tostring(resJ.msg), Style = "Warning", Duration = 3 })
                    end
                else
                    raidRunCard:Set("Find Party", "No active parties found on this server", "Warning")
                    Window:Notify({ Title = "Find Party", Content = "No active raid parties on this server right now.", Style = "Warning", Duration = 3 })
                end
            end
        end)
    end,
})

updateRaidStatus = function()
    local data = getLivePlayerData() or {}
    local heroStr, myPower, activeSlot = getTeamHeroesAndPower()

    local bName = getRaidBossDisplayName(raidBossKey)
    local dName = RAID_DIFF_ID_TO_NAME[raidDiffId] or "Normal"
    local dTbl = (type(RaidMod.Diffs) == "table" and RaidMod.Diffs[raidDiffId]) or {}

    local bossLv = tonumber(dTbl.level) or (raidDiffId == 1 and 60 or (raidDiffId == 2 and 93 or 107))
    local recPwr = tonumber(dTbl.rec) or (raidDiffId == 1 and 20000 or (raidDiffId == 2 and 69000 or 135000))
    local gemsRw = tonumber(dTbl.gems) or (raidDiffId == 1 and 200 or (raidDiffId == 2 and 600 or 1500))
    local scrollsTxt = formatRaidScrolls(dTbl, raidDiffId)
    local pwrReady = myPower >= recPwr
    local pwrStatus = pwrReady and "Ready" or (formatNum(recPwr - myPower) .. " Power Short")

    local infoLines = {
        string.format("Boss Lv: %d â€¢ Gems: %s â€¢ XP Scrolls: %s", bossLv, formatNum(gemsRw), scrollsTxt),
        string.format("Rec Power: %s â€¢ Yours: %s (%s)", formatNum(recPwr), formatNum(myPower), pwrStatus),
    }

    local guaranteedTxt = getRaidGuaranteedText(raidBossKey, raidDiffId)
    if guaranteedTxt then
        table.insert(infoLines, "Guaranteed: " .. guaranteedTxt)
    end

    raidBossCard:Set(
        string.format("%s (%s)", bName, dName),
        table.concat(infoLines, "\n"),
        pwrReady and "Success" or "Warning"
    )

    raidDropsCard:Set(
        "Best Drops â€¢ " .. bName,
        getRaidBestDropsText(raidBossKey),
        "Default"
    )

    local slotLabel = (activeSlot == 5) and "PvP Team" or ("Team " .. tostring(activeSlot))
    raidTeamCard:Set(
        "Heroes (" .. slotLabel .. " â€¢ Speed x" .. combatSpeed .. ")",
        heroStr,
        "Default"
    )

    local wins = tonumber(data.raidWins) or 0
    if autoRaidEnabled then
        raidRunCard:Set(
            "Running Raids (" .. raidMode .. ")",
            string.format("%s (%s) â€¢ Raids Won: %s", bName, dName, formatNum(wins)),
            "Success"
        )
    else
        raidRunCard:Set(
            "Raid Status â€¢ " .. raidMode,
            string.format("Idle â€¢ Raids Won: %s", formatNum(wins)),
            "Default"
        )
    end
end

task.spawn(function()
    while isAlive() do
        if shouldUpdateTab(FarmTab) then
            pcall(updateRaidStatus)
        end
        task.wait(2.5)
    end
end)

-- Helper: cek apakah player sedang berada di dalam combat/layar Raid (cached!)
local function isCurrentlyInRaidUI()
    return scanCombatUiCached(0.1).inRaidNow == true
end

enterAndStartRaid = function()
    if not RaidRemote or not autoRaidEnabled or isTimedModeHoldingCombat() or isTimedModeRequestingYield() then return false end
    applyCombatSpeed(combatSpeed)
    if raidMode == "Solo" or raidMode == "Create Party" then
        -- 1x "create" langsung (tanpa ulang-ulang create di loop biar hemat round-trip!)
        local okC, resC = pcall(function() return RaidRemote:InvokeServer("create", raidDiffId, raidBossKey) end)
        for attempt = 1, 15 do
            if not autoRaidEnabled or isTimedModeHoldingCombat() or isTimedModeRequestingYield() then return false end
            local okS, resS = pcall(function() return RaidRemote:InvokeServer("start") end)
            if okS and type(resS) == "table" and resS.ok ~= false then
                return true
            end
            -- Hanya re-create kalau server bilang belum ada party/lobby
            local msgLow = string.lower(tostring(type(resS) == "table" and resS.msg or ""))
            if string.find(msgLow, "no party") or string.find(msgLow, "not in") or string.find(msgLow, "lobby") then
                pcall(function() RaidRemote:InvokeServer("create", raidDiffId, raidBossKey) end)
            end
            task.wait(0.08)
        end
        return false
    elseif raidMode == "Find Party" and selectedPartyId then
        pcall(function() RaidRemote:InvokeServer("join", selectedPartyId) end)
        return true
    end
    return false
end

-- Ultra-Fast Instant Raid Loop (adaptive poll + zero-GC visible-branch scanner!)
task.spawn(function()
    local lastFastRaid = 0
    local outOfRaidTicks = 0
    while isAlive() do
        local wantLeaveRaidForOther = (not autoRaidEnabled) and (autoStoryEnabled or autoRushEnabled or isTimedModeRequestingYield())
        if (autoRaidEnabled or wantLeaveRaidForOther) and (not isTimedModeHoldingCombat()) and RaidRemote then
            local ui = scanCombatUiCached(0.06)
            local raidEnded = ui.raidEnded
            local inRaidNow = ui.inRaidNow
            local raidWipedRevive = ui.raidWipedRevive

            if raidWipedRevive and (os.clock() - lastFastRaid) >= 1.2 then
                lastFastRaid = os.clock()
                outOfRaidTicks = 0
                if wantLeaveRaidForOther or isTimedModeRequestingYield() then
                    local timedYielding = isTimedModeRequestingYield()
                    if ReviveRemote then pcall(function() ReviveRemote:InvokeServer("giveup") end) end
                    task.wait(0.2)
                    pcall(function() RaidRemote:InvokeServer("back") end)
                    clearAllPendingYields()
                    if (not timedYielding) and wantLeaveRaidForOther and autoStoryEnabled and (not isTimedModeHoldingCombat()) and resumeBaseCombatMode then
                        task.wait(0.15)
                        resumeBaseCombatMode()
                    end
                elseif autoRaidEnabled and not isTimedModeHoldingCombat() then
                    local restarted = false
                    if ReviveRemote then
                        local okA, resA = pcall(function() return ReviveRemote:InvokeServer("again") end)
                        if okA and type(resA) == "table" and resA.ok then
                            restarted = true
                        end
                    end
                    if not restarted then
                        if ReviveRemote then pcall(function() ReviveRemote:InvokeServer("giveup") end) end
                        task.wait(0.2)
                        pcall(function() RaidRemote:InvokeServer("back") end)
                        enterAndStartRaid()
                    end
                end
            elseif raidEnded and (os.clock() - lastFastRaid) >= 1.2 then
                lastFastRaid = os.clock()
                outOfRaidTicks = 0
                if wantLeaveRaidForOther or isTimedModeRequestingYield() then
                    local timedYielding = isTimedModeRequestingYield()
                    pcall(function() RaidRemote:InvokeServer("back") end)
                    clearAllPendingYields()
                    if (not timedYielding) and wantLeaveRaidForOther and autoStoryEnabled and (not isTimedModeHoldingCombat()) and resumeBaseCombatMode then
                        task.wait(0.15)
                        resumeBaseCombatMode()
                    end
                elseif autoRaidEnabled and not isTimedModeHoldingCombat() and (raidMode == "Solo" or raidMode == "Create Party") then
                    pcall(function() RaidRemote:InvokeServer("back") end)
                    enterAndStartRaid()
                end
            elseif inRaidNow then
                outOfRaidTicks = 0
            elseif autoRaidEnabled and (not isTimedModeRequestingYield()) and (raidMode == "Solo" or raidMode == "Create Party") then
                -- Self-healing: jika di luar Raid > 1.0s (13 ticks x 0.08s), langsung tarik masuk lagi!
                outOfRaidTicks = outOfRaidTicks + 1
                if outOfRaidTicks >= 13 and (os.clock() - lastFastRaid) >= 1.5 then
                    outOfRaidTicks = 0
                    lastFastRaid = os.clock()
                    enterAndStartRaid()
                end
            end
            task.wait(0.08)
        else
            outOfRaidTicks = 0
            task.wait(0.35)
        end
    end
end)

resumeBaseCombatMode = function()
    if _G.__AetherTeardown or isTimedModeHoldingCombat() then return end
    applyCombatSpeed(combatSpeed)
    if autoRaidEnabled and RaidRemote then
        if SettingRemote then pcall(function() SettingRemote:FireServer("raidAuto", false) end) end
        task.spawn(function()
            enterAndStartRaid()
        end)
    elseif autoStoryEnabled and StoryRemote then
        local data = getLivePlayerData() or {}
        local targetStage = resolveTargetStoryStage(data)
        local modeVal = (storyAutoMode == "Auto Repeat") and "repeat" or true
        if SettingRemote then pcall(function() SettingRemote:FireServer("storyAuto", modeVal) end) end
        task.spawn(function()
            pcall(function() StoryRemote:InvokeServer("start", targetStage, storyDiffId) end)
        end)
    end
end

--// ------------------------------------------------------------
--// MODE 3: BOSS RUSH
--// ------------------------------------------------------------
local RushCtrlBox = FarmTab:CreateBox("Boss Rush", "Full", {
    SubTab = "Boss Rush",
    Status = "IDLE",
    SubStatus = "READY",
})
local RushStatusBox = RushCtrlBox

local rushListNames = {}
local rushNameToTbl = {}
local rushIdToTbl   = {}

do
    local srcRushes = (type(BossRushMod.Rushes) == "table" and #BossRushMod.Rushes > 0) and BossRushMod.Rushes or {
        { id = "bijuu", name = "TAILED BEAST RUSH", bosses = { 1,2,3,4,5,6,7,8,9,10 }, clear = { gems = 2500, ore = 200, crest = 10 } },
    }
    for _, r in ipairs(srcRushes) do
        if type(r) == "table" then
            local rId = tostring(r.id or "bijuu")
            local rName = tostring(r.name or "TAILED BEAST RUSH")
            table.insert(rushListNames, rName)
            rushNameToTbl[rName] = r
            rushIdToTbl[rId] = r
        end
    end
end

local selectedRushTbl  = rushNameToTbl[rushListNames[1]] or { id = "bijuu", name = "TAILED BEAST RUSH" }
local selectedRushId   = tostring(selectedRushTbl.id or "bijuu")
local rushActionMode   = "Auto Continue (Full 10/10)" -- or "Quit & Bank at Target Boss"
local rushBankAtBoss   = 5
local rushCurrentBoss  = 0

local function getRushTotalBosses(rTbl)
    if type(rTbl) == "table" and type(rTbl.bosses) == "table" and #rTbl.bosses > 0 then
        return #rTbl.bosses
    end
    return 10
end

local function getRushBestRun(data, rId)
    if type(data) ~= "table" then return 0 end
    if type(data.rush) == "table" then
        return tonumber(data.rush[rId]) or tonumber(data.rush.best) or 0
    elseif type(data.rush) == "number" then
        return data.rush
    end
    return 0
end

local function getRushRecPower(rTbl, bossIdx)
    if type(BossRushMod.RecPower) == "function" then
        local ok, v = pcall(BossRushMod.RecPower, rTbl, bossIdx or 1)
        if ok and type(v) == "number" then return v end
    end
    return 41500
end

local function getRushEggCooldown(data)
    if type(BossRushMod.RestLeft) == "function" then
        local ok, left = pcall(BossRushMod.RestLeft, type(data) == "table" and data.rushClearAt or nil, getServerNow())
        if ok and type(left) == "number" then return math.max(0, math.floor(left)) end
    end
    return 0
end

local rushBankBossDropRef
local function updateRushBankVisibility()
    local showBank = (rushActionMode == "Quit & Bank at Target Boss")
    if rushBankBossDropRef and type(rushBankBossDropRef.SetVisible) == "function" then
        rushBankBossDropRef:SetVisible(showBank)
    end
end

-- 1) Select Boss Rush (Left 1)
RushCtrlBox:CreateDropdown({
    Name = "Select Boss Rush",
    Options = rushListNames,
    Default = rushListNames[1],
    Column = "Left",
    Callback = function(opt)
        local r = rushNameToTbl[opt]
        if r then
            selectedRushTbl = r
            selectedRushId = tostring(r.id or "bijuu")
            if updateRushStatus then updateRushStatus() end
        end
    end,
})

-- 2) Auto Action After Win (Left 2)
RushCtrlBox:CreateDropdown({
    Name = "After Boss Win",
    Options = { "Auto Continue (Full 10/10)", "Quit & Bank at Target Boss" },
    Default = "Auto Continue (Full 10/10)",
    Column = "Left",
    Callback = function(opt)
        rushActionMode = opt
        updateRushBankVisibility()
        if autoRushEnabled and SettingRemote then
            local nativeAuto = (rushActionMode == "Auto Continue (Full 10/10)")
            pcall(function() SettingRemote:FireServer("opt", { "rushAuto", nativeAuto }) end)
        end
        if updateRushStatus then updateRushStatus() end
    end,
})

-- 3) Heroes Team (Right 1) + Refresh Heroes Team directly underneath (Right 2)
rushTeamDropRef = RushCtrlBox:CreateDropdown({
    Name = "Heroes Team",
    Options = initTeamOpts,
    Default = initTeamOpts[storyTeamSlot] or initTeamOpts[1],
    Column = "Right",
    Callback = function(opt)
        local info = teamLabelToSlot[opt]
        if not info then return end
        local data = getLivePlayerData() or {}
        local liveCount = getSlotHeroCount(data, info.slot)
        if liveCount == 0 then
            Window:Notify({ Title = "Empty Team Slot", Content = "That team slot has no heroes equipped!", Style = "Warning", Duration = 3 })
            refreshTeamDropdown()
            return
        end
        storyTeamSlot = info.slot
        if ClientUI and type(ClientUI.UseTeamSlot) == "function" then
            pcall(ClientUI.UseTeamSlot, storyTeamSlot)
        elseif TeamSlotRemote then
            pcall(function() TeamSlotRemote:FireServer(storyTeamSlot) end)
        end
        task.delay(0.3, function()
            refreshTeamDropdown()
            if updateStoryStatus then pcall(updateStoryStatus) end
            if updateRaidStatus then pcall(updateRaidStatus) end
            if updateRushStatus then pcall(updateRushStatus) end
        end)
    end,
})

RushCtrlBox:CreateButton({
    Name = "Refresh Heroes Team",
    Style = "Default",
    Column = "Right",
    Callback = function()
        lastTeamSig = refreshTeamDropdown()
        if updateStoryStatus then pcall(updateStoryStatus) end
        if updateRaidStatus then pcall(updateRaidStatus) end
        if updateRushStatus then pcall(updateRushStatus) end
        Window:Notify({ Title = "Heroes Team", Content = "Team slots refreshed!", Style = "Success", Duration = 2 })
    end,
})

-- 4) Combat Speed x1 / x2 / x3 Pass (Full-Width â€” zero empty gap!)
rushSpeedDropRef = RushCtrlBox:CreateDropdown({
    Name = "Combat Speed",
    Options = COMBAT_SPEED_OPTS,
    Default = "x1 (Normal)",
    FullWidth = true,
    Callback = function(opt)
        applyCombatSpeed(speedNumFromLabel(opt))
        if updateStoryStatus then updateStoryStatus() end
        if updateRaidStatus then updateRaidStatus() end
        if updateRushStatus then updateRushStatus() end
    end,
})

-- 4b) Target Boss to Bank (Full-Width, only visible in Quit & Bank mode)
local bankBossOpts = {}
for i = 1, 10 do table.insert(bankBossOpts, "Boss " .. i) end

rushBankBossDropRef = RushCtrlBox:CreateDropdown({
    Name = "Quit & Bank After",
    Options = bankBossOpts,
    Default = "Boss 5",
    FullWidth = true,
    Callback = function(opt)
        local n = tonumber(string.match(tostring(opt), "%d+"))
        if n then rushBankAtBoss = math.clamp(n, 1, 10) end
        if updateRushStatus then updateRushStatus() end
    end,
})
updateRushBankVisibility()

-- Right Box: Boss Rush Live Status Cards
local rushInfoCard = RushStatusBox:CreateStatus("Boss Rush & Power", "Loading Boss Rush...")
local rushTeamCard = RushStatusBox:CreateStatus("Team Heroes", "Scanning team...")
local rushRunCard  = RushStatusBox:CreateStatus("Rush Status", "Idle")

-- 5) Toggle Auto Boss Rush
local rushToggleRef
rushToggleRef = RushCtrlBox:CreateToggle({
    Name = "Auto Boss Rush",
    Default = false,
    FullWidth = true,
    Callback = function(on)
        autoRushEnabled = on
        RushCtrlBox:SetHeaderStatus(on and "ON" or "IDLE", on and "Success" or "Default")
        if not on then
            local wasHolding = rushPriorityActive or rushPendingYield
            rushPriorityActive = false
            rushPendingYield = false
            if SettingRemote then
                pcall(function() SettingRemote:FireServer("opt", { "rushAuto", false }) end)
            end
            rushCurrentBoss = 0
            rushRunCard:Set("Rush Status", "Stopped", "Default")
            if wasHolding and (autoRaidEnabled or autoStoryEnabled) and resumeBaseCombatMode then
                resumeBaseCombatMode()
            end
            return
        end

        applyCombatSpeed(combatSpeed)
        local nativeAuto = (rushActionMode == "Auto Continue (Full 10/10)")
        if SettingRemote then
            pcall(function() SettingRemote:FireServer("opt", { "rushAuto", nativeAuto }) end)
        end

        rushCurrentBoss = 0
        local modeDesc = nativeAuto and "Auto Continue (Full 10/10)" or ("Quit & Bank at Boss " .. rushBankAtBoss)
        local dataNow = getLivePlayerData() or {}
        local eggCdNow = getRushEggCooldown(dataNow)
        local hasBaseEndless = (autoRaidEnabled or autoStoryEnabled)

        if wbPriorityActive then
            rushRunCard:Set("Boss Rush Standby", "Waiting for World Boss to finish...", "Warning")
        elseif hasBaseEndless and eggCdNow > 0 then
            rushPriorityActive = false
            rushPendingYield = false
            rushRunCard:Set("Standby (60m CD)", "Egg CD: " .. formatDuration(eggCdNow) .. " â€¢ Raids/Story running", "Warning")
        elseif hasBaseEndless and eggCdNow <= 0 then
            rushPendingYield = true
            rushYieldStartedAt = os.clock()
            if SettingRemote and autoStoryEnabled then
                pcall(function() SettingRemote:FireServer("storyAuto", false) end)
            end
            rushRunCard:Set("Priority Queued", "Finishing current Raid/Story, then starting Boss Rush!", "Warning")
        else
            rushPriorityActive = true
            rushRunCard:Set("Running Boss Rush", modeDesc .. " â€¢ Speed x" .. combatSpeed, "Success")
            task.spawn(function()
                if RushRemote then
                    local ok, res = pcall(function()
                        return RushRemote:InvokeServer("start", selectedRushId)
                    end)
                    if ok and type(res) == "table" and res.ok == false and res.msg then
                        rushRunCard:Set("Boss Rush Info", tostring(res.msg), "Warning")
                        Window:Notify({ Title = "Boss Rush", Content = tostring(res.msg), Style = "Warning", Duration = 3 })
                    end
                end
            end)
        end
    end,
})

local function isCurrentlyInStoryOrRaidUI()
    return scanCombatUiCached(0.1).inStoryOrRaid == true
end

local function isCurrentlyInBossRushUI()
    return scanCombatUiCached(0.1).inBossRush == true
end

-- Boss Rush Priority Scheduler (Works seamlessly alongside Auto Raids & Auto Story!)
task.spawn(function()
    local outOfRushTicks = 0
    while isAlive() do
        task.wait(1.0)
        if autoRushEnabled and RushRemote and (not wbPriorityActive) and (not wbPendingYield) then
            local data = getLivePlayerData() or {}
            local eggCd = getRushEggCooldown(data)
            local hasBaseEndless = (autoRaidEnabled or autoStoryEnabled)

            if hasBaseEndless then
                if eggCd <= 0 then
                    if not rushPriorityActive then
                        if not rushPendingYield then
                            if isCurrentlyInStoryOrRaidUI() then
                                -- Sedang di tengah Raid/Story -> minta yield setelah clear!
                                rushPendingYield = true
                                rushYieldStartedAt = os.clock()
                                if SettingRemote and autoStoryEnabled then
                                    pcall(function() SettingRemote:FireServer("storyAuto", false) end)
                                end
                                rushRunCard:Set("Boss Rush Priority", "Beast Egg READY! Finishing current combat...", "Warning")
                                Window:Notify({
                                    Title = "Boss Rush Ready!",
                                    Content = "Finishing current Raid/Story, then switching to Boss Rush!",
                                    Style = "Warning",
                                    Duration = 3.5,
                                })
                            end
                        else
                            -- Jika sudah tidak di dalam Raid/Story UI (atau lewat 35s safety timeout), langsung lepas yield!
                            if (not isCurrentlyInStoryOrRaidUI()) or (os.clock() - rushYieldStartedAt) >= 35 then
                                rushPendingYield = false
                            end
                        end

                        -- Mulai Boss Rush begitu Raid/Story sudah keluar ke lobby!
                        if (not rushPendingYield) and (not isCurrentlyInStoryOrRaidUI()) then
                            applyCombatSpeed(combatSpeed)
                            local nativeAuto = (rushActionMode == "Auto Continue (Full 10/10)")
                            if SettingRemote then
                                pcall(function() SettingRemote:FireServer("opt", { "rushAuto", nativeAuto }) end)
                            end
                            local okS, resS = pcall(function() return RushRemote:InvokeServer("start", selectedRushId) end)
                            if okS and type(resS) == "table" and resS.ok ~= false then
                                rushPriorityActive = true
                                outOfRushTicks = 0
                                rushCurrentBoss = 0
                                rushRunCard:Set("ACTIVE PRIORITY â€” Boss Rush", "Clearing for Beast Egg â€¢ Speed x" .. combatSpeed, "Success")
                            end
                        end
                    else
                        -- Watchdog saat rushPriorityActive: jika sudah tidak di dalam Boss Rush UI > 4 detik
                        if isCurrentlyInBossRushUI() then
                            outOfRushTicks = 0
                        else
                            outOfRushTicks = outOfRushTicks + 1
                            if outOfRushTicks >= 4 then
                                outOfRushTicks = 0
                                local okS, resS = pcall(function() return RushRemote:InvokeServer("start", selectedRushId) end)
                                if not (okS and type(resS) == "table" and resS.ok ~= false) then
                                    -- Gagal start (mungkin sudah masuk CD) -> kembalikan ke Raids/Story!
                                    rushPriorityActive = false
                                    if resumeBaseCombatMode then resumeBaseCombatMode() end
                                end
                            end
                        end
                    end
                else
                    -- Sedang 60m cooldown -> pastikan tidak menahan Raids/Story!
                    local wasHolding = rushPriorityActive or rushPendingYield
                    rushPriorityActive = false
                    rushPendingYield = false
                    outOfRushTicks = 0
                    if wasHolding and resumeBaseCombatMode then
                        resumeBaseCombatMode()
                    end
                end
            else
                -- Standalone Boss Rush mode (tanpa Raids/Story)
                rushPendingYield = false
                if not rushPriorityActive then
                    rushPriorityActive = true
                end
            end
        else
            outOfRushTicks = 0
        end
    end
end)

-- Boss Rush Choice / Auto-Restart Watcher (uses shared cached scanner!)
task.spawn(function()
    local lastChoiceAct = 0
    local lastRestartAct = 0
    local lastRushDoneNotifyAt = 0
    while isAlive() do
        if autoRushEnabled and RushRemote and rushPriorityActive then
            local ui = scanCombatUiCached(0.15)
            local hasContinueBtn = ui.rushContinue
            local hasQuitBankBtn = ui.rushQuitBank
            local hasResultScreen = ui.rushResult
            local detectedBossNum = ui.rushBossNum

            -- Handle Choice Screen (Continue vs Quit & Bank)
            if (hasQuitBankBtn or hasContinueBtn) and (os.clock() - lastChoiceAct) >= 2.5 and (not wbPriorityActive) then
                lastChoiceAct = os.clock()
                rushCurrentBoss = detectedBossNum or (rushCurrentBoss + 1)
                task.wait(0.4)
                if wbPendingYield then
                    pcall(function() RushRemote:InvokeServer("quit") end)
                    task.wait(0.45)
                    pcall(function() RushRemote:InvokeServer("leave") end)
                    rushPriorityActive = false
                    rushPendingYield = false
                    wbPendingYield = false
                elseif autoRushEnabled and not wbPriorityActive then
                    if rushActionMode == "Quit & Bank at Target Boss" and rushCurrentBoss >= rushBankAtBoss then
                        pcall(function() RushRemote:InvokeServer("quit") end)
                    else
                        pcall(function() RushRemote:InvokeServer("continue") end)
                    end
                end
            -- Handle End / Result Screen -> Leave & Restart next run (or yield to World Boss / Raids when on 60m CD!)
            elseif hasResultScreen and (os.clock() - lastRestartAct) >= 3.0 and (not wbPriorityActive) then
                lastRestartAct = os.clock()
                rushCurrentBoss = 0
                task.wait(0.6)
                if wbPendingYield then
                    pcall(function() RushRemote:InvokeServer("leave") end)
                    rushPriorityActive = false
                    rushPendingYield = false
                    wbPendingYield = false
                elseif autoRushEnabled and not wbPriorityActive then
                    pcall(function() RushRemote:InvokeServer("leave") end)
                    task.wait(0.8)
                    local freshData = getLivePlayerData() or {}
                    local eggCdAfter = getRushEggCooldown(freshData)
                    local hasBaseEndless = (autoRaidEnabled or autoStoryEnabled)

                    if hasBaseEndless and eggCdAfter > 0 then
                        rushPriorityActive = false
                        rushPendingYield = false
                        rushRunCard:Set("Boss Rush Done (60m CD)", "Resuming Raids/Story until next Beast Egg!", "Success")
                        if (os.clock() - lastRushDoneNotifyAt) >= 30 then
                            lastRushDoneNotifyAt = os.clock()
                            Window:Notify({
                                Title = "Boss Rush Complete!",
                                Content = "Beast Egg on 60m cooldown â€” resuming Auto Raids / Story!",
                                Style = "Success",
                                Duration = 3.5,
                            })
                        end
                        if resumeBaseCombatMode then resumeBaseCombatMode() end
                    elseif autoRushEnabled and (not wbPendingYield) and (not wbPriorityActive) then
                        pcall(function() RushRemote:InvokeServer("start", selectedRushId) end)
                    end
                end
            end
            task.wait(0.45)
        else
            task.wait(0.8)
        end
    end
end)

updateRushStatus = function()
    local data = getLivePlayerData() or {}
    local heroStr, myPower, activeSlot = getTeamHeroesAndPower()

    local rName = tostring(selectedRushTbl.name or "TAILED BEAST RUSH")
    local totalB = getRushTotalBosses(selectedRushTbl)
    local bestRun = getRushBestRun(data, selectedRushId)
    local recPwr = getRushRecPower(selectedRushTbl, 1)
    local pwrReady = myPower >= recPwr
    local pwrStatus = pwrReady and "Ready" or (formatNum(recPwr - myPower) .. " Power Short")

    local eggCd = getRushEggCooldown(data)
    local eggTxt = (eggCd <= 0) and "READY! (Available Now)" or ("Cooldown: " .. formatDuration(eggCd))
    RushCtrlBox:SetSubStatus(eggCd <= 0 and "EGG READY" or formatDuration(eggCd), eggCd <= 0 and "Success" or "Warning")

    local clearTxt = formatRewardDesc(selectedRushTbl.clear)

    rushInfoCard:Set(
        string.format("%s (Best: %d / %d)", rName, bestRun, totalB),
        string.format(
            "Rec Power: %s â€¢ Yours: %s (%s)\nFirst Clear: %s\nBeast Egg (1x/hr): %s",
            formatNum(recPwr), formatNum(myPower), pwrStatus, clearTxt, eggTxt
        ),
        pwrReady and "Success" or "Warning"
    )

    local slotLabel = (activeSlot == 5) and "PvP Team" or ("Team " .. tostring(activeSlot))
    rushTeamCard:Set(
        "Heroes (" .. slotLabel .. " â€¢ Speed x" .. combatSpeed .. ")",
        heroStr,
        "Default"
    )

    local modeShort = (rushActionMode == "Auto Continue (Full 10/10)")
        and "Auto Continue (10/10)"
        or ("Quit & Bank at Boss " .. rushBankAtBoss)
    if autoRushEnabled then
        if wbPriorityActive or wbPendingYield then
            rushRunCard:Set("Paused (World Boss Priority)", "Resumes automatically after World Boss", "Warning")
        elseif (autoRaidEnabled or autoStoryEnabled) and eggCd > 0 and not rushPriorityActive then
            rushRunCard:Set("Standby (60m Egg CD)", "Raids/Story active â€¢ Next in " .. formatDuration(eggCd), "Warning")
        else
            rushRunCard:Set("Running Boss Rush", modeShort .. " â€¢ Speed x" .. combatSpeed, "Success")
        end
    else
        rushRunCard:Set("Rush Status", "Idle â€¢ " .. modeShort, "Default")
    end
end

task.spawn(function()
    while isAlive() do
        if shouldUpdateTab(FarmTab) then
            pcall(updateRushStatus)
        end
        task.wait(2.5)
    end
end)

-- Forward declarations for Mode 5 (Elemental Rush) used by World Boss Priority Auto-Resume
local autoElemEnabled = false
local elemBossKey     = "er_puck"
local getElemWinsLeft

--// ------------------------------------------------------------
--// MODE 4: WORLD BOSS (Priority Interrupt + Auto-Resume)
--// ------------------------------------------------------------
local function initWorldBossMode()
local WbCtrlBox = FarmTab:CreateBox("World Boss", "Full", {
    SubTab = "World Boss",
    Status = "IDLE",
    SubStatus = "WAIT",
})
local WbStatusBox = WbCtrlBox

local WB_STOP_TARGETS = {
    ["Fight Until Defeated"]     = 0,
    ["Stop at 1 Bag (500K Dmg)"] = 500000,
    ["Stop at 2 Bags (5M Dmg)"]  = 5000000,
    ["Stop at 3 Bags (25M Dmg)"] = 25000000,
    ["Stop at 4 Bags (100M Dmg)"] = 100000000,
    ["Stop at 5 Bags (250M Dmg)"] = 250000000,
}

local autoWbEnabled     = false
local wbPriorityEnabled = true -- Priority Interrupt + Auto-Resume
local wbStopOption      = "Fight Until Defeated"
local wbDefeatedEpoch   = nil
local wbStateText       = "Idle"

local function getWbEpoch(now)
    if type(WorldBossMod.Epoch) == "function" then
        local ok, ep = pcall(WorldBossMod.Epoch, now)
        if ok and type(ep) == "number" then return ep end
    end
    local every = tonumber(WorldBossMod.Every) or 21600
    return math.floor(now / every)
end

local function isWbLiveNow(now)
    if type(WorldBossMod.Up) == "function" then
        local ok, up = pcall(WorldBossMod.Up, now)
        if ok then return up == true end
    end
    return false
end

local function getWbNextIn(now)
    if type(WorldBossMod.NextIn) == "function" then
        local ok, sec = pcall(WorldBossMod.NextIn, now)
        if ok and type(sec) == "number" then return math.max(0, math.floor(sec)) end
    end
    return 0
end

local function getWbLeavesIn(now)
    if type(WorldBossMod.LeavesIn) == "function" then
        local ok, sec = pcall(WorldBossMod.LeavesIn, now)
        if ok and type(sec) == "number" then return math.max(0, math.floor(sec)) end
    end
    return 0
end

local function getWbMyDamageAndBags(data)
    local dmg = (type(data) == "table" and type(data.wb) == "table" and tonumber(data.wb.dmg)) or 0
    local bags = 0
    if type(WorldBossMod.BagsFor) == "function" then
        local ok, b = pcall(WorldBossMod.BagsFor, dmg)
        if ok and type(b) == "number" then bags = b end
    else
        local bagAt = type(WorldBossMod.BagAt) == "table" and WorldBossMod.BagAt or { 500000, 5000000, 25000000, 100000000, 250000000 }
        for _, req in ipairs(bagAt) do
            if dmg >= req then bags = bags + 1 end
        end
    end
    local storedBags = (type(data) == "table" and tonumber(data.wbBags)) or 0
    return dmg, bags, storedBags
end

local function hasOtherCombatModeEnabled()
    return autoStoryEnabled or autoRaidEnabled or autoRushEnabled or autoElemEnabled
end

local function pauseOtherNativeAutos()
    if not SettingRemote then return end
    if autoStoryEnabled then pcall(function() SettingRemote:FireServer("storyAuto", false) end) end
    if autoRaidEnabled then pcall(function() SettingRemote:FireServer("raidAuto", false) end) end
    if autoRushEnabled then pcall(function() SettingRemote:FireServer("opt", { "rushAuto", false }) end) end
end

local function exitLingeringCombatModesForWb()
    if isCurrentlyInBossRushUI() and RushRemote then
        pcall(function() RushRemote:InvokeServer("quit") end)
        task.wait(0.35)
        pcall(function() RushRemote:InvokeServer("leave") end)
        task.wait(0.3)
    end
    if isCurrentlyInStoryOrRaidUI() then
        if RaidRemote then pcall(function() RaidRemote:InvokeServer("back") end) end
        if StoryRemote then pcall(function() StoryRemote:InvokeServer("leave") end) end
        task.wait(0.3)
    end
    rushPriorityActive = false
    rushPendingYield = false
    elemPriorityActive = false
    elemPendingYield = false
end

local function resumeOtherCombatMode()
    if _G.__AetherTeardown then return end
    applyCombatSpeed(combatSpeed)
    rushPriorityActive = false
    rushPendingYield = false
    elemPriorityActive = false
    elemPendingYield = false

    local data = getLivePlayerData() or {}
    local eggCd = getRushEggCooldown(data)

    -- Exact Priority Hierarchy: Boss Rush (if Egg ready) > Elemental Rush (if wins/keys left) > Raids / Story
    if autoRushEnabled and RushRemote and (eggCd <= 0 or not (autoRaidEnabled or autoStoryEnabled)) then
        local nativeAuto = (rushActionMode == "Auto Continue (Full 10/10)")
        if SettingRemote then pcall(function() SettingRemote:FireServer("opt", { "rushAuto", nativeAuto }) end) end
        rushPriorityActive = true
        task.spawn(function()
            pcall(function() RushRemote:InvokeServer("start", selectedRushId) end)
        end)
        Window:Notify({ Title = "World Boss Done", Content = "Resuming Auto Boss Rush!", Style = "Success", Duration = 3 })
    elseif autoElemEnabled and ElemRemote then
        local winsLeft = getElemWinsLeft(data, elemBossKey)
        local elemKeys = tonumber(data.elemKeys) or 0
        if winsLeft > 0 or elemKeys > 0 then
            elemPriorityActive = true
            task.spawn(function()
                pcall(function() ElemRemote:InvokeServer("start", elemBossKey) end)
            end)
            Window:Notify({ Title = "World Boss Done", Content = "Resuming Auto Elemental Rush!", Style = "Success", Duration = 3 })
            return
        end
        if resumeBaseCombatMode then resumeBaseCombatMode() end
    elseif autoRaidEnabled or autoStoryEnabled then
        if resumeBaseCombatMode then resumeBaseCombatMode() end
        Window:Notify({
            Title = "World Boss Done",
            Content = autoRaidEnabled and "Resuming Auto Raids!" or "Resuming Auto Story Mode!",
            Style = "Success",
            Duration = 3,
        })
    end
end

-- 1) Priority Mode (Left 1)
WbCtrlBox:CreateDropdown({
    Name = "Priority Mode",
    Options = { "Priority Interrupt (Auto-Resume)", "Standalone Only" },
    Default = "Priority Interrupt (Auto-Resume)",
    Column = "Left",
    Callback = function(opt)
        wbPriorityEnabled = (opt == "Priority Interrupt (Auto-Resume)")
        if updateWbStatus then updateWbStatus() end
    end,
})

-- 2) Stop Condition (Left 2)
WbCtrlBox:CreateDropdown({
    Name = "Stop Condition",
    Options = {
        "Fight Until Defeated",
        "Stop at 1 Bag (500K Dmg)",
        "Stop at 2 Bags (5M Dmg)",
        "Stop at 3 Bags (25M Dmg)",
        "Stop at 4 Bags (100M Dmg)",
        "Stop at 5 Bags (250M Dmg)",
    },
    Default = "Fight Until Defeated",
    Column = "Left",
    Callback = function(opt)
        wbStopOption = opt
        if updateWbStatus then updateWbStatus() end
    end,
})

-- 3) Heroes Team (Right 1) + Refresh Heroes Team directly underneath (Right 2)
wbTeamDropRef = WbCtrlBox:CreateDropdown({
    Name = "Heroes Team",
    Options = initTeamOpts,
    Default = initTeamOpts[storyTeamSlot] or initTeamOpts[1],
    Column = "Right",
    Callback = function(opt)
        local info = teamLabelToSlot[opt]
        if not info then return end
        local data = getLivePlayerData() or {}
        local liveCount = getSlotHeroCount(data, info.slot)
        if liveCount == 0 then
            Window:Notify({ Title = "Empty Team Slot", Content = "That team slot has no heroes equipped!", Style = "Warning", Duration = 3 })
            refreshTeamDropdown()
            return
        end
        storyTeamSlot = info.slot
        if ClientUI and type(ClientUI.UseTeamSlot) == "function" then
            pcall(ClientUI.UseTeamSlot, storyTeamSlot)
        elseif TeamSlotRemote then
            pcall(function() TeamSlotRemote:FireServer(storyTeamSlot) end)
        end
        task.delay(0.3, function()
            refreshTeamDropdown()
            if updateStoryStatus then pcall(updateStoryStatus) end
            if updateRaidStatus then pcall(updateRaidStatus) end
            if updateRushStatus then pcall(updateRushStatus) end
            if updateWbStatus then pcall(updateWbStatus) end
        end)
    end,
})

WbCtrlBox:CreateButton({
    Name = "Refresh Heroes Team",
    Style = "Default",
    Column = "Right",
    Callback = function()
        lastTeamSig = refreshTeamDropdown()
        if updateStoryStatus then pcall(updateStoryStatus) end
        if updateRaidStatus then pcall(updateRaidStatus) end
        if updateRushStatus then pcall(updateRushStatus) end
        if updateWbStatus then pcall(updateWbStatus) end
        Window:Notify({ Title = "Heroes Team", Content = "Team slots refreshed!", Style = "Success", Duration = 2 })
    end,
})

-- 4) Combat Speed x1 / x2 / x3 Pass (Full-Width â€” zero empty gap!)
wbSpeedDropRef = WbCtrlBox:CreateDropdown({
    Name = "Combat Speed",
    Options = COMBAT_SPEED_OPTS,
    Default = "x1 (Normal)",
    FullWidth = true,
    Callback = function(opt)
        applyCombatSpeed(speedNumFromLabel(opt))
        if updateStoryStatus then updateStoryStatus() end
        if updateRaidStatus then updateRaidStatus() end
        if updateRushStatus then updateRushStatus() end
        if updateWbStatus then updateWbStatus() end
        if updateElemStatus then updateElemStatus() end
    end,
})

-- Right Box: World Boss Live Status Cards
local wbScheduleCard = WbStatusBox:CreateStatus("Abyssal Devil Schedule", "Loading World Boss...")
local wbDamageCard   = WbStatusBox:CreateStatus("Damage & Loot Bags", "Reading damage...")
local wbTeamCard     = WbStatusBox:CreateStatus("Team Heroes", "Scanning team...")
local wbRunCard      = WbStatusBox:CreateStatus("Priority Status", "Idle")

-- 5) Toggle Auto World Boss
local wbToggleRef
wbToggleRef = WbCtrlBox:CreateToggle({
    Name = "Auto World Boss",
    Default = false,
    FullWidth = true,
    Callback = function(on)
        autoWbEnabled = on
        WbCtrlBox:SetHeaderStatus(on and "ON" or "IDLE", on and "Success" or "Default")
        if not on then
            local wasPriority = wbPriorityActive or wbPendingYield
            wbPendingYield = false
            wbPriorityActive = false
            wbStateText = "Stopped"
            wbRunCard:Set("Priority Status", "Stopped", "Default")
            if wasPriority and hasOtherCombatModeEnabled() then
                resumeOtherCombatMode()
            end
            return
        end
        wbStateText = "Monitoring World Boss schedule..."
        if updateWbStatus then updateWbStatus() end
    end,
})

-- World Boss Priority Scheduler & Auto-Fight Loop
task.spawn(function()
    local yieldStartedAt = 0
    while isAlive() do
        task.wait(1.5)
        if autoWbEnabled and WorldBossRemote then
            local now = getServerNow()
            local curEpoch = getWbEpoch(now)
            local liveNow = isWbLiveNow(now)
            local data = getLivePlayerData() or {}
            local myDmg = getWbMyDamageAndBags(data)
            local targetDmg = WB_STOP_TARGETS[wbStopOption] or 0
            local targetReached = (targetDmg > 0 and myDmg >= targetDmg)

            if liveNow and wbDefeatedEpoch ~= curEpoch and not targetReached then
                -- Phase 1: If another mode is running and we haven't taken priority yet, gracefully yield after current combat finishes
                if not wbPriorityActive then
                    local inOtherCombatNow = isCurrentlyInStoryOrRaidUI() or isCurrentlyInBossRushUI()
                    if wbPriorityEnabled and hasOtherCombatModeEnabled() and inOtherCombatNow then
                        if not wbPendingYield then
                            wbPendingYield = true
                            yieldStartedAt = os.clock()
                            pauseOtherNativeAutos()
                            wbStateText = "World Boss LIVE! Finishing current combat first..."
                            Window:Notify({
                                Title = "World Boss Spawned!",
                                Content = "Finishing current combat, then switching to World Boss!",
                                Style = "Warning",
                                Duration = 4,
                            })
                        else
                            -- Wait until current combat watcher clears wbPendingYield, OR max 20s safety timeout
                            local waited = os.clock() - yieldStartedAt
                            if waited >= 20 then
                                exitLingeringCombatModesForWb()
                                wbPendingYield = false
                            end
                        end
                    else
                        -- Not in any other combat UI -> no need to wait, enter World Boss immediately!
                        wbPendingYield = false
                    end

                    -- Once yield is cleared (combat finished!), take full priority
                    if not wbPendingYield then
                        exitLingeringCombatModesForWb()
                        wbPriorityActive = true
                        applyCombatSpeed(combatSpeed)
                        wbStateText = "ACTIVE PRIORITY â€” Fighting Abyssal Devil!"
                        Window:Notify({
                            Title = "World Boss Priority",
                            Content = "Entering Abyssal Devil fight!",
                            Style = "Success",
                            Duration = 3,
                        })
                    end
                end

                -- Phase 2: Actively fight World Boss until Defeated / Escaped / Target Dmg reached
                if wbPriorityActive then
                    -- Detect "YOUR TEAM FELL" / "TIME!" / "FIGHT AGAIN" result screen via cached scanner
                    local sawResultScreen = scanCombatUiCached(0.2).wbResult == true

                    local actionToSend = sawResultScreen and "again" or "fight"
                    if sawResultScreen then
                        wbStateText = "Team fell â€” sending FIGHT AGAIN..."
                    end

                    local okF, resF = pcall(function()
                        return WorldBossRemote:InvokeServer(actionToSend)
                    end)

                    -- If "again" wasn't accepted (e.g. already back in lobby), try "fight"
                    if sawResultScreen and (not okF or (type(resF) == "table" and resF.ok == false)) then
                        local msgA = string.lower(tostring(type(resF) == "table" and resF.msg or ""))
                        if not (string.find(msgA, "defeat") or string.find(msgA, "dead") or string.find(msgA, "gone") or string.find(msgA, "escap") or string.find(msgA, "not up") or string.find(msgA, "ended")) then
                            okF, resF = pcall(function()
                                return WorldBossRemote:InvokeServer("fight")
                            end)
                        end
                    end

                    if okF and type(resF) == "table" and resF.ok == false then
                        local msgLow = string.lower(tostring(resF.msg or ""))
                        if string.find(msgLow, "defeat") or string.find(msgLow, "dead") or string.find(msgLow, "gone") or string.find(msgLow, "escap") or string.find(msgLow, "not up") or string.find(msgLow, "ended") then
                            pcall(function() WorldBossRemote:InvokeServer("quit") end)
                            wbDefeatedEpoch = curEpoch
                            wbPriorityActive = false
                            wbPendingYield = false
                            wbStateText = "World Boss Defeated! Waiting next spawn..."
                            if wbPriorityEnabled and hasOtherCombatModeEnabled() then
                                resumeOtherCombatMode()
                            end
                        elseif string.find(msgLow, "already") or string.find(msgLow, "leave") or string.find(msgLow, "rush") or string.find(msgLow, "raid") or string.find(msgLow, "story") or string.find(msgLow, "busy") then
                            exitLingeringCombatModesForWb()
                        end
                    elseif okF and type(resF) == "table" and resF.ok == true then
                        wbStateText = "ACTIVE PRIORITY â€” Fighting Abyssal Devil!"
                    end
                    task.wait(0.8)
                end
            else
                -- World Boss is NOT live OR already defeated / target reached
                if wbPriorityActive or wbPendingYield then
                    pcall(function() WorldBossRemote:InvokeServer("quit") end)
                    wbPriorityActive = false
                    wbPendingYield = false
                    if targetReached then
                        wbDefeatedEpoch = curEpoch
                        wbStateText = "Target Damage Reached! Resuming other mode..."
                    else
                        wbStateText = "World Boss Ended! Resuming other mode..."
                    end
                    if wbPriorityEnabled and hasOtherCombatModeEnabled() then
                        resumeOtherCombatMode()
                    end
                else
                    wbStateText = hasOtherCombatModeEnabled()
                        and "Standby (Other mode running â€¢ Priority Ready)"
                        or "Standby â€¢ Waiting for next World Boss spawn"
                end
            end
        end
    end
end)

updateWbStatus = function()
    local data = getLivePlayerData() or {}
    local now = getServerNow()
    local curEpoch = getWbEpoch(now)
    local liveNow = isWbLiveNow(now)
    local heroStr, _, activeSlot = getTeamHeroesAndPower()
    local dmg, bags, storedBags = getWbMyDamageAndBags(data)
    local bossName = tostring(WorldBossMod.Name or "ABYSSAL DEVIL")

    if liveNow and wbDefeatedEpoch ~= curEpoch then
        local leavesIn = getWbLeavesIn(now)
        WbCtrlBox:SetSubStatus("LIVE!", "Success")
        wbScheduleCard:Set(
            bossName .. " â€¢ LIVE NOW!",
            "Leaves In: " .. formatDuration(leavesIn) .. "\nGlobal HP: " .. formatNum(WorldBossMod.Hp or 35000000000),
            "Success"
        )
    else
        local nextIn = getWbNextIn(now)
        WbCtrlBox:SetSubStatus(formatDuration(nextIn), "Default")
        wbScheduleCard:Set(
            bossName .. " â€¢ " .. (liveNow and "DEFEATED" or "COOLDOWN"),
            "Next World Boss In: " .. formatDuration(nextIn) .. "\nSpawns every 6h â€¢ Stays 1h",
            "Default"
        )
    end

    local bagAt = type(WorldBossMod.BagAt) == "table" and WorldBossMod.BagAt or { 500000, 5000000, 25000000, 100000000, 250000000 }
    local nextMilestone = "MAX (5/5 Bags)"
    for i, req in ipairs(bagAt) do
        if dmg < req then
            nextMilestone = string.format("Bag #%d at %s Dmg", i, formatNum(req))
            break
        end
    end

    wbDamageCard:Set(
        string.format("Damage: %s â€¢ Bags: %d/5", formatNum(dmg), bags),
        string.format("Next Milestone: %s\nUnopened WB Bags: %d", nextMilestone, storedBags),
        bags > 0 and "Success" or "Default"
    )

    local slotLabel = (activeSlot == 5) and "PvP Team" or ("Team " .. tostring(activeSlot))
    wbTeamCard:Set(
        "Heroes (" .. slotLabel .. " â€¢ Speed x" .. combatSpeed .. ")",
        heroStr,
        "Default"
    )

    local prioTag = wbPriorityEnabled and "Priority ON" or "Standalone"
    if autoWbEnabled then
        wbRunCard:Set(
            "Auto World Boss (" .. prioTag .. ")",
            wbStateText .. "\nRule: " .. wbStopOption,
            wbPriorityActive and "Success" or (wbPendingYield and "Warning" or "Default")
        )
    else
        wbRunCard:Set("Priority Status", "Idle â€¢ " .. prioTag, "Default")
    end
end

task.spawn(function()
    while isAlive() do
        if shouldUpdateTab(FarmTab) then
            pcall(updateWbStatus)
        end
        task.wait(2.5)
    end
end)
end
initWorldBossMode()

--// ------------------------------------------------------------
--// MODE 5: ELEMENTAL RUSH
--// ------------------------------------------------------------
local function initElemRushMode()
local ElemCtrlBox = FarmTab:CreateBox("Elemental Rush", "Full", {
    SubTab = "Elem Rush",
    Status = "IDLE",
    SubStatus = "3/3",
})
local ElemStatusBox = ElemCtrlBox

local ELEM_BOSS_META = {
    er_puck    = { name = "Puck",          bossElem = "Water",  needElem = "Nature" },
    er_ifrit   = { name = "Ifrit",         bossElem = "Fire",   needElem = "Water"  },
    er_adam    = { name = "Adam",          bossElem = "Light",  needElem = "Dark"   },
    er_guanyin = { name = "Guanyin",       bossElem = "Nature", needElem = "Fire"   },
    er_statue  = { name = "Statue of God", bossElem = "Dark",   needElem = "Light"  },
}

local elemBossOptions   = {}
local elemLabelToKey    = {}
local elemKeyToLabel    = {}

local function getElemBossInfo(bKey)
    local bTbl = type(ElemRushMod.Bosses) == "table" and ElemRushMod.Bosses[bKey] or {}
    local meta = ELEM_BOSS_META[bKey] or { name = tostring(bKey), bossElem = "Element", needElem = "Counter" }
    local dName = (type(bTbl.name) == "string" and bTbl.name ~= "") and bTbl.name or meta.name
    local domainName = (type(bTbl.domain) == "table" and type(bTbl.domain.name) == "string") and bTbl.domain.name or "Elemental Domain"
    return {
        key = bKey,
        name = dName,
        bossElem = meta.bossElem,
        needElem = meta.needElem,
        domain = domainName,
        raw = bTbl,
    }
end

do
    local srcList = (type(ElemRushMod.List) == "table" and #ElemRushMod.List > 0)
        and ElemRushMod.List
        or { "er_puck", "er_ifrit", "er_adam", "er_guanyin", "er_statue" }
    for _, bKey in ipairs(srcList) do
        local keyStr = tostring(bKey)
        local info = getElemBossInfo(keyStr)
        local lbl = string.format("%s (%s â€¢ Need %s)", info.name, info.bossElem, info.needElem)
        table.insert(elemBossOptions, lbl)
        elemLabelToKey[lbl] = keyStr
        elemKeyToLabel[keyStr] = lbl
    end
end

elemBossKey     = elemLabelToKey[elemBossOptions[1]] or "er_puck"
autoElemEnabled = false
local elemTeamDropRef
local elemSlotLabelToIdx = {}

local function getElemBossSlot(data, bKey)
    if type(ElemRushMod.SlotOf) == "function" then
        local ok, s = pcall(ElemRushMod.SlotOf, data, bKey)
        if ok and type(s) == "number" then return math.clamp(s, 1, 5) end
    end
    return 1
end

local function getElemBossTeamAndOk(data, bKey)
    local slotIdx = getElemBossSlot(data, bKey)
    local teamList = nil
    if type(ElemRushMod.TeamOf) == "function" then
        local okT, t = pcall(ElemRushMod.TeamOf, data, bKey)
        if okT and type(t) == "table" then teamList = t end
    end
    if type(teamList) ~= "table" then
        local teams = type(data) == "table" and type(data.teams) == "table" and data.teams or {}
        teamList = type(teams[slotIdx]) == "table" and teams[slotIdx] or {}
    end

    local isOk, reason = false, "Team not configured"
    if type(ElemRushMod.TeamOk) == "function" then
        local okCheck, resOk, resReason = pcall(ElemRushMod.TeamOk, data, bKey, ElementsMod, teamList)
        if okCheck then
            isOk = (resOk == true)
            reason = (resReason ~= nil and tostring(resReason) ~= "") and tostring(resReason) or (isOk and "Valid Element Team" or "Wrong Element in Team")
        end
    end

    local names = {}
    for _, k in ipairs(teamList) do
        if type(k) == "string" and k ~= "" then
            table.insert(names, getCharName(k))
        end
    end
    local heroStr = (#names > 0) and table.concat(names, ", ") or "Empty Slot"

    local teamPower = 0
    if type(Meta.TeamPower) == "function" then
        local okP, p = pcall(Meta.TeamPower, data, teamList)
        if okP and type(p) == "number" then teamPower = math.floor(p) end
    end
    if teamPower <= 0 then
        local _, fallbackPwr = getTeamHeroesAndPower()
        teamPower = fallbackPwr
    end

    return slotIdx, heroStr, teamPower, isOk, reason
end

getElemWinsLeft = function(data, bKey)
    local maxW = tonumber(ElemRushMod.DailyWins) or 3
    if type(ElemRushMod.WinsLeft) == "function" and type(data) == "table" then
        local okW, left = pcall(ElemRushMod.WinsLeft, data, bKey, data.day)
        if okW and type(left) == "number" then return math.max(0, left), maxW end
    end
    return maxW, maxW
end

local function buildElemTeamSlotOptions()
    local data = getLivePlayerData() or {}
    local opts = {}
    elemSlotLabelToIdx = {}
    local slotNames = { [1] = "Team 1", [2] = "Team 2", [3] = "Team 3", [4] = "Team 4", [5] = "PvP Team" }
    for idx = 1, 5 do
        local cnt = getSlotHeroCount(data, idx)
        local lbl = string.format("%s (%s)", slotNames[idx], cnt > 0 and (cnt .. " Heroes") or "Empty")
        table.insert(opts, lbl)
        elemSlotLabelToIdx[lbl] = idx
    end
    return opts
end

local function refreshElemTeamDropdown()
    local data = getLivePlayerData() or {}
    local opts = buildElemTeamSlotOptions()
    local slotIdx = getElemBossSlot(data, elemBossKey)
    if elemTeamDropRef then
        elemTeamDropRef:Refresh(opts, opts[slotIdx] or opts[1])
    end
end

-- 1) Select Elemental Boss (Left 1)
ElemCtrlBox:CreateDropdown({
    Name = "Select Boss",
    Options = elemBossOptions,
    Default = elemBossOptions[1],
    Column = "Left",
    Callback = function(opt)
        elemBossKey = elemLabelToKey[opt] or "er_puck"
        refreshElemTeamDropdown()
        if updateElemStatus then updateElemStatus() end
    end,
})

-- 2) Dedicated Boss Team Slot (Right 1) + Refresh Boss Teams directly underneath (Right 2)
local initElemTeamOpts = buildElemTeamSlotOptions()
local initElemSlot = getElemBossSlot(getLivePlayerData() or {}, elemBossKey)

elemTeamDropRef = ElemCtrlBox:CreateDropdown({
    Name = "Boss Team Slot",
    Options = initElemTeamOpts,
    Default = initElemTeamOpts[initElemSlot] or initElemTeamOpts[1],
    Column = "Right",
    Callback = function(opt)
        local idx = elemSlotLabelToIdx[opt]
        if not idx then return end
        task.spawn(function()
            if ElemRemote then
                local ok, res = pcall(function()
                    return ElemRemote:InvokeServer("slot", elemBossKey, idx)
                end)
                if ok and type(res) == "table" and res.ok == false and res.msg then
                    Window:Notify({ Title = "Boss Team", Content = tostring(res.msg), Style = "Warning", Duration = 3 })
                end
            end
            task.wait(0.25)
            refreshElemTeamDropdown()
            if updateElemStatus then pcall(updateElemStatus) end
        end)
    end,
})

ElemCtrlBox:CreateButton({
    Name = "Refresh Boss Teams",
    Style = "Default",
    Column = "Right",
    Callback = function()
        refreshElemTeamDropdown()
        if updateElemStatus then pcall(updateElemStatus) end
        Window:Notify({ Title = "Elemental Rush", Content = "Boss team slots refreshed!", Style = "Success", Duration = 2 })
    end,
})

-- 3) Combat Speed x1 / x2 / x3 Pass (Left 2 â€” balanced 2 vs 2!)
elemSpeedDropRef = ElemCtrlBox:CreateDropdown({
    Name = "Combat Speed",
    Options = COMBAT_SPEED_OPTS,
    Default = "x1 (Normal)",
    Column = "Left",
    Callback = function(opt)
        applyCombatSpeed(speedNumFromLabel(opt))
        if updateStoryStatus then updateStoryStatus() end
        if updateRaidStatus then updateRaidStatus() end
        if updateRushStatus then updateRushStatus() end
        if updateWbStatus then updateWbStatus() end
        if updateElemStatus then updateElemStatus() end
    end,
})

-- Right Box: Elemental Rush Live Status Cards
local elemBossCard = ElemStatusBox:CreateStatus("Boss & Requirement", "Loading Elemental Rush...")
local elemTeamCard = ElemStatusBox:CreateStatus("Boss Team Check", "Scanning team...")
local elemRunCard  = ElemStatusBox:CreateStatus("Elemental Rush Status", "Idle")

-- 4) Toggle Auto Elemental Rush
local elemToggleRef
elemToggleRef = ElemCtrlBox:CreateToggle({
    Name = "Auto Elemental Rush",
    Default = false,
    FullWidth = true,
    Callback = function(on)
        autoElemEnabled = on
        ElemCtrlBox:SetHeaderStatus(on and "ON" or "IDLE", on and "Success" or "Default")
        if not on then
            local wasHolding = elemPriorityActive or elemPendingYield
            elemPriorityActive = false
            elemPendingYield = false
            elemRunCard:Set("Elemental Rush Status", "Stopped", "Default")
            if wasHolding and (autoRaidEnabled or autoStoryEnabled) and resumeBaseCombatMode then
                resumeBaseCombatMode()
            end
            return
        end

        local data = getLivePlayerData() or {}
        local _, _, _, teamOk, reason = getElemBossTeamAndOk(data, elemBossKey)
        if not teamOk then
            autoElemEnabled = false
            elemToggleRef:Set(false, true)
            ElemCtrlBox:SetHeaderStatus("IDLE", "Default")
            local info = getElemBossInfo(elemBossKey)
            Window:Notify({
                Title = "Team Element Invalid",
                Content = string.format("%s requires %s fighters only! (%s)", info.name, info.needElem, reason),
                Style = "Warning",
                Duration = 4,
            })
            return
        end

        local winsLeft = getElemWinsLeft(data, elemBossKey)
        local elemKeys = tonumber(data.elemKeys) or 0
        if winsLeft <= 0 and elemKeys <= 0 then
            autoElemEnabled = false
            elemToggleRef:Set(false, true)
            ElemCtrlBox:SetHeaderStatus("IDLE", "Default")
            Window:Notify({
                Title = "No Wins Left",
                Content = "0 daily wins and 0 Elemental Keys left for this boss today!",
                Style = "Warning",
                Duration = 3.5,
            })
            return
        end

        applyCombatSpeed(combatSpeed)
        local info = getElemBossInfo(elemBossKey)
        if wbPriorityActive or rushPriorityActive then
            elemRunCard:Set("Elemental Standby", "Waiting for World Boss / Boss Rush to finish...", "Warning")
        elseif autoRaidEnabled or autoStoryEnabled then
            elemPendingYield = true
            elemRunCard:Set("Priority Queued", "Finishing current Raid/Story, then starting " .. info.name .. "!", "Warning")
            task.spawn(function()
                local waitStart = os.clock()
                while elemPendingYield and autoElemEnabled and (os.clock() - waitStart) < 20 do
                    task.wait(0.25)
                end
                if not autoElemEnabled or wbPriorityActive or rushPriorityActive then return end
                elemPendingYield = false
                elemPriorityActive = true
                elemRunCard:Set("Running Elemental Rush", info.name .. " â€¢ Speed x" .. combatSpeed, "Success")
                if ElemRemote then
                    local ok, res = pcall(function() return ElemRemote:InvokeServer("start", elemBossKey) end)
                    if ok and type(res) == "table" and res.ok == false and res.msg then
                        elemRunCard:Set("Elemental Rush Info", tostring(res.msg), "Warning")
                    end
                end
            end)
        else
            elemPriorityActive = true
            elemRunCard:Set("Running Elemental Rush", info.name .. " â€¢ Speed x" .. combatSpeed, "Success")
            task.spawn(function()
                if ElemRemote then
                    local ok, res = pcall(function()
                        return ElemRemote:InvokeServer("start", elemBossKey)
                    end)
                    if ok and type(res) == "table" and res.ok == false and res.msg then
                        elemRunCard:Set("Elemental Rush Info", tostring(res.msg), "Warning")
                        Window:Notify({ Title = "Elemental Rush", Content = tostring(res.msg), Style = "Warning", Duration = 3 })
                    end
                end
            end)
        end
    end,
})

-- Auto-Loop Watcher for Elemental Rush (uses shared cached scanner!)
task.spawn(function()
    local lastElemAct = 0
    while isAlive() do
        if autoElemEnabled and (not wbPriorityActive) and ElemRemote and (os.clock() - lastElemAct) >= 4.0 then
            if scanCombatUiCached(0.2).elemEnded then
                lastElemAct = os.clock()
                task.wait(1.2)
                if wbPendingYield then
                    pcall(function() ElemRemote:InvokeServer("leave") end)
                    wbPendingYield = false
                elseif autoElemEnabled and not wbPriorityActive then
                    pcall(function() ElemRemote:InvokeServer("leave") end)
                    task.wait(1.2)
                    if autoElemEnabled and (not wbPendingYield) and (not wbPriorityActive) then
                        local data = getLivePlayerData() or {}
                        local winsLeft = getElemWinsLeft(data, elemBossKey)
                        local elemKeys = tonumber(data.elemKeys) or 0
                        if winsLeft > 0 or elemKeys > 0 then
                            pcall(function() ElemRemote:InvokeServer("start", elemBossKey) end)
                        else
                            elemPriorityActive = false
                            elemPendingYield = false
                            autoElemEnabled = false
                            elemToggleRef:Set(false, true)
                            ElemCtrlBox:SetHeaderStatus("DONE", "Success")
                            elemRunCard:Set("Elemental Rush Complete", "All daily wins completed!", "Success")
                            Window:Notify({ Title = "Elemental Rush", Content = "All daily wins finished! Resuming other mode...", Style = "Success", Duration = 3.5 })
                            if (autoRaidEnabled or autoStoryEnabled) and resumeBaseCombatMode then
                                resumeBaseCombatMode()
                            end
                        end
                    end
                end
            end
            task.wait(0.5)
        else
            task.wait(1.0)
        end
    end
end)

updateElemStatus = function()
    local data = getLivePlayerData() or {}
    local info = getElemBossInfo(elemBossKey)
    local slotIdx, heroStr, teamPwr, teamOk, reason = getElemBossTeamAndOk(data, elemBossKey)
    local winsLeft, maxWins = getElemWinsLeft(data, elemBossKey)
    local elemKeys = tonumber(data.elemKeys) or 0
    local recPwr = tonumber(ElemRushMod.Rec) or 350000
    local pwrReady = teamPwr >= recPwr
    local pwrStatus = pwrReady and "Ready" or (formatNum(recPwr - teamPwr) .. " Short")

    ElemCtrlBox:SetSubStatus(string.format("%d/%d", winsLeft, maxWins), (winsLeft > 0 or elemKeys > 0) and "Accent" or "Warning")

    elemBossCard:Set(
        string.format("%s (%s Boss)", info.name, info.bossElem),
        string.format(
            "Only %s Fighters â€¢ Domain: %s\nRec Power: %s+ â€¢ Yours: %s (%s)\nWins Left Today: %d/%d â€¢ Elem Keys: %d",
            info.needElem, info.domain, formatNum(recPwr), formatNum(teamPwr), pwrStatus, winsLeft, maxWins, elemKeys
        ),
        (teamOk and pwrReady) and "Success" or "Warning"
    )

    local slotLbl = (slotIdx == 5) and "PvP Team" or ("Team " .. tostring(slotIdx))
    elemTeamCard:Set(
        string.format("Boss Team (%s â€¢ %s)", slotLbl, teamOk and "VALID" or "INVALID"),
        heroStr .. "\nStatus: " .. (teamOk and ("All " .. info.needElem .. " Fighters Ready") or reason),
        teamOk and "Success" or "Warning"
    )

    if autoElemEnabled then
        elemRunCard:Set("Running Elemental Rush", info.name .. " â€¢ Speed x" .. combatSpeed, "Success")
    else
        elemRunCard:Set("Elemental Rush Status", "Idle â€¢ Target: " .. info.name, "Default")
    end
end

task.spawn(function()
    while isAlive() do
        if shouldUpdateTab(FarmTab) then
            pcall(updateElemStatus)
        end
        task.wait(2.5)
    end
end)
end
initElemRushMode()


pcall(updateStoryStatus)
pcall(updateRaidStatus)
pcall(updateRushStatus)
pcall(updateWbStatus)
pcall(updateElemStatus)

if type(FarmTab.OnSelect) == "function" then
    FarmTab:OnSelect(function()
        pcall(updateStoryStatus)
        pcall(updateRaidStatus)
        pcall(updateRushStatus)
        pcall(updateWbStatus)
        pcall(updateElemStatus)
    end)
end
