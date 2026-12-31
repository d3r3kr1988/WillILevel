--[[
    Will I Level - Overlay
    XP bar overlay, level-ready alert and event handling.
    The overlay is an independent UIParent child to avoid modifying
    Blizzard's protected XP-bar frame hierarchy.
]]

local ADDON, ns = ...
local TITLE, Number, Big = ns.TITLE, ns.Number, ns.Big
local fmt, min, max = string.format, math.min, math.max

local FILL = [[Interface\TargetingFrame\UI-StatusBar]]

local ghost, hostBar, pulseAnimation, label, segCompleted, segPlanned
local last = {}                -- last drawn values; lets Draw skip no-op work
local alertNotified = false
local quietUntil = math.huge   -- no alerts until the login settles

--------------------------------------------------
-- XP BAR DISCOVERY
--------------------------------------------------

local function FindXPBar()
    for _, name in ipairs({
        "MainStatusTrackingBarContainer",
        "SecondaryStatusTrackingBarContainer",
    }) do
        local container = _G[name]

        for _, bar in pairs(container and container.bars or {}) do
            if type(bar) == "table"
                and (bar.isExpBar or bar.ExhaustionLevelFillBar)
                and bar.StatusBar
            then
                return bar.StatusBar
            end
        end
    end

    local classic = _G.MainMenuExpBar

    if classic
        and classic.GetObjectType
        and classic:GetObjectType() == "StatusBar"
    then
        return classic
    end

    return nil
end


--------------------------------------------------
-- PULSE AND ALERT
--------------------------------------------------

local function SetPulse(active)
    if not ghost then
        return
    end

    active = active and ns.options.pulseEnabled and ns.options.showOverlay

    if active then
        ghost:SetAlpha(1)

        if pulseAnimation and not pulseAnimation:IsPlaying() then
            pulseAnimation:Play()
        end
    else
        if pulseAnimation and pulseAnimation:IsPlaying() then
            pulseAnimation:Stop()
        end

        ghost:SetAlpha(1)
    end
end

local function Banner(text)
    if RaidNotice_AddMessage and RaidWarningFrame and ChatTypeInfo then
        pcall(RaidNotice_AddMessage, RaidWarningFrame, text,
            ChatTypeInfo["RAID_WARNING"])
    elseif UIErrorsFrame then
        UIErrorsFrame:AddMessage(text, 0.25, 0.95, 0.25)
    end
end

local function FireAlert()
    local options = ns.options

    print("|cff40f240Will I Level: ENOUGH XP TO LEVEL!|r")
    print(
        "Your selected completed and planned quests contain enough XP to gain a level. "
        .. "Remember to verify that you've selected the correct quests "
        .. "with /wil before returning to town."
    )

    if options.alertBanner then
        Banner("Will I Level: enough quest XP to level!")
    end

    if options.alertSound then
        pcall(PlaySound, SOUNDKIT and SOUNDKIT.READY_CHECK or 8960)
    end
end

-- Returns the projection and whether it gains a level.
local function UpdateAlert(tally, allowPulse)
    local projection = ns.ProjectLevel(tally.xp)
    local ready = projection and projection.gainedLevels > 0

    if ready then
        if not alertNotified then
            alertNotified = true

            -- Staying quiet right after login/reload: the state is tracked,
            -- but we only announce a change that happens while playing.
            if GetTime() >= quietUntil then
                FireAlert()
            end
        end

        SetPulse(allowPulse == true)
    else
        alertNotified = false
        SetPulse(false)
    end

    return projection, ready
end

--------------------------------------------------
-- OVERLAY FRAME
--------------------------------------------------

local function Attach(bar)
    if hostBar == bar and ghost then
        return
    end

    hostBar = bar
    last.bar = nil

    if not ghost then
        -- Never parent the overlay to Blizzard's XP bar. Keeping it under
        -- UIParent avoids adding addon frames to the protected frame tree.
        ghost = CreateFrame("Frame", nil, UIParent)
        ghost:EnableMouse(false)

        pulseAnimation = ghost:CreateAnimationGroup()
        pulseAnimation:SetLooping("BOUNCE")

        local alpha = pulseAnimation:CreateAnimation("Alpha")
        alpha:SetFromAlpha(0.70)
        alpha:SetToAlpha(1)
        alpha:SetDuration(0.8)
        alpha:SetSmoothing("IN_OUT")

        -- A neutral texture so custom colors display accurately.
        segCompleted = ghost:CreateTexture(nil, "ARTWORK", nil, 1)
        segCompleted:SetTexture(FILL)
        segCompleted:Hide()

        segPlanned = ghost:CreateTexture(nil, "ARTWORK", nil, 2)
        segPlanned:SetTexture(FILL)
        segPlanned:Hide()

        label = ghost:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        label:SetPoint("CENTER", ghost, "CENTER", 0, 0)
        label:Hide()
    end

    ghost:SetFrameStrata(bar:GetFrameStrata())
    ghost:SetFrameLevel(bar:GetFrameLevel() + 1)
end

-- Position using screen coordinates rather than anchoring to the Blizzard
-- XP bar. This keeps the addon frame completely independent of that frame.
local function PositionGhost(bar)
    local left, bottom = bar:GetLeft(), bar:GetBottom()
    local width, height = bar:GetWidth(), bar:GetHeight()

    if not (left and bottom and width and height and width > 0 and height > 0) then
        return false
    end

    local scale = bar:GetEffectiveScale() / UIParent:GetEffectiveScale()

    ghost:ClearAllPoints()
    ghost:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", left, bottom)
    ghost:SetSize(width * scale, height * scale)

    return true
end

local function Paint()
    local options = ns.options
    local alpha = options.overlayOpacity / 100
    local c, p = options.overlayColor, options.plannedOverlayColor

    segCompleted:SetVertexColor(c.r, c.g, c.b, alpha)
    segPlanned:SetVertexColor(p.r, p.g, p.b, alpha)
end

local function Place(texture, fromXP, toXP, maxXP, width)
    local a = min(max(fromXP / maxXP, 0), 1)
    local b = min(max(toXP / maxXP, 0), 1)

    if b - a <= 0 or width <= 0 then
        texture:Hide()
        return
    end

    texture:ClearAllPoints()
    texture:SetPoint("TOPLEFT", ghost, "TOPLEFT", a * width, 0)
    texture:SetPoint("BOTTOMLEFT", ghost, "BOTTOMLEFT", a * width, 0)
    texture:SetWidth((b - a) * width)
    texture:SetTexCoord(a, b, 0, 1)
    texture:Show()
end

--------------------------------------------------
-- DRAW
--------------------------------------------------

-- force = true after an option changed (colors, opacity, toggles).
function ns.Draw(force)
    if not ns.db then
        return
    end

    local options = ns.options
    local tally = ns.Tally()
    local bar = FindXPBar()

    if not bar then
        ns.problem = "the game's XP bar isn't available."
        last.xp = nil
        UpdateAlert(tally, false)
        return
    end

    Attach(bar)

    if not PositionGhost(bar) then
        ns.problem = "the game's XP bar position isn't available."
        last.xp = nil
        UpdateAlert(tally, false)
        ghost:Hide()
        return
    end

    local xp = Number(UnitXP("player"))
    local maxXP = Number(UnitXPMax("player"))
    local width = Number(bar:GetWidth())
    local level = Number(UnitLevel("player"))

    local disabled = IsXPUserDisabled and IsXPUserDisabled()
    local atCap = GameRulesUtil
        and GameRulesUtil.IsPlayerAtEffectiveMaxLevel
        and GameRulesUtil.IsPlayerAtEffectiveMaxLevel()

    if disabled or atCap then
        ns.problem = "XP is disabled or you're at the level cap."
    elseif not (xp and maxXP and maxXP > 0 and width) then
        ns.problem = "the game isn't reporting your XP or XP bar size."
    else
        ns.problem = nil
    end

    if ns.problem then
        last.xp = nil
        UpdateAlert(tally, false)
        ghost:Hide()
        return
    end

    -- Nothing that affects the drawing has changed: skip the work.
    if not force
        and last.bar == bar
        and last.xp == xp
        and last.maxXP == maxXP
        and last.width == width
        and last.level == level
        and last.completed == tally.completedXP
        and last.planned == tally.plannedXP
    then
        return
    end

    last.bar, last.xp, last.maxXP = bar, xp, maxXP
    last.width, last.level = width, level
    last.completed, last.planned = tally.completedXP, tally.plannedXP

    -- The alert is independent of overlay visibility.
    local projection, ready = UpdateAlert(tally, true)

    if not options.showOverlay then
        SetPulse(false)
        label:Hide()
        ghost:Hide()
        return
    end

    ghost:Show()
    Paint()

    -- Completed quest XP first, then planned quest XP, on the same scale.
    Place(segCompleted, xp, xp + tally.completedXP, maxXP, width)
    Place(
        segPlanned,
        xp + tally.completedXP,
        xp + tally.completedXP + tally.plannedXP,
        maxXP, width
    )

    if ready then
        label:SetText("+" .. Big(projection.remainingXP) .. " XP over")
        label:Show()
    else
        label:Hide()
    end
end

function ns.Refresh()
    ns.Draw()

    if ns.RefreshWindow then
        ns.RefreshWindow()
    end
end

--------------------------------------------------
-- QUEST TOOLTIPS: show the quest's XP and whether it is counted
--------------------------------------------------

local function HookQuestTooltips()
    if ns.questTooltipHooked
        or not (TooltipDataProcessor
            and TooltipDataProcessor.AddTooltipPostCall
            and Enum
            and Enum.TooltipDataType
            and Enum.TooltipDataType.Quest)
    then
        return
    end

    ns.questTooltipHooked = true

    TooltipDataProcessor.AddTooltipPostCall(
        Enum.TooltipDataType.Quest,
        function(tooltip, data)
            pcall(function()
                local id = data and Number(data.id)

                if not id then
                    return
                end

                local quest, isComplete = ns.FindQuest(id)

                if not quest or quest.xp == 0 then
                    return
                end

                local state

                if isComplete then
                    state = ns.excluded[id] and "excluded" or "counted"
                else
                    state = ns.planned[id] and "planned" or "not planned"
                end

                tooltip:AddLine(
                    fmt("%s: %s XP (%s)", TITLE, Big(quest.xp), state),
                    0.25, 1, 0.25
                )
            end)
        end
    )
end

--------------------------------------------------
-- EVENTS
--------------------------------------------------

local events = CreateFrame("Frame")
local firstEntry = true

for _, event in ipairs({
    "ADDON_LOADED",
    "PLAYER_LOGIN",
    "PLAYER_ENTERING_WORLD",
    "PLAYER_XP_UPDATE",
    "PLAYER_LEVEL_UP",
    "QUEST_LOG_UPDATE",
    "QUEST_TURNED_IN",
    "QUEST_REMOVED",
    "QUEST_ACCEPTED",
    "QUEST_DATA_LOAD_RESULT",
    "EDIT_MODE_LAYOUTS_UPDATED",
}) do
    pcall(events.RegisterEvent, events, event)
end

events:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" then
        if arg1 ~= ADDON then
            return
        end

        events:UnregisterEvent("ADDON_LOADED")
        ns.InitDB()

        if ns.UpdateMinimapButton then
            ns.UpdateMinimapButton()
        end

        return
    end

    if not ns.db then
        return
    end

    if event == "PLAYER_LOGIN" then
        -- Bind again: the character name is certain now, and the saved
        -- table may have arrived after ADDON_LOADED.
        ns.InitDB()
        ns.db.logins = (tonumber(ns.db.logins) or 0) + 1

        if ns.UpdateMinimapButton then
            ns.UpdateMinimapButton()
        end

        ns.Invalidate(true)

    elseif event == "PLAYER_ENTERING_WORLD" then
        if firstEntry then
            firstEntry = false
            quietUntil = GetTime() + 8
            HookQuestTooltips()
        end

        ns.Invalidate(true)

    elseif event == "PLAYER_XP_UPDATE"
        or event == "PLAYER_LEVEL_UP"
        or event == "EDIT_MODE_LAYOUTS_UPDATED"
    then
        -- Only the bar needs to be redrawn.

    elseif event == "QUEST_TURNED_IN" then
        -- The only time a choice is forgotten. QUEST_REMOVED and quest log
        -- checks during loading can wipe choices that are still wanted.
        local questID = Number(arg1)

        if questID then
            ns.excluded[questID] = nil
            ns.planned[questID] = nil
        end

        ns.Invalidate(true)

    elseif event == "QUEST_DATA_LOAD_RESULT" then
        local questID = Number(arg1)

        if questID and ns.requested[questID] then
            ns.requested[questID] = "loaded"
        end

        ns.Invalidate(true)

    else
        ns.Invalidate(true)
    end

    ns.Queue()
end)
