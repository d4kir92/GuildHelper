local _, GuildHelper = ...
local Bridge = {}
GuildHelper.Bridge = Bridge
local Theme = GuildHelper.Theme
local Window = GuildHelper.Window
Bridge.PREFIX = "GHBridge"
Bridge.TIMEOUT = 6
Bridge.HELLO = 300
Bridge.MEMBER_REFRESH = 1800
Bridge.KEEP = 30 * 86400
Bridge.Q_COOLDOWN = 90
Bridge.Q_GLOBAL_COOLDOWN = 15
Bridge.OFFICERRANK = 1
Bridge.status = "none"
Bridge.guilds = {}
Bridge.handlers = {}
Bridge.sentMember = {}
Bridge.lastQAnswer = {}
Bridge.lastQAnswerAt = 0
Bridge.lastMemberFullAt = nil
function Bridge:GetStore()
    local key = GuildHelper.Sync:GetGuildKey()
    if key == nil then return nil end
    GHTAB = GHTAB or {}
    GHTAB.BRIDGE = GHTAB.BRIDGE or {}
    GHTAB.BRIDGE[key] = GHTAB.BRIDGE[key] or {}

    return GHTAB.BRIDGE[key]
end

function Bridge:GetGuildName()
    if not IsInGuild() then return nil end
    local guild = GetGuildInfo("player")
    if not GuildHelper:CanAccessValues(guild) or type(guild) ~= "string" or guild == "" then return nil end

    return guild
end

function Bridge:GetLeader()
    return GuildHelper.Events and GuildHelper.Events:GetLeader()
end

function Bridge:CanEdit()
    return GuildHelper:IsGuildLeader()
end

function Bridge:IsLeaderName(sender)
    local leader = self:GetLeader()

    return leader ~= nil and GuildHelper.Groups:Name(sender) == leader
end

function Bridge:GetOfficerRank()
    local store = self:GetStore()

    return store and store.officerRank or self.OFFICERRANK
end

function Bridge:IsRaidLocked()
    local store = self:GetStore()

    return store ~= nil and store.raidLock == true
end

function Bridge:SanitizeLink(text)
    if type(text) ~= "string" then return nil end
    text = strtrim(text:gsub("[~%c\r\n]", ""))
    if text == "" or text:find("%s") then return nil end
    if #text > 110 then text = strsub(text, 1, 110) end

    return text
end

function Bridge:GetDiscordLink()
    local store = self:GetStore()

    return store and store.discord or nil
end

function Bridge:GetWebsiteLink()
    local store = self:GetStore()

    return store and store.website or nil
end

Bridge.QUERYCOOLDOWN = 30

function Bridge:ScheduleQueryAnswer(field, heardField, canAnswer, broadcastFn)
    if not canAnswer then return end
    local now = GetTime()
    if self[field] or (self[heardField] and now - self[heardField] < self.QUERYCOOLDOWN) then return end
    self[field] = true
    local asked = now
    local delay = self:CanEdit() and 0.5 or random(2, 6)
    C_Timer.After(delay, function()
        self[field] = nil
        if (self[heardField] or 0) < asked then broadcastFn() end
    end)
end

function Bridge:BroadcastLinks()
    local store = self:GetStore()
    if not store or not store.linksRevision or not GuildHelper:IsGuildOfficer() then return end
    local discord = self:SanitizeLink(store.discord) or ""
    local website = self:SanitizeLink(store.website) or ""
    self.linksHeardAt = GetTime()
    GuildHelper.Sync:Send(format("GSL~%d~%s~%s", store.linksRevision, discord, website), "GSL")
end

function Bridge:SaveLinks(discord, website)
    local store = self:GetStore()
    if not store or not GuildHelper:IsGuildOfficer() then return end
    store.discord = self:SanitizeLink(discord)
    store.website = self:SanitizeLink(website)
    store.linksRevision = max(time(), (store.linksRevision or 0) + 1)
    self:BroadcastLinks()
    self:UpdateVisible()
    if GuildHelper.Dashboard and GuildHelper.Dashboard.UpdateLinks then GuildHelper.Dashboard:UpdateLinks() end
end

function Bridge:OnLinksMessage(message, sender)
    if message == "GSL~Q" then
        self:ScheduleQueryAnswer("linksAnswerPending", "linksHeardAt", GuildHelper:IsGuildOfficer(), function() Bridge:BroadcastLinks() end)

        return
    end

    local revision, discord, website = message:match("^GSL~(%d+)~([^~]*)~([^~]*)$")
    revision = tonumber(revision)
    local store = self:GetStore()
    if not revision or not store then return end
    self.linksHeardAt = GetTime()
    if revision <= (store.linksRevision or 0) then return end
    if not self:IsOfficerName(sender) then return end
    store.linksRevision = revision
    store.discord = self:SanitizeLink(discord)
    store.website = self:SanitizeLink(website)
    self:UpdateVisible()
    if GuildHelper.Dashboard and GuildHelper.Dashboard.UpdateLinks then GuildHelper.Dashboard:UpdateLinks() end
end

function Bridge:SanitizeCommunity(key)
    if type(key) ~= "string" then return nil end
    key = strtrim(key)
    if key == "" or not key:match("^%d+:%d+$") then return nil end

    return key
end

function Bridge:GetCommunityChannel()
    local store = self:GetStore()

    return store and store.community or ""
end

function Bridge:BroadcastCommunity()
    local store = self:GetStore()
    if not store or not store.communityRevision or not GuildHelper:IsGuildOfficer() then return end
    local community = self:SanitizeCommunity(store.community) or ""
    self.communityHeardAt = GetTime()
    GuildHelper.Sync:Send(format("GSC~%d~%s", store.communityRevision, community), "GSC")
end

function Bridge:SaveCommunity(key)
    local store = self:GetStore()
    if not store or not GuildHelper:IsGuildOfficer() then return end
    store.community = self:SanitizeCommunity(key)
    store.communityRevision = max(time(), (store.communityRevision or 0) + 1)
    self:BroadcastCommunity()
    self:UpdateVisible()
end

function Bridge:OnCommunityMessage(message, sender)
    if message == "GSC~Q" then
        self:ScheduleQueryAnswer("communityAnswerPending", "communityHeardAt", GuildHelper:IsGuildOfficer(), function() Bridge:BroadcastCommunity() end)

        return
    end

    local revision, community = message:match("^GSC~(%d+)~([^~]*)$")
    revision = tonumber(revision)
    local store = self:GetStore()
    if not revision or not store then return end
    self.communityHeardAt = GetTime()
    if revision <= (store.communityRevision or 0) then return end
    if not self:IsOfficerName(sender) then return end
    store.communityRevision = revision
    store.community = self:SanitizeCommunity(community)
    self:UpdateVisible()
end

function Bridge:GetRankIndex(name)
    local Members = GuildHelper.Members
    local cached = Members and Members.FindByName and Members:FindByName(name)
    if cached and cached.rankIndex ~= nil then return cached.rankIndex end
    local Groups = GuildHelper.Groups
    local key = Groups:Name(name)
    if not key then return nil end
    for index = 1, GetNumGuildMembers() or 0 do
        local member, _, rank = GetGuildRosterInfo(index)
        if GuildHelper:CanAccessValues(member, rank) and member and Groups:Name(member) == key then return rank end
    end
end

function Bridge:IsOfficerName(sender)
    if self:IsLeaderName(sender) then return true end
    local rank = self:GetRankIndex(sender)

    return rank ~= nil and rank <= self:GetOfficerRank()
end

function Bridge:GetRankName(rank)
    local name = GuildControlGetRankName and GuildControlGetRankName(rank + 1)
    if type(name) ~= "string" or name == "" or not GuildHelper:CanAccessValue(name) then return format("#%d", rank) end

    return name
end

function Bridge:GetRankCount()
    return GuildControlGetNumRanks and GuildControlGetNumRanks() or 0
end

function Bridge:GetOfficerRankNames()
    local names = {}
    for rank = 1, min(self:GetOfficerRank(), self:GetRankCount() - 1) do
        tinsert(names, self:GetRankName(rank))
    end

    return #names > 0 and table.concat(names, ", ") or GuildHelper:Trans("LID_NONE")
end

function Bridge:IsPollLocked()
    local store = self:GetStore()

    return store ~= nil and store.pollLock == true
end

function Bridge:IsSoftReserveEnabled()
    local store = self:GetStore()

    return not (store and store.srDisabled == true)
end

function Bridge:BroadcastSettings()
    local store = self:GetStore()
    if not store or not store.settingsRevision or not GuildHelper:IsGuildOfficer() then return end
    self.settingsHeardAt = GetTime()
    GuildHelper.Sync:Send(format("GS~%d~%d~%d~%d~%d", store.settingsRevision, self:GetOfficerRank(), store.raidLock and 1 or 0, store.pollLock and 1 or 0, store.srDisabled and 1 or 0), "GS")
end

function Bridge:SaveSettings(officerRank, raidLock, pollLock, srEnabled)
    local store = self:GetStore()
    if not store or not GuildHelper:IsGuildOfficer() then return end
    if officerRank ~= self:GetOfficerRank() and not self:CanEdit() then return end
    if pollLock == nil then pollLock = self:IsPollLocked() end
    if srEnabled == nil then srEnabled = self:IsSoftReserveEnabled() end
    store.officerRank = officerRank
    store.raidLock = raidLock or nil
    store.pollLock = pollLock or nil
    store.srDisabled = (srEnabled == false) and true or nil
    store.settingsRevision = max(time(), (store.settingsRevision or 0) + 1)
    self:BroadcastSettings()
    self:UpdateVisible()
    GuildHelper.Groups:Refresh()
    if GuildHelper.Polls then GuildHelper.Polls:Refresh() end
    if GuildHelper.RaidLoot and GuildHelper.RaidLoot.Changed then GuildHelper.RaidLoot:Changed() end
end

function Bridge:OnSettingsMessage(message, sender)
    if message == "GS~Q" then
        self:ScheduleQueryAnswer("settingsAnswerPending", "settingsHeardAt", GuildHelper:IsGuildOfficer(), function() Bridge:BroadcastSettings() end)

        return
    end
    local revision, officerRank, raidLock, pollLock, srDisabled = message:match("^GS~(%d+)~(%d+)~([01])~([01])~([01])$")
    if not revision then
        revision, officerRank, raidLock, pollLock = message:match("^GS~(%d+)~(%d+)~([01])~([01])$")
    end
    if not revision then
        revision, officerRank, raidLock = message:match("^GS~(%d+)~(%d+)~([01])$")
    end
    revision, officerRank = tonumber(revision), tonumber(officerRank)
    local store = self:GetStore()
    if not revision or not store then return end
    self.settingsHeardAt = GetTime()
    if revision <= (store.settingsRevision or 0) then return end
    if not self:IsLeaderName(sender) and (officerRank ~= self:GetOfficerRank() or not self:IsOfficerName(sender)) then return end
    store.settingsRevision, store.officerRank, store.raidLock = revision, officerRank, raidLock == "1" or nil
    if pollLock ~= nil then store.pollLock = pollLock == "1" or nil end
    if srDisabled ~= nil then store.srDisabled = srDisabled == "1" or nil end
    self:UpdateVisible()
    GuildHelper.Groups:Refresh()
    if GuildHelper.Polls then GuildHelper.Polls:Refresh() end
    if GuildHelper.RaidLoot and GuildHelper.RaidLoot.Changed then GuildHelper.RaidLoot:Changed() end
end

function Bridge:Validate(name, password)
    name = strtrim(name or "")
    password = strtrim(password or "")
    if #name < 2 or #name > 24 or not name:match("^%a%w+$") then return nil end
    if password == "" or #password > 24 or password:find("[%s~]") then return nil end

    return name, password
end

function Bridge:IsChannel(name, other)
    return type(name) == "string" and type(other) == "string" and strlower(name) == strlower(other)
end

function Bridge:GetChannelID(name)
    name = name or self.joined
    if name == nil or GetChannelName == nil then return 0 end
    local id = GetChannelName(name)
    if GuildHelper:CanAccessValues(id) and type(id) == "number" then return id end

    return 0
end

function Bridge:IsChannelRestricted()
    if InCombatLockdown and InCombatLockdown() then return true end
    if C_ChatInfo and C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown() then return true end
    local restricted = C_RestrictedActions and C_RestrictedActions.IsAddOnRestrictionActive
    if restricted and Enum and Enum.AddOnRestrictionType then
        for _, value in pairs(Enum.AddOnRestrictionType) do
            if restricted(value) then return true end
        end
    end

    return false
end

function Bridge:ClearPendingLeave(name)
    if not self.pendingLeaves or type(name) ~= "string" then return end
    for channel in pairs(self.pendingLeaves) do
        if self:IsChannel(channel, name) then self.pendingLeaves[channel] = nil end
    end
end

function Bridge:FlushDeferred()
    if self:IsChannelRestricted() then return end
    if self.pendingLeaves then
        local leaves = self.pendingLeaves
        self.pendingLeaves = nil
        for channel in pairs(leaves) do
            self:LeaveChannel(channel)
        end
    end

    if self.pendingHides then
        local hides = self.pendingHides
        self.pendingHides = nil
        for channel in pairs(hides) do
            self:HideChannel(channel)
        end
    end

    if self.pendingPasswords then
        local passwords = self.pendingPasswords
        self.pendingPasswords = nil
        for channel, password in pairs(passwords) do
            if SetChannelPassword and self:GetChannelID(channel) > 0 then pcall(SetChannelPassword, channel, password) end
        end
    end

    if self.pendingApply then
        self.pendingApply = nil
        self:ApplyConfig()
    end
end

function Bridge:JoinChannel(name, password)
    if name == nil or self:IsChannelRestricted() then return false end
    local join = JoinTemporaryChannel or JoinChannelByName
    if join == nil then return false end
    self:ClearPendingLeave(name)

    return pcall(join, name, password)
end

function Bridge:LeaveChannel(name)
    if not name or not LeaveChannelByName or self:GetChannelID(name) <= 0 then return false end
    if self:IsChannelRestricted() then
        self.pendingLeaves = self.pendingLeaves or {}
        self.pendingLeaves[name] = true

        return false
    end

    self:ClearPendingLeave(name)
    pcall(LeaveChannelByName, name)

    return true
end

function Bridge:HideChannel(name)
    if name == nil then return end
    if self:IsChannelRestricted() then
        self.pendingHides = self.pendingHides or {}
        self.pendingHides[name] = true

        return
    end

    local remove = ChatFrame_RemoveChannel or (ChatFrameUtil and ChatFrameUtil.RemoveChannel) or (ChatFrameMixin and ChatFrameMixin.RemoveChannel)
    if remove == nil then return end
    for index = 1, NUM_CHAT_WINDOWS or 10 do
        local frame = _G["ChatFrame" .. index]
        if frame then pcall(remove, frame, name) end
    end
end

function Bridge:SetStatus(status)
    self.status = status
    self:Update()
end

function Bridge:Attempt(name, password, manual)
    if self.pending then return end
    if self:GetChannelID(name) > 0 then
        self.pending = {
            name = name,
            password = password,
            previous = self.joined,
            manual = manual
        }

        self:Finish(true)

        return
    end

    if self:IsChannelRestricted() then
        if not manual then
            self.pendingApply = true
        else
            self:SetStatus("failed")
        end

        return
    end

    local pending = {
        name = name,
        password = password,
        previous = self.joined,
        manual = manual
    }

    self.pending = pending
    self:SetStatus("joining")
    if not self:JoinChannel(name, password) then
        self:Finish(false, "failed")

        return
    end

    self:Check(pending, 0)
end

function Bridge:Check(pending, elapsed)
    if self.pending ~= pending then return end
    if self:GetChannelID(pending.name) > 0 then
        self:Finish(true)
    elseif elapsed >= self.TIMEOUT then
        self:Finish(false, "failed")
    else
        C_Timer.After(0.5, function() Bridge:Check(pending, elapsed + 0.5) end)
    end
end

function Bridge:Finish(success, reason)
    local pending = self.pending
    self.pending = nil
    if pending == nil then return end
    if not success then
        self:SetStatus(reason)

        return
    end

    if pending.previous and not self:IsChannel(pending.previous, pending.name) then self:LeaveChannel(pending.previous) end
    self:ClearPendingLeave(pending.name)
    self.joined = pending.name
    self:HideChannel(pending.name)
    if pending.manual then
        if SetChannelPassword then
            if self:IsChannelRestricted() then
                self.pendingPasswords = self.pendingPasswords or {}
                self.pendingPasswords[pending.name] = pending.password
            else
                pcall(SetChannelPassword, pending.name, pending.password)
            end
        end

        self:SaveConfig(pending.name, pending.password)
        self:Broadcast()
    end

    self:ResetRemote(pending.name)
    wipe(self.sentMember)
    self.sentMemberChannel = self.joined
    self.sentMemberGuild = self:GetGuildName()
    self.lastMemberFullAt = nil
    self:SetStatus("joined")
    self:SendAddon("Q~" .. (self:GetGuildName() or ""), "Q")
    self:SendHello(true)
end

function Bridge:SaveConfig(name, password)
    local store = self:GetStore()
    if store == nil then return end
    store.name = name
    store.password = password
    store.rev = max(time(), (store.rev or 0) + 1)
end

function Bridge:Broadcast()
    local store = self:GetStore()
    if store == nil or store.rev == nil then return end
    GuildHelper.Sync:Send(format("BR~%d~%s~%s", store.rev, store.name or "", store.password or ""), "BR")
end

function Bridge:IsLiveRepeatEnabled()
    local store = self:GetStore()
    return store ~= nil and store.liveRepeatEnabled == true
end

function Bridge:BroadcastLiveRepeat()
    if not self:CanEdit() then return end
    local sync = GuildHelper.Sync
    local guild = sync:GetGuildKey()
    local store = self:GetStore()
    if not store or not store.liveRepeatRevision then return end
    self.liveRepeatHeardAt = GetTime()
    sync:Send(format("GR~%d~%d", store.liveRepeatRevision, store.liveRepeatEnabled and 1 or 0), "GR", nil, guild)
end

function Bridge:ToggleLiveRepeat()
    if not self:CanEdit() then return end
    local store = self:GetStore()
    if not store then return end
    store.liveRepeatEnabled = not store.liveRepeatEnabled
    store.liveRepeatRevision = max(time(), (store.liveRepeatRevision or 0) + 1)
    self:BroadcastLiveRepeat()
    self:UpdateVisible()
    GuildHelper.Groups:Refresh()
end

function Bridge:OnLiveRepeatMessage(message, sender)
    if message == "GR~Q" then
        self:ScheduleQueryAnswer("liveRepeatAnswerPending", "liveRepeatHeardAt", self:CanEdit(), function() Bridge:BroadcastLiveRepeat() end)

        return
    end
    local revision, enabled = message:match("^GR~(%d+)~([01])$")
    revision = tonumber(revision)
    if not revision or not self:IsLeaderName(sender) then return end
    self.liveRepeatHeardAt = GetTime()
    local store = self:GetStore()
    if not store or revision <= (store.liveRepeatRevision or 0) then return end
    store.liveRepeatRevision = revision
    store.liveRepeatEnabled = enabled == "1"
    self:UpdateVisible()
    GuildHelper.Groups:Refresh()
end

function Bridge:OnQuery()
    local store = self:GetStore()
    if not store or self.queryPending then return end
    local now = GetTime()
    if self.lastQueryAnswer and now - self.lastQueryAnswer < self.QUERYCOOLDOWN then return end
    if (store.rev or store.liveRepeatRevision or store.settingsRevision or store.linksRevision or store.communityRevision) and self:CanEdit() then
        self.queryPending = true
        C_Timer.After(random(3, 15), function()
            Bridge.queryPending = nil
            Bridge.lastQueryAnswer = GetTime()
            Bridge:Broadcast()
            Bridge:BroadcastLiveRepeat()
            Bridge:BroadcastSettings()
            Bridge:BroadcastLinks()
            Bridge:BroadcastCommunity()
        end)
    elseif (store.settingsRevision or store.linksRevision or store.communityRevision) and GuildHelper:IsGuildOfficer() then
        self.queryPending = true
        local asked = now
        C_Timer.After(random(20, 40), function()
            Bridge.queryPending = nil
            Bridge.lastQueryAnswer = GetTime()
            if store.settingsRevision and (Bridge.settingsHeardAt or 0) < asked then Bridge:BroadcastSettings() end
            if store.linksRevision and (Bridge.linksHeardAt or 0) < asked then Bridge:BroadcastLinks() end
            if store.communityRevision and (Bridge.communityHeardAt or 0) < asked then Bridge:BroadcastCommunity() end
        end)
    end
end

function Bridge:OnGuildMessage(message, sender)
    local rev, name, password = message:match("^BR~(%d+)~([^~]*)~([^~]*)$")
    rev = tonumber(rev)
    local store = self:GetStore()
    if rev == nil or store == nil or not self:IsLeaderName(sender) then return end
    if store.rev and store.rev >= rev then
        if store.rev > rev and self:CanEdit() then self:Broadcast() end

        return
    end

    store.rev = rev
    store.name = name ~= "" and name or nil
    store.password = password ~= "" and password or nil
    self:ApplyConfig()
end

function Bridge:ApplyConfig()
    local store = self:GetStore()
    local name = store and store.name
    if name == nil then
        if self.joined then self:LeaveChannel(self.joined) end
        self.joined = nil
        wipe(self.guilds)
        wipe(self.sentMember)
        wipe(self.lastQAnswer)
        self.sentMemberChannel = nil
        self.sentMemberGuild = nil
        self.lastMemberFullAt = nil
        self:ResetRemote(nil)
        self:SetStatus("none")

        return
    end

    self:Attempt(name, store.password, false)
end

function Bridge:Submit()
    if not self:CanEdit() or self.ui == nil then return end
    local name, password = self:Validate(self.ui.name:GetText(), self.ui.password:GetText())
    if name == nil then
        self:SetStatus("invalid")

        return
    end

    self.ui.name:ClearFocus()
    self.ui.password:ClearFocus()
    self:Attempt(name, password, true)
end

function Bridge:Clear()
    if not self:CanEdit() then return end
    local store = self:GetStore()
    if store == nil or store.name == nil then return end
    self:SaveConfig(nil, nil)
    self:Broadcast()
    self:ApplyConfig()
end

function Bridge:IsChatInput()
    local active = (ChatEdit_GetActiveWindow and ChatEdit_GetActiveWindow()) or (ChatFrameUtil and ChatFrameUtil.GetActiveWindow and ChatFrameUtil.GetActiveWindow())
    if ChatEdit_GetActiveWindow == nil and (ChatFrameUtil == nil or ChatFrameUtil.GetActiveWindow == nil) then return true end

    return active ~= nil
end

function Bridge:Trim(text, limit)
    if #text <= limit then return text end
    local cut = limit
    while cut > 0 do
        local byte = strbyte(text, cut + 1)
        if byte == nil or byte < 128 or byte >= 192 then break end
        cut = cut - 1
    end

    return strsub(text, 1, cut)
end

function Bridge:OnSendChat(message, chatType)
    if self.relaying or self:IsChannelRestricted() then return end
    if not GuildHelper:CanAccessValues(message, chatType) or chatType ~= "GUILD" or type(message) ~= "string" or message == "" then return end
    local id = self:GetChannelID()
    local guild = self:GetGuildName()
    if id <= 0 or guild == nil or not self:IsChatInput() then return end
    local now = GetTime()
    if self.lastMessage == message and self.lastTime == now then return end
    self.lastMessage = message
    self.lastTime = now
    local text = self:Trim(format("<%s> %s", guild, message), 255)
    local send = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
    if send == nil then return end
    self.relaying = true
    pcall(send, text, "CHANNEL", nil, id)
    self.relaying = false
end

function Bridge:SeeGuild(guild)
    if guild == nil or guild == "" or guild == self:GetGuildName() then return end
    self.guilds[guild] = GetTime()
    self:Update()
end

function Bridge:ShowRelay(text, sender, guid)
    local guild = text:match("^<([^>]+)> .+$")
    if guild == nil or guild == self:GetGuildName() then return end
    self:SeeGuild(guild)
    if self:DispatchGuild(text, sender, guid) then return end
    local info = ChatTypeInfo and ChatTypeInfo.GUILD
    local frame = DEFAULT_CHAT_FRAME or ChatFrame1
    if frame then frame:AddMessage(self:FormatFallback(text, sender),info and info.r or 0.25, info and info.g or 1, info and info.b or 0.25) end
end

function Bridge:FormatFallback(message, sender)
    local name = Ambiguate and Ambiguate(sender, "none") or sender
    local link = format("|Hplayer:%s|h[%s]|h", sender, name)

    return format(CHAT_GUILD_GET or "[%s]: ", link) .. message
end

function Bridge:HasGuildChat(frame)
    if frame == nil or type(frame.messageTypeList) ~= "table" then return false end
    for _, group in ipairs(frame.messageTypeList) do
        if group == "GUILD" then return true end
    end

    return false
end

function Bridge:DispatchGuild(message, sender, guid)
    local shown = false
    for index = 1, NUM_CHAT_WINDOWS or 10 do
        local frame = _G["ChatFrame" .. index]
        local handler = frame and frame.GetScript and frame:GetScript("OnEvent")
        if handler and self:HasGuildChat(frame) then
            local ok = pcall(handler, frame, "CHAT_MSG_GUILD", message, sender, "", "", "", "", 0, 0, "", 0, 0, guid)
            shown = shown or ok
        end
    end

    return shown
end


function Bridge:OnChannelChat(text, sender, baseName, guid)
    if not GuildHelper:CanAccessValues(text, sender, baseName, guid) or type(text) ~= "string" or type(sender) ~= "string" then return end
    if not self:IsChannel(baseName, self.joined) then return end
    self:ShowRelay(text, sender, type(guid) == "string" and guid ~= "" and guid or nil)
end

function Bridge:FilterChannel(_, _, _, _, _, _, _, _, _, _, baseName)
    return GuildHelper:CanAccessValues(baseName) and self:IsChannel(baseName, self.joined)
end

function Bridge:OnNotice(text, baseName, channelName)
    local pending = self.pending
    if pending == nil or not GuildHelper:CanAccessValues(text, baseName, channelName) then return end
    if not self:IsChannel(baseName, pending.name) and not (type(channelName) == "string" and strlower(channelName):find(strlower(pending.name), 1, true)) then return end
    if text == "WRONG_PASSWORD" then
        self:Finish(false, "wrongpassword")
    elseif text == "BANNED" or text == "INVALID_NAME" then
        self:Finish(false, "failed")
    end
end

function Bridge:SendAddon(message, key)
    if GuildHelper.Sync and GuildHelper.Sync:IsDisabled() then return false end
    local id = self:GetChannelID()
    if id <= 0 then return false end
    GuildHelper.Sync:Send(message, key and ("BRIDGE-" .. key) or nil, self.PREFIX, nil, id)

    return true
end

function Bridge:SendHello(includeMember)
    local guild = self:GetGuildName()
    if guild == nil then return end
    self:SendAddon("H~" .. guild, "H")
    local now = GetTime()
    if includeMember or not self.lastMemberFullAt or now - self.lastMemberFullAt >= self.MEMBER_REFRESH then
        self:SendMember(true)
    end
end

function Bridge:RegisterHandler(kind, callback)
    self.handlers[kind] = callback
end

function Bridge:OnAddon(message, sender)
    if not GuildHelper:CanAccessValues(message, sender) or type(message) ~= "string" or type(sender) ~= "string" then return end
    local kind, guild, payload = message:match("^(%a+)~([^~]*)~?(.*)$")
    if kind == nil or guild == nil or guild == self:GetGuildName() then return end
    self:SeeGuild(guild)
    if kind == "Q" then
        local now = GetTime()
        if self.qAnswerPending then return end
        if (self.lastQAnswer[guild] and now - self.lastQAnswer[guild] < self.Q_COOLDOWN) or (now - (self.lastQAnswerAt or 0) < self.Q_GLOBAL_COOLDOWN) then return end
        self.qAnswerPending = true
        local sync = GuildHelper.Sync
        local delay = (sync and sync.ScaleJitter) and sync:ScaleJitter(3, 10, 0.35, 35) or random(3, 12)
        C_Timer.After(delay, function()
            Bridge.qAnswerPending = nil
            if Bridge:GetChannelID() <= 0 or (GuildHelper.Sync and GuildHelper.Sync:IsDisabled()) then return end
            local answeredAt = GetTime()
            Bridge.lastQAnswer[guild] = answeredAt
            Bridge.lastQAnswerAt = answeredAt
            Bridge:SendHello(true)
        end)
    elseif self.handlers[kind] then
        self.handlers[kind](payload, guild, sender)
    end
end

function Bridge:GetGuildList()
    local list = {}
    local now = GetTime()
    for guild, seen in pairs(self.guilds) do
        if now - seen <= self.HELLO * 2 + 60 then tinsert(list, guild) end
    end

    sort(list)

    return list
end

function Bridge:GetRemoteStore()
    local key = GuildHelper.Sync:GetGuildKey()
    if key == nil then return nil end
    GHTAB = GHTAB or {}
    GHTAB.BRIDGEDATA = GHTAB.BRIDGEDATA or {}
    GHTAB.BRIDGEDATA[key] = GHTAB.BRIDGEDATA[key] or {guilds = {}}
    local store = GHTAB.BRIDGEDATA[key]
    store.guilds = store.guilds or {}

    return store
end

function Bridge:ResetRemote(channel)
    local store = self:GetRemoteStore()
    if store == nil then return end
    if channel and store.channel and self:IsChannel(store.channel, channel) then return end
    store.channel = channel
    wipe(store.guilds)
    GuildHelper.Sync:Notify()
end

function Bridge:GetRemoteEntry(guild, sender)
    local store = self:GetRemoteStore()
    if store == nil or guild == "" or sender == "" then return nil end
    store.guilds[guild] = store.guilds[guild] or {}
    local key = GuildHelper.Sync:GetKey(sender)
    local entry = store.guilds[guild][key] or {}
    store.guilds[guild][key] = entry
    entry.name = sender
    entry.seen = time()

    return entry
end

function Bridge:IsRemoteOnline(entry)
    return entry.seen ~= nil and time() - entry.seen <= self.HELLO * 2 + 60
end

function Bridge:GetRemoteMembers()
    local list = {}
    local store = IsInGuild() and self:GetRemoteStore()
    if not store then return list end
    local now = time()
    local Members = GuildHelper.Members
    for guild, entries in pairs(store.guilds) do
        for key, entry in pairs(entries) do
            if entry.seen == nil or now - entry.seen > self.KEEP then
                entries[key] = nil
            elseif entry.name then
                local short = Members:ShortName(entry.name)
                local online = self:IsRemoteOnline(entry)
                local className = entry.classFile and ((LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[entry.classFile]) or entry.classFile) or ""
                local member = {
                    name = entry.name,
                    short = format("%s <%s>", short, guild),
                    key = strlower(guild) .. ">" .. key,
                    remote = true,
                    guild = guild,
                    data = entry,
                    rank = "",
                    rankIndex = 99,
                    isGuildLeader = false,
                    level = entry.level or 0,
                    className = className,
                    classFile = entry.classFile,
                    zone = "",
                    note = "",
                    officerNote = "",
                    online = online,
                    lastOnline = online and -1 or floor((now - entry.seen) / 3600),
                    declaredMain = entry.main ~= nil and entry.main ~= "" and GuildHelper.Sync:GetKey(entry.main) == key,
                }

                member.search = strlower(table.concat({short, guild, className}, "\n"))
                tinsert(list, member)
            end
        end

        if next(entries) == nil then store.guilds[guild] = nil end
    end

    return list
end

function Bridge:FitParts(parts)
    local message = table.concat(parts, "~")
    while #message > 255 and #parts > 3 do
        tremove(parts)
        message = table.concat(parts, "~")
    end

    return #message <= 255 and message or nil
end

function Bridge:SendMember(force)
    local guild = self:GetGuildName()
    if guild == nil or self:GetChannelID() <= 0 then return end
    if self.sentMemberGuild ~= guild or self.sentMemberChannel ~= self.joined then
        wipe(self.sentMember)
        self.sentMemberGuild = guild
        self.sentMemberChannel = self.joined
        self.lastMemberFullAt = nil
    end
    local sync = GuildHelper.Sync
    local _, classFile = UnitClass("player")
    local _, race = UnitRace("player")
    local sex = UnitSex("player")
    if not GuildHelper:CanAccessValues(classFile, race, sex) then return end
    race = type(race) == "string" and race:match("^[A-Za-z]+$") and race:lower() or ""
    local sentAny = false
    local mc = format("MC~%s~%s;%d;%s;%s", guild, classFile or "", UnitLevel("player") or 0, race, tostring(sex or ""))
    if (force or self.sentMember.MC ~= mc) and self:SendAddon(mc, "MC") then
        self.sentMember.MC = mc
        sentAny = true
    end
    local info = {strsplit("~", sync:BuildInfo())}
    info[1] = guild
    tinsert(info, 1, "MI")
    local message = self:FitParts(info)
    if message and (force or self.sentMember.MI ~= message) and self:SendAddon(message, "MI") then
        self.sentMember.MI = message
        sentAny = true
    end
    local specs = {strsplit("~", sync:BuildSpecs())}
    specs[1] = guild
    tinsert(specs, 1, "MS")
    tinsert(specs, GuildHelper.Specs:GetTwitch() or "")
    message = table.concat(specs, "~")
    if #message <= 255 and (force or self.sentMember.MS ~= message) and self:SendAddon(message, "MS") then
        self.sentMember.MS = message
        sentAny = true
    end
    if force and sentAny then self.lastMemberFullAt = GetTime() end
end

function Bridge:OnMemberClass(payload, guild, sender)
    local classFile, level, race, sex = strsplit(";", payload)
    local entry = self:GetRemoteEntry(guild, sender)
    if entry == nil then return end
    entry.classFile = classFile and classFile:match("^%u+$") or entry.classFile
    entry.level = tonumber(level) or entry.level
    if race and race:match("^[a-z]+$") then entry.portraitRace = race end
    if sex == "2" or sex == "3" then entry.portraitGender = sex == "2" and "male" or "female" end
    GuildHelper.Sync:Notify()
end

function Bridge:OnMemberInfo(payload, guild, sender)
    local entry = self:GetRemoteEntry(guild, sender)
    if entry == nil then return end
    local parts = {strsplit("~", payload)}
    local professions = {}
    for index = 2, #parts do
        local name, rank, maxRank, skillLineID = strsplit(";", parts[index])
        if name and name ~= "" then tinsert(professions, {name, tonumber(rank) or 0, tonumber(maxRank) or 0, tonumber(skillLineID)}) end
    end

    local ilvl = tonumber(parts[1])
    entry.ilvl = ilvl and ilvl > 0 and ilvl or nil
    entry.professions = professions
    GuildHelper.Sync:Notify()
end

function Bridge:OnMemberSpecs(payload, guild, sender)
    local entry = self:GetRemoteEntry(guild, sender)
    if entry == nil then return end
    local parts = {strsplit("~", payload)}
    local slots = #GuildHelper.Specs.SLOTS
    local specs = {}
    for slot = 1, slots do
        local role, spec, icon = strsplit(";", parts[slot + 1] or "")
        specs[slot] = {role = role or "", spec = spec or "", icon = tonumber(icon) or (icon ~= nil and icon ~= "" and icon or nil)}
    end

    entry.main = parts[1] or ""
    entry.specs = specs
    entry.twitch = parts[slots + 2] or entry.twitch
    GuildHelper.Sync:Notify()
end

function Bridge:CreateBox(parent, width, password, maxLetters)
    local box = CreateFrame("EditBox", nil, parent, Theme:IsNative() and "InputBoxTemplate" or nil)
    box:SetSize(width, 26)
    if Theme:IsNative() then
        Theme:FlatNative(box)
    else
        box:SetTextInsets(10, 10, 0, 0)
        box.fill, box.border = Theme:Panel(box, "control", "border", 7)
        Theme:Track(box, "text", "text", 12.5)
    end

    box:SetAutoFocus(false)
    box:SetMaxLetters(maxLetters or 24)
    if password then box:SetPassword(true) end
    box:SetScript("OnEnterPressed", function(sel) sel:ClearFocus() end)
    box:SetScript("OnEscapePressed", function(sel) sel:ClearFocus() end)
    box:SetScript("OnEditFocusGained", function(sel) if sel.border then Theme:SetKey(sel.border, "accent") end end)
    box:SetScript("OnEditFocusLost", function(sel) if sel.border then Theme:SetKey(sel.border, "border") end end)

    return box
end

function Bridge:CreateLabeledBox(parent, y, label, password, width, maxLetters)
    local box = self:CreateBox(parent, width or 220, password, maxLetters)
    box:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -18, y)
    local title = Theme:Text(parent, 13, "text")
    title:SetPoint("LEFT", parent, "TOPLEFT", 18, y - 13)
    title:SetPoint("RIGHT", box, "LEFT", -10, 0)
    Theme:SetTrans(title, label)

    return box
end

function Bridge:CreateButton(parent, label, width, action, primary)
    local button = GuildHelper.Members:CreateButton(parent, label, primary)
    button:SetWidth(width)
    button:SetScript("OnClick", action)

    return button
end

function Bridge:CreatePanel(parent, height, title)
    local panel = CreateFrame("Frame", nil, parent)
    panel:SetSize(520, height)
    Theme:Panel(panel, "panel", "border", 9)
    local header = Theme:Text(panel, 11, "muted")
    header:SetPoint("TOPLEFT", panel, "TOPLEFT", 18, -16)
    Theme:SetTrans(header, title, true)

    return panel
end

function Bridge:CreateInfoLine(panel, y)
    local text = Theme:Text(panel, 12, "text")
    text:SetPoint("TOPLEFT", panel, "TOPLEFT", 18, y)
    text:SetPoint("RIGHT", panel, "RIGHT", -18, 0)
    text:SetJustifyH("LEFT")
    text:SetWordWrap(true)

    return text
end

function Bridge:Build(content, entry)
    Window:CreatePageTitle(content, entry.label)
    local scroll = CreateFrame("ScrollFrame", nil, content)
    scroll:SetPoint("TOPLEFT", content, "TOPLEFT", Window.PADDING, -80)
    scroll:SetPoint("BOTTOMRIGHT", content, "BOTTOMRIGHT", -Window.PADDING, Window.PADDING)
    local scrollBody = CreateFrame("Frame", nil, scroll)
    scrollBody:SetSize(560, 820)
    scroll:SetScrollChild(scrollBody)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(sel, delta)
        sel:SetVerticalScroll(min(max(sel:GetVerticalScroll() - delta * 40, 0), sel:GetVerticalScrollRange()))
    end)
    scroll:SetScript("OnSizeChanged", function(_, width) scrollBody:SetWidth(max(540, width)) end)
    scroll:SetScript("OnScrollRangeChanged", function(sel)
        sel:SetVerticalScroll(min(sel:GetVerticalScroll(), sel:GetVerticalScrollRange()))
    end)
    if GuildHelper.Feedback and GuildHelper.Feedback.AddThumb then GuildHelper.Feedback:AddThumb(scroll, 2) end
    local locked = Theme:Text(scrollBody, 14, "muted")
    locked:SetJustifyH("LEFT")
    locked:SetWordWrap(true)
    Theme:SetTrans(locked, "LID_BRIDGENOPERMISSION")
    local access = self:CreatePanel(scrollBody, 132, "LID_MANAGEMENTACCESS")
    local accessLeader = self:CreateInfoLine(access, -38)
    local accessOfficer = self:CreateInfoLine(access, -60)
    local rankLabel = Theme:Text(access, 12, "muted")
    rankLabel:SetPoint("TOPLEFT", access, "TOPLEFT", 18, -98)
    Theme:SetTrans(rankLabel, "LID_MANAGEMENTOFFICERRANK")
    local rankSelect = GuildHelper.Members:CreateSelect(access, "")
    rankSelect:SetPoint("LEFT", rankLabel, "RIGHT", 10, 0)
    rankSelect:SetScript("OnClick", function(button) Bridge:OpenRankMenu(button) end)
    local officer = self:CreatePanel(scrollBody, 260, "LID_MANAGEMENTOFFICERSETTINGS")
    officer:SetPoint("TOPLEFT", access, "BOTTOMLEFT", 0, -12)
    local raidLock = GuildHelper.Settings:CreateCheck(officer)
    raidLock:SetPoint("TOPLEFT", officer, "TOPLEFT", 18, -40)
    raidLock:SetScript("OnClick", function() Bridge:SaveSettings(Bridge:GetOfficerRank(), not Bridge:IsRaidLocked(), Bridge:IsPollLocked(), Bridge:IsSoftReserveEnabled()) end)
    local raidLabel = Theme:Text(officer, 13, "text")
    raidLabel:SetPoint("LEFT", raidLock, "RIGHT", 10, 0)
    raidLabel:SetPoint("RIGHT", officer, "RIGHT", -18, 0)
    raidLabel:SetJustifyH("LEFT")
    raidLabel:SetWordWrap(true)
    Theme:SetTrans(raidLabel, "LID_MANAGEMENTRAIDLOCK")
    local pollLock = GuildHelper.Settings:CreateCheck(officer)
    pollLock:SetPoint("TOPLEFT", officer, "TOPLEFT", 18, -70)
    pollLock:SetScript("OnClick", function() Bridge:SaveSettings(Bridge:GetOfficerRank(), Bridge:IsRaidLocked(), not Bridge:IsPollLocked(), Bridge:IsSoftReserveEnabled()) end)
    local pollLabel = Theme:Text(officer, 13, "text")
    pollLabel:SetPoint("LEFT", pollLock, "RIGHT", 10, 0)
    pollLabel:SetPoint("RIGHT", officer, "RIGHT", -18, 0)
    pollLabel:SetJustifyH("LEFT")
    pollLabel:SetWordWrap(true)
    Theme:SetTrans(pollLabel, "LID_MANAGEMENTPOLLLOCK")
    local srEnabled = GuildHelper.Settings:CreateCheck(officer)
    srEnabled:SetPoint("TOPLEFT", officer, "TOPLEFT", 18, -100)
    srEnabled:SetScript("OnClick", function() Bridge:SaveSettings(Bridge:GetOfficerRank(), Bridge:IsRaidLocked(), Bridge:IsPollLocked(), not Bridge:IsSoftReserveEnabled()) end)
    local srLabel = Theme:Text(officer, 13, "text")
    srLabel:SetPoint("LEFT", srEnabled, "RIGHT", 10, 0)
    srLabel:SetPoint("RIGHT", officer, "RIGHT", -18, 0)
    srLabel:SetJustifyH("LEFT")
    srLabel:SetWordWrap(true)
    Theme:SetTrans(srLabel, "LID_MANAGEMENTSRENABLED")
    local linksLine = Theme:Line(officer, "divider")
    linksLine:SetHeight(1)
    linksLine:SetPoint("TOPLEFT", officer, "TOPLEFT", 18, -134)
    linksLine:SetPoint("TOPRIGHT", officer, "TOPRIGHT", -18, -134)
    local discordBox = self:CreateLabeledBox(officer, -146, "LID_GUILDDISCORD", false, 300, 110)
    local websiteBox = self:CreateLabeledBox(officer, -180, "LID_GUILDWEBSITE", false, 300, 110)
    discordBox:SetScript("OnTabPressed", function() websiteBox:SetFocus() end)
    websiteBox:SetScript("OnTabPressed", function() discordBox:SetFocus() end)
    local function saveLinks()
        discordBox:ClearFocus()
        websiteBox:ClearFocus()
        Bridge:SaveLinks(discordBox:GetText(), websiteBox:GetText())
    end
    discordBox:SetScript("OnEnterPressed", saveLinks)
    websiteBox:SetScript("OnEnterPressed", saveLinks)
    local saveLinksBtn = self:CreateButton(officer, "LID_FBSAVE", 110, saveLinks, true)
    saveLinksBtn:SetPoint("TOPRIGHT", officer, "TOPRIGHT", -18, -216)
    local commLine = Theme:Line(officer, "divider")
    commLine:SetHeight(1)
    commLine:SetPoint("TOPLEFT", officer, "TOPLEFT", 18, -256)
    commLine:SetPoint("TOPRIGHT", officer, "TOPRIGHT", -18, -256)
    local commLabel = Theme:Text(officer, 13, "text")
    commLabel:SetPoint("TOPLEFT", officer, "TOPLEFT", 18, -272)
    Theme:SetTrans(commLabel, "LID_GROUPCHATCOMMUNITY")
    local commSelect = GuildHelper.Members:CreateSelect(officer, "")
    commSelect:SetPoint("TOPRIGHT", officer, "TOPRIGHT", -18, -266)
    local commText = GuildHelper.Members:PillLabel(commSelect)
    if commText then
        commText:ClearAllPoints()
        commText:SetPoint("LEFT", commSelect, "LEFT", 10, 0)
        if commSelect.Arrow then
            commText:SetPoint("RIGHT", commSelect.Arrow, "LEFT", -4, 0)
        else
            commText:SetPoint("RIGHT", commSelect, "RIGHT", -10, 0)
        end
        commText:SetJustifyH("LEFT")
        commText:SetWordWrap(false)
    end
    if commSelect.SetMotionScriptsWhileDisabled then commSelect:SetMotionScriptsWhileDisabled(true) end
    commSelect:SetScript("OnClick", function(button)
        if not GuildHelper.Groups or not GuildHelper.Groups.GetCommunityOptions then return end
        local options = GuildHelper.Groups:GetCommunityOptions()
        GuildHelper.Members:OpenMenu(button, options, Bridge:GetCommunityChannel(), function(value)
            Bridge:SaveCommunity(value)
        end)
    end)
    commSelect:HookScript("OnEnter", function(sel)
        GameTooltip:SetOwner(sel, "ANCHOR_TOP")
        GameTooltip:SetText(GuildHelper:Trans(sel.hasCommunities and "LID_GROUPCHATCOMMUNITYTIP" or "LID_GROUPCHATCOMMUNITYEMPTY"), 1, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    commSelect:HookScript("OnLeave", function() GameTooltip:Hide() end)
    local body = CreateFrame("Frame", nil, scrollBody)
    body:SetPoint("TOPLEFT", officer, "BOTTOMLEFT", 0, -12)
    body:SetPoint("BOTTOMRIGHT", scrollBody, "BOTTOMRIGHT", 0, 0)
    local panel = CreateFrame("Frame", nil, body)
    panel:SetPoint("TOPLEFT", body, "TOPLEFT", 0, 0)
    panel:SetSize(520, 300)
    Theme:Panel(panel, "panel", "border", 9)
    local header = Theme:Text(panel, 11, "muted")
    header:SetPoint("TOPLEFT", panel, "TOPLEFT", 18, -16)
    Theme:SetTrans(header, "LID_BRIDGE", true)
    local desc = Theme:Text(panel, 12, "muted")
    desc:SetPoint("TOPLEFT", panel, "TOPLEFT", 18, -36)
    desc:SetPoint("RIGHT", panel, "RIGHT", -18, 0)
    desc:SetJustifyH("LEFT")
    desc:SetWordWrap(true)
    Theme:SetTrans(desc, "LID_BRIDGEDESC")
    local ui = {}
    ui.name = self:CreateLabeledBox(panel, -88, "LID_BRIDGENAME")
    ui.password = self:CreateLabeledBox(panel, -124, "LID_BRIDGEPASSWORD", true)
    ui.name:SetScript("OnTabPressed", function() ui.password:SetFocus() end)
    ui.password:SetScript("OnTabPressed", function() ui.name:SetFocus() end)
    ui.password:SetScript("OnEnterPressed", function() Bridge:Submit() end)
    ui.create = self:CreateButton(panel, "LID_BRIDGECREATE", 120, function() Bridge:Submit() end, true)
    ui.create:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -18, -164)
    ui.leave = self:CreateButton(panel, "LID_BRIDGELEAVE", 100, function() Bridge:Clear() end)
    ui.leave:SetPoint("RIGHT", ui.create, "LEFT", -8, 0)
    ui.status = Theme:Text(panel, 13, "text")
    ui.status:SetPoint("TOPLEFT", panel, "TOPLEFT", 18, -212)
    ui.status:SetPoint("RIGHT", panel, "RIGHT", -18, 0)
    ui.status:SetJustifyH("LEFT")
    ui.status:SetWordWrap(true)
    ui.guilds = Theme:Text(panel, 12, "muted")
    ui.guilds:SetPoint("TOPLEFT", ui.status, "BOTTOMLEFT", 0, -8)
    ui.guilds:SetPoint("RIGHT", panel, "RIGHT", -18, 0)
    ui.guilds:SetJustifyH("LEFT")
    ui.guilds:SetWordWrap(true)
    local recruitment = CreateFrame("Frame", nil, body)
    recruitment:SetPoint("TOPLEFT", panel, "BOTTOMLEFT", 0, -12)
    recruitment:SetSize(520, 48)
    Theme:Panel(recruitment, "panel", "border", 9)
    ui.liveRepeat = GuildHelper.Settings:CreateCheck(recruitment)
    ui.liveRepeat:SetPoint("LEFT", recruitment, "LEFT", 18, 0)
    ui.liveRepeat:SetScript("OnClick", function() Bridge:ToggleLiveRepeat() end)
    local repeatLabel = Theme:Text(recruitment, 13, "text")
    repeatLabel:SetPoint("LEFT", ui.liveRepeat, "RIGHT", 10, 0)
    repeatLabel:SetPoint("RIGHT", recruitment, "RIGHT", -18, 0)
    repeatLabel:SetJustifyH("LEFT")
    repeatLabel:SetWordWrap(true)
    Theme:SetTrans(repeatLabel, "LID_GROUPCHATREPEATENABLED")
    ui.body = body
    ui.scrollBody = scrollBody
    ui.locked = locked
    ui.access = access
    ui.accessLeader = accessLeader
    ui.accessOfficer = accessOfficer
    ui.rankLabel = rankLabel
    ui.rankSelect = rankSelect
    ui.officer = officer
    ui.raidLock = raidLock
    ui.pollLock = pollLock
    ui.srEnabled = srEnabled
    ui.discordBox = discordBox
    ui.websiteBox = websiteBox
    ui.saveLinksBtn = saveLinksBtn
    ui.commLine = commLine
    ui.commLabel = commLabel
    ui.commSelect = commSelect
    ui.content = content
    self.ui = ui
    Window:BuildPlaceholder(body, entry, recruitment)
    if not self.hooked then
        self.hooked = true
        Theme:OnRefresh(function() Bridge:Update() end)
    end

    content.OnPageShow = function() Bridge:Update() end
    self:Update()
end

function Bridge:OpenRankMenu(button)
    local options = {}
    for rank = 1, max(1, self:GetRankCount() - 1) do
        tinsert(options, {value = rank, label = self:GetRankName(rank)})
    end

    GuildHelper.Members:OpenMenu(button, options, self:GetOfficerRank(), function(value) Bridge:SaveSettings(value, Bridge:IsRaidLocked(), Bridge:IsPollLocked(), Bridge:IsSoftReserveEnabled()) end)
end

function Bridge:SetButtonEnabled(button, enabled)
    button:SetEnabled(enabled)
    button:SetAlpha(enabled and 1 or 0.45)
end

function Bridge:Update()
    local ui = self.ui
    if ui == nil then return end
    local store = self:GetStore()
    local canEdit = self:CanEdit()
    local officer = GuildHelper:IsGuildOfficer()
    local top = 0
    ui.access:ClearAllPoints()
    ui.access:SetPoint("TOPLEFT", ui.scrollBody, "TOPLEFT", 0, top)
    ui.locked:ClearAllPoints()
    ui.locked:SetPoint("TOPLEFT", ui.scrollBody, "TOPLEFT", 0, top)
    ui.locked:SetPoint("RIGHT", ui.scrollBody, "RIGHT", 0, 0)
    ui.locked:SetShown(not officer)
    ui.access:SetShown(officer)
    ui.officer:SetShown(officer)
    if officer then
        ui.accessLeader:SetText(format(GuildHelper:Trans("LID_MANAGEMENTACCESSLEADER"), self:GetRankName(0)))
        ui.accessOfficer:SetText(format(GuildHelper:Trans("LID_MANAGEMENTACCESSOFFICER"), self:GetOfficerRankNames()))
        ui.rankLabel:SetShown(canEdit)
        ui.rankSelect:SetShown(canEdit)
        if canEdit then GuildHelper.Members:SetPillText(ui.rankSelect, self:GetRankName(self:GetOfficerRank())) end
        ui.raidLock:SetChecked(self:IsRaidLocked())
        if ui.pollLock then ui.pollLock:SetChecked(self:IsPollLocked()) end
        if ui.srEnabled then ui.srEnabled:SetChecked(self:IsSoftReserveEnabled()) end
        if ui.discordBox and not ui.discordBox:HasFocus() then ui.discordBox:SetText(self:GetDiscordLink() or "") end
        if ui.websiteBox and not ui.websiteBox:HasFocus() then ui.websiteBox:SetText(self:GetWebsiteLink() or "") end
        local Groups = GuildHelper.Groups
        local showComm = Groups ~= nil and Groups.HasCommunityAPI ~= nil and Groups:HasCommunityAPI()
        ui.officer:SetHeight(showComm and 308 or 260)
        if ui.commLine then ui.commLine:SetShown(showComm) end
        if ui.commLabel then ui.commLabel:SetShown(showComm) end
        if ui.commSelect then
            ui.commSelect:SetShown(showComm)
            if showComm then
                local channels, map = Groups:GetCommunityChannels()
                local selected = self:GetCommunityChannel()
                local current = map[selected]
                ui.commSelect.hasCommunities = #channels > 0
                ui.commSelect:SetEnabled(#channels > 0 or selected ~= "")
                ui.commSelect:SetAlpha((#channels > 0 or selected ~= "") and 1 or 0.55)
                local label = (current and current.label) or (selected ~= "" and ("#" .. selected)) or GuildHelper:Trans("LID_NONE")
                GuildHelper.Members:SetPillText(ui.commSelect, label)
                if ui.commSelect:GetWidth() > 300 then ui.commSelect:SetWidth(300) end
            end
        end
    else
        if ui.discordBox then ui.discordBox:ClearFocus() end
        if ui.websiteBox then ui.websiteBox:ClearFocus() end
    end
    ui.body:SetShown(canEdit)
    local commExtra = (ui.officer and ui.officer:GetHeight() > 260) and 48 or 0
    ui.scrollBody:SetHeight(canEdit and (850 + commExtra) or (officer and (400 + commExtra) or 120))
    if not canEdit then
        ui.name:ClearFocus()
        ui.password:ClearFocus()

        return
    end

    ui.liveRepeat:SetChecked(store and store.liveRepeatEnabled == true or false)
    if not ui.name:HasFocus() then ui.name:SetText(store and store.name or "") end
    if not ui.password:HasFocus() then ui.password:SetText(store and store.password or "") end
    ui.name:SetEnabled(canEdit)
    ui.password:SetEnabled(canEdit)
    ui.create.text:SetText(GuildHelper:Trans(self.joined and "LID_BRIDGEUPDATE" or "LID_BRIDGECREATE"))
    self:SetButtonEnabled(ui.create, canEdit and self.pending == nil)
    self:SetButtonEnabled(ui.leave, canEdit and self.pending == nil and store ~= nil and store.name ~= nil)
    local channel = (self.pending and self.pending.name) or self.joined or (store and store.name) or ""
    ui.status:SetText(format(GuildHelper:Trans("LID_BRIDGESTATUS" .. strupper(self.status)), channel))
    local guilds = self:GetGuildList()
    ui.guilds:SetText(format(GuildHelper:Trans("LID_BRIDGEGUILDS"), #guilds > 0 and table.concat(guilds, ", ") or GuildHelper:Trans("LID_NONE")))
end

function Bridge:UpdateVisible()
    if self.ui and self.ui.content:IsVisible() then self:Update() end
end

function Bridge:HookChat()
    if C_ChatInfo and C_ChatInfo.SendChatMessage then hooksecurefunc(C_ChatInfo, "SendChatMessage", function(message, chatType) Bridge:OnSendChat(message, chatType) end) end
    if SendChatMessage then hooksecurefunc("SendChatMessage", function(message, chatType) Bridge:OnSendChat(message, chatType) end) end
    local register = (ChatFrameUtil and ChatFrameUtil.AddMessageEventFilter) or ChatFrame_AddMessageEventFilter
    if register then register("CHAT_MSG_CHANNEL", function(...) return Bridge:FilterChannel(...) end) end
end

function Bridge:Init()
    self.repeatGuild = GuildHelper.Sync:GetGuildKey()
    if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
        C_ChatInfo.RegisterAddonMessagePrefix(self.PREFIX)
    elseif RegisterAddonMessagePrefix then
        RegisterAddonMessagePrefix(self.PREFIX)
    end

    self:HookChat()
    self:RegisterHandler("MC", function(payload, guild, sender) Bridge:OnMemberClass(payload, guild, sender) end)
    self:RegisterHandler("MI", function(payload, guild, sender) Bridge:OnMemberInfo(payload, guild, sender) end)
    self:RegisterHandler("MS", function(payload, guild, sender) Bridge:OnMemberSpecs(payload, guild, sender) end)
    self:RegisterHandler("H", function(_, guild, sender) Bridge:GetRemoteEntry(guild, sender) end)
    C_Timer.After(10, function() Bridge:ApplyConfig() end)
    C_Timer.NewTicker(self.HELLO, function() Bridge:SendHello(false) end)
end

Bridge.events = CreateFrame("Frame")
Bridge.events:RegisterEvent("PLAYER_LOGIN")
Bridge.events:RegisterEvent("PLAYER_GUILD_UPDATE")
Bridge.events:RegisterEvent("GUILD_ROSTER_UPDATE")
Bridge.events:RegisterEvent("CHAT_MSG_CHANNEL")
Bridge.events:RegisterEvent("CHAT_MSG_CHANNEL_NOTICE_USER")
Bridge.events:RegisterEvent("CHAT_MSG_ADDON")
Bridge.events:RegisterEvent("PLAYER_REGEN_ENABLED")
if C_EventUtils and C_EventUtils.IsEventValid and C_EventUtils.IsEventValid("ADDON_RESTRICTION_STATE_CHANGED") then
    pcall(Bridge.events.RegisterEvent, Bridge.events, "ADDON_RESTRICTION_STATE_CHANGED")
end
Bridge.events:SetScript("OnEvent", function(_, event, ...)
    if event == "PLAYER_LOGIN" then
        Bridge:Init()
    elseif event == "PLAYER_REGEN_ENABLED" or event == "ADDON_RESTRICTION_STATE_CHANGED" then
        Bridge:FlushDeferred()
    elseif event == "PLAYER_GUILD_UPDATE" then
        local unit = ...
        if unit and unit ~= "player" then return end
        local sync = GuildHelper.Sync
        local guild = sync:GetGuildKey()
        if guild ~= Bridge.repeatGuild then
            Bridge.repeatGuild = guild
            if guild then
                local joinedAt = GetTime()
                C_Timer.After(random(25, 45), function()
                    if sync:GetGuildKey() ~= guild then return end
                    local needed = {}
                    if (Bridge.liveRepeatHeardAt or 0) < joinedAt then tinsert(needed, {message = "GR~Q", key = "GR~Q"}) end
                    if (Bridge.settingsHeardAt or 0) < joinedAt then tinsert(needed, {message = "GS~Q", key = "GS~Q"}) end
                    if (Bridge.linksHeardAt or 0) < joinedAt then tinsert(needed, {message = "GSL~Q", key = "GSL~Q"}) end
                    if (Bridge.communityHeardAt or 0) < joinedAt then tinsert(needed, {message = "GSC~Q", key = "GSC~Q"}) end
                    if #needed > 0 then sync:SendBatch(needed, guild) end
                end)
            end
        end
        if not IsInGuild() and Bridge.joined then
            Bridge:LeaveChannel(Bridge.joined)
            Bridge.joined = nil
            wipe(Bridge.sentMember)
            wipe(Bridge.lastQAnswer)
            Bridge.sentMemberChannel = nil
            Bridge.sentMemberGuild = nil
            Bridge.lastMemberFullAt = nil
            Bridge:SetStatus("none")
        end
        Bridge:UpdateVisible()
    elseif event == "GUILD_ROSTER_UPDATE" then
        Bridge:UpdateVisible()
    elseif event == "CHAT_MSG_CHANNEL" then
        local text, sender, _, _, _, _, _, _, baseName, _, _, guid = ...
        Bridge:OnChannelChat(text, sender, baseName, guid)
    elseif event == "CHAT_MSG_CHANNEL_NOTICE_USER" then
        local text, _, _, channelName, _, _, _, _, baseName = ...
        Bridge:OnNotice(text, baseName, channelName)
    elseif event == "CHAT_MSG_ADDON" then
        local prefix, message, channel, sender = ...
        if prefix == Bridge.PREFIX and channel == "CHANNEL" then Bridge:OnAddon(message, sender) end
    end
end)

Window:SetPageBuilder("management", function(content, entry) Bridge:Build(content, entry) end)
