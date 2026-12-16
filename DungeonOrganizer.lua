-- ============================================================
-- DUNGEON ORGANIZER v1.3 (WoW Forever - Interface 16001)
-- ============================================================

DungeonOrganizer = {}
DungeonOrganizer.__index = DungeonOrganizer

DungeonOrganizer.roleKeywords = {
    Tank   = { "inv t", "tank" },
    Healer = { "inv h", "heal" },
    DPS    = { "inv d", "dps", "dd" }
}

local function SafeSendChat(msg, chatType, target)
    if C_ChatInfo and C_ChatInfo.SendChatMessage then
        C_ChatInfo.SendChatMessage(msg, chatType, nil, target)
    elseif SendChatMessage then
        SendChatMessage(msg, chatType, nil, target)
    else
        print("|cffff0000DO Fehler: Keine SendChatMessage-Funktion verfuegbar.|r")
    end
end

local function SafeInvite(name)
    if C_PartyInfo and C_PartyInfo.InviteUnit then
        C_PartyInfo.InviteUnit(name)
    elseif InviteUnit then
        InviteUnit(name)
    end
end

-- ============================================================
-- UI-Farben und -Helfer
-- ============================================================

local COLORS = {
    accent      = { 0.83, 0.66, 0.32, 1.00 },
    accentLo    = { 0.83, 0.66, 0.32, 0.35 },
    bg          = { 0.055, 0.043, 0.030, 0.98 },
    panel       = { 0.140, 0.110, 0.080, 0.95 },
    panelActive = { 0.320, 0.235, 0.115, 0.98 },
    panelHover  = { 0.220, 0.170, 0.100, 0.98 },
    input       = { 0.040, 0.032, 0.024, 0.98 },
    border      = { 0.48, 0.36, 0.19, 1.00 },
    borderDim   = { 0.26, 0.20, 0.12, 0.90 },
    textGold    = { 1.00, 0.84, 0.48, 1.00 },
    textLight   = { 0.92, 0.89, 0.82, 1.00 },
    textMuted   = { 0.72, 0.62, 0.44, 1.00 },
}

local function DrawBorder(frame, color)
    color = color or COLORS.border
    frame._borders = {}
    local function edge(p1, p2, w, h)
        local t = frame:CreateTexture(nil, "BORDER")
        t:SetPoint(p1, frame, p1, 0, 0)
        t:SetPoint(p2, frame, p2, 0, 0)
        if w then t:SetWidth(w) end
        if h then t:SetHeight(h) end
        t:SetColorTexture(unpack(color))
        table.insert(frame._borders, t)
    end
    edge("TOPLEFT", "TOPRIGHT", nil, 1)
    edge("BOTTOMLEFT", "BOTTOMRIGHT", nil, 1)
    edge("TOPLEFT", "BOTTOMLEFT", 1, nil)
    edge("TOPRIGHT", "BOTTOMRIGHT", 1, nil)
end

local function SetBorderColor(frame, color)
    if not frame._borders then return end
    for _, t in ipairs(frame._borders) do
        t:SetColorTexture(unpack(color))
    end
end

local function ApplyPanel(frame, bgColor, borderColor)
    bgColor = bgColor or COLORS.panel
    local bg = frame:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(true)
    bg:SetColorTexture(unpack(bgColor))
    frame._bg = bg
    DrawBorder(frame, borderColor or COLORS.borderDim)
end

local function CreateFlatButton(parent, width, height, text, bgColor, activeColor)
    local btn = CreateFrame("Button", nil, parent)
    btn:SetSize(width, height)
    ApplyPanel(btn, bgColor or COLORS.panel, COLORS.borderDim)

    local label = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    label:SetPoint("CENTER")
    label:SetText(text)
    label:SetTextColor(unpack(COLORS.textLight))
    btn.label = label
    btn._baseBg = bgColor or COLORS.panel
    btn._activeBg = activeColor or COLORS.panelActive
    btn._isActive = false

    function btn:SetActive(state)
        self._isActive = state and true or false
        if self._isActive then
            self._bg:SetColorTexture(unpack(self._activeBg))
            SetBorderColor(self, COLORS.accent)
            self.label:SetTextColor(unpack(COLORS.textGold))
        else
            self._bg:SetColorTexture(unpack(self._baseBg))
            SetBorderColor(self, COLORS.borderDim)
            self.label:SetTextColor(unpack(COLORS.textLight))
        end
    end

    btn:SetScript("OnEnter", function(self)
        if not self._isActive then
            self._bg:SetColorTexture(unpack(COLORS.panelHover))
        end
    end)
    btn:SetScript("OnLeave", function(self)
        if not self._isActive then
            self._bg:SetColorTexture(unpack(self._baseBg))
        end
    end)

    return btn
end

local function GetGroupSize()
    if GetNumGroupMembers then
        return GetNumGroupMembers()
    end
    local raid = GetNumRaidMembers and GetNumRaidMembers() or 0
    if raid > 0 then return raid end
    local party = GetNumPartyMembers and GetNumPartyMembers() or 0
    return party > 0 and (party + 1) or 0
end

-- ============================================================
-- KONSTRUKTOR
-- ============================================================

function DungeonOrganizer:New()
    local obj = setmetatable({}, DungeonOrganizer)

    obj.isRunning = false
    DO_Settings = DO_Settings or {}
    obj.settings = DO_Settings
    obj.maxPlayers = tonumber(obj.settings.maxPlayers) or 5
    obj.adMode = obj.settings.adMode or "HC"
    obj.dungeonName = obj.settings.dungeonName or "Daily HC"
    obj.roleCounts = obj.settings.roleCounts or { tank = 1, healer = 1, dps = 3 }
    obj.targetChannels = obj.settings.targetChannels or { 1, 2, 3 }
    obj.channelOptions = { 1, 2, 3 }

    obj.activeChannels = {}
    obj.recentWhispers = {}
    obj.groupButtons = {}
    obj.activityButtons = {}
    obj.internalTimer = 0
    obj.levelCheckDelay = nil

    obj:CreateMainFrame()
    obj:BuildUI()
    obj:SetupEvents()

    print("|cffd6b46aDungeon Organizer v1.3 geladen. /do oeffnet das Fenster.|r")
    return obj
end

-- ============================================================
-- HAUPTFENSTER
-- ============================================================

function DungeonOrganizer:CreateMainFrame()
    local f = CreateFrame("Frame", "DungeonOrganizerMain", UIParent)
    f:SetSize(460, 468)
    f:SetPoint("CENTER")
    f:SetFrameStrata("DIALOG")
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(frame) frame:StartMoving() end)
    f:SetScript("OnDragStop", function(frame) frame:StopMovingOrSizing() end)

    local bg = f:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(true)
    bg:SetColorTexture(unpack(COLORS.bg))
    DrawBorder(f, COLORS.border)

    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 18, -14)
    title:SetText("|cffffd77aDungeon Organizer|r")

    local version = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    version:SetPoint("RIGHT", f, "TOPRIGHT", -44, -22)
    version:SetText("|cffc5a66av1.3|r")

    local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    closeBtn:SetPoint("TOPRIGHT", -4, -4)
    closeBtn:SetSize(26, 26)
    closeBtn:SetScript("OnClick", function() f:Hide() end)

    local divider = f:CreateTexture(nil, "ARTWORK")
    divider:SetPoint("TOPLEFT", 16, -42)
    divider:SetPoint("TOPRIGHT", -16, -42)
    divider:SetHeight(1)
    divider:SetColorTexture(unpack(COLORS.accentLo))

    f:Hide()
    self.mainFrame = f
end

function DungeonOrganizer:CreateSectionLabel(parent, text, x, y)
    local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    fs:SetPoint("TOPLEFT", x, y)
    fs:SetText("|cffffe29a" .. text .. "|r")
    return fs
end

function DungeonOrganizer:CreateRoleCard(parent, label, x, y, width, height, initialValue)
    local card = CreateFrame("Frame", nil, parent)
    card:SetSize(width, height)
    card:SetPoint("TOPLEFT", x, y)
    ApplyPanel(card, COLORS.panel, COLORS.borderDim)

    local title = card:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    title:SetPoint("TOP", 0, -10)
    title:SetText("|cffffd77a" .. label .. "|r")

    local eb = CreateFrame("EditBox", nil, card)
    eb:SetSize(44, 24)
    eb:SetPoint("BOTTOM", 0, 10)
    eb:SetFontObject("GameFontNormalLarge")
    eb:SetJustifyH("CENTER")
    eb:SetAutoFocus(false)
    eb:SetNumeric(true)
    eb:SetMaxLetters(2)
    eb:SetText(tostring(initialValue or 0))
    eb:SetScript("OnEscapePressed", function(s) s:ClearFocus() end)
    eb:SetScript("OnEnterPressed", function(s)
        s:ClearFocus()
        if self.SaveSettings then self:SaveSettings() end
    end)

    local minus = CreateFlatButton(card, 22, 22, "-", COLORS.input, COLORS.panelActive)
    minus:SetPoint("LEFT", card, "BOTTOMLEFT", 10, 22)
    minus:SetScript("OnClick", function()
        local v = (tonumber(eb:GetText()) or 0) - 1
        eb:SetText(v < 0 and 0 or v)
        if self.SaveSettings then self:SaveSettings() end
    end)

    local plus = CreateFlatButton(card, 22, 22, "+", COLORS.input, COLORS.panelActive)
    plus:SetPoint("RIGHT", card, "BOTTOMRIGHT", -10, 22)
    plus:SetScript("OnClick", function()
        eb:SetText((tonumber(eb:GetText()) or 0) + 1)
        if self.SaveSettings then self:SaveSettings() end
    end)

    return eb
end

-- ============================================================
-- LOGIC & ENGINE
-- ============================================================

function DungeonOrganizer:RefreshChannels()
    self.activeChannels = {}

    for _, channelNumber in ipairs(self.targetChannels) do
        local id, name = GetChannelName(channelNumber)
        if id and id > 0 and name then
            table.insert(self.activeChannels, id)
        end
    end
end

function DungeonOrganizer:PostLFM(forceManual)
    if not self.isRunning and not forceManual then return end

    if #self.activeChannels == 0 then
        self:RefreshChannels()
    end

    if #self.activeChannels == 0 then
        print("|cffff0000DO: Keine aktiven Ziel-Channels gefunden.|r")
        return
    end

    if GetGroupSize() >= self.maxPlayers then
        print("|cffff0000DO: Group full! Stopping search.|r")
        if self.isRunning then self:ToggleSearch() end
        return
    end

    local t = tonumber(self.tankInput:GetText()) or 0
    local h = tonumber(self.healInput:GetText()) or 0
    local d = tonumber(self.dpsInput:GetText()) or 0

    if t <= 0 and h <= 0 and d <= 0 then
        print("|cffff0000DO: Keine Rollen angegeben.|r")
        if self.isRunning then self:ToggleSearch() end
        return
    end

    local dungeonName = self.dungeonInput:GetText()
    if not dungeonName or dungeonName == "" then
        dungeonName = (self.adMode == "Leveling") and "Random Dungeon" or "Random HC"
    end

    local msg = "LFM " .. dungeonName .. ": "
    if t > 0 then msg = msg .. t .. " Tank " end
    if h > 0 then msg = msg .. h .. " Heal " end
    if d > 0 then msg = msg .. d .. " DPS " end

    local whisperParts = {}
    if t > 0 then table.insert(whisperParts, "'inv T' for Tank") end
    if h > 0 then table.insert(whisperParts, "'inv H' for Heal") end
    if d > 0 then table.insert(whisperParts, "'inv D' for DPS") end

    msg = msg .. "- Whisper " .. table.concat(whisperParts, ", ") .. "."

    for _, id in ipairs(self.activeChannels) do
        SafeSendChat(msg, "CHANNEL", id)
    end
    print("|cff00ff00DO: LFM gesendet:|r " .. msg)
end

function DungeonOrganizer:CheckGroupLevel()
    if not self.isRunning then return end

    local maxLevel = GetMaxLevelForPlayerExpansion and GetMaxLevelForPlayerExpansion() or 80
    local requiresMaxLevel = (self.adMode == "HC" or self.adMode == "Raid")
    local numMembers = GetGroupSize()
    if numMembers <= 1 then return end

    for i = 1, numMembers do
        local unit = IsInRaid() and ("raid" .. i) or ("party" .. i)
        if not IsInRaid() and i == numMembers then unit = "player" end

        local name = UnitName(unit)
        local level = UnitLevel(unit)

        if name and name ~= UnitName("player") and level > 0 then
            local isInvalid = false
            local reasonMsg = ""

            if requiresMaxLevel then
                if level < maxLevel then
                    isInvalid = true
                    reasonMsg = "Hello! This group requires Level " .. maxLevel .. ". You are currently Level " .. level .. "."
                end
            else
                if level < 15 or level >= maxLevel then
                    isInvalid = true
                    if level < 15 then
                        reasonMsg = "Hello! This dungeon group is for Level 15-" .. (maxLevel - 1) .. ". You are below the minimum level."
                    else
                        reasonMsg = "Hello! This group is for Leveling Dungeons. Since you are already Level " .. maxLevel .. ", you might want to join a Heroic or Raid instead."
                    end
                end
            end

            if isInvalid and not self.recentWhispers[name .. "_lvlwarn"] then
                print("|cffff0000DO: " .. name .. " (Lv " .. level .. ") does not match group type. Warning sent.|r")
                SafeSendChat("DO: " .. reasonMsg, "WHISPER", name)
                self.recentWhispers[name .. "_lvlwarn"] = true
            end
        end
    end
end

function DungeonOrganizer:HandleWhisper(text, sender)
    if not self.isRunning or sender == UnitName("player") then return end
    local msg = text:lower()
    local roleFound, inputField

    for role, words in pairs(self.roleKeywords) do
        for _, w in ipairs(words) do
            if msg:find(w) then
                roleFound = role
                inputField = (role == "Tank" and self.tankInput) or (role == "Healer" and self.healInput) or self.dpsInput
                break
            end
        end
        if roleFound then break end
    end

    if roleFound then
        local current = tonumber(inputField:GetText()) or 0
        if current > 0 then
            inputField:SetText(current - 1)
            SafeInvite(sender)
            self.recentWhispers[sender] = nil
        elseif not self.recentWhispers[sender] then
            SafeSendChat("DO: Sorry, " .. roleFound .. " slots are full!", "WHISPER", sender)
            self.recentWhispers[sender] = true
        end
    elseif (msg:find("inv") or msg:find("invite")) and not self.recentWhispers[sender] then
        local maxLevel = GetMaxLevelForPlayerExpansion and GetMaxLevelForPlayerExpansion() or 80
        local minLevel = (self.adMode == "HC" or self.adMode == "Raid") and maxLevel or 15
        SafeSendChat("DO: Min Level " .. minLevel .. ". Please whisper 'inv T', 'inv H' or 'inv D'!", "WHISPER", sender)
        self.recentWhispers[sender] = true
    end
end

-- ============================================================
-- EVENT ENGINE
-- ============================================================

function DungeonOrganizer:ToggleSearch()
    self.isRunning = not self.isRunning
    if self.isRunning then
        self:RefreshChannels()
        self.btn.label:SetText("Stop Search")
        self.btn:SetActive(true)
        if self.statusText then self.statusText:SetText("|cff55dd55• Suche aktiv|r") end
        self.recentWhispers = {}
        self.internalTimer = 0
        print("|cff00ff00DO: Search started...|r")
        self:PostLFM(true)
    else
        self.btn.label:SetText("Start Search")
        self.btn:SetActive(false)
        if self.statusText then self.statusText:SetText("|cffc5a66a• Bereit • Keine aktive Suche|r") end
        print("|cffffd100DO: Search paused.|r")
    end
end

function DungeonOrganizer:SetupEvents()
    self.eventFrame = CreateFrame("Frame")
    self.eventFrame:RegisterEvent("CHAT_MSG_WHISPER")
    self.eventFrame:RegisterEvent("GROUP_ROSTER_UPDATE")
    self.eventFrame:RegisterEvent("PLAYER_LOGOUT")

    self.eventFrame:SetScript("OnUpdate", function(_, elapsed)
        if self.isRunning then
            self.internalTimer = self.internalTimer + elapsed
            if self.internalTimer >= 120 then
                self:PostLFM(false)
                self.internalTimer = 0
            end

            if self.levelCheckDelay then
                self.levelCheckDelay = self.levelCheckDelay - elapsed
                if self.levelCheckDelay <= 0 then
                    self.levelCheckDelay = nil
                    self:CheckGroupLevel()
                end
            end
        end
    end)

    self.eventFrame:SetScript("OnEvent", function(_, event, arg1, arg2)
        if event == "PLAYER_LOGOUT" then
            self:SaveSettings()
        elseif event == "CHAT_MSG_WHISPER" then
            self:HandleWhisper(arg1, arg2)
        elseif event == "GROUP_ROSTER_UPDATE" then
            if self.isRunning then
                self.levelCheckDelay = 2
            end
        end
    end)
end

function DungeonOrganizer:SaveSettings()
    self.settings.maxPlayers = self.maxPlayers
    self.settings.adMode = self.adMode
    self.settings.dungeonName = self.dungeonInput and self.dungeonInput:GetText() or self.dungeonName
    self.settings.roleCounts = {
        tank = tonumber(self.tankInput and self.tankInput:GetText()) or 1,
        healer = tonumber(self.healInput and self.healInput:GetText()) or 1,
        dps = tonumber(self.dpsInput and self.dpsInput:GetText()) or 3,
    }
    self.settings.targetChannels = self.targetChannels
end

-- ============================================================
-- UI AUFBAU (2 TABS: Dungeon & Channels)
-- ============================================================

function DungeonOrganizer:ShowTab(tabName)
    for name, page in pairs(self.pages) do
        if name == tabName then page:Show() else page:Hide() end
    end
    for name, button in pairs(self.tabButtons) do
        button:SetActive(name == tabName)
    end
    self.currentTab = tabName
end

function DungeonOrganizer:BuildUI()
    local main = self.mainFrame
    self.pages = {}
    self.tabButtons = {}

    local tabNames = {
        { key = "dungeon",  label = "Dungeon" },
        { key = "channels", label = "Channels" },
    }

    local tabWidth = 210
    for i, tab in ipairs(tabNames) do
        local button = CreateFlatButton(main, tabWidth, 28, tab.label)
        button:SetPoint("TOPLEFT", main, "TOPLEFT", 16 + (i - 1) * (tabWidth + 8), -52)
        button:SetScript("OnClick", function() self:ShowTab(tab.key) end)
        self.tabButtons[tab.key] = button

        local page = CreateFrame("Frame", nil, main)
        page:SetPoint("TOPLEFT", main, "TOPLEFT", 0, -86)
        page:SetPoint("BOTTOMRIGHT", main, "BOTTOMRIGHT", 0, 74)
        page:Hide()
        self.pages[tab.key] = page
    end

    -- ========================================================
    -- TAB 1: Dungeon, Rollen, Gruppengroesse & Aktivitaet
    -- ========================================================
    local pDungeon = self.pages.dungeon

    self:CreateSectionLabel(pDungeon, "Dungeon / Raid", 16, -6)
    local dInput = CreateFrame("EditBox", nil, pDungeon)
    dInput:SetSize(428, 30)
    dInput:SetPoint("TOPLEFT", 16, -28)
    ApplyPanel(dInput, COLORS.input, COLORS.borderDim)
    dInput:SetFontObject("ChatFontNormal")
    dInput:SetTextInsets(10, 10, 0, 0)
    dInput:SetAutoFocus(false)
    dInput:SetMaxLetters(40)
    dInput:SetText(self.dungeonName)
    dInput:SetScript("OnEscapePressed", function(box) box:ClearFocus() end)
    dInput:SetScript("OnEnterPressed", function(box) box:ClearFocus(); self:SaveSettings() end)
    self.dungeonInput = dInput

    self:CreateSectionLabel(pDungeon, "Benötigte Rollen", 16, -72)
    self.tankInput = self:CreateRoleCard(pDungeon, "Tank",   16,  -94, 136, 62, self.roleCounts.tank or 1)
    self.healInput = self:CreateRoleCard(pDungeon, "Healer", 162, -94, 136, 62, self.roleCounts.healer or 1)
    self.dpsInput  = self:CreateRoleCard(pDungeon, "DPS",    308, -94, 136, 62, self.roleCounts.dps or 3)

    self:CreateSectionLabel(pDungeon, "Gruppengröße", 16, -172)
    local function setGroupSize(size, tank, healer, dps, activeBtn)
        self.maxPlayers = size
        self.tankInput:SetText(tank)
        self.healInput:SetText(healer)
        self.dpsInput:SetText(dps)
        for _, b in ipairs(self.groupButtons) do b:SetActive(b == activeBtn) end
        self:SaveSettings()
    end

    local groupDefs = {
        { size = 5,  label = "5 Spieler",  t = 1, h = 1, d = 3 },
        { size = 10, label = "10 Spieler", t = 2, h = 2, d = 6 },
        { size = 25, label = "25 Spieler", t = 2, h = 5, d = 18 },
    }
    for i, info in ipairs(groupDefs) do
        local b = CreateFlatButton(pDungeon, 136, 28, info.label)
        b:SetPoint("TOPLEFT", 16 + (i - 1) * 146, -194)
        b:SetScript("OnClick", function(selfBtn)
            setGroupSize(info.size, info.t, info.h, info.d, selfBtn)
        end)
        b:SetActive(self.maxPlayers == info.size)
        table.insert(self.groupButtons, b)
    end

    self:CreateSectionLabel(pDungeon, "Aktivität", 16, -236)
    local function setActivity(mode, activeBtn)
        self.adMode = mode
        if mode == "HC" and self.dungeonInput:GetText() == "Random Dungeon" then
            self.dungeonInput:SetText("Daily HC")
        elseif mode == "Leveling" and self.dungeonInput:GetText() == "Daily HC" then
            self.dungeonInput:SetText("Random Dungeon")
        end
        for _, b in ipairs(self.activityButtons) do b:SetActive(b == activeBtn) end
        self:SaveSettings()
    end

    local actDefs = {
        { mode = "HC",       label = "Heroic" },
        { mode = "Leveling", label = "Leveling" },
        { mode = "Raid",     label = "Raid" },
    }
    for i, info in ipairs(actDefs) do
        local b = CreateFlatButton(pDungeon, 136, 28, info.label)
        b:SetPoint("TOPLEFT", 16 + (i - 1) * 146, -258)
        b:SetScript("OnClick", function(selfBtn)
            setActivity(info.mode, selfBtn)
        end)
        b:SetActive(self.adMode == info.mode)
        table.insert(self.activityButtons, b)
    end

    -- ========================================================
    -- TAB 2: Channels
    -- ========================================================
    local pChan = self.pages.channels

    self:CreateSectionLabel(pChan, "Ziel-Channels für LFM-Posts", 16, -6)
    local channelHint = pChan:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    channelHint:SetPoint("TOPLEFT", 16, -28)
    channelHint:SetText("Wähle die Channel-Nummern, in denen gesucht/gepostet wird:")

    self.channelChecks = {}
    local saved = {}
    for _, num in ipairs(self.targetChannels) do saved[num] = true end

    for i, num in ipairs(self.channelOptions) do
        local check = CreateFrame("CheckButton", nil, pChan, "UICheckButtonTemplate")
        check:SetPoint("TOPLEFT", 16, -56 - (i - 1) * 34)
        check:SetSize(24, 24)
        check:SetChecked(saved[num] == true)

        local label = check:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        label:SetPoint("LEFT", check, "RIGHT", 6, 0)
        label:SetText("Channel " .. tostring(num))

        check:SetScript("OnClick", function()
            self.targetChannels = {}
            for chNum, control in pairs(self.channelChecks) do
                if control:GetChecked() then table.insert(self.targetChannels, chNum) end
            end
            table.sort(self.targetChannels)
            self:SaveSettings()
            self.activeChannels = {}
        end)
        self.channelChecks[num] = check
    end

    local refresh = CreateFlatButton(pChan, 180, 28, "Channels aktualisieren")
    refresh:SetPoint("TOPLEFT", 16, -172)
    refresh:SetScript("OnClick", function() self:RefreshChannels() end)

    -- ========================================================
    -- FUSSZEILE (immer sichtbar)
    -- ========================================================
    local footerLine = main:CreateTexture(nil, "ARTWORK")
    footerLine:SetPoint("BOTTOMLEFT", 16, 70)
    footerLine:SetPoint("BOTTOMRIGHT", -16, 70)
    footerLine:SetHeight(1)
    footerLine:SetColorTexture(unpack(COLORS.accentLo))

    self.btn = CreateFlatButton(main, 210, 32, "Start Search", COLORS.panelActive, { 0.45, 0.16, 0.12, 0.98 })
    self.btn:SetPoint("BOTTOMLEFT", 16, 28)
    self.btn:SetScript("OnClick", function() self:ToggleSearch() end)

    self.postBtn = CreateFlatButton(main, 210, 32, "Post LFM", COLORS.panelActive)
    self.postBtn:SetPoint("BOTTOMRIGHT", -16, 28)
    self.postBtn:SetScript("OnClick", function() self:PostLFM(true) end)

    self.statusText = main:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    self.statusText:SetPoint("BOTTOM", main, "BOTTOM", 0, 10)
    self.statusText:SetText("|cffc5a66a• Bereit • Keine aktive Suche|r")

    self:ShowTab("dungeon")
    self:SaveSettings()
end

-- Initialisierung & Slash-Command
myDO = DungeonOrganizer:New()
SLASH_DUNGEONORGANIZER1 = "/do"
SlashCmdList["DUNGEONORGANIZER"] = function()
    if myDO and myDO.mainFrame then
        if myDO.mainFrame:IsShown() then myDO.mainFrame:Hide() else myDO.mainFrame:Show() end
    end
end
