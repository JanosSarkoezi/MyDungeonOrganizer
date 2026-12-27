-- ============================================================
-- DUNGEON ORGANIZER - UI (Frontend / Oberfläche)
-- ============================================================

DungeonOrganizerUI = {}
DungeonOrganizerUI.__index = DungeonOrganizerUI

function DungeonOrganizerUI:New(core)
    local obj = setmetatable({}, DungeonOrganizerUI)
    obj.core = core
    obj.pages = {}
    obj.tabButtons = {}
    obj.groupButtons = {}
    obj.activityButtons = {}
    obj.roleInputs = {}
    obj.channelChecks = {}

    obj:CreateMainFrame()
    obj:BuildUI()
    core:AttachUI(obj)

    print("|cffd6b46aDungeon Organizer v1.3 geladen. /do oeffnet das Fenster.|r")
    return obj
end

function DungeonOrganizerUI:CreateMainFrame()
    local f = CreateFrame("Frame", "DungeonOrganizerMain", UIParent)
    f:SetSize(450, 445)
    f:SetPoint("CENTER")
    f:SetFrameStrata("DIALOG")
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(frame) frame:StartMoving() end)
    f:SetScript("OnDragStop", function(frame) frame:StopMovingOrSizing() end)

    local bg = f:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(true)
    bg:SetColorTexture(0.06, 0.06, 0.06, 0.95)

    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -12)
    title:SetText("Dungeon Organizer")

    local version = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    version:SetPoint("RIGHT", f, "TOPRIGHT", -42, -19)
    version:SetText("v1.3")

    local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    closeBtn:SetPoint("TOPRIGHT", -3, -3)
    closeBtn:SetSize(26, 26)
    closeBtn:SetScript("OnClick", function() f:Hide() end)

    f:Hide()
    self.mainFrame = f
end

function DungeonOrganizerUI:CreateSectionHeader(parent, text, x, y)
    local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    fs:SetPoint("TOPLEFT", x, y)
    fs:SetText(text)
    return fs
end

function DungeonOrganizerUI:CreateRoleBox(parent, roleKey, label, x, y)
    local title = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    title:SetPoint("TOPLEFT", x, y)
    title:SetText(label)

    local minus = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    minus:SetSize(24, 24)
    minus:SetPoint("TOPLEFT", x, y - 20)
    minus:SetText("-")
    minus:SetScript("OnClick", function()
        self.core:AdjustRoleCount(roleKey, -1)
    end)

    local eb = CreateFrame("EditBox", nil, parent)
    eb:SetSize(44, 24)
    eb:SetPoint("LEFT", minus, "RIGHT", 4, 0)
    eb:SetFontObject("ChatFontNormal")
    eb:SetJustifyH("CENTER")
    eb:SetAutoFocus(false)
    eb:SetNumeric(true)
    eb:SetMaxLetters(2)
    eb:SetText(tostring(self.core.roleCounts[roleKey] or 0))

    local ebBg = eb:CreateTexture(nil, "BACKGROUND")
    ebBg:SetAllPoints(true)
    ebBg:SetColorTexture(0, 0, 0, 0.7)

    eb:SetScript("OnEscapePressed", function(s)
        s:ClearFocus()
        s:SetText(tostring(self.core.roleCounts[roleKey] or 0))
    end)
    eb:SetScript("OnEnterPressed", function(s)
        s:ClearFocus()
        self.core:SetRoleCount(roleKey, s:GetText())
    end)
    eb:SetScript("OnEditFocusLost", function(s)
        self.core:SetRoleCount(roleKey, s:GetText())
    end)

    local plus = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    plus:SetSize(24, 24)
    plus:SetPoint("LEFT", eb, "RIGHT", 4, 0)
    plus:SetText("+")
    plus:SetScript("OnClick", function()
        self.core:AdjustRoleCount(roleKey, 1)
    end)

    self.roleInputs[roleKey] = eb
    return eb
end

function DungeonOrganizerUI:ShowTab(tabName)
    for name, page in pairs(self.pages) do
        if name == tabName then page:Show() else page:Hide() end
    end
    for name, button in pairs(self.tabButtons) do
        if name == tabName then
            button:LockHighlight()
        else
            button:UnlockHighlight()
        end
    end
    self.currentTab = tabName
end

function DungeonOrganizerUI:SyncFromCore()
    if self.dungeonInput and self.dungeonInput:GetText() ~= self.core.dungeonName then
        self.dungeonInput:SetText(self.core.dungeonName or "")
    end

    for roleKey, box in pairs(self.roleInputs) do
        local val = tostring(self.core.roleCounts[roleKey] or 0)
        if box:GetText() ~= val then
            box:SetText(val)
        end
    end

    for _, b in ipairs(self.groupButtons) do
        if b._size == self.core.maxPlayers then b:LockHighlight() else b:UnlockHighlight() end
    end

    for _, b in ipairs(self.activityButtons) do
        if b._mode == self.core.adMode then b:LockHighlight() else b:UnlockHighlight() end
    end

    if self.btn then
        self.btn:SetText(self.core.isRunning and "Stop Search" or "Start Search")
    end
    if self.statusText then
        self.statusText:SetText(self.core.isRunning and "Suche aktiv" or "Bereit / pausiert")
    end
end

function DungeonOrganizerUI:BuildUI()
    local main = self.mainFrame

    self.btn = CreateFrame("Button", "DO_MainBtn", main, "UIPanelButtonTemplate")
    self.btn:SetPoint("BOTTOMLEFT", 16, 58)
    self.btn:SetSize(204, 30)
    self.btn:SetText("Start Search")
    self.btn:SetScript("OnClick", function() self.core:ToggleSearch() end)

    self.postBtn = CreateFrame("Button", "DO_PostBtn", main, "UIPanelButtonTemplate")
    self.postBtn:SetPoint("BOTTOMRIGHT", -16, 58)
    self.postBtn:SetSize(204, 30)
    self.postBtn:SetText("Post LFM")
    self.postBtn:SetScript("OnClick", function() self.core:PostLFM(true) end)

    self.statusText = main:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    self.statusText:SetPoint("BOTTOM", main, "BOTTOM", 0, 38)
    self.statusText:SetText("Bereit / pausiert")

    local tabDefs = {
        { key = "dungeon",  label = "Dungeon" },
        { key = "channels", label = "Channels" },
    }
    local tabWidth = 116
    for i, info in ipairs(tabDefs) do
        local tab = CreateFrame("Button", nil, main, "UIPanelButtonTemplate")
        tab:SetSize(tabWidth, 26)
        tab:SetPoint("BOTTOMLEFT", main, "BOTTOMLEFT", 16 + (i - 1) * (tabWidth + 4), -22)
        tab:SetText(info.label)
        tab:SetScript("OnClick", function() self:ShowTab(info.key) end)
        self.tabButtons[info.key] = tab

        local page = CreateFrame("Frame", nil, main)
        page:SetPoint("TOPLEFT", main, "TOPLEFT", 0, -44)
        page:SetPoint("BOTTOMRIGHT", main, "BOTTOMRIGHT", 0, 96)
        page:Hide()
        self.pages[info.key] = page
    end

    -- TAB 1: Dungeon
    local pDungeon = self.pages.dungeon

    self:CreateSectionHeader(pDungeon, "Dungeon / Raid", 16, -8)
    local dInput = CreateFrame("EditBox", nil, pDungeon)
    dInput:SetSize(418, 28)
    dInput:SetPoint("TOPLEFT", 16, -30)
    dInput:SetFontObject("ChatFontNormal")
    dInput:SetTextInsets(8, 8, 0, 0)
    dInput:SetAutoFocus(false)
    dInput:SetMaxLetters(40)
    dInput:SetText(self.core.dungeonName)
    local dBg = dInput:CreateTexture(nil, "BACKGROUND")
    dBg:SetAllPoints(true)
    dBg:SetColorTexture(0, 0, 0, 0.7)
    dInput:SetScript("OnEscapePressed", function(box)
        box:ClearFocus()
        box:SetText(self.core.dungeonName or "")
    end)
    dInput:SetScript("OnEnterPressed", function(box)
        box:ClearFocus()
        self.core:SetDungeonName(box:GetText())
    end)
    dInput:SetScript("OnEditFocusLost", function(box)
        self.core:SetDungeonName(box:GetText())
    end)
    self.dungeonInput = dInput

    self:CreateSectionHeader(pDungeon, "Benoetigte Rollen", 16, -70)
    self:CreateRoleBox(pDungeon, "tank",   "Tank",   16,  -92)
    self:CreateRoleBox(pDungeon, "healer", "Healer", 162, -92)
    self:CreateRoleBox(pDungeon, "dps",    "DPS",    308, -92)

    self:CreateSectionHeader(pDungeon, "Gruppengroesse", 16, -160)
    local groupDefs = {
        { size = 5,  label = "5 Spieler" },
        { size = 10, label = "10 Spieler" },
        { size = 25, label = "25 Spieler" },
    }
    for i, info in ipairs(groupDefs) do
        local b = CreateFrame("Button", nil, pDungeon, "UIPanelButtonTemplate")
        b:SetSize(134, 26)
        b:SetPoint("TOPLEFT", 16 + (i - 1) * 142, -182)
        b:SetText(info.label)
        b._size = info.size
        b:SetScript("OnClick", function()
            self.core:SetGroupSize(info.size)
        end)
        table.insert(self.groupButtons, b)
    end

    self:CreateSectionHeader(pDungeon, "Aktivitaet", 16, -222)
    local actDefs = {
        { mode = "HC",       label = "Heroic" },
        { mode = "Leveling", label = "Leveling" },
        { mode = "Raid",     label = "Raid" },
    }
    for i, info in ipairs(actDefs) do
        local b = CreateFrame("Button", nil, pDungeon, "UIPanelButtonTemplate")
        b:SetSize(134, 26)
        b:SetPoint("TOPLEFT", 16 + (i - 1) * 142, -244)
        b:SetText(info.label)
        b._mode = info.mode
        b:SetScript("OnClick", function()
            self.core:SetActivity(info.mode)
        end)
        table.insert(self.activityButtons, b)
    end

    -- TAB 2: Channels
    local pChan = self.pages.channels

    self:CreateSectionHeader(pChan, "Ziel-Channels", 16, -8)
    local channelHint = pChan:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    channelHint:SetPoint("TOPLEFT", 16, -32)
    channelHint:SetText("Waehle die Channel-Nummern, in denen LFM-Nachrichten gepostet werden:")

    local saved = {}
    for _, num in ipairs(self.core.targetChannels) do saved[num] = true end

    for i, num in ipairs(self.core.channelOptions) do
        local check = CreateFrame("CheckButton", nil, pChan, "UICheckButtonTemplate")
        check:SetPoint("TOPLEFT", 18, -58 - (i - 1) * 34)
        check:SetSize(24, 24)
        check:SetChecked(saved[num] == true)

        local label = check:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        label:SetPoint("LEFT", check, "RIGHT", 6, 0)
        label:SetText("Channel " .. tostring(num))

        check:SetScript("OnClick", function()
            local selected = {}
            for chNum, control in pairs(self.channelChecks) do
                if control:GetChecked() then table.insert(selected, chNum) end
            end
            self.core:SetTargetChannels(selected)
        end)
        self.channelChecks[num] = check
    end

    local refresh = CreateFrame("Button", nil, pChan, "UIPanelButtonTemplate")
    refresh:SetSize(180, 28)
    refresh:SetPoint("TOPLEFT", 16, -172)
    refresh:SetText("Channels aktualisieren")
    refresh:SetScript("OnClick", function()
        local count = self.core:RefreshChannels()
        print("DO: Channels aktualisiert (" .. tostring(count) .. " aktiv).")
    end)

    self:ShowTab("dungeon")
    self:SyncFromCore()
end

function DungeonOrganizerUI:Toggle()
    if self.mainFrame:IsShown() then
        self.mainFrame:Hide()
    else
        self:SyncFromCore()
        self.mainFrame:Show()
    end
end

-- Initialisierung & Slash-Command
DO_Core = DungeonOrganizerCore:New()
DO_UI = DungeonOrganizerUI:New(DO_Core)

SLASH_DUNGEONORGANIZER1 = "/do"
SlashCmdList["DUNGEONORGANIZER"] = function()
    if DO_UI then
        DO_UI:Toggle()
    end
end
