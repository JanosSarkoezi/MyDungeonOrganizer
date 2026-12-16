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

-- Classic-WoW-inspirierte Farbpalette
local COLORS = {
    accent   = { 0.83, 0.66, 0.32, 1 },
    accentLo = { 0.83, 0.66, 0.32, 0.45 },
    bg       = { 0.055, 0.043, 0.030, 0.98 },
    input    = { 0.025, 0.020, 0.015, 0.96 },
    border   = { 0.48, 0.36, 0.19, 1 },
}

local function DrawBorder(frame, color)
    color = color or COLORS.border
    local function edge(p1, p2, w, h)
        local t = frame:CreateTexture(nil, "BORDER")
        t:SetPoint(p1, frame, p1, 0, 0)
        t:SetPoint(p2, frame, p2, 0, 0)
        if w then t:SetWidth(w) end
        if h then t:SetHeight(h) end
        t:SetColorTexture(unpack(color))
    end
    edge("TOPLEFT", "TOPRIGHT", nil, 1)
    edge("BOTTOMLEFT", "BOTTOMRIGHT", nil, 1)
    edge("TOPLEFT", "BOTTOMLEFT", 1, nil)
    edge("TOPRIGHT", "BOTTOMRIGHT", 1, nil)
end

local function ApplyPanel(frame, bgColor)
    bgColor = bgColor or COLORS.input
    local bg = frame:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(true)
    bg:SetColorTexture(unpack(bgColor))
    DrawBorder(frame)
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

function DungeonOrganizer:New()
    local obj = setmetatable({}, DungeonOrganizer)

    obj.isRunning = false
    DO_Settings = DO_Settings or {}
    obj.settings = DO_Settings
    obj.maxPlayers = tonumber(obj.settings.maxPlayers) or 5
    obj.adMode = obj.settings.adMode or "HC"
    obj.dungeonName = obj.settings.dungeonName or "Daily HC"
    obj.roleCounts = obj.settings.roleCounts or { tank = 1, healer = 1, dps = 3 }
    obj.targetChannels = obj.settings.targetChannels or { "world", "global", "lfg", "lookingforgroup" }
    obj.channelOptions = { "world", "global", "lfg", "lookingforgroup" }

    obj.activeChannels = {}
    obj.recentWhispers = {}
    obj.groupRadios = {}
    obj.activityRadios = {}
    obj.internalTimer = 0
    obj.levelCheckDelay = nil

    obj:CreateMainFrame()
    obj:BuildUI()
    obj:SetupEvents()

    print("|cffd6b46aDungeon Organizer v1.3 geladen. /do oeffnet das Fenster.|r")
    return obj
end

-- ============================================================
-- UI GENERATION
-- ============================================================

function DungeonOrganizer:CreateMainFrame()
    local f = CreateFrame("Frame", "DungeonOrganizerMain", UIParent)
    f:SetSize(430, 440)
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

    local titleBar = f:CreateTexture(nil, "BORDER")
    titleBar:SetPoint("TOPLEFT", 2, -2)
    titleBar:SetPoint("TOPRIGHT", -2, -2)
    titleBar:SetHeight(34)
    titleBar:SetColorTexture(0.13, 0.095, 0.045, 1)

    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -10)
    title:SetText("|cffffd77aDungeon Organizer|r")

    local version = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    version:SetPoint("RIGHT", f, "TOPRIGHT", -42, -17)
    version:SetText("|cffc5a66av1.3|r")

    local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    closeBtn:SetPoint("TOPRIGHT", -2, -2)
    closeBtn:SetSize(26, 26)
    closeBtn:SetScript("OnClick", function() f:Hide() end)

    local divider = f:CreateTexture(nil, "ARTWORK")
    divider:SetPoint("TOPLEFT", 10, -38)
    divider:SetPoint("TOPRIGHT", -10, -38)
    divider:SetHeight(2)
    divider:SetColorTexture(unpack(COLORS.accent))

    f:Hide()
    self.frame = f
    self.mainFrame = f
end

function DungeonOrganizer:CreateSectionHeader(text, y)
    local fs = self.frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    fs:SetPoint("TOPLEFT", 20, y)
    fs:SetText("|cffffd77a" .. text .. "|r")

    local line = self.frame:CreateTexture(nil, "ARTWORK")
    line:SetPoint("LEFT", fs, "RIGHT", 8, 0)
    line:SetPoint("RIGHT", self.frame, "RIGHT", -20, 0)
    line:SetHeight(1)
    line:SetColorTexture(unpack(COLORS.accentLo))
    return fs
end

function DungeonOrganizer:CreateRoleInput(label, y)
    local fs = self.frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    fs:SetPoint("TOPLEFT", 28, y)
    fs:SetText(label)
    fs:SetWidth(120)
    fs:SetJustifyH("LEFT")

    local eb = CreateFrame("EditBox", nil, self.frame)
    eb:SetSize(40, 22)
    eb:SetPoint("TOPLEFT", 166, y + 1)
    ApplyPanel(eb, COLORS.input)
    eb:SetFontObject("ChatFontNormal")
    eb:SetJustifyH("CENTER")
    eb:SetTextInsets(4, 4, 0, 0)
    eb:SetAutoFocus(false)
    eb:SetNumeric(true)
    eb:SetMaxLetters(2)
    eb:SetScript("OnEscapePressed", function(s) s:ClearFocus() end)
    eb:SetScript("OnEnterPressed", function(s) s:ClearFocus(); if self.SaveSettings then self:SaveSettings() end end)

    local minus = CreateFrame("Button", nil, self.frame, "UIPanelButtonTemplate")
    minus:SetSize(22, 22)
    minus:SetText("-")
    minus:SetPoint("RIGHT", eb, "LEFT", -4, 0)
    minus:SetScript("OnClick", function()
        local v = (tonumber(eb:GetText()) or 0) - 1
        eb:SetText(v < 0 and 0 or v)
        if self.SaveSettings then self:SaveSettings() end
    end)

    local plus = CreateFrame("Button", nil, self.frame, "UIPanelButtonTemplate")
    plus:SetSize(22, 22)
    plus:SetText("+")
    plus:SetPoint("LEFT", eb, "RIGHT", 4, 0)
    plus:SetScript("OnClick", function()
        eb:SetText((tonumber(eb:GetText()) or 0) + 1)
        if self.SaveSettings then self:SaveSettings() end
    end)

    return eb
end

function DungeonOrganizer:CreateRadio(label, x, y, group, onClick)
    local cb = CreateFrame("CheckButton", nil, self.frame, "UICheckButtonTemplate")
    cb:SetPoint("TOPLEFT", x, y)
    cb:SetSize(22, 22)

    local text = cb:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    text:SetText(label)
    text:SetPoint("LEFT", cb, "RIGHT", 2, 0)

    local width = text:GetStringWidth() or 40
    if width < 10 then width = 40 end
    cb:SetHitRectInsets(0, -(width + 6), 0, 0)

    cb:SetScript("OnClick", function(button)
        for _, btn in ipairs(group) do btn:SetChecked(false) end
        button:SetChecked(true)
        onClick()
    end)
    table.insert(group, cb)
    return cb
end

-- ============================================================
-- LOGIC & ENGINE
-- ============================================================

function DungeonOrganizer:RefreshChannels()
    self.activeChannels = {}
    local found = false
    for i = 1, 20 do
        local id, name = GetChannelName(i)
        if name and id and id > 0 then
            local lowName = name:lower()
            for _, pattern in ipairs(self.targetChannels) do
                if lowName:find(pattern:lower()) then
                    table.insert(self.activeChannels, id)
                    found = true
                    print("|cff69ccf0DO: Channel found:|r [" .. id .. "] " .. name)
                    break
                end
            end
        end
    end
    if not found then
        print("|cffff0000DO Warning: No target channels found! Join /world, /lfg or /suchenachgruppe.|r")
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
        self.btn:SetText("Stop Search")
        if self.statusText then self.statusText:SetText("|cff55dd55Suche aktiv|r") end
        self.recentWhispers = {}
        self.internalTimer = 0
        print("|cff00ff00DO: Search started...|r")
        self:PostLFM(true)
    else
        self.btn:SetText("Start Search")
        if self.statusText then self.statusText:SetText("|cffc5a66aBereit / pausiert|r") end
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

function DungeonOrganizer:ShowTab(tabName)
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

function DungeonOrganizer:BuildUI()
    local main = self.mainFrame
    self.pages = {}
    self.tabButtons = {}

    local tabNames = {
        { key = "dungeon", label = "Dungeon" },
        { key = "roles", label = "Rollen" },
        { key = "channels", label = "Channels" },
    }

    for i, tab in ipairs(tabNames) do
        local button = CreateFrame("Button", nil, main, "UIPanelButtonTemplate")
        button:SetSize(126, 26)
        button:SetPoint("TOPLEFT", main, "TOPLEFT", 16 + (i - 1) * 132, -48)
        button:SetText(tab.label)
        button:SetScript("OnClick", function() self:ShowTab(tab.key) end)
        self.tabButtons[tab.key] = button

        local page = CreateFrame("Frame", nil, main)
        page:SetPoint("TOPLEFT", main, "TOPLEFT", 0, -82)
        page:SetPoint("BOTTOMRIGHT", main, "BOTTOMRIGHT", 0, 58)
        page:Hide()
        self.pages[tab.key] = page
    end

    -- TAB 1: Dungeon und Aktivitaet
    self.frame = self.pages.dungeon
    self:CreateSectionHeader("Dungeon / Raid", -18)
    local dInput = CreateFrame("EditBox", nil, self.frame)
    dInput:SetSize(350, 24)
    dInput:SetPoint("TOPLEFT", 28, -42)
    ApplyPanel(dInput, COLORS.input)
    dInput:SetFontObject("ChatFontNormal")
    dInput:SetTextInsets(6, 6, 0, 0)
    dInput:SetAutoFocus(false)
    dInput:SetMaxLetters(40)
    dInput:SetText(self.dungeonName)
    dInput:SetScript("OnEscapePressed", function(box) box:ClearFocus() end)
    dInput:SetScript("OnEnterPressed", function(box) box:ClearFocus(); self:SaveSettings() end)
    self.dungeonInput = dInput

    self:CreateSectionHeader("Gruppengroesse", -92)
    local function setGroupSize(size, tank, healer, dps)
        self.maxPlayers = size
        self.tankInput:SetText(tank)
        self.healInput:SetText(healer)
        self.dpsInput:SetText(dps)
        self:SaveSettings()
    end
    local r5 = self:CreateRadio("5 Spieler", 28, -116, self.groupRadios, function() setGroupSize(5, 1, 1, 3) end)
    local r10 = self:CreateRadio("10 Spieler", 148, -116, self.groupRadios, function() setGroupSize(10, 2, 2, 6) end)
    local r25 = self:CreateRadio("25 Spieler", 278, -116, self.groupRadios, function() setGroupSize(25, 2, 5, 18) end)
    local selectedGroup = self.maxPlayers == 10 and r10 or (self.maxPlayers == 25 and r25 or r5)
    selectedGroup:SetChecked(true)

    self:CreateSectionHeader("Aktivitaet", -164)
    local hc = self:CreateRadio("Heroic", 28, -188, self.activityRadios, function()
        self.adMode = "HC"
        if self.dungeonInput:GetText() == "Random Dungeon" then self.dungeonInput:SetText("Daily HC") end
        self:SaveSettings()
    end)
    local leveling = self:CreateRadio("Leveling", 148, -188, self.activityRadios, function()
        self.adMode = "Leveling"
        if self.dungeonInput:GetText() == "Daily HC" then self.dungeonInput:SetText("Random Dungeon") end
        self:SaveSettings()
    end)
    local raid = self:CreateRadio("Raid", 278, -188, self.activityRadios, function()
        self.adMode = "Raid"
        self:SaveSettings()
    end)
    local selectedActivity = self.adMode == "Leveling" and leveling or (self.adMode == "Raid" and raid or hc)
    selectedActivity:SetChecked(true)

    -- TAB 2: Rollen
    self.frame = self.pages.roles
    self:CreateSectionHeader("Freie Plaetze nach Rolle", -18)
    local hint = self.frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    hint:SetPoint("TOPLEFT", 28, -44)
    hint:SetWidth(350)
    hint:SetJustifyH("LEFT")
    hint:SetText("Lege fest, wie viele Spieler du fuer jede Rolle suchst.")
    self.tankInput = self:CreateRoleInput("Tanks:", -86)
    self.healInput = self:CreateRoleInput("Heals:", -126)
    self.dpsInput = self:CreateRoleInput("DPS:", -166)
    self.tankInput:SetText(tostring(self.roleCounts.tank or 1))
    self.healInput:SetText(tostring(self.roleCounts.healer or 1))
    self.dpsInput:SetText(tostring(self.roleCounts.dps or 3))
    local roleNote = self.frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    roleNote:SetPoint("TOPLEFT", 28, -220)
    roleNote:SetWidth(350)
    roleNote:SetJustifyH("LEFT")
    roleNote:SetText("|cffc5a66aHinweis:|r Bei einer erfolgreichen Einladung wird der entsprechende Rollenplatz reduziert.")

    -- TAB 3: Channel-Auswahl
    self.frame = self.pages.channels
    self:CreateSectionHeader("Zu durchsuchende Chatkanaele", -18)
    local channelHint = self.frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    channelHint:SetPoint("TOPLEFT", 28, -44)
    channelHint:SetText("Das Addon sucht in beigetretenen Kanaelen nach diesen Namen:")
    self.channelChecks = {}
    local saved = {}
    for _, name in ipairs(self.targetChannels) do saved[name] = true end
    for i, name in ipairs(self.channelOptions) do
        local check = CreateFrame("CheckButton", nil, self.frame, "UICheckButtonTemplate")
        check:SetPoint("TOPLEFT", 24, -70 - (i - 1) * 38)
        check:SetSize(24, 24)
        check:SetChecked(saved[name] == true)
        local label = check:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        label:SetPoint("LEFT", check, "RIGHT", 4, 0)
        label:SetText(" " .. name)
        check:SetScript("OnClick", function()
            self.targetChannels = {}
            for channel, control in pairs(self.channelChecks) do
                if control:GetChecked() then table.insert(self.targetChannels, channel) end
            end
            table.sort(self.targetChannels)
            self:SaveSettings()
            self.activeChannels = {}
        end)
        self.channelChecks[name] = check
    end
    local refresh = CreateFrame("Button", nil, self.frame, "UIPanelButtonTemplate")
    refresh:SetSize(150, 26)
    refresh:SetPoint("BOTTOMLEFT", 24, 16)
    refresh:SetText("Kanaele aktualisieren")
    refresh:SetScript("OnClick", function() self:RefreshChannels() end)

    -- Fusszeile bleibt auf allen Tabs sichtbar
    self.frame = main
    self.btn = CreateFrame("Button", "DO_MainBtn", main, "UIPanelButtonTemplate")
    self.btn:SetPoint("BOTTOMLEFT", 18, 16)
    self.btn:SetSize(185, 30)
    self.btn:SetText("Start Search")
    self.btn:SetScript("OnClick", function() self:ToggleSearch() end)

    self.postBtn = CreateFrame("Button", "DO_PostBtn", main, "UIPanelButtonTemplate")
    self.postBtn:SetPoint("BOTTOMRIGHT", -18, 16)
    self.postBtn:SetSize(185, 30)
    self.postBtn:SetText("Post LFM")
    self.postBtn:SetScript("OnClick", function() self:PostLFM(true) end)

    self.statusText = main:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    self.statusText:SetPoint("BOTTOM", main, "BOTTOM", 0, 52)
    self.statusText:SetText("|cffc5a66aBereit|r")

    self:ShowTab("dungeon")
    self:SaveSettings()
end

-- Initialisierung & Slash-Command
myDO = DungeonOrganizer:New()
SLASH_DUNGEONORGANIZER1 = "/do"
SlashCmdList["DUNGEONORGANIZER"] = function()
    if myDO and myDO.frame then
        if myDO.frame:IsShown() then myDO.frame:Hide() else myDO.frame:Show() end
    end
end
