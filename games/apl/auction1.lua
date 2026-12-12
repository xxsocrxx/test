--// ============================================================
--// ANIME PIXEL LEGEND — Auction House Tab (games/apl/auction.lua)
--// Auto Sell with Persistent Retry When Auction House Is Full
--// ============================================================

local Ctx = ...
local Window            = Ctx.Window
local AuctionTab        = Ctx.Tabs.Auction
local AuctionMod        = Ctx.Modules.Auction or {}
local MailMod           = Ctx.Modules.Mail or {}
local EquipMod          = Ctx.Modules.Equip or {}
local PetsMod           = Ctx.Modules.Pets or {}
local DefsMod           = Ctx.Modules.Defs or {}
local AuctionRemote     = Ctx.Remotes.Auction
local getLivePlayerData = Ctx.getLivePlayerData
local formatNum         = Ctx.formatNum
local formatDuration    = Ctx.formatDuration
local getServerNow      = Ctx.getServerNow

local function initAuctionSell()
    --// State
    local selectedCategory = "All Sellable"
    local selectedItemLabel = "No Sellable Items"
    local selectedHours = 1
    local retryDelay = 2
    local startPriceText = ""
    local buyoutPriceText = ""
    local sellQtyText = "1"

    local autoSellRunning = false
    local autoClaimRunning = false
    local attemptCount = 0
    local totalListed = 0
    local totalClaimed = 0
    local lastServerMsg = "Idle — Ready to list"
    local lastServerStyle = "Accent"
    local myActiveListings = {}
    local lastMineFetch = 0

    local itemList = {}
    local itemByLabel = {}

    local function parseGems(str)
        if type(str) ~= "string" then return nil end
        local cleaned = string.gsub(str, "[,%s]", "")
        if cleaned == "" then return nil end
        local n = tonumber(cleaned)
        if not n or n <= 0 then return nil end
        return math.floor(n)
    end

    local function safeCall(fn, ...)
        if type(fn) ~= "function" then return false, nil end
        return pcall(fn, ...)
    end

    --// Extract Grade letter ("S","A","B","C","D") safely from string or table
    local function extractGradeStr(raw)
        if type(raw) == "string" and raw ~= "" then
            return string.upper(raw)
        elseif type(raw) == "table" then
            local g = raw.id or raw.grade or raw.letter or raw.name or raw.label or raw[1]
            if type(g) == "string" and g ~= "" then
                return string.upper(g)
            end
        end
        return nil
    end

    --// Extract Quality Percentage ("90%") safely
    local function extractPctStr(rawVal)
        if type(rawVal) == "string" and rawVal ~= "" then
            if rawVal:find("%%") then return rawVal end
            local n = tonumber(rawVal)
            if n then return tostring(math.floor(n + 0.5)) .. "%" end
            return rawVal
        elseif type(rawVal) == "number" then
            local pct = (rawVal <= 1.01 and rawVal >= 0) and math.floor(rawVal * 100 + 0.5) or math.floor(rawVal + 0.5)
            return tostring(pct) .. "%"
        end
        return nil
    end

    local function getGearTierTag(rawGear, pickedObj)
        local target = rawGear or pickedObj
        local grade, pct = nil, nil

        local okG, gRes = safeCall(EquipMod.Grade, target)
        if okG then grade = extractGradeStr(gRes) end

        local okQ, qRes = safeCall(EquipMod.Quality, target)
        if okQ then pct = extractPctStr(qRes) end
        if not pct then
            local okP, pRes = safeCall(EquipMod.Pct, target)
            if okP then pct = extractPctStr(pRes) end
        end

        if grade and pct then
            return grade .. " " .. pct
        elseif grade then
            return grade
        elseif pct then
            return pct
        end
        return "Gear"
    end

    local function getPetTierTag(rawPet, pickedObj)
        local target = rawPet or pickedObj
        local grade, pct = nil, nil

        local okG, gRes = safeCall(PetsMod.Grade, target)
        if okG then grade = extractGradeStr(gRes) end

        local okQT, qtRes = safeCall(PetsMod.QualityText, target)
        if okQT and type(qtRes) == "string" and qtRes ~= "" then
            pct = extractPctStr(qtRes)
        end
        if not pct then
            local okQ, qRes = safeCall(PetsMod.Quality, target)
            if okQ then pct = extractPctStr(qRes) end
        end
        if not pct then
            local okPT, ptRes = safeCall(PetsMod.PctText, target)
            if okPT then pct = extractPctStr(ptRes) end
        end

        if grade and pct then
            return grade .. " " .. pct
        elseif grade then
            return grade
        elseif pct then
            return pct
        end
        return "Pet"
    end

    --// Build lookup sets for Stack classification (Heroes Secret / Eggs / Other)
    local function tableHasKeyOrVal(tbl, key)
        if type(tbl) ~= "table" or not key then return false end
        if tbl[key] ~= nil then return true end
        for _, v in pairs(tbl) do
            if v == key or (type(v) == "table" and (v.key == key or v.id == key)) then
                return true
            end
        end
        return false
    end

    local function classifyStack(stDef, displayName)
        local key = tostring(stDef.key or "")
        local kl = string.lower(key)
        local nl = string.lower(tostring(displayName or ""))

        -- 1. Secret Heroes / Unit Stacks
        if tableHasKeyOrVal(PetsMod.SecretStacks, key)
            or tableHasKeyOrVal(PetsMod.UnitStacks, key)
            or stDef.unit ~= nil or stDef.hero ~= nil or stDef.char ~= nil then
            return "Heroes (Secret)"
        end
        if type(DefsMod.Chars) == "table" and DefsMod.Chars[key] then
            return "Heroes (Secret)"
        end

        -- 2. Eggs (Beast Egg & Regular Egg)
        if tableHasKeyOrVal(PetsMod.EggKinds, key)
            or tableHasKeyOrVal(PetsMod.EggKind, key)
            or kl:find("egg") or kl:find("beast") or nl:find("egg") then
            return "Eggs"
        end

        return "Other"
    end

    local function getDurationOptions()
        local hrs = (type(AuctionMod.Hours) == "table" and #AuctionMod.Hours > 0)
            and AuctionMod.Hours or { 0.25, 0.5, 1, 2 }
        local opts = {}
        local map = {}
        for _, h in ipairs(hrs) do
            local lbl = nil
            local okT, t = safeCall(AuctionMod.HoursText, h)
            if okT and type(t) == "string" and t ~= "" then
                lbl = t
            else
                if h < 1 then
                    lbl = tostring(math.floor(h * 60)) .. "m"
                else
                    lbl = tostring(h) .. "h"
                end
            end
            table.insert(opts, lbl)
            map[lbl] = h
        end
        return opts, map
    end

    local durOpts, durMap = getDurationOptions()
    local defaultDurLabel = durOpts[3] or durOpts[1] or "1h"
    selectedHours = durMap[defaultDurLabel] or 1

    local DELAY_MAP = {
        ["1s (Fast)"]   = 1,
        ["2s (Normal)"] = 2,
        ["3s (Steady)"] = 3,
        ["5s (Safe)"]   = 5,
    }
    local DELAY_OPTS = { "1s (Fast)", "2s (Normal)", "3s (Steady)", "5s (Safe)" }

    local CATEGORY_OPTS = {
        "All Sellable",
        "Gear",
        "Pets",
        "Heroes (Secret)",
        "Eggs",
        "Other",
    }

    local function getItemRange(itemObj)
        local okR, minP, maxP = safeCall(AuctionMod.Range, itemObj)
        if okR and type(minP) == "number" then
            return math.floor(minP), (type(maxP) == "number" and math.floor(maxP) or nil)
        end
        return 100, nil
    end

    local function getItemName(itemObj, fallback)
        local okN, nm = safeCall(AuctionMod.Name, itemObj)
        if okN and type(nm) == "string" and nm ~= "" then
            return nm
        end
        return tostring(fallback or "Unknown Item")
    end

    --// Exact game sellable() logic using AuctionMod.Pick(data, ref)
    local function scanSellableItems()
        local data = getLivePlayerData()
        local found = {}
        if type(data) ~= "table" or type(AuctionMod.Pick) ~= "function" then
            return found
        end

        -- 1. Gear (Mythic / Secret / Divine / etc. — filtered directly by Auction.Pick!)
        if type(data.gear) == "table" then
            for gearId, rawGear in pairs(data.gear) do
                if type(rawGear) == "table" then
                    local okP, picked = pcall(AuctionMod.Pick, data, { k = "gear", id = gearId })
                    if okP and picked then
                        if selectedCategory == "All Sellable" or selectedCategory == "Gear" then
                            local name = getItemName(picked, rawGear.t or gearId)
                            local minP, maxP = getItemRange(picked)
                            local tierTag = getGearTierTag(rawGear, picked)
                            local lv = tonumber(rawGear.l) or 0
                            local lvTag = lv > 0 and (" +" .. tostring(lv)) or ""
                            local okQ, qNum = safeCall(EquipMod.Quality, rawGear)
                            local sortQ = (okQ and type(qNum) == "number") and qNum or 0

                            table.insert(found, {
                                category = "Gear",
                                order = 1,
                                sortR = tonumber(picked.r or rawGear.r) or 0,
                                sortQ = sortQ,
                                ref = { k = "gear", id = gearId },
                                itemObj = picked,
                                name = name,
                                tierTag = tierTag,
                                fingerprint = "gear:" .. tostring(rawGear.t or picked.t) .. ":" .. tostring(rawGear.r or picked.r) .. ":" .. tostring(lv) .. ":" .. tostring(tierTag),
                                baseLabel = "[" .. tierTag .. "] " .. name .. lvTag,
                                minPrice = minP,
                                maxPrice = maxP,
                                qty = 1,
                                have = 1,
                                id = tostring(gearId),
                            })
                        end
                    end
                end
            end
        end

        -- 2. Pets (filtered directly by Auction.Pick!)
        if type(data.petBag) == "table" then
            for petId, rawPet in pairs(data.petBag) do
                if type(rawPet) == "table" then
                    local okP, picked = pcall(AuctionMod.Pick, data, { k = "pet", id = petId })
                    if okP and picked then
                        if selectedCategory == "All Sellable" or selectedCategory == "Pets" then
                            local name = getItemName(picked, rawPet.k or petId)
                            local minP, maxP = getItemRange(picked)
                            local tierTag = getPetTierTag(rawPet, picked)
                            local st = tonumber(picked.st or rawPet.st) or 0
                            local stTag = st > 0 and (" ★" .. tostring(st)) or ""
                            local okSh, isShiny = safeCall(PetsMod.IsShiny, rawPet)
                            local shTag = (okSh and isShiny) and " [Shiny]" or ""
                            local okD, pDef = safeCall(PetsMod.Def, picked.t or rawPet.k)
                            local pRar = (okD and type(pDef) == "table" and tonumber(pDef.rarity)) or 1
                            local okQ, qNum = safeCall(PetsMod.Quality, rawPet)
                            local sortQ = (okQ and type(qNum) == "number") and qNum or (pRar * 10 + st)

                            table.insert(found, {
                                category = "Pets",
                                order = 2,
                                sortR = pRar,
                                sortQ = sortQ,
                                ref = { k = "pet", id = petId },
                                itemObj = picked,
                                name = name,
                                tierTag = tierTag,
                                fingerprint = "pet:" .. tostring(rawPet.k or picked.t) .. ":" .. tostring(st) .. ":" .. tostring(shTag) .. ":" .. tostring(tierTag),
                                baseLabel = "[" .. tierTag .. "] " .. name .. stTag .. shTag,
                                minPrice = minP,
                                maxPrice = maxP,
                                qty = 1,
                                have = 1,
                                id = tostring(petId),
                            })
                        end
                    end
                end
            end
        end

        -- 3. Stacks (Secret Heroes, Beast Eggs, Regular Eggs, Skins, Vouchers)
        if type(PetsMod.Stacks) == "table" and type(PetsMod.Eggs) == "function" then
            for _, stDef in ipairs(PetsMod.Stacks) do
                if type(stDef) == "table" and stDef.key then
                    local okE, have = pcall(PetsMod.Eggs, data, stDef.key)
                    have = (okE and tonumber(have)) or 0
                    if have >= 1 then
                        local okP, picked = pcall(AuctionMod.Pick, data, { k = "stack", id = stDef.key, n = 1 })
                        if okP and picked then
                            local stackObj = { k = "stack", t = stDef.key, n = 1 }
                            local name = getItemName(stackObj, stDef.name or stDef.key)
                            local cat = classifyStack(stDef, name)

                            if selectedCategory == "All Sellable" or selectedCategory == cat then
                                local minP, maxP = getItemRange(stackObj)
                                local prefix = (cat == "Heroes (Secret)" and "Secret")
                                    or (cat == "Eggs" and "Egg")
                                    or "Stack"
                                local orderIdx = (cat == "Heroes (Secret)" and 3)
                                    or (cat == "Eggs" and 4)
                                    or 5

                                table.insert(found, {
                                    category = cat,
                                    order = orderIdx,
                                    sortR = 0,
                                    sortQ = have,
                                    ref = { k = "stack", id = stDef.key },
                                    itemObj = stackObj,
                                    name = name,
                                    tierTag = prefix .. " x" .. tostring(have),
                                    fingerprint = "stack:" .. tostring(stDef.key),
                                    baseLabel = "[" .. prefix .. " x" .. tostring(have) .. "] " .. name,
                                    minPrice = minP,
                                    maxPrice = maxP,
                                    qty = 1,
                                    have = have,
                                    id = tostring(stDef.key),
                                })
                            end
                        end
                    end
                end
            end
        end

        table.sort(found, function(a, b)
            if a.order ~= b.order then return a.order < b.order end
            if a.sortR ~= b.sortR then return a.sortR > b.sortR end
            if a.sortQ ~= b.sortQ then return a.sortQ > b.sortQ end
            if a.baseLabel ~= b.baseLabel then return a.baseLabel < b.baseLabel end
            return a.id < b.id
        end)

        -- Guarantee unique dropdown labels
        local counts = {}
        for _, e in ipairs(found) do
            counts[e.baseLabel] = (counts[e.baseLabel] or 0) + 1
        end
        for _, e in ipairs(found) do
            if counts[e.baseLabel] > 1 then
                e.label = e.baseLabel .. " (#" .. e.id .. ")"
            else
                e.label = e.baseLabel
            end
        end

        return found
    end

    --// ============================================================
    --// UI TOP: LIVE STATUS (DIRECTLY INSIDE TAB, NON-COLLAPSIBLE)
    --// ============================================================
    local StatusBox = AuctionTab:CreateBox("Auction Live Status", "Full", {
        Collapsible = false,
        DefaultOpen = true,
        InlineStatus = true,
        Status = "IDLE",
        SubStatus = "0 LISTED",
    })

    local stItem  = StatusBox:CreateStatus("Selected Item", "No item selected", "Left")
    local stPrice = StatusBox:CreateStatus("Listing Setup", "Price: - | Duration: " .. defaultDurLabel, "Right")
    local stLoop  = StatusBox:CreateStatus("Auto Sell State", "Idle — Ready to list", "Left")
    local stStats = StatusBox:CreateStatus("Auction Stats", "Loading...", "Right")

    --// ============================================================
    --// UI BOTTOM: AUTO SELL CONTROLS (ALWAYS OPEN, NO OVERVIEW)
    --// ============================================================
    local SellBox = AuctionTab:CreateBox("Auto Sell (Auction House)", "Full", {
        Collapsible = false,
        DefaultOpen = true,
    })

    local ddItem, inpPrice, inpBuyout, inpQty, tgAutoSell

    local function getActiveListingsFromData(data)
        local list = {}
        if type(data) ~= "table" or type(data.ah) ~= "table" or type(data.ah.out) ~= "table" then
            return list
        end
        local now = (type(getServerNow) == "function") and getServerNow() or os.time()
        for listingId, row in pairs(data.ah.out) do
            if type(row) == "table" then
                local nm = getItemName(row.g or row, row.name or "Item")
                local price = tonumber(row.cb or row.bid or row.sp or row.bo) or 0
                local exp = tonumber(row.exp) or 0
                local leftSec = exp > 0 and math.max(0, math.floor(exp - now)) or 0
                table.insert(list, {
                    id = tostring(listingId),
                    name = nm,
                    price = price,
                    leftSec = leftSec,
                    bids = tonumber(row.nb) or 0,
                })
            end
        end
        return list
    end

    local function fetchMyListings()
        if not AuctionRemote then return end
        lastMineFetch = os.clock()
        pcall(function()
            AuctionRemote:InvokeServer("mine")
        end)
        myActiveListings = getActiveListingsFromData(getLivePlayerData())
    end

    local function getEffectiveQty(entry)
        if not entry or entry.ref.k ~= "stack" then return 1 end
        local raw = inpQty and inpQty:Get() or sellQtyText
        local q = parseGems(raw) or 1
        local maxCap = math.min(entry.have or 1, tonumber(AuctionMod.MaxQty) or (entry.have or 1))
        return math.clamp(q, 1, math.max(1, maxCap))
    end

    local function getEffectiveRange(entry)
        if not entry then return 100, nil end
        if entry.ref.k == "stack" then
            local q = getEffectiveQty(entry)
            return getItemRange({ k = "stack", t = entry.ref.id, n = q })
        end
        return entry.minPrice, entry.maxPrice
    end

    local function syncQtyVisibility()
        local entry = itemByLabel[selectedItemLabel]
        if not inpQty then return end
        if entry and entry.ref.k == "stack" then
            local maxCap = math.min(entry.have or 1, tonumber(AuctionMod.MaxQty) or (entry.have or 1))
            inpQty:SetTitle("Sell Quantity (Owned: " .. tostring(entry.have or 1) .. " | Max: " .. tostring(maxCap) .. ")")
            inpQty:SetVisible(true)
        else
            inpQty:SetVisible(false)
        end
    end

    local function updateLiveStatus()
        local entry = itemByLabel[selectedItemLabel]
        local data = getLivePlayerData()

        if entry then
            local minP, maxP = getEffectiveRange(entry)
            local rangeStr = maxP
                and (formatNum(minP) .. " - " .. formatNum(maxP) .. " Gems")
                or ("Min " .. formatNum(minP) .. " Gems")
            local subInfo = (entry.ref.k == "stack")
                and string.format("%s | Sell x%d (Have %d)", entry.category, getEffectiveQty(entry), entry.have or 1)
                or string.format("%s | %s", entry.category, entry.tierTag or "-")
            stItem:Set(
                entry.name,
                string.format("%s\nRange: %s", subInfo, rangeStr),
                "Accent"
            )
        else
            stItem:Set("Selected Item", "Select a tradable item below\n(Only Auction-eligible items shown)", "Warning")
        end

        local pNum = parseGems(startPriceText)
        local bNum = parseGems(buyoutPriceText)
        local feeStr = "-"
        if pNum and entry then
            if type(AuctionMod.Fee) == "function" then
                local itemForFee = (entry.ref.k == "stack")
                    and { k = "stack", t = entry.ref.id, n = getEffectiveQty(entry) }
                    or entry.itemObj
                local okF, f = pcall(AuctionMod.Fee, pNum, itemForFee)
                if okF and type(f) == "number" then
                    feeStr = formatNum(f) .. " Gems"
                end
            elseif type(AuctionMod.ListFee) == "function" then
                local okF, f = pcall(AuctionMod.ListFee, pNum, selectedHours)
                if okF and type(f) == "number" then
                    feeStr = formatNum(f) .. " Gems"
                end
            end
        end
        local durLbl = defaultDurLabel
        for k, v in pairs(durMap) do
            if v == selectedHours then durLbl = k break end
        end
        stPrice:Set(
            "Listing Setup",
            string.format(
                "Start: %s Gems | Buyout: %s\nDuration: %s | Fee: %s",
                pNum and formatNum(pNum) or "Not Set",
                bNum and formatNum(bNum) or "None",
                durLbl,
                feeStr
            ),
            "Accent"
        )

        if autoSellRunning then
            stLoop:Set(
                "Retrying Listing (#" .. tostring(attemptCount) .. ")",
                "Delay: " .. tostring(retryDelay) .. "s\n" .. tostring(lastServerMsg),
                "Warning"
            )
        else
            stLoop:Set("Auto Sell State", tostring(lastServerMsg) .. "\nReady", lastServerStyle)
        end

        local maxSlots = tonumber(AuctionMod.MaxListings) or 1
        myActiveListings = getActiveListingsFromData(data)
        local usedSlots = #myActiveListings
        local soldAll = 0
        local holdCount = 0
        local soldMailCount = 0
        local lastLogSoldName = nil

        if type(data) == "table" then
            local okS, sVal = safeCall(AuctionMod.Slots, data)
            if okS and type(sVal) == "number" then maxSlots = sVal end

            if type(MailMod.List) == "function" then
                local okM, mList = pcall(MailMod.List, data)
                if okM and type(mList) == "table" then
                    holdCount = #mList
                    for _, m in ipairs(mList) do
                        if type(m) == "table" then
                            local mk = string.lower(tostring(m.k or m.kind or ""))
                            if mk:find("sold") or mk:find("sale") or mk:find("sell") then
                                soldMailCount = soldMailCount + 1
                            end
                        end
                    end
                end
            elseif type(data.mail) == "table" then
                holdCount = #data.mail
            end

            if type(data.ah) == "table" then
                soldAll = tonumber(data.ah.sold) or 0
                if holdCount == 0 and type(data.ah.hold) == "table" then
                    for _ in pairs(data.ah.hold) do holdCount = holdCount + 1 end
                end
                if type(data.ah.log) == "table" and #data.ah.log > 0 then
                    for i = #data.ah.log, 1, -1 do
                        local lg = data.ah.log[i]
                        if type(lg) == "table" then
                            local lk = string.lower(tostring(lg.k or lg.kind or lg.t or ""))
                            if lk:find("sold") or lk:find("sale") then
                                local lItem = lg.g or lg.item or lg
                                lastLogSoldName = getItemName(lItem, lg.name or "Item")
                                break
                            end
                        end
                    end
                end
            end
        end

        -- Display clear Listed vs Sold status on load & live
        if usedSlots > 0 then
            local firstL = myActiveListings[1]
            local listedLine = firstL
                and (firstL.name .. (firstL.price > 0 and (" • " .. formatNum(firstL.price)) or ""))
                or ("Active Listings: " .. tostring(usedSlots))
            local leftTxt = (firstL and firstL.leftSec and firstL.leftSec > 0 and type(formatDuration) == "function")
                and ("Left: " .. formatDuration(firstL.leftSec) .. " | ")
                or ""
            stStats:Set(
                string.format("LISTED (%d/%d)", usedSlots, maxSlots),
                string.format("%s\n%sSold: %d | Mail: %d", listedLine, leftTxt, soldAll, holdCount),
                "Success"
            )
            StatusBox:SetSubStatus(tostring(usedSlots) .. " LISTED", "Success")
        elseif soldMailCount > 0 or holdCount > 0 then
            stStats:Set(
                string.format("SOLD! Claim Mail (%d)", holdCount),
                string.format("Slots: 0/%d | Ready to claim!\nTotal Sold: %d", maxSlots, soldAll),
                "Warning"
            )
            StatusBox:SetSubStatus("SOLD • MAIL", "Warning")
        else
            local line1 = lastLogSoldName
                and ("Last Sold: " .. lastLogSoldName)
                or ("Slots: 0/" .. tostring(maxSlots) .. " • Not Listed")
            stStats:Set(
                "My Listings (0/" .. tostring(maxSlots) .. ")",
                string.format("%s\nTotal Sold: %d | Mail: 0", line1, soldAll),
                "Accent"
            )
            StatusBox:SetSubStatus("0 LISTED", "Default")
        end

        if autoSellRunning then
            StatusBox:SetHeaderStatus("RETRY #" .. tostring(attemptCount), "Warning")
        elseif usedSlots > 0 then
            StatusBox:SetHeaderStatus("ACTIVE", "Success")
        elseif soldMailCount > 0 or holdCount > 0 then
            StatusBox:SetHeaderStatus("SOLD!", "Warning")
        else
            StatusBox:SetHeaderStatus("IDLE", "Default")
        end
    end

    local function refreshItems(silent)
        local prevEntry = itemByLabel[selectedItemLabel]
        local prevKey = prevEntry and (tostring(prevEntry.ref.k) .. ":" .. tostring(prevEntry.ref.id)) or nil

        itemList = scanSellableItems()
        itemByLabel = {}
        local opts = {}
        local matchedLabel = nil
        for _, e in ipairs(itemList) do
            table.insert(opts, e.label)
            itemByLabel[e.label] = e
            local eKey = tostring(e.ref.k) .. ":" .. tostring(e.ref.id)
            if prevKey and eKey == prevKey then
                matchedLabel = e.label
            end
        end
        if #opts == 0 then
            opts = { "No Sellable Items" }
            selectedItemLabel = "No Sellable Items"
        elseif matchedLabel then
            selectedItemLabel = matchedLabel
        elseif not itemByLabel[selectedItemLabel] then
            selectedItemLabel = opts[1]
            local first = itemByLabel[selectedItemLabel]
            if first then
                if first.ref.k == "stack" then
                    sellQtyText = "1"
                    if inpQty then inpQty:Set("1") end
                end
                local minP = getEffectiveRange(first)
                if minP then
                    startPriceText = tostring(minP)
                    if inpPrice then inpPrice:Set(startPriceText) end
                end
            end
        end
        if ddItem then
            ddItem:Refresh(opts, selectedItemLabel)
        end
        syncQtyVisibility()
        updateLiveStatus()
        if not silent then
            Window:Notify({
                Title = "Auction House",
                Content = "Found " .. tostring(#itemList) .. " sellable item(s).",
                Style = #itemList > 0 and "Success" or "Warning",
                Duration = 2.5,
            })
        end
    end

    --// LEFT COLUMN (158px total)
    SellBox:CreateDropdown({
        Name = "Item Category",
        Column = "Left",
        Options = CATEGORY_OPTS,
        Default = "All Sellable",
        Callback = function(v)
            selectedCategory = v
            refreshItems(true)
        end,
    })

    ddItem = SellBox:CreateDropdown({
        Name = "Select Item",
        Column = "Left",
        Searchable = true,
        Options = { "No Sellable Items" },
        Default = "No Sellable Items",
        Callback = function(v)
            selectedItemLabel = v
            local entry = itemByLabel[v]
            if entry then
                if entry.ref.k == "stack" then
                    sellQtyText = "1"
                    if inpQty then inpQty:Set("1") end
                end
                local minP = getEffectiveRange(entry)
                if minP then
                    startPriceText = tostring(minP)
                    if inpPrice then inpPrice:Set(startPriceText) end
                end
            end
            syncQtyVisibility()
            updateLiveStatus()
        end,
    })

    SellBox:CreateButton({
        Name = "Refresh Items",
        Column = "Left",
        Callback = function()
            refreshItems(false)
        end,
    })

    inpPrice = SellBox:CreateInput({
        Name = "Start Price (Gems)",
        Column = "Left",
        Placeholder = "e.g. 5000",
        Default = "",
        Callback = function(txt)
            startPriceText = tostring(txt or "")
            updateLiveStatus()
        end,
    })

    --// RIGHT COLUMN (158px total — Exact Pixel Symmetry!)
    SellBox:CreateDropdown({
        Name = "Duration",
        Column = "Right",
        Options = durOpts,
        Default = defaultDurLabel,
        Callback = function(v)
            selectedHours = durMap[v] or 1
            updateLiveStatus()
        end,
    })

    SellBox:CreateDropdown({
        Name = "Retry Delay",
        Column = "Right",
        Options = DELAY_OPTS,
        Default = "2s (Normal)",
        Callback = function(v)
            retryDelay = DELAY_MAP[v] or 2
            updateLiveStatus()
        end,
    })

    SellBox:CreateToggle({
        Name = "Auto Claim Sold Mail",
        Column = "Right",
        Default = false,
        Callback = function(state)
            autoClaimRunning = state
            if state then
                task.spawn(function()
                    while autoClaimRunning do
                        if AuctionRemote then
                            local data = getLivePlayerData()
                            local pendingCount = 0
                            if type(data) == "table" then
                                if type(MailMod.List) == "function" then
                                    local okM, mList = pcall(MailMod.List, data)
                                    if okM and type(mList) == "table" then pendingCount = #mList end
                                elseif type(data.mail) == "table" then
                                    pendingCount = #data.mail
                                end
                            end

                            if pendingCount > 0 then
                                local okC, resC = pcall(function()
                                    return AuctionRemote:InvokeServer("claim", "all", nil)
                                end)
                                if okC and type(resC) == "table" and resC.ok then
                                    totalClaimed = totalClaimed + pendingCount
                                    Window:Notify({
                                        Title = "Auction Mail Claimed!",
                                        Content = "Claimed " .. tostring(pendingCount) .. " Auction mail reward(s)!",
                                        Style = "Success",
                                        Duration = 3,
                                    })
                                    task.wait(0.5)
                                    refreshItems(true)
                                end
                            end
                        end
                        updateLiveStatus()
                        for _ = 1, 5 do
                            if not autoClaimRunning then break end
                            task.wait(1)
                        end
                    end
                end)
            end
        end,
    })

    inpBuyout = SellBox:CreateInput({
        Name = "Buyout Price (Optional)",
        Column = "Right",
        Placeholder = "Leave blank for bid only",
        Default = "",
        Callback = function(txt)
            buyoutPriceText = tostring(txt or "")
            updateLiveStatus()
        end,
    })

    --// Non-retryable error checker (Global Auction House Full / Busy will ALWAYS retry; personal slot full / validation errors stop!)
    local function isHardValidationError(msgLower)
        if msgLower:find("already have") or msgLower:find("listing slot") or msgLower:find("your listing")
            or msgLower:find("at a time") or msgLower:find("one listing") or msgLower:find("claim your mail") then
            return true
        end
        if msgLower:find("full") or msgLower:find("cap") or msgLower:find("room")
            or msgLower:find("busy") or msgLower:find("try again") or msgLower:find("wait")
            or msgLower:find("moment") or msgLower:find("shard") or msgLower:find("crowded") then
            return false
        end
        if msgLower:find("price") or msgLower:find("range") or msgLower:find("minimum")
            or msgLower:find("maximum") or msgLower:find("buyout")
            or msgLower:find("not enough gem") or msgLower:find("fee")
            or msgLower:find("level") or msgLower:find("equip")
            or msgLower:find("don't have") or msgLower:find("dont have")
            or msgLower:find("that piece") or msgLower:find("no longer")
            or msgLower:find("not found") or msgLower:find("invalid") then
            return true
        end
        return false
    end

    --// STACK QUANTITY INPUT (Auto-shown ONLY when a Stack item is selected)
    inpQty = SellBox:CreateInput({
        Name = "Sell Quantity",
        FullWidth = true,
        Placeholder = "Enter quantity (e.g. 1)",
        Default = "1",
        Callback = function(txt)
            sellQtyText = tostring(txt or "1")
            local entry = itemByLabel[selectedItemLabel]
            if entry and entry.ref.k == "stack" then
                local q = getEffectiveQty(entry)
                sellQtyText = tostring(q)
                inpQty:Set(sellQtyText)
            end
            updateLiveStatus()
        end,
    })
    inpQty:SetVisible(false)

    --// FULL-WIDTH BOTTOM TOGGLE
    tgAutoSell = SellBox:CreateToggle({
        Name = "Auto Sell (Retry Until Listed)",
        FullWidth = true,
        Default = false,
        Callback = function(state)
            autoSellRunning = state
            if not state then
                lastServerMsg = "Stopped by user"
                lastServerStyle = "Accent"
                updateLiveStatus()
                return
            end

            if not AuctionRemote then
                Window:Notify({
                    Title = "Auction House",
                    Content = "Auction remote not found!",
                    Style = "Danger",
                    Duration = 3,
                })
                autoSellRunning = false
                tgAutoSell:Set(false, true)
                return
            end

            -- Block immediately if player's personal listing slots are already full!
            local slotData = getLivePlayerData()
            local activeNow = getActiveListingsFromData(slotData)
            local maxSlotsNow = tonumber(AuctionMod.MaxListings) or 1
            if type(slotData) == "table" then
                local okS, sVal = safeCall(AuctionMod.Slots, slotData)
                if okS and type(sVal) == "number" then maxSlotsNow = sVal end
            end
            if #activeNow >= maxSlotsNow then
                local existingName = activeNow[1] and activeNow[1].name or "an item"
                lastServerMsg = "Slot full (" .. tostring(#activeNow) .. "/" .. tostring(maxSlotsNow) .. "): " .. existingName
                lastServerStyle = "Warning"
                Window:Notify({
                    Title = "Already Listed!",
                    Content = "You already have an active listing (" .. existingName .. "). Wait until it sells or expires first!",
                    Style = "Warning",
                    Duration = 4,
                })
                autoSellRunning = false
                tgAutoSell:Set(false, true)
                updateLiveStatus()
                return
            end

            local entry = itemByLabel[selectedItemLabel]
            if not entry then
                Window:Notify({
                    Title = "Auction House",
                    Content = "Please select a sellable item first!",
                    Style = "Warning",
                    Duration = 3,
                })
                autoSellRunning = false
                tgAutoSell:Set(false, true)
                return
            end

            local pNum = parseGems(inpPrice and inpPrice:Get() or startPriceText)
            if not pNum then
                Window:Notify({
                    Title = "Auction House",
                    Content = "Enter a valid Start Price (Gems)!",
                    Style = "Warning",
                    Duration = 3,
                })
                autoSellRunning = false
                tgAutoSell:Set(false, true)
                return
            end

            local qtyNum = getEffectiveQty(entry)
            local minP, maxP = getEffectiveRange(entry)

            if minP and pNum < minP then
                Window:Notify({
                    Title = "Auction House",
                    Content = "Start Price too low! Minimum is " .. formatNum(minP) .. " Gems.",
                    Style = "Warning",
                    Duration = 3.5,
                })
                autoSellRunning = false
                tgAutoSell:Set(false, true)
                return
            end

            if maxP and pNum > maxP then
                Window:Notify({
                    Title = "Auction House",
                    Content = "Start Price too high! Maximum is " .. formatNum(maxP) .. " Gems.",
                    Style = "Warning",
                    Duration = 3.5,
                })
                autoSellRunning = false
                tgAutoSell:Set(false, true)
                return
            end

            local bNum = parseGems(inpBuyout and inpBuyout:Get() or buyoutPriceText)
            if bNum and bNum <= pNum then
                Window:Notify({
                    Title = "Auction House",
                    Content = "Buyout Price must be higher than Start Price!",
                    Style = "Warning",
                    Duration = 3.5,
                })
                autoSellRunning = false
                tgAutoSell:Set(false, true)
                return
            end

            -- Live-verify item is still in bag, unequipped & unlocked right before listing
            local liveData = getLivePlayerData()
            local checkRef = {
                k = entry.ref.k,
                id = entry.ref.id,
                n = (entry.ref.k == "stack") and qtyNum or 1,
            }
            if type(liveData) == "table" and type(AuctionMod.Pick) == "function" then
                local okPick, pickedNow, pickErr = pcall(AuctionMod.Pick, liveData, checkRef)
                if okPick and not pickedNow then
                    local reason = tostring(pickErr or "Item is no longer sellable")
                    lastServerMsg = reason
                    lastServerStyle = "Danger"
                    Window:Notify({
                        Title = "Cannot List Item",
                        Content = reason .. " — refreshing list...",
                        Style = "Danger",
                        Duration = 3.5,
                    })
                    autoSellRunning = false
                    tgAutoSell:Set(false, true)
                    refreshItems(true)
                    return
                end
            end

            attemptCount = 0
            lastServerMsg = "Starting auto-list loop..."
            lastServerStyle = "Warning"
            updateLiveStatus()

            task.spawn(function()
                local finalN = 1
                if entry.ref.k == "stack" then
                    finalN = qtyNum
                else
                    local okQ, exactQty = safeCall(AuctionMod.Qty, entry.itemObj)
                    if okQ and exactQty ~= nil then
                        finalN = exactQty
                    end
                end

                local targetFingerprint = entry.fingerprint
                local payloadRef = {
                    k = entry.ref.k,
                    id = entry.ref.id,
                    n = finalN,
                }
                local payloadOpts = {
                    p = pNum,
                    h = selectedHours,
                    b = bNum or nil,
                }

                -- Rebind new item ID when server refunds Gear/Pet after "Auction House is full"
                local function rebindItemIfRefunded()
                    if payloadRef.k == "stack" then return true end
                    local curData = getLivePlayerData()
                    if type(curData) == "table" and type(AuctionMod.Pick) == "function" then
                        local okStill, stillPicked = pcall(AuctionMod.Pick, curData, payloadRef)
                        if okStill and stillPicked then
                            return true
                        end
                    end

                    -- Wait briefly for refund packet to sync, then locate the new ID by fingerprint
                    for _ = 1, 4 do
                        if not autoSellRunning then return false end
                        local fresh = scanSellableItems()
                        local best = nil
                        local bestNum = -1
                        for _, e in ipairs(fresh) do
                            if e.ref.k == payloadRef.k and e.fingerprint == targetFingerprint then
                                local nId = tonumber(string.match(tostring(e.id), "%d+")) or 0
                                if nId >= bestNum then
                                    bestNum = nId
                                    best = e
                                end
                            end
                        end
                        if best then
                            entry = best
                            payloadRef.id = best.ref.id
                            itemList = fresh
                            itemByLabel = {}
                            local opts = {}
                            for _, e in ipairs(fresh) do
                                table.insert(opts, e.label)
                                itemByLabel[e.label] = e
                            end
                            selectedItemLabel = best.label
                            if ddItem then ddItem:Refresh(opts, selectedItemLabel) end
                            return true
                        end
                        task.wait(0.25)
                    end
                    return false
                end

                while autoSellRunning do
                    if attemptCount > 0 then
                        local foundAgain = rebindItemIfRefunded()
                        if not foundAgain then
                            lastServerMsg = "Item no longer in bag"
                            lastServerStyle = "Danger"
                            autoSellRunning = false
                            tgAutoSell:Set(false, true)
                            Window:Notify({
                                Title = "Auction Stopped",
                                Content = "Could not find refunded item in bag.",
                                Style = "Danger",
                                Duration = 3.5,
                            })
                            refreshItems(true)
                            break
                        end
                    end

                    attemptCount = attemptCount + 1
                    updateLiveStatus()

                    local okCall, res = pcall(function()
                        return AuctionRemote:InvokeServer("list", payloadRef, payloadOpts)
                    end)

                    if not autoSellRunning then break end

                    if okCall and type(res) == "table" and res.ok then
                        totalListed = totalListed + 1
                        lastServerMsg = "LISTED! " .. entry.name .. " (" .. formatNum(pNum) .. " Gems)"
                        lastServerStyle = "Success"
                        autoSellRunning = false
                        tgAutoSell:Set(false, true)
                        Window:Notify({
                            Title = "Auction Listed!",
                            Content = entry.name .. " is now on the Auction House for " .. formatNum(pNum) .. " Gems!",
                            Style = "Success",
                            Duration = 4.5,
                        })
                        task.wait(0.6)
                        fetchMyListings()
                        refreshItems(true)
                        break
                    else
                        local rawMsg = (okCall and type(res) == "table" and res.msg)
                            and tostring(res.msg)
                            or "Auction Full / Server Busy"
                        lastServerMsg = rawMsg
                        lastServerStyle = "Warning"

                        if isHardValidationError(string.lower(rawMsg)) then
                            lastServerStyle = "Danger"
                            autoSellRunning = false
                            tgAutoSell:Set(false, true)
                            Window:Notify({
                                Title = "Auction Error",
                                Content = rawMsg,
                                Style = "Danger",
                                Duration = 4,
                            })
                            refreshItems(true)
                            break
                        end

                        updateLiveStatus()
                    end

                    -- Wait retryDelay seconds (interruptible immediately if user toggles off)
                    local waited = 0
                    while autoSellRunning and waited < retryDelay do
                        task.wait(0.25)
                        waited = waited + 0.25
                    end
                end
            end)
        end,
    })

    -- Refresh immediately whenever user opens the Auction tab
    if type(AuctionTab.OnSelect) == "function" then
        AuctionTab:OnSelect(function()
            if not autoSellRunning and (os.clock() - lastMineFetch) >= 5 then
                fetchMyListings()
            end
            if not autoSellRunning then
                refreshItems(true)
            else
                updateLiveStatus()
            end
        end)
    end

    -- Initial scan + fetch active listings ("mine") & visibility-gated background sync ticker
    task.spawn(function()
        local isAlive = Ctx.isAlive or function() return true end
        local shouldUpdateTab = Ctx.shouldUpdateTab or function() return true end
        task.wait(0.6)
        fetchMyListings()
        refreshItems(true)
        local tick = 0
        while isAlive() do
            task.wait(3)
            if shouldUpdateTab(AuctionTab) then
                tick = tick + 1
                if not autoSellRunning and (os.clock() - lastMineFetch) >= 12 then
                    fetchMyListings()
                end
                if not autoSellRunning and (tick % 2 == 0) then
                    refreshItems(true)
                else
                    updateLiveStatus()
                end
            end
        end
    end)
end

initAuctionSell()
