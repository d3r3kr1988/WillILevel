--[[
    Will I Level - UI
    One window with three tabs (Completed / Planned / Options), a small
    minimap button and the /wil slash commands. Windows are created the
    first time they are opened.
]]

local ADDON, ns = ...
local TITLE, Big = ns.TITLE, ns.Big
local Say = ns.Say
local fmt, min = string.format, math.min

local ROW_HEIGHT = 29

local win, content
local rows, headers = {}, {}
local RefreshWindow, RefreshList, RefreshOptions

local KIND = {
    completed = {
        instruction = "Check the quests you plan to turn in. Unchecked quests are excluded.",
        empty = "No completed, unturned-in quests in your quest log.",
        clear = "Deselect All",
    },
    planned = {
        instruction = "Select incomplete quests whose XP you want included in your level projection.",
        empty = "No incomplete quests in your quest log.",
        clear = "Clear Selection",
    },
}

--------------------------------------------------
-- OPEN QUEST IN QUEST LOG
--------------------------------------------------

local function OpenQuestInLog(questID)
    if not _G.WorldMapFrame and C_AddOns and C_AddOns.LoadAddOn then
        pcall(C_AddOns.LoadAddOn, "Blizzard_WorldMap")
    end

    local panel = _G.WorldMapFrame or _G.QuestLogFrame

    if panel then
        if ShowUIPanel then
            ShowUIPanel(panel)
        else
            panel:Show()
        end
    end

    C_Timer.After(0.15, function()
        if type(QuestMapFrame_OpenToQuestDetails) == "function" then
            pcall(QuestMapFrame_OpenToQuestDetails, questID)
        end

        if C_QuestLog and type(C_QuestLog.SetSelectedQuest) == "function" then
            pcall(C_QuestLog.SetSelectedQuest, questID)
        elseif C_QuestLog
            and type(C_QuestLog.GetLogIndexForQuestID) == "function"
            and type(SelectQuestLogEntry) == "function"
        then
            local index = C_QuestLog.GetLogIndexForQuestID(questID)

            if index then
                pcall(SelectQuestLogEntry, index)
            end
        end
    end)
end

--------------------------------------------------
-- WIDGET HELPERS
--------------------------------------------------

local function MakeButton(parent, text, width, anchor, x, y, callback)
    local button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")

    button:SetSize(width, 26)
    button:SetPoint(anchor, parent, anchor, x, y)
    button:SetText(text)
    button:SetScript("OnClick", callback)

    return button
end

local function SetTabAppearance(tab, active)
    tab.isActive = active

    if active then
        tab.background:SetColorTexture(0.22, 0.19, 0.13, 0.85)
        tab.label:SetTextColor(1, 0.82, 0.42)
        tab.underline:Show()
    else
        tab.background:SetColorTexture(0.12, 0.12, 0.12, 0.35)
        tab.label:SetTextColor(0.72, 0.72, 0.72)
        tab.underline:Hide()
    end
end

-- Flat navigation tabs, separate from the raised action buttons.
local function MakeTab(parent, text, width, x, callback)
    local tab = CreateFrame("Button", nil, parent)
    tab:SetSize(width, 30)
    tab:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -38)

    tab.background = tab:CreateTexture(nil, "BACKGROUND")
    tab.background:SetAllPoints()

    tab.label = tab:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    tab.label:SetPoint("CENTER", tab, "CENTER", 0, 1)
    tab.label:SetText(text)

    tab.underline = tab:CreateTexture(nil, "ARTWORK")
    tab.underline:SetPoint("BOTTOMLEFT", tab, "BOTTOMLEFT", 0, 0)
    tab.underline:SetPoint("BOTTOMRIGHT", tab, "BOTTOMRIGHT", 0, 0)
    tab.underline:SetHeight(2)
    tab.underline:SetColorTexture(0.72, 0.52, 0.18, 1)

    SetTabAppearance(tab, false)

    tab:SetScript("OnEnter", function(self)
        if not self.isActive then
            self.label:SetTextColor(1, 0.82, 0.42)
            self.background:SetColorTexture(0.18, 0.18, 0.18, 0.55)
        end
    end)
    tab:SetScript("OnLeave", function(self)
        if not self.isActive then
            SetTabAppearance(self, false)
        end
    end)
    tab:SetScript("OnClick", callback)

    return tab
end

local function NewHeader()
    local header = CreateFrame("Frame", nil, content)
    header:SetHeight(27)

    local background = header:CreateTexture(nil, "BACKGROUND")
    background:SetAllPoints()
    background:SetColorTexture(0.10, 0.09, 0.07, 0.92)

    header.text = header:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    header.text:SetPoint("LEFT", header, "LEFT", 9, 0)
    header.text:SetJustifyH("LEFT")
    header.text:SetTextColor(1, 0.78, 0.22)

    local underline = header:CreateTexture(nil, "ARTWORK")
    underline:SetColorTexture(0.65, 0.48, 0.16, 0.85)
    underline:SetPoint("BOTTOMLEFT", header, "BOTTOMLEFT", 0, 0)
    underline:SetPoint("BOTTOMRIGHT", header, "BOTTOMRIGHT", 0, 0)
    underline:SetHeight(1)

    -- Select or clear every quest in this zone.
    local toggle = CreateFrame("Button", nil, header)
    toggle:SetSize(90, 20)
    toggle:SetPoint("RIGHT", header, "RIGHT", -6, 0)

    local toggleText = toggle:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    toggleText:SetAllPoints()
    toggleText:SetJustifyH("RIGHT")
    toggleText:SetText("Toggle zone")

    toggle:SetScript("OnClick", function(self)
        ns.ToggleZone(win.activeTab, self:GetParent().zone)
    end)
    toggle:SetScript("OnEnter", function()
        toggleText:SetTextColor(1, 0.82, 0)
    end)
    toggle:SetScript("OnLeave", function()
        toggleText:SetTextColor(1, 1, 1)
    end)

    return header
end

local function NewRow()
    local row = CreateFrame("Frame", nil, content)
    row:SetHeight(28)

    local check = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
    check:SetSize(24, 24)
    check:SetPoint("LEFT", row, "LEFT", 0, 0)
    check:SetScript("OnClick", function(self)
        ns.SetSelected(win.activeTab, row.questID, self:GetChecked() == true)
        ns.SelectionChanged()
    end)
    row.check = check

    local nameButton = CreateFrame("Button", nil, row)
    nameButton:SetPoint("LEFT", check, "RIGHT", 2, 0)
    nameButton:SetSize(350, 24)

    row.questName = nameButton:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    row.questName:SetAllPoints(nameButton)
    row.questName:SetJustifyH("LEFT")

    nameButton:SetScript("OnClick", function()
        OpenQuestInLog(row.questID)
    end)
    nameButton:SetScript("OnEnter", function(self)
        row.questName:SetTextColor(1, 0.82, 0)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Click to open this quest in the quest log.", 1, 1, 1)
        GameTooltip:Show()
    end)
    nameButton:SetScript("OnLeave", function()
        row.questName:SetTextColor(row.nr, row.ng, row.nb)
        GameTooltip:Hide()
    end)

    row.xpText = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    row.xpText:SetPoint("RIGHT", row, "RIGHT", -8, 0)
    row.xpText:SetJustifyH("RIGHT")

    return row
end

--------------------------------------------------
-- QUEST LIST (Completed and Planned tabs)
--------------------------------------------------

RefreshList = function()
    local kind = win.activeTab
    local config = KIND[kind]
    local scan = ns.Scan()
    local quests = kind == "completed" and scan.completed or scan.incomplete
    local tally = ns.Tally()
    local tint = ns.options.plannedOverlayColor

    win.instruction:SetText(config.instruction)
    win.clearButton:SetText(config.clear)

    local usedRows, usedHeaders, line, previousZone = 0, 0, 0, nil

    for _, quest in ipairs(quests) do
        if quest.zone ~= previousZone then
            usedHeaders = usedHeaders + 1
            line = line + 1

            local header = headers[usedHeaders]

            if not header then
                header = NewHeader()
                headers[usedHeaders] = header
            end

            header.zone = quest.zone
            header.text:SetText(quest.zone)
            header:ClearAllPoints()
            header:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -((line - 1) * ROW_HEIGHT))
            header:SetPoint("TOPRIGHT", content, "TOPRIGHT", 0, -((line - 1) * ROW_HEIGHT))
            header:Show()

            previousZone = quest.zone
        end

        usedRows = usedRows + 1
        line = line + 1

        local row = rows[usedRows]

        if not row then
            row = NewRow()
            rows[usedRows] = row
        end

        local selected = ns.IsSelected(kind, quest.id)
        local xr, xg, xb

        if not selected then
            row.nr, row.ng, row.nb = 0.75, 0.75, 0.75
            xr, xg, xb = 0.65, 0.65, 0.65
        elseif kind == "planned" then
            row.nr = min(1, tint.r + 0.35)
            row.ng = min(1, tint.g + 0.25)
            row.nb = min(1, tint.b + 0.10)
            xr, xg, xb = tint.r, tint.g, tint.b
        else
            row.nr, row.ng, row.nb = 0.9, 0.9, 0.9
            xr, xg, xb = 0.35, 1, 0.35
        end

        row.questID = quest.id
        row.questName:SetText(quest.title)
        row.questName:SetTextColor(row.nr, row.ng, row.nb)
        row.xpText:SetText(Big(quest.xp) .. " XP")
        row.xpText:SetTextColor(xr, xg, xb)
        row.check:SetChecked(selected)

        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -((line - 1) * ROW_HEIGHT))
        row:SetPoint("TOPRIGHT", content, "TOPRIGHT", 0, -((line - 1) * ROW_HEIGHT))
        row:Show()
    end

    for index = usedRows + 1, #rows do
        rows[index]:Hide()
    end

    for index = usedHeaders + 1, #headers do
        headers[index]:Hide()
    end

    content:SetHeight(math.max(1, line * ROW_HEIGHT))

    local summary

    if kind == "completed" then
        summary = fmt(
            "|cff40f240Selected:|r %s XP (%d)     |cffff6060Excluded:|r %s XP (%d)",
            Big(tally.completedXP), tally.completedCount,
            Big(tally.excludedXP), tally.excludedCount
        )

        if tally.plannedCount > 0 then
            summary = summary .. fmt(
                "     |cff80c0ffPlanned:|r %s XP (%d)",
                Big(tally.plannedXP), tally.plannedCount
            )
        end
    else
        summary = fmt(
            "|cff80c0ffPlanned:|r %s XP (%d %s)",
            Big(tally.plannedXP), tally.plannedCount,
            tally.plannedCount == 1 and "quest" or "quests"
        )
    end

    win.summary:SetText(summary)

    if #quests == 0 then
        win.prediction:SetText(config.empty)
    else
        win.prediction:SetText(ns.PredictionText(ns.ProjectLevel(tally.xp)))
    end
end

--------------------------------------------------
-- OPTIONS TAB
--------------------------------------------------

local function PickColor(key, texture)
    local current = ns.options[key]
    local previous = { r = current.r, g = current.g, b = current.b }

    local function Apply()
        local r, g, b = ColorPickerFrame:GetColorRGB()

        ns.options[key] = { r = r, g = g, b = b }
        texture:SetColorTexture(r, g, b, 1)
        ns.Draw(true)
    end

    local function Cancel()
        ns.options[key] = { r = previous.r, g = previous.g, b = previous.b }
        texture:SetColorTexture(previous.r, previous.g, previous.b, 1)
        ns.Draw(true)
    end

    if ColorPickerFrame.SetupColorPickerAndShow then
        ColorPickerFrame:SetupColorPickerAndShow({
            r = previous.r, g = previous.g, b = previous.b,
            hasOpacity = false,
            swatchFunc = Apply,
            opacityFunc = Apply,
            cancelFunc = Cancel,
        })
    else
        ColorPickerFrame.hasOpacity = false
        ColorPickerFrame.func = Apply
        ColorPickerFrame.opacityFunc = Apply
        ColorPickerFrame.cancelFunc = Cancel
        ColorPickerFrame.previousValues = previous
        ColorPickerFrame:SetColorRGB(previous.r, previous.g, previous.b)
        ColorPickerFrame:Show()
    end
end

local function MakeSwatch(panel, text, y, key)
    local label = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    label:SetPoint("TOPLEFT", panel, "TOPLEFT", 4, y)
    label:SetText(text)

    local swatch = CreateFrame("Button", nil, panel)
    swatch:SetSize(42, 24)
    swatch:SetPoint("TOPLEFT", panel, "TOPLEFT", 230, y + 4)

    local border = swatch:CreateTexture(nil, "BACKGROUND")
    border:SetAllPoints()
    border:SetColorTexture(0.8, 0.8, 0.8, 1)

    local texture = swatch:CreateTexture(nil, "ARTWORK")
    texture:SetPoint("TOPLEFT", swatch, "TOPLEFT", 2, -2)
    texture:SetPoint("BOTTOMRIGHT", swatch, "BOTTOMRIGHT", -2, 2)

    swatch:SetScript("OnClick", function()
        PickColor(key, texture)
    end)

    texture.key = key
    return texture
end

local function MakeCheck(panel, text, y, key, after)
    local check = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
    check:SetSize(26, 26)
    check:SetPoint("TOPLEFT", panel, "TOPLEFT", -4, y)

    local label = check:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    label:SetPoint("LEFT", check, "RIGHT", 4, 0)
    label:SetText(text)

    check:SetScript("OnClick", function(self)
        ns.options[key] = self:GetChecked() == true

        if after then
            after()
        end

        ns.Draw(true)
    end)

    check.key = key
    return check
end

local function BuildOptions()
    local panel = CreateFrame("Frame", nil, win)
    panel:SetPoint("TOPLEFT", win, "TOPLEFT", 24, -78)
    panel:SetSize(490, 365)

    panel.swatches = {
        MakeSwatch(panel, "Completed quest XP color", -6, "overlayColor"),
        MakeSwatch(panel, "Planned quest XP color", -46, "plannedOverlayColor"),
    }

    local help = panel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    help:SetPoint("TOPLEFT", panel, "TOPLEFT", 4, -70)
    help:SetText("Completed XP uses the first color; planned XP uses the second.")

    local opacityLabel = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    opacityLabel:SetPoint("TOPLEFT", panel, "TOPLEFT", 4, -92)
    opacityLabel:SetText("Overlay opacity")

    local opacityValue = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    opacityValue:SetPoint("LEFT", opacityLabel, "RIGHT", 18, 0)

    local slider = CreateFrame("Slider", nil, panel)
    slider:SetSize(220, 16)
    slider:SetPoint("TOPLEFT", panel, "TOPLEFT", 6, -121)
    slider:SetOrientation("HORIZONTAL")
    slider:SetMinMaxValues(0, 100)
    slider:SetValueStep(5)
    slider:SetObeyStepOnDrag(true)

    local track = slider:CreateTexture(nil, "BACKGROUND")
    track:SetColorTexture(0.15, 0.15, 0.15, 1)
    track:SetPoint("LEFT", slider, "LEFT", 0, 0)
    track:SetPoint("RIGHT", slider, "RIGHT", 0, 0)
    track:SetHeight(6)

    local thumb = slider:CreateTexture(nil, "ARTWORK")
    thumb:SetSize(14, 20)
    thumb:SetColorTexture(0.85, 0.85, 0.85, 1)
    slider:SetThumbTexture(thumb)

    local minimum = slider:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    minimum:SetPoint("TOPLEFT", slider, "BOTTOMLEFT", 0, -5)
    minimum:SetText("0%")

    local maximum = slider:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    maximum:SetPoint("TOPRIGHT", slider, "BOTTOMRIGHT", 0, -5)
    maximum:SetText("100%")

    slider:SetScript("OnValueChanged", function(_, value)
        value = math.floor(value + 0.5)
        ns.options.overlayOpacity = value
        opacityValue:SetText(value .. "%")
        ns.Draw(true)
    end)

    panel.slider = slider

    panel.checks = {
        MakeCheck(panel, "Show XP overlay", -165, "showOverlay"),
        MakeCheck(panel, "Enable pulse animation", -195, "pulseEnabled"),
        MakeCheck(panel, "Play a sound when you have enough XP to level", -225, "alertSound"),
        MakeCheck(panel, "Show an on-screen banner when you have enough XP to level", -255, "alertBanner"),
        MakeCheck(panel, "Show minimap button", -285, "minimapButton", function()
            ns.UpdateMinimapButton()
        end),
    }

    return panel
end

RefreshOptions = function()
    local panel = win.optionsPanel

    for _, texture in ipairs(panel.swatches) do
        local c = ns.options[texture.key]
        texture:SetColorTexture(c.r, c.g, c.b, 1)
    end

    for _, check in ipairs(panel.checks) do
        check:SetChecked(ns.options[check.key])
    end

    panel.slider:SetValue(ns.options.overlayOpacity)
end

--------------------------------------------------
-- WINDOW
--------------------------------------------------

RefreshWindow = function()
    if not (win and win:IsShown() and win.activeTab) then
        return
    end

    if win.activeTab == "options" then
        RefreshOptions()
    else
        RefreshList()
    end
end

ns.RefreshWindow = RefreshWindow

local function SetTab(tab)
    win.activeTab = tab

    local isList = tab ~= "options"

    win.listPanel:SetShown(isList)

    if not isList and not win.optionsPanel then
        win.optionsPanel = BuildOptions()
    end

    if win.optionsPanel then
        win.optionsPanel:SetShown(not isList)
    end

    for key, button in pairs(win.tabs) do
        SetTabAppearance(button, key == tab)
    end

    RefreshWindow()
end

local function CreateWindow()
    win = CreateFrame("Frame", "WillILevelQuestWindow", UIParent, "BackdropTemplate")
    win:SetSize(560, 520)
    win:SetPoint("CENTER")
    win:SetFrameStrata("DIALOG")
    win:SetClampedToScreen(true)
    win:SetMovable(true)
    win:EnableMouse(true)
    win:RegisterForDrag("LeftButton")
    win:SetScript("OnDragStart", win.StartMoving)
    win:SetScript("OnDragStop", win.StopMovingOrSizing)
    win:SetScript("OnShow", RefreshWindow)
    win:SetBackdrop({
        bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
        edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
        tile = true, tileSize = 32, edgeSize = 32,
        insets = { left = 11, right = 12, top = 12, bottom = 11 },
    })
    win:SetBackdropColor(0.05, 0.05, 0.05, 0.95)
    win:Hide()

    -- Escape closes the window.
    table.insert(UISpecialFrames, "WillILevelQuestWindow")

    local title = win:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOP", win, "TOP", 0, -18)
    title:SetText(TITLE)

    local close = CreateFrame("Button", nil, win, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", win, "TOPRIGHT", -6, -6)

    MakeButton(win, "Close", 90, "BOTTOMRIGHT", -24, 22, function()
        win:Hide()
    end)

    win.tabs = {
        completed = MakeTab(win, "Completed", 145, 24, function() SetTab("completed") end),
        planned = MakeTab(win, "Planned Quests", 145, 169, function() SetTab("planned") end),
        options = MakeTab(win, "Options", 110, 314, function() SetTab("options") end),
    }

    -- Everything the two quest tabs share lives in one panel.
    local list = CreateFrame("Frame", nil, win)
    list:SetAllPoints(win)
    win.listPanel = list

    win.instruction = list:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    win.instruction:SetPoint("TOPLEFT", list, "TOPLEFT", 24, -72)

    win.summary = list:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    win.summary:SetPoint("TOPLEFT", win.instruction, "BOTTOMLEFT", 0, -13)

    win.prediction = list:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    win.prediction:SetPoint("TOPLEFT", win.summary, "BOTTOMLEFT", 0, -5)

    local divider = list:CreateTexture(nil, "ARTWORK")
    divider:SetColorTexture(0.6, 0.6, 0.6, 0.45)
    divider:SetPoint("TOPLEFT", list, "TOPLEFT", 20, -129)
    divider:SetPoint("TOPRIGHT", list, "TOPRIGHT", -20, -129)
    divider:SetHeight(1)

    local scroll = CreateFrame("ScrollFrame", "WillILevelQuestScrollFrame",
        list, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", list, "TOPLEFT", 24, -140)
    scroll:SetPoint("BOTTOMRIGHT", list, "BOTTOMRIGHT", -44, 94)

    content = CreateFrame("Frame", nil, scroll)
    content:SetSize(470, 1)
    scroll:SetScrollChild(content)

    MakeButton(list, "Select All", 100, "BOTTOMLEFT", 24, 22, function()
        ns.SetAll(win.activeTab, true)
    end)

    win.clearButton = MakeButton(list, "Deselect All", 110, "BOTTOMLEFT", 24, 54, function()
        ns.SetAll(win.activeTab, false)
    end)
end

function ns.ShowWindow(tab)
    if not win then
        CreateWindow()
    end

    SetTab(tab or "completed")
    win:Show()
end

function ns.ToggleWindow()
    if win and win:IsShown() then
        win:Hide()
    else
        ns.ShowWindow("completed")
    end
end

--------------------------------------------------
-- MINIMAP BUTTON
--------------------------------------------------

local minimapButton

local function PlaceMinimapButton()
    local angle = math.rad(ns.options.minimapAngle)
    local radius = (Minimap:GetWidth() / 2) + 5

    minimapButton:ClearAllPoints()
    minimapButton:SetPoint(
        "CENTER", Minimap, "CENTER",
        math.cos(angle) * radius, math.sin(angle) * radius
    )
end

local function DragMinimapButton()
    local centerX, centerY = Minimap:GetCenter()
    local cursorX, cursorY = GetCursorPosition()
    local scale = Minimap:GetEffectiveScale()

    if not centerX then
        return
    end

    local atan2 = math.atan2 or math.atan

    ns.options.minimapAngle = math.deg(atan2(
        cursorY / scale - centerY,
        cursorX / scale - centerX
    ))

    PlaceMinimapButton()
end

local function CreateMinimapButton()
    local button = CreateFrame("Button", "WillILevelMinimapButton", Minimap)
    button:SetSize(31, 31)
    button:SetFrameStrata("MEDIUM")
    button:SetFrameLevel(8)
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:RegisterForDrag("LeftButton")

    local icon = button:CreateTexture(nil, "BACKGROUND")
    icon:SetSize(20, 20)
    icon:SetPoint("CENTER", button, "CENTER", 0, 0)
    icon:SetTexture("Interface\\Icons\\INV_Misc_Note_01")

    local border = button:CreateTexture(nil, "OVERLAY")
    border:SetSize(53, 53)
    border:SetPoint("TOPLEFT", button, "TOPLEFT", 0, 0)
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")

    button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

    button:SetScript("OnClick", function(_, mouseButton)
        if mouseButton == "RightButton" then
            ns.ShowWindow("options")
        else
            ns.ToggleWindow()
        end
    end)
    button:SetScript("OnDragStart", function(self)
        self:SetScript("OnUpdate", DragMinimapButton)
    end)
    button:SetScript("OnDragStop", function(self)
        self:SetScript("OnUpdate", nil)
    end)
    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText(TITLE, 1, 0.82, 0)

        for _, line in ipairs(ns.SummaryLines()) do
            GameTooltip:AddLine(line, 1, 1, 1, true)
        end

        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("Left-click: quests    Right-click: options", 0.7, 0.7, 0.7)
        GameTooltip:AddLine("Drag: move this button", 0.7, 0.7, 0.7)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    return button
end

-- Creates the button the first time it is wanted, then shows/hides it.
function ns.UpdateMinimapButton()
    if not ns.db then
        return
    end

    if ns.options.minimapButton then
        if not minimapButton then
            minimapButton = CreateMinimapButton()
        end

        PlaceMinimapButton()
        minimapButton:Show()
    elseif minimapButton then
        minimapButton:Hide()
    end
end

--------------------------------------------------
-- CHAT OUTPUT
--------------------------------------------------

local function PrintSummary()
    for _, line in ipairs(ns.SummaryLines()) do
        Say(line)
    end

    ns.Draw(true)

    if ns.problem then
        Say("Nothing drawn: " .. ns.problem)
    end
end

local function PrintQuestList()
    local quests = ns.Scan().completed

    if #quests == 0 then
        Say("No completed, unturned-in quests found.")
        return
    end

    Say("Completed quests (use /wil toggle <number>)")

    local includedXP, excludedXP = 0, 0

    for index, quest in ipairs(quests) do
        if ns.excluded[quest.id] then
            excludedXP = excludedXP + quest.xp
            print(fmt("|cffff6060[EXCLUDED]|r %d. %s - %s XP",
                index, quest.title, Big(quest.xp)))
        else
            includedXP = includedXP + quest.xp
            print(fmt("|cff40f240[INCLUDED]|r %d. %s - %s XP",
                index, quest.title, Big(quest.xp)))
        end
    end

    print(fmt("|cffffd100Counted:|r %s XP    |cffff6060Excluded:|r %s XP",
        Big(includedXP), Big(excludedXP)))
end

local function SetQuestSelection(number, shouldExclude)
    local quests = ns.Scan().completed
    number = tonumber(number)

    if not number
        or number ~= math.floor(number)
        or not quests[number]
    then
        Say("Invalid quest number. Use /wil list.")
        return
    end

    local quest = quests[number]

    ns.SetSelected("completed", quest.id, not shouldExclude)
    ns.SelectionChanged()
    Say((shouldExclude and "Excluded " or "Included ") .. quest.title .. ".")
    PrintSummary()
end

--------------------------------------------------
-- MAP DEBUG: a window with text that can be copied
--------------------------------------------------

local copyWindow

local function ShowCopyWindow(text)
    if not copyWindow then
        local f = CreateFrame("Frame", "WillILevelCopyWindow", UIParent, "BackdropTemplate")
        f:SetSize(520, 360)
        f:SetPoint("CENTER")
        f:SetFrameStrata("FULLSCREEN_DIALOG")
        f:SetBackdrop({
            bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
            edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
            tile = true, tileSize = 32, edgeSize = 32,
            insets = { left = 11, right = 12, top = 12, bottom = 11 },
        })
        table.insert(UISpecialFrames, "WillILevelCopyWindow")

        local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
        close:SetPoint("TOPRIGHT", -6, -6)

        local hint = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        hint:SetPoint("TOPLEFT", 20, -20)
        hint:SetText("Press Ctrl+C to copy (Cmd+C on Mac)")

        local scroll = CreateFrame("ScrollFrame", "WillILevelCopyScrollFrame",
            f, "UIPanelScrollFrameTemplate")
        scroll:SetPoint("TOPLEFT", 20, -46)
        scroll:SetPoint("BOTTOMRIGHT", -40, 20)

        local box = CreateFrame("EditBox", nil, scroll)
        box:SetMultiLine(true)
        box:SetAutoFocus(false)
        box:SetFontObject("ChatFontNormal")
        box:SetWidth(450)
        box:SetScript("OnEscapePressed", function() f:Hide() end)
        scroll:SetScrollChild(box)

        f.box = box
        copyWindow = f
    end

    copyWindow:Show()
    copyWindow.box:SetText(text)
    copyWindow.box:SetFocus()
    copyWindow.box:HighlightText()
end

local function MapDebug()
    local lines = {}
    local mapID = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")

    if not (mapID and C_QuestLog.GetQuestsOnMap) then
        ShowCopyWindow("Map or quest location data isn't available. Map ID: " .. tostring(mapID))
        return
    end

    local info = C_Map.GetMapInfo and C_Map.GetMapInfo(mapID)
    lines[#lines + 1] = fmt("Map %d (%s)", mapID, info and info.name or "?")

    local pos = C_Map.GetPlayerMapPosition and C_Map.GetPlayerMapPosition(mapID, "player")
    if pos then
        local x, y = pos:GetXY()
        if ns.Number(x) and ns.Number(y) then
            lines[#lines + 1] = fmt("You: %.1f, %.1f", x * 100, y * 100)
        end
    end

    local spots = {}
    for _, q in ipairs(C_QuestLog.GetQuestsOnMap(mapID) or {}) do
        spots[q.questID] = q
    end

    local scan = ns.Scan()
    for _, set in ipairs({ { "complete", scan.completed }, { "incomplete", scan.incomplete } }) do
        for _, quest in ipairs(set[2]) do
            local spot = spots[quest.id]
            local where = "no location on this map"
            if spot and ns.Number(spot.x) and ns.Number(spot.y) then
                where = fmt("%.1f, %.1f", spot.x * 100, spot.y * 100)
            end
            lines[#lines + 1] = fmt("[%s] %d %s (%s): %s",
                set[1], quest.id, quest.title, quest.zone, where)
        end
    end

    ShowCopyWindow(table.concat(lines, "\n"))
end

--------------------------------------------------
-- SLASH COMMANDS
--------------------------------------------------

SLASH_WILLEVEL1 = "/wil"

SlashCmdList.WILLEVEL = function(message)
    local command, argument = (message or ""):match("^%s*(%S*)%s*(.-)%s*$")

    command = (command or ""):lower()

    if command == "" or command == "window" or command == "gui" then
        ns.ShowWindow("completed")

    elseif command == "planned" then
        ns.ShowWindow("planned")

    elseif command == "options" then
        ns.ShowWindow("options")

    elseif command == "status" then
        PrintSummary()

    elseif command == "list" then
        PrintQuestList()

    elseif command == "toggle" then
        local number = tonumber(argument)
        local quest = number and ns.Scan().completed[number]

        if quest then
            SetQuestSelection(number, not ns.excluded[quest.id])
        else
            Say("Usage: /wil toggle <quest number>. Use /wil list.")
        end

    elseif command == "include" then
        SetQuestSelection(argument, false)

    elseif command == "exclude" then
        SetQuestSelection(argument, true)

    elseif command == "all" then
        ns.SetAll("completed", true)
        Say("Included all currently completed quests.")
        PrintSummary()

    elseif command == "none" then
        ns.SetAll("completed", false)
        Say("Excluded all currently completed quests.")
        PrintSummary()

    elseif command == "debug" then
        local excluded, planned = 0, 0
        for _ in pairs(ns.excluded) do excluded = excluded + 1 end
        for _ in pairs(ns.planned) do planned = planned + 1 end
        Say(fmt("saved loads: %d, excluded: %d, planned: %d",
            ns.db.logins or 0, excluded, planned))

    elseif command == "mapdebug" then
        MapDebug()

    elseif command == "minimap" then
        ns.options.minimapButton = not ns.options.minimapButton
        ns.UpdateMinimapButton()
        Say("Minimap button " .. (ns.options.minimapButton and "shown." or "hidden."))

    else
        Say("commands:")
        print("/wil - Open the quest window (Completed Quests tab)")
        print("/wil planned - Open the Planned Quests tab")
        print("/wil options - Open the Options tab")
        print("/wil status - Show XP and level prediction in chat")
        print("/wil list - List completed quests and their selection status")
        print("/wil toggle <number> - Toggle a quest")
        print("/wil include <number> - Include a quest")
        print("/wil exclude <number> - Exclude a quest")
        print("/wil all - Include all completed quests")
        print("/wil none - Exclude all currently completed quests")
        print("/wil minimap - Show or hide the minimap button")
    end
end
