-- ============================================================
-- DUNGEON ORGANIZER v1.2 (WoW Forever - Interface 16001)
-- ============================================================

DungeonOrganizer = {}
DungeonOrganizer.__index = DungeonOrganizer

DungeonOrganizer.roleKeywords = {
    Tank   = { "inv t", "tank" },
    Healer = { "inv h", "heal" },
    DPS    = { "inv d", "dps", "dd" }
}

-- Sichere Wrapper fuer Chat und Einladungen (moderne API + Fallback)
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

-- Hilfsfunktion fuer Rahmen & Hintergrund ohne BackdropTemplate
local function CreateSimpleBox(parent, r, g, b, a)
    local bg = parent:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(true)
    bg:SetColorTexture(r or 0, g or 0, b or 0, a or 0.8)

    local borderColor = { 0.4, 0.4, 0.4, 0.9 }
    local top = parent:CreateTexture(nil, "BORDER")
    top:SetPoint("TOPLEFT", 0, 0); top:SetPoint("TOPRIGHT", 0, 0); top:SetHeight(1)
    top:SetColorTexture(unpack(borderColor))

    local bottom = parent:CreateTexture(nil, "BORDER")
    bottom:SetPoint("BOTTOMLEFT", 0, 0); bottom:SetPoint("BOTTOMRIGHT", 0, 0); bottom:SetHeight(1)
    bottom:SetColorTexture(unpack(borderColor))

    local left = parent:CreateTexture(nil, "BORDER")
    left:SetPoint("TOPLEFT", 0, 0); left:SetPoint("BOTTOMLEFT", 0, 0); left:SetWidth(1)
    left:SetColorTexture(unpack(borderColor))

    local right = parent:CreateTexture(nil, "BORDER")
    right:SetPoint("TOPRIGHT", 0, 0); right:SetPoint("BOTTOMRIGHT", 0, 0); right:SetWidth(1)
    right:SetColorTexture(unpack(borderColor))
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

    -- Config
    obj.isRunning = false
    obj.maxPlayers = 5
    obj.adMode = "HC"
    obj.targetChannels = { "world", "global", "lfg", "lookingforgroup", "test" }

    -- Cache & Logic
    obj.activeChannels = {}
    obj.recentWhispers = {}
    obj.groupRadios = {}
    obj.activityRadios = {}
    obj.internalTimer = 0
    obj.levelCheckDelay = nil

    obj:CreateMainFrame()
    obj:BuildUI()
    obj:SetupEvents()

    print("|cff69ccf0DungeonOrganizer v1.2 loaded. Use /do to toggle UI.|r")
    return obj
end

-- ============================================================
-- UI GENERATION (Ohne BackdropTemplate)
-- ============================================================

function DungeonOrganizer:CreateMainFrame()
    local f = CreateFrame("Frame", "DungeonOrganizerMain", UIParent)
    f:SetSize(300, 350)
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    f:SetFrameStrata("DIALOG")
    CreateSimpleBox(f, 0.05, 0.05, 0.08, 0.9)

    f:Hide()
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)

    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOP", 0, -15)
    title:SetText("Dungeon Organizer v1.2")

    local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    closeBtn:SetPoint("TOPRIGHT", -2, -2)

    self.frame = f
end

function DungeonOrganizer:CreateRoleInput(label, y)
    local txt = self.frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    txt:SetPoint("LEFT", self.frame, "TOPLEFT", 30, y)
    txt:SetText(label)

    local eb = CreateFrame("EditBox", nil, self.frame)
    eb:SetSize(36, 20)
    eb:SetPoint("LEFT", self.frame, "TOPLEFT", 175, y)
    CreateSimpleBox(eb, 0, 0, 0, 0.85)
    eb:SetFontObject("ChatFontNormal")
    eb:SetJustifyH("CENTER")
    eb:SetAutoFocus(false)
    eb:SetNumeric(true)
    eb:SetMaxLetters(2)
    eb:SetScript("OnEscapePressed", function(s) s:ClearFocus() end)

    local function CreateStepBtn(text, offset, step)
        local btn = CreateFrame("Button", nil, self.frame, "UIPanelButtonTemplate")
        btn:SetSize(22, 22)
        btn:SetText(text)
        btn:SetPoint(offset > 0 and "LEFT" or "RIGHT", eb, offset > 0 and "RIGHT" or "LEFT", offset, 0)
        btn:SetScript("OnClick", function()
            local val = (tonumber(eb:GetText()) or 0) + step
            eb:SetText(val < 0 and 0 or val)
        end)
    end
    CreateStepBtn("-", -5, -1)
    CreateStepBtn("+", 5, 1)
    return eb
end

function DungeonOrganizer:CreateRadio(label, x, y, group, onClick)
    local cb = CreateFrame("CheckButton", nil, self.frame, "UICheckButtonTemplate")
    cb:SetPoint("TOPLEFT", x, y)
    cb:SetSize(24, 24)

    local text = cb:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    text:SetText(label)
    text:SetPoint("LEFT", cb, "RIGHT", 2, 0)

    cb:SetHitRectInsets(0, -45, 0, 0)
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
        self.btn:SetText("|cff00ff00Stop Search|r")
        self.recentWhispers = {}
        self.internalTimer = 0
        print("|cff00ff00DO: Search started...|r")
        self:PostLFM(true)
    else
        self.btn:SetText("Start Search")
        print("|cffffd100DO: Search paused.|r")
    end
end

function DungeonOrganizer:SetupEvents()
    self.eventFrame = CreateFrame("Frame")
    self.eventFrame:RegisterEvent("CHAT_MSG_WHISPER")
    self.eventFrame:RegisterEvent("GROUP_ROSTER_UPDATE")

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
        if event == "CHAT_MSG_WHISPER" then
            self:HandleWhisper(arg1, arg2)
        elseif event == "GROUP_ROSTER_UPDATE" then
            if self.isRunning then
                self.levelCheckDelay = 2
            end
        end
    end)
end

function DungeonOrganizer:BuildUI()
    local function Sep(y)
        local l = self.frame:CreateTexture(nil, "ARTWORK")
        l:SetSize(240, 1)
        l:SetPoint("TOP", 0, y)
        l:SetColorTexture(1, 1, 1, 0.15)
    end

    local dLabel = self.frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    dLabel:SetPoint("TOPLEFT", 30, -50)
    dLabel:SetText("Dungeon / Raid:")

    local dInput = CreateFrame("EditBox", nil, self.frame)
    dInput:SetSize(140, 20)
    dInput:SetPoint("LEFT", dLabel, "RIGHT", 8, 0)
    CreateSimpleBox(dInput, 0, 0, 0, 0.85)
    dInput:SetFontObject("ChatFontNormal")
    dInput:SetAutoFocus(false)
    dInput:SetMaxLetters(30)
    dInput:SetText("Daily HC")
    dInput:SetScript("OnEscapePressed", function(s) s:ClearFocus() end)
    self.dungeonInput = dInput

    Sep(-80)

    self.tankInput = self:CreateRoleInput("Tanks needed:", -100)
    self.healInput = self:CreateRoleInput("Heals needed:", -130)
    self.dpsInput  = self:CreateRoleInput("DPS needed:", -160)
    self.tankInput:SetText("1")
    self.healInput:SetText("1")
    self.dpsInput:SetText("3")

    Sep(-185)

    local r5 = self:CreateRadio("5-man", 25, -193, self.groupRadios, function()
        self.maxPlayers = 5
        self.tankInput:SetText("1"); self.healInput:SetText("1"); self.dpsInput:SetText("3")
    end)
    r5:SetChecked(true)

    self:CreateRadio("10-man", 105, -193, self.groupRadios, function()
        self.maxPlayers = 10
        self.tankInput:SetText("2"); self.healInput:SetText("2"); self.dpsInput:SetText("6")
    end)

    self:CreateRadio("25-man", 190, -193, self.groupRadios, function()
        self.maxPlayers = 25
        self.tankInput:SetText("2"); self.healInput:SetText("5"); self.dpsInput:SetText("18")
    end)

    Sep(-225)

    local rHC = self:CreateRadio("Heroic (Max)", 25, -233, self.activityRadios, function()
        self.adMode = "HC"
        if self.dungeonInput:GetText() == "Random Dungeon" then self.dungeonInput:SetText("Daily HC") end
    end)
    rHC:SetChecked(true)

    self:CreateRadio("Leveling", 130, -233, self.activityRadios, function()
        self.adMode = "Leveling"
        if self.dungeonInput:GetText() == "Daily HC" then self.dungeonInput:SetText("Random Dungeon") end
    end)

    self:CreateRadio("Raid", 215, -233, self.activityRadios, function()
        self.adMode = "Raid"
    end)

    self.btn = CreateFrame("Button", "DO_MainBtn", self.frame, "UIPanelButtonTemplate")
    self.btn:SetPoint("BOTTOMLEFT", 22, 22)
    self.btn:SetSize(122, 28)
    self.btn:SetText("Start Search")
    self.btn:SetScript("OnClick", function() self:ToggleSearch() end)

    self.postBtn = CreateFrame("Button", "DO_PostBtn", self.frame, "UIPanelButtonTemplate")
    self.postBtn:SetPoint("BOTTOMRIGHT", -22, 22)
    self.postBtn:SetSize(122, 28)
    self.postBtn:SetText("Post LFM")
    self.postBtn:SetScript("OnClick", function() self:PostLFM(true) end)
end

-- Initialisierung & Slash-Command
myDO = DungeonOrganizer:New()
SLASH_DUNGEONORGANIZER1 = "/do"
SlashCmdList["DUNGEONORGANIZER"] = function()
    if myDO and myDO.frame then
        if myDO.frame:IsShown() then myDO.frame:Hide() else myDO.frame:Show() end
    end
end
