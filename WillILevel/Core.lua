--[[
    Will I Level - Core
    Saved variables, quest scanning, XP tally and level projection.

    Design notes:
    - Saved variables are initialised on ADDON_LOADED (not at file load),
      so defaults are always merged into the real saved data.
    - Quest selections (excluded / planned) are stored per character.
    - The quest log is scanned once and cached; the tally is cached on top
      of that. Both are only rebuilt when something actually changed.
]]

local ADDON, ns = ...
ns.TITLE = "Will I Level"

local TITLE = ns.TITLE
local fmt, max, min, ceil = string.format, math.max, math.min, math.ceil

--------------------------------------------------
-- XP TABLE (XP needed to go from level N to N+1)
--------------------------------------------------

local XP_TO_LEVEL = {
    400, 900, 1400, 2100, 2800, 3600, 4500, 5400, 6500, 7600,
    8800, 10100, 11400, 12900, 14400, 16000, 17700, 19400, 21300, 23200,
    25200, 27300, 29400, 31700, 34000, 36400, 38900, 41400, 44300, 47400,
    50800, 54500, 58600, 62800, 67100, 71600, 76100, 80800, 85700, 90700,
    95800, 101000, 106300, 111800, 117500, 123200, 129100, 135100, 141200, 147500,
    153900, 160400, 167100, 173900, 180800, 187900, 195000, 202300, 209800,
}

--------------------------------------------------
-- HELPERS
--------------------------------------------------

local function Number(value)
    if issecretvalue and issecretvalue(value) then
        return nil
    end
    return type(value) == "number" and value or nil
end

local function Big(value)
    return BreakUpLargeNumbers and BreakUpLargeNumbers(value)
        or tostring(value)
end

ns.Number, ns.Big = Number, Big

function ns.Say(message)
    print("|cffffd100" .. TITLE .. "|r: " .. message)
end

--------------------------------------------------
-- SAVED VARIABLES
--------------------------------------------------

local DEFAULT_OPTIONS = {
    overlayColor        = { r = 0.25, g = 0.95, b = 0.25 },
    plannedOverlayColor = { r = 0.25, g = 0.65, b = 1.00 },
    overlayOpacity      = 100,
    pulseEnabled        = true,
    showOverlay         = true,
    alertSound          = true,
    alertBanner         = true,
    minimapButton       = true,
    minimapAngle        = 215,
}

-- Fill missing (or wrongly typed) values from the defaults.
local function Fill(dst, src)
    for key, value in pairs(src) do
        if type(value) == "table" then
            if type(dst[key]) ~= "table" then
                dst[key] = {}
            end
            Fill(dst[key], value)
        elseif type(dst[key]) ~= type(value) then
            dst[key] = value
        end
    end
end

local function EnsureTable(parent, key)
    if type(parent[key]) ~= "table" then
        parent[key] = {}
    end
    return parent[key]
end

function ns.InitDB()
    if type(WillILevelDB) ~= "table" then
        WillILevelDB = {}
    end

    local db = WillILevelDB
    local options = EnsureTable(db, "options")

    Fill(options, DEFAULT_OPTIONS)
    options.overlayOpacity = max(0, min(100, options.overlayOpacity))

    local chars = EnsureTable(db, "chars")
    local key = (UnitName("player") or "?") .. "-" .. (GetRealmName() or "?")
    local char = EnsureTable(chars, key)

    local excluded = EnsureTable(char, "excluded")
    local planned = EnsureTable(char, "planned")

    -- One-time migration of the old account-wide tables. Entries that do
    -- not belong to this character are harmless: only quests in the log are counted.
    if type(db.excluded) == "table" then
        for id, value in pairs(db.excluded) do
            if excluded[id] == nil then excluded[id] = value end
        end
        db.excluded = nil
    end

    if type(db.planned) == "table" then
        for id, value in pairs(db.planned) do
            if planned[id] == nil then planned[id] = value end
        end
        db.planned = nil
    end

    ns.db = db
    ns.options = options
    ns.excluded = excluded
    ns.planned = planned
end

--------------------------------------------------
-- QUEST API WRAPPERS
--------------------------------------------------

local requested = {}
ns.requested = requested

local function QuestXP(questID)
    if type(GetQuestLogRewardXP) ~= "function" then
        return 0
    end

    local ok, xp = pcall(GetQuestLogRewardXP, questID)
    xp = ok and Number(xp) or nil

    return xp and xp > 0 and xp or 0
end

local function IsComplete(questID, info)
    local isComplete = C_QuestLog and C_QuestLog.IsComplete

    if isComplete then
        local ok, done = pcall(isComplete, questID)

        if ok and not (issecretvalue and issecretvalue(done)) then
            return done == true
        end
    end

    return info.isComplete == true or info.isComplete == 1
end

local function IsFailed(questID)
    local isFailed = C_QuestLog and C_QuestLog.IsFailed

    if not isFailed then
        return false
    end

    local ok, failed = pcall(isFailed, questID)
    return ok and failed == true
end

--------------------------------------------------
-- QUEST SCAN (cached)
--------------------------------------------------

local scan = { completed = {}, incomplete = {} }
local scanDirty, tallyDirty = true, true
local tallyCache

local EMPTY_TALLY = {
    xp = 0, count = 0, uncached = 0,
    excludedCount = 0, excludedXP = 0,
    completedXP = 0, completedCount = 0,
    plannedXP = 0, plannedCount = 0,
}

-- rescan = true when the quest log itself changed.
-- rescan = false when only a selection or an XP value changed.
function ns.Invalidate(rescan)
    tallyDirty = true

    if rescan then
        scanDirty = true
    end
end

local function Rescan()
    scanDirty = false
    tallyDirty = true

    local completed, incomplete = {}, {}
    scan.completed, scan.incomplete = completed, incomplete

    if not (C_QuestLog
        and C_QuestLog.GetNumQuestLogEntries
        and C_QuestLog.GetInfo) then
        return
    end

    local zone = "Other"

    for index = 1, C_QuestLog.GetNumQuestLogEntries() do
        local info = C_QuestLog.GetInfo(index)

        if info then
            if info.isHeader then
                local title = info.title
                zone = (type(title) == "string" and title ~= "")
                    and title or "Other"
            else
                local id = Number(info.questID)

                if id and not info.isHidden and not IsFailed(id) then
                    local title = info.title

                    if type(title) ~= "string" or title == "" then
                        title = "Quest " .. id
                    end

                    local xp = QuestXP(id)

                    if xp == 0
                        and not requested[id]
                        and C_QuestLog.RequestLoadQuestByID
                    then
                        requested[id] = "asked"
                        pcall(C_QuestLog.RequestLoadQuestByID, id)
                    end

                    local list = IsComplete(id, info) and completed or incomplete
                    list[#list + 1] = {
                        id = id, title = title, zone = zone, xp = xp,
                    }
                end
            end
        end
    end
end

-- Returns { completed = {...}, incomplete = {...} } in quest-log order.
-- Entries: { id, title, zone, xp }. Treat the result as read-only.
function ns.Scan()
    if scanDirty then
        Rescan()
    end

    return scan
end

function ns.FindQuest(questID)
    ns.Scan()

    for _, list in ipairs({ scan.completed, scan.incomplete }) do
        for _, quest in ipairs(list) do
            if quest.id == questID then
                return quest, list == scan.completed
            end
        end
    end
end

--------------------------------------------------
-- SELECTION
--------------------------------------------------
-- kind "completed": selected = NOT excluded
-- kind "planned":   selected = planned

function ns.IsSelected(kind, questID)
    if kind == "completed" then
        return not ns.excluded[questID]
    end

    return ns.planned[questID] == true
end

function ns.SetSelected(kind, questID, on)
    if kind == "completed" then
        ns.excluded[questID] = (not on) or nil
    else
        ns.planned[questID] = on or nil
    end
end

local function ListFor(kind)
    ns.Scan()
    return kind == "completed" and scan.completed or scan.incomplete
end

function ns.SelectionChanged()
    ns.Invalidate(false)
    ns.Queue()

    if ns.RefreshWindow then
        ns.RefreshWindow()
    end
end

function ns.SetAll(kind, on)
    for _, quest in ipairs(ListFor(kind)) do
        ns.SetSelected(kind, quest.id, on)
    end

    ns.SelectionChanged()
end

-- If anything in the zone is unselected, select the whole zone;
-- otherwise clear it.
function ns.ToggleZone(kind, zone)
    local list = ListFor(kind)
    local anyOff = false

    for _, quest in ipairs(list) do
        if quest.zone == zone and not ns.IsSelected(kind, quest.id) then
            anyOff = true
            break
        end
    end

    for _, quest in ipairs(list) do
        if quest.zone == zone then
            ns.SetSelected(kind, quest.id, anyOff)
        end
    end

    ns.SelectionChanged()
end

--------------------------------------------------
-- TALLY (cached)
--------------------------------------------------

local function Retally()
    tallyDirty = false

    local tally = {
        xp = 0, count = 0, uncached = 0,
        excludedCount = 0, excludedXP = 0,
        completedXP = 0, completedCount = 0,
        plannedXP = 0, plannedCount = 0,
    }

    for _, quest in ipairs(scan.completed) do
        local xp = quest.xp

        if ns.excluded[quest.id] then
            tally.excludedCount = tally.excludedCount + 1
            tally.excludedXP = tally.excludedXP + xp
        else
            tally.xp = tally.xp + xp
            tally.count = tally.count + 1
            tally.completedXP = tally.completedXP + xp
            tally.completedCount = tally.completedCount + 1

            if xp == 0 and requested[quest.id] == "asked" then
                tally.uncached = tally.uncached + 1
            end
        end
    end

    for _, quest in ipairs(scan.incomplete) do
        if ns.planned[quest.id] then
            local xp = quest.xp

            tally.xp = tally.xp + xp
            tally.count = tally.count + 1
            tally.plannedXP = tally.plannedXP + xp
            tally.plannedCount = tally.plannedCount + 1

            if xp == 0 and requested[quest.id] == "asked" then
                tally.uncached = tally.uncached + 1
            end
        end
    end

    tallyCache = tally
end

-- Treat the returned table as read-only.
function ns.Tally()
    if not ns.db then
        return EMPTY_TALLY
    end

    ns.Scan()

    if tallyDirty or not tallyCache then
        Retally()
    end

    return tallyCache
end

--------------------------------------------------
-- LEVEL PROJECTION
--------------------------------------------------

local levelCap

local function GetLevelCap()
    if levelCap then
        return levelCap
    end

    local cap

    if GameRulesUtil and GameRulesUtil.GetEffectiveMaxLevelForPlayer then
        local ok, value = pcall(GameRulesUtil.GetEffectiveMaxLevelForPlayer)
        cap = ok and Number(value) or nil
    end

    if not cap and GetMaxPlayerLevel then
        local ok, value = pcall(GetMaxPlayerLevel)
        cap = ok and Number(value) or nil
    end

    levelCap = cap or (#XP_TO_LEVEL + 1)
    return levelCap
end

function ns.ProjectLevel(extraXP)
    local currentLevel = Number(UnitLevel("player"))
    local xp = Number(UnitXP("player"))
    local maxXP = Number(UnitXPMax("player"))

    if not (currentLevel and xp and maxXP and maxXP > 0) then
        return nil
    end

    local cap = GetLevelCap()
    local level, total, gained = currentLevel, xp + extraXP, 0

    while total >= maxXP and level < cap do
        total = total - maxXP
        level = level + 1
        gained = gained + 1
        maxXP = XP_TO_LEVEL[level] or XP_TO_LEVEL[#XP_TO_LEVEL]
    end

    return {
        currentLevel = currentLevel,
        resultingLevel = level,
        gainedLevels = gained,
        remainingXP = total,   -- XP into the resulting level
        nextLevelXP = maxXP,   -- size of the resulting level
        capped = level >= cap,
    }
end

-- Rough number of kills of same-level mobs needed to cover `needed` XP.
-- Base kill XP is 45 + 5 * level. Rested XP doubles kill XP until the
-- rested pool is used up. Quest XP is not affected by rested XP.
function ns.KillsToLevel(needed)
    local level = Number(UnitLevel("player"))

    if not level or needed <= 0 then
        return nil
    end

    local perKill = 45 + 5 * level
    local rested = Number(GetXPExhaustion and GetXPExhaustion()) or 0
    local kills

    if rested > 0 then
        if needed <= rested * 2 then
            kills = needed / (perKill * 2)
        else
            kills = (needed - rested) / perKill
        end
    else
        kills = needed / perKill
    end

    return max(1, ceil(kills))
end

function ns.PredictionText(projection)
    if not projection then
        return "Level prediction is currently unavailable."
    end

    if projection.gainedLevels > 0 then
        return fmt(
            "|cff40f240YES|r - the selected quests would gain %d %s (to level %d), with %s XP into the next level.",
            projection.gainedLevels,
            projection.gainedLevels == 1 and "level" or "levels",
            projection.resultingLevel,
            Big(projection.remainingXP)
        )
    end

    local needed = max(0, projection.nextLevelXP - projection.remainingXP)
    local text = "|cffffd100NO|r - you would still need "
        .. Big(needed) .. " XP to level."
    local kills = ns.KillsToLevel(needed)

    if kills then
        text = text .. " (about " .. Big(kills) .. " kills of your level)"
    end

    return text
end

function ns.SummaryLines(tally)
    tally = tally or ns.Tally()

    local lines = {
        fmt(
            "|cff40f240Selected quest XP:|r %s XP (%d %s)",
            Big(tally.xp), tally.count,
            tally.count == 1 and "quest" or "quests"
        ),
        ns.PredictionText(ns.ProjectLevel(tally.xp)),
    }

    if tally.uncached > 0 then
        lines[#lines + 1] = fmt(
            "%d selected quest %s still loading; XP may update when quest data arrives.",
            tally.uncached,
            tally.uncached == 1 and "is" or "are"
        )
    end

    return lines
end

--------------------------------------------------
-- DEBOUNCED REFRESH
--------------------------------------------------

local pending = false

function ns.Queue()
    if pending then
        return
    end

    pending = true

    C_Timer.After(0.2, function()
        pending = false

        if ns.Refresh then
            ns.Refresh()
        end
    end)
end
