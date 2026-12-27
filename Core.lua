-- ============================================================
-- DUNGEON ORGANIZER - CORE (Backend / Logik)
-- ============================================================

DungeonOrganizerCore = {}
DungeonOrganizerCore.__index = DungeonOrganizerCore

DungeonOrganizerCore.roleKeywords = {
    Tank   = { "inv t", "tank" },
    Healer = { "inv h", "heal" },
    DPS    = { "inv d", "dps", "dd" }
}

local function NormalizeName(name)
    if not name or name == "" then return "" end
    if Ambiguate then
        return Ambiguate(name, "none")
    end
    return name:match("^[^-]+") or name
end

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

local function GetGroupSize()
    if GetNumGroupMembers then
        return GetNumGroupMembers()
    end
    local raid = GetNumRaidMembers and GetNumRaidMembers() or 0
    if raid > 0 then return raid end
    local party = GetNumPartyMembers and GetNumPartyMembers() or 0
    return party > 0 and (party + 1) or 0
end

local function RoleMatches(msg, keyword)
    local escaped = keyword:gsub("([%%%^%$%(%)%.%[%]%*%+%-%?])", "%%%1")
    local pattern = "(%f[%w]" .. escaped .. "%f[^%w])"
    return msg:find(pattern) ~= nil
end

function DungeonOrganizerCore:New()
    local obj = setmetatable({}, DungeonOrganizerCore)

    DO_Settings = DO_Settings or {}
    obj.settings = DO_Settings

    obj.isRunning = false
    obj.maxPlayers = tonumber(obj.settings.maxPlayers) or 5
    obj.adMode = obj.settings.adMode or "HC"
    obj.dungeonName = obj.settings.dungeonName or "Daily HC"
    obj.roleCounts = {
        tank   = tonumber(obj.settings.roleCounts and obj.settings.roleCounts.tank) or 1,
        healer = tonumber(obj.settings.roleCounts and obj.settings.roleCounts.healer) or 1,
        dps    = tonumber(obj.settings.roleCounts and obj.settings.roleCounts.dps) or 3,
    }
    obj.targetChannels = obj.settings.targetChannels or { 1, 2, 3 }
    obj.channelOptions = { 1, 2, 3 }

    obj.activeChannels = {}
    obj.recentWhispers = {}
    obj.pendingInvites = {}   -- [shortName] = { roleKey = "tank", expiresAt = time }
    obj.joinedMembers = {}    -- [shortName] = roleKey
    obj.internalTimer = 0
    obj.levelCheckDelay = nil
    obj.ui = nil

    obj:SaveSettings()
    obj:SetupEvents()
    return obj
end

function DungeonOrganizerCore:AttachUI(ui)
    self.ui = ui
    self:NotifyUI()
end

function DungeonOrganizerCore:NotifyUI()
    if self.ui and self.ui.SyncFromCore then
        self.ui:SyncFromCore()
    end
end

function DungeonOrganizerCore:SaveSettings()
    self.settings.maxPlayers = self.maxPlayers
    self.settings.adMode = self.adMode
    self.settings.dungeonName = self.dungeonName
    self.settings.roleCounts = {
        tank   = self.roleCounts.tank or 0,
        healer = self.roleCounts.healer or 0,
        dps    = self.roleCounts.dps or 0,
    }
    self.settings.targetChannels = self.targetChannels
end

function DungeonOrganizerCore:SetDungeonName(name)
    self.dungeonName = name or ""
    self:SaveSettings()
end

function DungeonOrganizerCore:SetRoleCount(roleKey, newVal)
    local clamped = math.max(0, math.floor(tonumber(newVal) or 0))
    self.roleCounts[roleKey] = clamped
    self:SaveSettings()
    self:NotifyUI()
end

function DungeonOrganizerCore:AdjustRoleCount(roleKey, delta)
    local current = self.roleCounts[roleKey] or 0
    self:SetRoleCount(roleKey, current + delta)
end

function DungeonOrganizerCore:SetGroupSize(size)
    self.maxPlayers = size
    if size == 5 then
        self.roleCounts.tank, self.roleCounts.healer, self.roleCounts.dps = 1, 1, 3
    elseif size == 10 then
        self.roleCounts.tank, self.roleCounts.healer, self.roleCounts.dps = 2, 2, 6
    elseif size == 25 then
        self.roleCounts.tank, self.roleCounts.healer, self.roleCounts.dps = 2, 5, 18
    end
    self:SaveSettings()
    self:NotifyUI()
end

function DungeonOrganizerCore:SetActivity(mode)
    self.adMode = mode
    if mode == "HC" and self.dungeonName == "Random Dungeon" then
        self.dungeonName = "Daily HC"
    elseif mode == "Leveling" and self.dungeonName == "Daily HC" then
        self.dungeonName = "Random Dungeon"
    end
    self:SaveSettings()
    self:NotifyUI()
end

function DungeonOrganizerCore:SetTargetChannels(channelList)
    self.targetChannels = channelList or {}
    table.sort(self.targetChannels)
    self:RefreshChannels()
    self:SaveSettings()
end

function DungeonOrganizerCore:RefreshChannels()
    self.activeChannels = {}
    for _, channelNumber in ipairs(self.targetChannels) do
        local id, name = GetChannelName(channelNumber)
        if id and id > 0 and name then
            table.insert(self.activeChannels, id)
        end
    end
    return #self.activeChannels
end

function DungeonOrganizerCore:ToggleSearch()
    self.isRunning = not self.isRunning
    if self.isRunning then
        self:RefreshChannels()
        self.recentWhispers = {}
        self.pendingInvites = {}
        self.internalTimer = 0
        print("|cff00ff00DO: Search started...|r")
        self:NotifyUI()
        self:PostLFM(true)
    else
        print("|cffffd100DO: Search paused.|r")
        self:NotifyUI()
    end
end

function DungeonOrganizerCore:PostLFM(forceManual)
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

    local t = self.roleCounts.tank or 0
    local h = self.roleCounts.healer or 0
    local d = self.roleCounts.dps or 0

    if t <= 0 and h <= 0 and d <= 0 then
        print("|cffff0000DO: Keine Rollen angegeben.|r")
        if self.isRunning then self:ToggleSearch() end
        return
    end

    local dungeon = self.dungeonName
    if not dungeon or dungeon == "" then
        dungeon = (self.adMode == "Leveling") and "Random Dungeon" or "Random HC"
    end

    local roleParts = {}
    if t > 0 then table.insert(roleParts, t .. " Tank") end
    if h > 0 then table.insert(roleParts, h .. " Heal") end
    if d > 0 then table.insert(roleParts, d .. " DPS") end

    local whisperParts = {}
    if t > 0 then table.insert(whisperParts, "'inv T' for Tank") end
    if h > 0 then table.insert(whisperParts, "'inv H' for Heal") end
    if d > 0 then table.insert(whisperParts, "'inv D' for DPS") end

    local msg = "LFM " .. dungeon .. ": " .. table.concat(roleParts, " ")
        .. " - Whisper " .. table.concat(whisperParts, ", ") .. "."

    for _, id in ipairs(self.activeChannels) do
        SafeSendChat(msg, "CHANNEL", id)
    end
    print("|cff00ff00DO: LFM gesendet:|r " .. msg)
end

function DungeonOrganizerCore:GetCurrentGroupNames()
    local names = {}
    local numMembers = GetGroupSize()
    if numMembers <= 1 then return names end

    if IsInRaid() then
        for i = 1, numMembers do
            local unit = "raid" .. i
            if not UnitIsUnit(unit, "player") then
                local name = NormalizeName(UnitName(unit))
                if name ~= "" then names[name] = unit end
            end
        end
    else
        for i = 1, (numMembers - 1) do
            local unit = "party" .. i
            local name = NormalizeName(UnitName(unit))
            if name ~= "" then names[name] = unit end
        end
    end
    return names
end

function DungeonOrganizerCore:ReconcileGroupRoster()
    local currentNames = self:GetCurrentGroupNames()

    -- Neu beigetretene Spieler mit ausstehendem Invite verrechnen
    for name, pending in pairs(self.pendingInvites) do
        if currentNames[name] then
            local roleKey = pending.roleKey
            if not self.joinedMembers[name] then
                self.joinedMembers[name] = roleKey
                local current = self.roleCounts[roleKey] or 0
                if current > 0 then
                    self:SetRoleCount(roleKey, current - 1)
                end
            end
            self.pendingInvites[name] = nil
            self.recentWhispers[name] = nil
        end
    end

    -- Verlassene Spieler bereinigen (Level-Warnung darf bei Re-Join wieder greifen)
    for name in pairs(self.joinedMembers) do
        if not currentNames[name] then
            self.joinedMembers[name] = nil
            self.recentWhispers[name .. "_lvlwarn"] = nil
        end
    end
end

function DungeonOrganizerCore:CleanupExpiredInvites()
    local now = GetTime and GetTime() or 0
    for name, pending in pairs(self.pendingInvites) do
        if now >= (pending.expiresAt or 0) then
            self.pendingInvites[name] = nil
        end
    end
end

function DungeonOrganizerCore:CheckGroupLevel()
    if not self.isRunning then return end

    local maxLevel = GetMaxLevelForPlayerExpansion and GetMaxLevelForPlayerExpansion() or 80
    local requiresMaxLevel = (self.adMode == "HC" or self.adMode == "Raid")
    local members = self:GetCurrentGroupNames()

    for name, unit in pairs(members) do
        local level = UnitLevel(unit)
        if level and level > 0 then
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

function DungeonOrganizerCore:HandleWhisper(text, sender)
    if not self.isRunning or not text or not sender then return end

    local cleanSender = NormalizeName(sender)
    local playerName = NormalizeName(UnitName("player"))
    if cleanSender == "" or cleanSender == playerName then return end

    local msg = text:lower()
    local roleFound, roleKey

    for role, words in pairs(self.roleKeywords) do
        for _, w in ipairs(words) do
            if RoleMatches(msg, w) then
                roleFound = role
                roleKey = (role == "Tank" and "tank") or (role == "Healer" and "healer") or "dps"
                break
            end
        end
        if roleFound then break end
    end

    if roleFound and roleKey then
        local current = self.roleCounts[roleKey] or 0
        if current > 0 then
            local now = GetTime and GetTime() or 0
            self.pendingInvites[cleanSender] = {
                roleKey = roleKey,
                expiresAt = now + 90,
            }
            SafeInvite(sender)
            self.recentWhispers[cleanSender] = nil
        elseif not self.recentWhispers[cleanSender] then
            SafeSendChat("DO: Sorry, " .. roleFound .. " slots are full!", "WHISPER", sender)
            self.recentWhispers[cleanSender] = true
        end
    elseif (RoleMatches(msg, "inv") or RoleMatches(msg, "invite")) and not self.recentWhispers[cleanSender] then
        local maxLevel = GetMaxLevelForPlayerExpansion and GetMaxLevelForPlayerExpansion() or 80
        local minLevel = (self.adMode == "HC" or self.adMode == "Raid") and maxLevel or 15
        SafeSendChat("DO: Min Level " .. minLevel .. ". Please whisper 'inv T', 'inv H' or 'inv D'!", "WHISPER", sender)
        self.recentWhispers[cleanSender] = true
    end
end

function DungeonOrganizerCore:SetupEvents()
    self.eventFrame = CreateFrame("Frame")
    self.eventFrame:RegisterEvent("CHAT_MSG_WHISPER")
    self.eventFrame:RegisterEvent("GROUP_ROSTER_UPDATE")
    self.eventFrame:RegisterEvent("PLAYER_LOGOUT")

    self.eventFrame:SetScript("OnUpdate", function(_, elapsed)
        self:CleanupExpiredInvites()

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
            self:ReconcileGroupRoster()
            if self.isRunning then
                self.levelCheckDelay = 2
            end
        end
    end)
end
