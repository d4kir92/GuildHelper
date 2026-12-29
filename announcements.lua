local _, GuildHelper = ...
local Groups = GuildHelper.Groups
Groups.announcements = {}
Groups.LIVECHATCOOLDOWN = 15
Groups.DEFAULTCHATREPEATMINUTES = 2

function Groups:GetChatCooldown()
    local elapsed
    if self.lastChatSend then
        elapsed = GetTime() - self.lastChatSend
    else
        local last = GuildHelper:GetConfig("GROUPCHATLAST", 0)
        elapsed = max(0, time() - last - 1)
    end
    return max(0, self.LIVECHATCOOLDOWN - elapsed)
end

function Groups:GetLiveChatState(entry, text)
    return table.concat({text, entry.activity, entry.note or "", entry.chatLanguage or "", entry.soloRole or "", self:EncodeOptionalRoles(entry.opt), entry.rosterSignature or ""}, "\n")
end

function Groups:GetLiveAnnouncementDelay(entry, state, clock, now)
    if state ~= entry.lastChatState then return 0 end
    if not GuildHelper.Bridge:IsLiveRepeatEnabled() then return math.huge end
    local elapsed = entry.lastChatSend and (clock - entry.lastChatSend) or (now - (entry.lastChatAt or 0))
    return max(0, (entry.chatRepeatMinutes or self.DEFAULTCHATREPEATMINUTES) * 60 - elapsed)
end

function Groups:AnnouncementText(entry)
    local lang = entry.chatLanguage or GuildHelper:GetLanguage()
    local needs = {}
    if self:IsOutdoor(self:GetListingMode(entry)) then
        needs[1] = GuildHelper:Trans("LID_GROUPNEEDS", lang) .. " " .. self:Total(entry)
    else
        local optional = {}
        for _, role in ipairs(GuildHelper.Specs.ROLES) do
            local count = entry[role.value] or 0
            if count > 0 then
                tinsert(needs, count .. " [" .. GuildHelper:Trans(role.label, lang) .. "]")
            elseif self:IsRoleOptional(entry, role.value) then
                tinsert(optional, "[" .. GuildHelper:Trans(role.label, lang) .. "]")
            end
        end
        if #optional > 0 then
            tinsert(needs, format(GuildHelper:Trans("LID_GROUPCHATOPT", lang), table.concat(optional, " ")))
        end
    end

    local function compose(activity)
        if entry.kind == "P" then
            return "[GuildHelper] " .. format(GuildHelper:Trans("LID_GROUPCHATPLANNED", lang), date("%Y-%m-%d %H:%M", entry.when), table.concat(needs, " "), activity)
        end
        return "[GuildHelper] " .. format(GuildHelper:Trans("LID_GROUPCHATLIVE", lang), table.concat(needs, " "), activity)
    end
    local note = self:CleanText(entry.note, 110)
    local tail = note ~= "" and ": " .. note or ""
    local text = compose(self:ChatActivityText(entry, max(0, 255 - #compose("") - #tail), lang))
    note = self:CleanText(note, max(0, 255 - #text - 2))
    if note ~= "" then text = text .. ": " .. note end

    return text
end

function Groups:ChatActivityLabels(entry)
    local labels = {}
    for _, key in ipairs(self:GetActivityKeys(entry)) do
        local activity = self:GetActivity(key)
        if not activity then return {self:GetActivityName(entry)} end
        tinsert(labels, self:CleanText(activity.label, 255))
    end
    if #labels < 2 then return labels end

    local prefix = labels[1]
    for index = 2, #labels do
        local label, size = labels[index], 0
        while size < #prefix and size < #label and prefix:byte(size + 1) == label:byte(size + 1) do
            size = size + 1
        end
        prefix = prefix:sub(1, size)
    end

    local cut = 0
    local start = prefix:find(" - ", 1, true)
    while start do
        cut = start + 2
        start = prefix:find(" - ", start + 1, true)
    end
    if cut == 0 then return labels end
    for index = 2, #labels do
        if #labels[index] <= cut then return labels end
        labels[index] = labels[index]:sub(cut + 1)
    end

    return labels
end

function Groups:ChatActivityText(entry, room, lang)
    local labels = self:ChatActivityLabels(entry)
    local text = labels[1] or ""
    if #text > room then return self:CleanText(text, room - 3) .. "..." end
    for index = 2, #labels do
        local candidate = text .. ", " .. labels[index]
        local rest = #labels - index
        local more = rest > 0 and " " .. format(GuildHelper:Trans("LID_GROUPCHATMORE", lang), rest) or ""
        if #candidate + #more > room then
            local suffix = " " .. format(GuildHelper:Trans("LID_GROUPCHATMORE", lang), #labels - index + 1)
            return self:CleanText(text, room - #suffix) .. suffix
        end
        text = candidate
    end

    return text
end

function Groups:IsManualRepost(entry)
    if not entry or not self:IsOwn(entry) then return false end
    return entry.kind == "P" or not GuildHelper.Bridge:IsLiveRepeatEnabled()
end

function Groups:HasDraftChanges(entry)
    local draft = self.draft[self.mode]
    if not entry or not draft then return false end
    local activity = self:GetModeActivities(self.mode).map[draft.activity]
    if not activity or activity.value ~= entry.activity then return true end
    if table.concat(self:GetDraftActivities(self.mode), ",") ~= table.concat(self:GetActivityKeys(entry), ",") then return true end
    if self:ReservedSignature(draft.reserved) ~= self:ReservedSignature(entry.reserved) then return true end
    if not self:IsOutdoor(self.mode) and self:EncodeOptionalRoles(draft.optional) ~= self:EncodeOptionalRoles(entry.opt) then return true end
    if self:CleanText(draft.note, 110) ~= (entry.note or "") then return true end
    if (draft.chatLanguage or GuildHelper:GetLanguage()) ~= (entry.chatLanguage or GuildHelper:GetLanguage()) then return true end
    if entry.kind == "L" then return draft.soloRole ~= entry.soloRole end
    if self:GetDraftTime() ~= entry.when then return true end
    for _, role in ipairs(GuildHelper.Specs.ROLES) do
        if (draft[role.value] or 0) ~= (entry[role.value] or 0) then return true end
    end
    return false
end

function Groups:UpdatePublishLabel(current, cooldown)
    local label = current and "LID_GROUPUPDATE" or "LID_GROUPPUBLISH"
    if self:IsManualRepost(current) then
        label = self:HasDraftChanges(current) and "LID_GROUPUPDATEPOST" or "LID_GROUPPOSTGUILD"
    end
    GuildHelper.Theme:SetTrans(self.publish.text, label)
    local function fit(button, minWidth)
        local text = button.text
        local width = text.GetUnboundedStringWidth and text:GetUnboundedStringWidth() or text:GetStringWidth()
        button:SetWidth(max(minWidth, math.ceil(width) + 28))
    end
    fit(self.publish, 170)
    fit(self.new, 104)
    if cooldown > 0 then self.publish.text:SetText(format("0:%02d", math.ceil(cooldown))) end
    self.publish:SetAlpha(cooldown > 0 and 0.55 or 1)
end

function Groups:QueueAnnouncement(entry)
    if entry.kind ~= "P" or not self:IsOwn(entry) then return end
    local text = self:AnnouncementText(entry)
    local pending = self.announcements[entry.key]
    entry.chatPending = text ~= entry.lastChatText or nil
    if entry.chatPending then
        self.announcements[entry.key] = pending or {queued = GetTime()}
    else
        self.announcements[entry.key] = nil
    end
end

function Groups:NeedsClickToPost()
    return self.chatNeedsClick == true or C_RestrictedActions ~= nil
end

function Groups:IsChatRestricted()
    if InCombatLockdown() then return true end
    if C_ChatInfo and C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown() then return true end
    local restricted = C_RestrictedActions and C_RestrictedActions.IsAddOnRestrictionActive
    if restricted and Enum and Enum.AddOnRestrictionType then
        for _, value in pairs(Enum.AddOnRestrictionType) do
            if restricted(value) then return true end
        end
    end

    return false
end

function Groups:TickAnnouncements(timed)
    if not self.guild or self:GetChatCooldown() > 0 then return end
    if C_GuildInfo and C_GuildInfo.CanSpeakInGuildChat and not C_GuildInfo.CanSpeakInGuildChat() then return end
    if self:IsChatRestricted() then return end
    local now, clock = time(), GetTime()
    local selected, oldest, text, liveState
    local prompt = timed and self:NeedsClickToPost()

    local last = GuildHelper:GetConfig("GROUPCHATLAST", 0)
    if now - last >= 120 and not (prompt and self.planPromptAt and clock - self.planPromptAt < 120) then
        for _, entry in pairs(self:GetPlanned() or {}) do
            if self:IsOwn(entry) and entry.chatPending then
                self.announcements[entry.key] = self.announcements[entry.key] or {queued = clock}
            end
        end

        for key, pending in pairs(self.announcements) do
            local entry = self:Find(key)
            if not entry or not self:IsOwn(entry) or entry.when <= now then
                self.announcements[key] = nil
            elseif not oldest or pending.queued < oldest then
                selected, oldest = entry, pending.queued
            end
        end
    end

    if not selected and (not self.rosterReadyAt or clock >= self.rosterReadyAt) then
        for _, live in pairs(self.live) do
            if self:IsOwn(live) and (not selected or (live.lastChatAt or 0) < (selected.lastChatAt or 0)) then
                local candidate = self:AnnouncementText(live)
                local state = self:GetLiveChatState(live, candidate)
                local prompted = prompt and live.chatPromptState == state and clock - (live.chatPromptAt or 0) < (live.chatRepeatMinutes or self.DEFAULTCHATREPEATMINUTES) * 60
                if not prompted and self:GetLiveAnnouncementDelay(live, state, clock, now) == 0 then
                    selected, text, liveState = live, candidate, state
                end
            end
        end
    end

    if not selected then return end
    if prompt then
        self:PromptAnnouncement(selected, liveState, clock)
        return
    end
    self:SendAnnouncement(selected, text, liveState, not timed)
end

function Groups:PromptAnnouncement(entry, state, clock)
    if entry.kind == "P" then
        self.planPromptAt = clock
    else
        entry.chatPromptAt, entry.chatPromptState = clock, state
    end
    if GuildHelper.Notifications then GuildHelper.Notifications:Repost(entry.key) end
end

function Groups:PostNow(key)
    local entry = self:Find(key)
    if not entry or not self:IsOwn(entry) then return end
    if self:GetChatCooldown() > 0 or self:IsChatRestricted() then
        UIErrorsFrame:AddMessage(GuildHelper:Trans("LID_GROUPREPOSTLATER"), 1, 0.3, 0.3)
        return
    end
    local text = self:AnnouncementText(entry)
    self:SendAnnouncement(entry, text, entry.kind ~= "P" and self:GetLiveChatState(entry, text) or nil, true)
    self:Refresh()
end

function Groups:HasCommunityAPI()
    return C_Club ~= nil and C_Club.GetSubscribedClubs ~= nil and C_Club.GetStreams ~= nil and C_Club.SendMessage ~= nil
end

function Groups:AddClubStreams(list, map, clubId, clubName, guildStreamType, officerStreamType)
    local okStreams, streams = pcall(C_Club.GetStreams, clubId)
    if not okStreams or type(streams) ~= "table" then return end
    local valid = {}
    for _, stream in ipairs(streams) do
        if type(stream) == "table" and stream.streamId ~= nil and GuildHelper:CanAccessValues(stream.streamId, stream.name)
            and (guildStreamType == nil or stream.streamType ~= guildStreamType)
            and (officerStreamType == nil or stream.streamType ~= officerStreamType) then
            tinsert(valid, stream)
        end
    end
    for _, stream in ipairs(valid) do
        local streamName = type(stream.name) == "string" and strtrim(stream.name) or ""
        local label = (#valid > 1 and streamName ~= "") and (clubName .. " · " .. streamName) or clubName
        local key = tostring(clubId) .. ":" .. tostring(stream.streamId)
        local item = {value = key, label = label, clubId = clubId, streamId = stream.streamId}
        tinsert(list, item)
        map[key] = item
    end
end

function Groups:GetCommunityChannels()
    local list, map = {}, {}
    if not self:HasCommunityAPI() then return list, map end
    local okClubs, clubs = pcall(C_Club.GetSubscribedClubs)
    if not okClubs or type(clubs) ~= "table" then return list, map end
    local guildType = Enum and Enum.ClubType and Enum.ClubType.Guild
    local guildClubId = C_Club.GetGuildClubId and select(2, pcall(C_Club.GetGuildClubId)) or nil
    local guildStreamType = Enum and Enum.ClubStreamType and Enum.ClubStreamType.Guild
    local officerStreamType = Enum and Enum.ClubStreamType and Enum.ClubStreamType.Officer
    for _, club in ipairs(clubs) do
        if type(club) == "table" and club.clubId ~= nil and GuildHelper:CanAccessValues(club.clubId, club.name)
            and (guildType == nil or club.clubType ~= guildType)
            and (guildClubId == nil or club.clubId ~= guildClubId) then
            local clubName = type(club.name) == "string" and strtrim(club.name) or ""
            if clubName ~= "" then self:AddClubStreams(list, map, club.clubId, clubName, guildStreamType, officerStreamType) end
        end
    end
    table.sort(list, function(a, b) return strlower(a.label) < strlower(b.label) end)

    return list, map
end

function Groups:ResolveCommunity(key)
    if type(key) ~= "string" or key == "" then return nil end
    local _, map = self:GetCommunityChannels()

    return map[key]
end

function Groups:GetCommunityOptions()
    local options = {{value = "", label = GuildHelper:Trans("LID_NONE")}}
    local channels = self:GetCommunityChannels()
    for _, item in ipairs(channels) do
        tinsert(options, {value = item.value, label = item.label})
    end

    return options, #channels
end

function Groups:SendCommunityAnnouncement(text)
    if not self:HasCommunityAPI() then return false end
    local key = GuildHelper.Bridge and GuildHelper.Bridge:GetCommunityChannel() or ""
    local target = self:ResolveCommunity(key)
    if not target then return false end
    local ok = pcall(C_Club.SendMessage, target.clubId, target.streamId, text)

    return ok
end

function Groups:SendAnnouncement(selected, text, liveState, fromClick)
    local now, clock = time(), GetTime()
    local send = C_ChatInfo and C_ChatInfo.SendChatMessage or SendChatMessage
    if not send then return end
    text = text or self:AnnouncementText(selected)
    if #text > 255 then return end
    self.chatSendingAt = clock
    send(text, "GUILD")
    if fromClick then self:SendCommunityAnnouncement(text) end
    GuildHelper:SetConfig("GROUPCHATLAST", now)
    self.lastChatSend = clock
    selected.chatPending = nil
    selected.lastChatAt = now
    selected.lastChatSend = clock
    selected.lastChatText = text
    selected.lastChatState = liveState
    self.announcements[selected.key] = nil
end

function Groups:GetChatLanguages()
    local options = {}
    for _, lang in ipairs(GuildHelper.LANGUAGECODES) do
        tinsert(options, {value = lang, label = GuildHelper:Trans("LID_LANG" .. strupper(lang))})
    end
    return options
end

function Groups:BuildAnnouncementOptions(form)
    local Members = GuildHelper.Members
    self.chatLabel = self:Text(form, "LID_GROUPCHATLANG", 14, -119)
    self.chatLanguage = Members:CreateSelect(form, "")
    self.chatLanguage:SetScript("OnClick", function(button)
        local draft = self.draft[self.mode]
        Members:OpenMenu(button, self:GetChatLanguages(), draft.chatLanguage or GuildHelper:GetLanguage(), function(value)
            draft.chatLanguage = value
            self:Refresh()
        end)
    end)
    self.chatRepeatLabel = self:Text(form, "LID_GROUPCHATREPEAT", 14, -153)
    self.chatRepeat = Members:CreateSelect(form, "")
    self.chatRepeat:SetPoint("TOPLEFT", form, "TOPLEFT", 150, -146)
    self.chatRepeatOff = GuildHelper.Theme:Text(form, 13, "muted")
    self.chatRepeatOff:SetPoint("TOPLEFT", self.chatRepeatLabel, "TOPLEFT", 136, 0)
    self.chatRepeatOff:SetPoint("RIGHT", form, "RIGHT", -16, 0)
    self.chatRepeatOff:SetWordWrap(true)
    GuildHelper.Theme:SetTrans(self.chatRepeatOff, "LID_GROUPCHATREPEATOFF")
    self.chatCountdown = self:Text(form, nil, 0, 0)
    self.chatCountdown:ClearAllPoints()
    self.chatCountdown:SetPoint("LEFT", self.chatRepeat, "RIGHT", 12, 0)
    self.chatRepeat:SetScript("OnClick", function(button)
        local draft = self.draft[self.mode]
        local options = {}
        local label = GuildHelper:Trans("LID_GROUPCHATMINUTES")
        for minutes = self.DEFAULTCHATREPEATMINUTES, 20 do
            tinsert(options, {value = minutes, label = format(label, minutes)})
        end
        Members:OpenMenu(button, options, draft.chatRepeatMinutes or self.DEFAULTCHATREPEATMINUTES, function(value)
            draft.chatRepeatMinutes = value
            local live = self:GetOwnLive(self.mode)
            if live then live.chatRepeatMinutes = value end
            self:Refresh()
        end)
    end)
end

function Groups:RefreshAnnouncementOptions(planned, extra)
    local draft = self.draft[self.mode]
    local y = (planned and -177 or -119) - extra
    self.chatRepeatLabel:ClearAllPoints()
    self.chatRepeatLabel:SetPoint("TOPLEFT", self.form, "TOPLEFT", 14, -153 - extra)
    self.chatRepeat:ClearAllPoints()
    self.chatRepeat:SetPoint("TOPLEFT", self.form, "TOPLEFT", 150, -146 - extra)
    self.chatLabel:ClearAllPoints()
    self.chatLabel:SetPoint("TOPLEFT", self.form, "TOPLEFT", 14, y)
    self.chatLanguage:ClearAllPoints()
    self.chatLanguage:SetPoint("TOPLEFT", self.form, "TOPLEFT", 150, y + 7)
    GuildHelper.Members:SetPillText(self.chatLanguage, GuildHelper:Trans("LID_LANG" .. strupper(draft.chatLanguage or GuildHelper:GetLanguage())))
    local repeatEnabled = not planned and GuildHelper.Bridge:IsLiveRepeatEnabled()
    self.chatRepeatLabel:SetShown(not planned)
    self.chatRepeat:SetShown(repeatEnabled)
    self.chatRepeatOff:SetShown(not planned and not repeatEnabled)
    local live = repeatEnabled and self:GetOwnLive(self.mode)
    self.chatCountdown:SetShown(live and true or false)
    if live then
        local clock = GetTime()
        local state = self:GetLiveChatState(live, self:AnnouncementText(live))
        local delay = self:GetLiveAnnouncementDelay(live, state, clock, time())
        local remaining = math.ceil(max(delay, self:GetChatCooldown(), (self.rosterReadyAt or clock) - clock))
        local countdown = format("%d:%02d", floor(remaining / 60), remaining % 60)
        self.chatCountdown:SetText(format(GuildHelper:Trans("LID_GROUPCHATNEXT"), countdown))
    end
    if repeatEnabled then
        GuildHelper.Members:SetPillText(self.chatRepeat, format(GuildHelper:Trans("LID_GROUPCHATMINUTES"), draft.chatRepeatMinutes or self.DEFAULTCHATREPEATMINUTES))
    end
end

function Groups:FormatChatRoles(message)
    if not GuildHelper:CanAccessValues(message) or type(message) ~= "string" or not message:find("[GuildHelper]", 1, true) then return message end
    local icons = {}
    for _, lang in ipairs(GuildHelper.LANGUAGECODES) do
        for _, role in ipairs(GuildHelper.Specs.ROLES) do
            icons[GuildHelper:Trans(role.label, lang)] = GuildHelper.Specs:GetIconString(GuildHelper.Specs.ROLEICONS, role.coords)
        end
    end
    message = message:gsub("%[([^%]]+)%]", function(label) return icons[label] or "[" .. label .. "]" end)
    return message
end

function Groups:ChatRoleIcons(_, _, message, ...)
    local formatted = self:FormatChatRoles(message)
    if not GuildHelper:CanAccessValues(message) or formatted == message then return false end

    return false, formatted, ...
end

function Groups:RegisterChatRoleIcons()
    if self.chatRoleFilterRegistered then return end
    local register = (ChatFrameUtil and ChatFrameUtil.AddMessageEventFilter) or ChatFrame_AddMessageEventFilter
    if not register then return end
    register("CHAT_MSG_GUILD", function(...) return Groups:ChatRoleIcons(...) end)
    register("CHAT_MSG_COMMUNITIES_CHANNEL", function(...) return Groups:ChatRoleIcons(...) end)
    self.chatRoleFilterRegistered = true
end

Groups:RegisterChatRoleIcons()

Groups.chatGuard = CreateFrame("Frame")
Groups.chatGuard:RegisterEvent("ADDON_ACTION_BLOCKED")
Groups.chatGuard:SetScript("OnEvent", function(_, _, addon)
    if addon ~= "GuildHelper" or not Groups.chatSendingAt or GetTime() - Groups.chatSendingAt > 2 then return end
    Groups.chatNeedsClick = true
end)
