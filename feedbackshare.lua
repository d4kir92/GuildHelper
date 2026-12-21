local _, GuildHelper = ...
local Share = {}
GuildHelper.FeedbackShare = Share
Share.PREFIX = "GHFeedShare"
Share.CHANNEL = "GuildHelperDev"
Share.PASSWORD = "ghfs7311"
Share.DEVELOPERS = {"Dakir Klaue-CAMWOWEURealmPvE", "Dakir Durstig-CAMWOWEURealmPvE", "Dakir Flitzhuf-CAMWOWEURealmRP", "Xira Mondwächter-CAMWOWEURealmPvP"}
Share.DEVELOPERGUIDS = {["Player-6855-0014A410"] = "Dakir Klaue", ["Player-6855-0BBEADAA"] = "Dakir Durstig", ["Player-6944-001833C7"] = "Dakir Flitzhuf", ["Player-6938-011B4142"] = "Xira Mondwächter"}
Share.COOLDOWN = 60
Share.STAY = 300
Share.ANSWERAGAIN = 600
Share.DETAILWINDOW = 1800
Share.DETAILAGAIN = 30
Share.MAXENTRIES = 60
Share.JOINAGAIN = 60
Share.claims = {}
Share.answered = {}
Share.detailSent = {}
Share.responders = {}
Share.chunks = {}
Share.asked = {}
function Share:SplitName(name)
    local key = GuildHelper.Groups:Name(name)
    if key == nil then return nil end
    local short, realm = key:match("^(.-)%-(.*)$")

    return short or key, realm or ""
end

function Share:GetOwnRealm()
    local realm = GetNormalizedRealmName and GetNormalizedRealmName()
    if GuildHelper:CanAccessValue(realm) and type(realm) == "string" and realm ~= "" then return realm end
    realm = GetRealmName and GetRealmName()
    if GuildHelper:CanAccessValue(realm) and type(realm) == "string" and realm ~= "" then return realm:gsub("%s", "") end

    return ""
end

function Share:GetOwnFaction()
    local faction = UnitFactionGroup and UnitFactionGroup("player")
    if GuildHelper:CanAccessValue(faction) and type(faction) == "string" then return faction end

    return ""
end

function Share:GetServerID(guid)
    if type(guid) ~= "string" or not GuildHelper:CanAccessValue(guid) then return nil end

    return guid:match("^Player%-(%d+)%-")
end

function Share:NormalizeRealm(realm)
    if type(realm) ~= "string" then return "" end
    local clean = strlower(realm:gsub("%s", ""))
    if clean:sub(1, 6) == "camwow" then return clean:gsub("%d+", "") end

    return clean
end

function Share:RealmsMatch(a, b)
    local na = self:NormalizeRealm(a)
    local nb = self:NormalizeRealm(b)
    if na == "" or nb == "" then return false end

    return na == nb
end

function Share:GetChannelName()
    if not GuildHelper:IsForever() then return self.CHANNEL end
    local realm = self:GetServerID(UnitGUID("player")) or self:NormalizeRealm(self:GetOwnRealm()):gsub("^camwow", ""):gsub("[^%w]", "")
    if realm == "" then return nil end

    return strsub("GHDev" .. realm, 1, 31)
end

function Share:IsDeveloperOnOwnServer(short)
    local server = self:GetServerID(UnitGUID("player"))
    if server == nil then return false end
    for guid, developer in pairs(self.DEVELOPERGUIDS) do
        if self:GetServerID(guid) == server and self:SplitName(developer) == short then return true end
    end

    return false
end

function Share:IsDeveloperName(name)
    local short, realm = self:SplitName(name)
    if short == nil then return false end
    local ownRealm = self:GetOwnRealm()
    if (realm == "" or self:RealmsMatch(realm, ownRealm)) and self:IsDeveloperOnOwnServer(short) then return true end
    if realm == "" then realm = ownRealm end
    if self:NormalizeRealm(realm) == "" then return false end
    for _, developer in ipairs(self.DEVELOPERS) do
        local devShort, devRealm = self:SplitName(developer)
        if short == devShort and (devRealm == "" or self:RealmsMatch(realm, devRealm)) then return true end
    end

    return false
end

function Share:IsDeveloper()
    local guid = UnitGUID("player")
    if GuildHelper:CanAccessValue(guid) and guid and self.DEVELOPERGUIDS[guid] then return true end
    for _, developer in ipairs(self.DEVELOPERS) do
        if GuildHelper.Groups:IsSelfName(developer) then return true end
    end

    local name, surname = UnitName("player")
    if not GuildHelper:CanAccessValues(name, surname) or type(name) ~= "string" or name == "" then return false end
    if GuildHelper:IsForever() and not name:find(" ", 1, true) and type(surname) == "string" and surname ~= "" then name = name .. " " .. surname end
    local realm = self:GetOwnRealm()

    return self:IsDeveloperName(name .. "-" .. realm)
end

function Share:IsOfficer()
    if not IsInGuild() then return false end
    if GuildHelper.Bridge and GuildHelper.Bridge:CanEdit() then return true end
    if C_GuildInfo and C_GuildInfo.CanViewOfficerNote then return C_GuildInfo.CanViewOfficerNote() == true end

    return CanViewOfficerNote ~= nil and CanViewOfficerNote() == true
end

function Share:GetChannelID()
    local channel = self:GetChannelName()
    if channel == nil then return 0 end

    return GuildHelper.Bridge:GetChannelID(channel)
end

function Share:UpdateMembership()
    if GuildHelper.Bridge:IsChannelRestricted() then
        self.pendingMembership = true

        return
    end

    self.pendingMembership = nil
    if GuildHelper:IsForever() and GuildHelper.Bridge:GetChannelID(self.CHANNEL) > 0 then
        GuildHelper.Bridge:LeaveChannel(self.CHANNEL)
    end
    local channel = self:GetChannelName()
    if channel == nil then return end
    local wanted = self:IsOfficer() or (self.stayUntil ~= nil and GetTime() < self.stayUntil)
    local id = self:GetChannelID()
    if wanted and id == 0 then
        if self.lastJoin and GetTime() - self.lastJoin < self.JOINAGAIN and not self.forceJoin then return end
        self.lastJoin = GetTime()
        self.forceJoin = nil
        GuildHelper.Bridge:JoinChannel(channel, self.PASSWORD)
        C_Timer.After(2, function() GuildHelper.Bridge:HideChannel(channel) end)
    elseif wanted and id > 0 then
        GuildHelper.Bridge:ClearPendingLeave(channel)
    elseif not wanted and id > 0 then
        GuildHelper.Bridge:LeaveChannel(channel)
    end
end

function Share:GetRemoteStore(key)
    GHTAB = GHTAB or {}
    GHTAB.FEEDBACKREMOTE = GHTAB.FEEDBACKREMOTE or {}
    GHTAB.FEEDBACKREMOTE[key] = GHTAB.FEEDBACKREMOTE[key] or {}
    local store = GHTAB.FEEDBACKREMOTE[key]
    store.entries = store.entries or {}
    store.votes = store.votes or {}
    store.comments = store.comments or {}

    return store
end

function Share:MergeInto(target, source)
    for _, field in ipairs({"entries", "votes", "comments"}) do
        target[field] = target[field] or {}
        for id, value in pairs(source[field] or {}) do
            local existing = target[field][id]
            if existing == nil then
                target[field][id] = value
            elseif field ~= "entries" and type(existing) == "table" and type(value) == "table" then
                for key, item in pairs(value) do
                    if existing[key] == nil then existing[key] = item end
                end
            end
        end
    end
end

function Share:MergeRemoteStores()
    local remote = GHTAB and GHTAB.FEEDBACKREMOTE
    if not remote or not GuildHelper:IsForever() then return end
    local keys = {}
    for key, store in pairs(remote) do
        if type(store) == "table" and store.name and key ~= store.name then tinsert(keys, key) end
    end
    for _, key in ipairs(keys) do
        local store = remote[key]
        local target = remote[store.name]
        if not target then
            remote[store.name] = store
        else
            local newer, older = target, store
            if (store.updated or 0) > (target.updated or 0) then newer, older = store, target end
            self:MergeInto(newer, older)
            remote[store.name] = newer
        end
        remote[key] = nil
        if GuildHelper.Feedback.remote == key then GuildHelper.Feedback.remote = store.name end
    end
end

function Share:CountEntries(store)
    local count = 0
    for _, entry in pairs(store and store.entries or {}) do
        if type(entry) == "table" and not entry.deleted then count = count + 1 end
    end
    return count
end

function Share:GetViewOptions()
    self:MergeRemoteStores()
    local options = {
        {
            value = "",
            label = self:GetViewLabel(nil),
            count = self:CountEntries(GHTAB and GHTAB.FEEDBACK and GuildHelper.Feedback.guild and GHTAB.FEEDBACK[GuildHelper.Feedback.guild])
        }
    }

    local keys = {}
    for key in pairs(GHTAB and GHTAB.FEEDBACKREMOTE or {}) do
        tinsert(keys, key)
    end

    sort(keys, function(a, b) return strlower(self:GetViewLabel(a)) < strlower(self:GetViewLabel(b)) end)
    for _, key in ipairs(keys) do
        tinsert(options, {
            value = key,
            label = self:GetViewLabel(key),
            count = self:CountEntries(GHTAB.FEEDBACKREMOTE[key])
        })
    end

    return options
end

function Share:GetViewLabel(key)
    if key == nil then return GetGuildInfo("player") or GuildHelper:Trans("LID_FBOWNGUILD") end
    local store = GHTAB and GHTAB.FEEDBACKREMOTE and GHTAB.FEEDBACKREMOTE[key]

    return store and store.name or key
end

function Share:Print(key, ...)
    local frame = DEFAULT_CHAT_FRAME or ChatFrame1
    if frame then frame:AddMessage("|cff55d2ffGuildHelper|r: " .. format(GuildHelper:Trans(key), ...)) end
end

function Share:GetOwnLabel()
    local _, name = GuildHelper:GetPlayerCharacterKey()

    return name or GuildHelper.Groups:Self() or UnitName("player") or "?"
end

function Share:Request()
    if not self:IsDeveloper() then
        self:Print("LID_DEVFBNOTDEV", self:GetOwnLabel())

        return
    end

    if self.lastRequest and GetTime() - self.lastRequest < self.COOLDOWN then
        self:Print("LID_DEVFBCOOLDOWN", ceil(self.COOLDOWN - (GetTime() - self.lastRequest)))
        self:OpenPage()

        return
    end

    self.lastRequest = GetTime()
    self.stayUntil = GetTime() + self.STAY
    self.forceJoin = true
    self.reqid = GuildHelper.Feedback:Base36(time()) .. GuildHelper.Feedback:Base36(random(0, 1295))
    self.answers = 0
    local channel = self:GetChannelName() or self.CHANNEL
    self:Print("LID_DEVFBJOINING", channel)
    self:UpdateMembership()
    self:SendRequest(self.reqid, 0)
    C_Timer.After(self.STAY + 1, function() Share:UpdateMembership() end)
    self:OpenPage()
end

function Share:SendRequest(reqid, elapsed)
    if reqid ~= self.reqid then return end
    local channel = self:GetChannelName() or self.CHANNEL
    local id = self:GetChannelID()
    if id > 0 then
        GuildHelper.Sync:Send(table.concat({"R", reqid, GetGuildInfo("player") or "", self:GetOwnRealm(), self:GetOwnFaction()}, "~"), "FSR", self.PREFIX, nil, id)
        self:Print("LID_DEVFBSENT", channel, id)
        C_Timer.After(15, function() Share:Summarize(reqid) end)
    elseif elapsed < 8 then
        C_Timer.After(0.5, function() Share:SendRequest(reqid, elapsed + 0.5) end)
    else
        self:Print("LID_DEVFBNOCHANNEL", channel)
    end
end

function Share:Summarize(reqid)
    if reqid ~= self.reqid then return end
    if (self.answers or 0) == 0 then
        self:Print("LID_DEVFBNOANSWER")
    else
        self:Print("LID_DEVFBDONE", self.answers)
    end
end

function Share:OpenPage()
    local Window = GuildHelper.Window
    if Window.frame == nil then return end
    Window.frame:Show()
    Window:SelectPage("feedback")
end

function Share:OnRequest(reqid, sender)
    if not self:IsOfficer() or not self:IsDeveloperName(sender) or GuildHelper.Groups:IsSelfName(sender) then return end
    if type(reqid) ~= "string" or #reqid > 16 or reqid:find("[^%w]") or self.claims[reqid] then return end
    local developer = GuildHelper.Groups:Name(sender)
    if self.answered[developer] and time() - self.answered[developer] < self.ANSWERAGAIN then return end
    C_Timer.After(random(1, 6), function()
        if Share.claims[reqid] or not Share:IsOfficer() then return end
        Share.claims[reqid] = true
        GuildHelper.Sync:Send("C~" .. reqid .. "~" .. developer, nil, Share.PREFIX)
        Share:Answer(reqid, sender, developer)
    end)
end

function Share:Answer(reqid, target, developer)
    local Feedback = GuildHelper.Feedback
    local guild = GetGuildInfo("player")
    if not Feedback:CheckGuild() or not guild then return end
    self.answered[developer] = time()
    local list = Feedback:GetList("A")
    local count = min(#list, self.MAXENTRIES)
    Feedback:Queue(format("H~%s~%d~%s", reqid, count, guild), target)
    for index = 1, count do
        local id = list[index].id
        Feedback:SendEntry(id, target, true)
        Feedback:SendVotes(id, target)
        Feedback:SendStatus(id, target)
    end
end

function Share:OnDetail(id, sender)
    local Feedback = GuildHelper.Feedback
    local developer = GuildHelper.Groups:Name(sender)
    if not self:IsDeveloperName(sender) or not Feedback:ValidId(id) or not Feedback:CheckGuild() then return end
    if not self.answered[developer] or time() - self.answered[developer] > self.DETAILWINDOW then return end
    local key = developer .. ":" .. id
    if self.detailSent[key] and time() - self.detailSent[key] < self.DETAILAGAIN then return end
    if not Feedback:Find(id) then return end
    self.detailSent[key] = time()
    Feedback:SendBody(id, sender)
    Feedback:SendComments(id, sender)
end

function Share:RequestDetail(key, entry)
    local store = self:GetRemoteStore(key)
    local asked = key .. ":" .. entry.id
    if not store.target or (self.asked[asked] and GetTime() - self.asked[asked] < self.DETAILAGAIN) then return end
    self.asked[asked] = GetTime()
    GuildHelper.Sync:Send("G~" .. entry.id, nil, self.PREFIX, nil, store.target)
end

function Share:GetRemoteKey(guild, sender)
    if GuildHelper:IsForever() then return guild end
    local realm = sender:match("%-(.+)$") or GetRealmName() or ""

    return guild .. "-" .. realm
end

function Share:OnHead(parts, sender, senderKey)
    local reqid, guild = parts[2], GuildHelper.Groups:CleanText(table.concat(parts, "~", 4), 48)
    if reqid ~= self.reqid or guild == "" or guild == GetGuildInfo("player") then return end
    local key = self:GetRemoteKey(guild, sender)
    GHTAB.FEEDBACKREMOTE = GHTAB.FEEDBACKREMOTE or {}
    GHTAB.FEEDBACKREMOTE[key] = nil
    local store = self:GetRemoteStore(key)
    store.name = guild
    store.target = sender
    store.updated = time()
    self.responders[senderKey] = key
    self.answers = (self.answers or 0) + 1
    self:Print("LID_DEVFBANSWER", guild, sender, tonumber(parts[3]) or 0)
end

function Share:ReadHeader(store, parts, edit)
    local Feedback, Groups = GuildHelper.Feedback, GuildHelper.Groups
    local id, kind, created, count = parts[2], parts[3], tonumber(parts[4]), tonumber(parts[5])
    if not Feedback:ValidId(id) or (kind ~= "I" and kind ~= "B") or not created or not count or count > 40 then return end
    local edited = edit and tonumber(parts[9])
    if edit and not edited then return end
    local owner = Groups:Name(parts[6])
    local title = Feedback:CleanTitle(table.concat(parts, "~", edit and 10 or 9))
    if not owner or title == "" then return end
    store.entries[id] = {
        id = id,
        kind = kind,
        created = created,
        owner = owner,
        version = Groups:CleanText(parts[7], 20),
        author = Groups:CleanText(parts[8], 48),
        title = title,
        edited = edited and floor(edited) or nil,
        chunks = count,
        text = count == 0 and "" or nil
    }
end

function Share:ReadChunk(key, store, message)
    local Feedback = GuildHelper.Feedback
    local id, index, text = message:match("^T~(%w+)~(%d+)~(.*)$")
    local entry = id and store.entries[id]
    index = tonumber(index)
    if not entry or not index or index > (entry.chunks or 0) then return end
    local pending = self.chunks[key .. ":" .. id] or {
        count = 0,
        parts = {}
    }

    self.chunks[key .. ":" .. id] = pending
    if pending.parts[index] then return end
    pending.parts[index] = Feedback:Decode(text)
    pending.count = pending.count + 1
    if pending.count < entry.chunks then return end
    self.chunks[key .. ":" .. id] = nil
    entry.text = Feedback:CleanBody(table.concat(pending.parts))
end

function Share:ReadVotes(store, id, list)
    if not store.entries[id] or type(list) ~= "string" then return end
    for item in string.gmatch(list, "[^;]+") do
        local voter, value, stamp = strsplit(",", item)
        voter = GuildHelper.Groups:Name(voter)
        value = tonumber(value)
        stamp = tonumber(stamp)
        if voter and value and stamp and value >= -1 and value <= 1 then
            store.votes[id] = store.votes[id] or {}
            store.votes[id][voter] = {floor(value), floor(stamp)}
        end
    end
end

function Share:ReadComment(store, parts)
    local Feedback, Groups = GuildHelper.Feedback, GuildHelper.Groups
    local id, cid, created = parts[2], parts[3], tonumber(parts[4])
    if not store.entries[id] or not Feedback:ValidId(cid) or not created then return end
    local owner = Groups:Name(parts[5])
    local text = Groups:CleanText(table.concat(parts, "~", 7), 254)
    if not owner or text == "" then return end
    store.comments[id] = store.comments[id] or {}
    store.comments[id][cid] = {
        id = cid,
        created = created,
        owner = owner,
        author = Groups:CleanText(parts[6], 48),
        text = text
    }
end

function Share:ReadStatus(store, id, status, stamp)
    local entry = store.entries[id]
    stamp = tonumber(stamp)
    if not entry or entry.deleted or not stamp or (status ~= "-" and not GuildHelper.Feedback.TAGS[status]) then return end
    if entry.statusAt and stamp <= entry.statusAt then return end
    entry.status = status ~= "-" and status or nil
    entry.statusAt = floor(stamp)
end

function Share:OnTag(message, sender)
    local Feedback = GuildHelper.Feedback
    local id, status, stamp = message:match("^S~(%w+)~([%w%-])~(%d+)$")
    if not id or not self:IsDeveloperName(sender) or not Feedback:CheckGuild() or not Feedback:Find(id) then return end
    Feedback:ReadStatus(id, status, stamp, sender)
    Feedback:SendStatus(id)
end

function Share:OnData(message, sender)
    if not self:IsDeveloper() then return end
    local senderKey = GuildHelper.Groups:Name(sender)
    if senderKey == nil then return end
    local parts = {strsplit("~", message)}
    local kind = parts[1]
    if kind == "H" then
        self:OnHead(parts, sender, senderKey)
    else
        local key = self.responders[senderKey]
        if key == nil then
            for remoteKey, store in pairs(GHTAB and GHTAB.FEEDBACKREMOTE or {}) do
                if store.target and GuildHelper.Groups:Name(store.target) == senderKey then key = remoteKey end
            end
        end

        if key == nil then return end
        local store = self:GetRemoteStore(key)
        if kind == "E" or kind == "U" then
            self:ReadHeader(store, parts, kind == "U")
        elseif kind == "T" then
            self:ReadChunk(key, store, message)
        elseif kind == "V" then
            self:ReadVotes(store, parts[2], parts[3])
        elseif kind == "C" then
            self:ReadComment(store, parts)
        elseif kind == "S" then
            self:ReadStatus(store, parts[2], parts[3], parts[4])
        else
            return
        end
    end

    self:ScheduleRefresh()
end

function Share:ScheduleRefresh()
    if self.refreshing then return end
    self.refreshing = true
    C_Timer.After(0.3, function()
        Share.refreshing = nil
        GuildHelper.Feedback:Refresh()
    end)
end

function Share:GetNotFoundPattern()
    if self.notFoundPattern ~= nil then return self.notFoundPattern or nil end
    if type(ERR_CHAT_PLAYER_NOT_FOUND_S) == "string" and ERR_CHAT_PLAYER_NOT_FOUND_S ~= "" then
        self.notFoundPattern = "^" .. ERR_CHAT_PLAYER_NOT_FOUND_S:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1"):gsub("%%%%s", "(.+)") .. "$"
    else
        self.notFoundPattern = false
    end

    return self.notFoundPattern or nil
end

function Share:OnSystemMessage(message)
    if #GuildHelper.Sync.queue == 0 or type(message) ~= "string" or not GuildHelper:CanAccessValue(message) then return end
    local pattern = self:GetNotFoundPattern()
    local missing = pattern and message:match(pattern)
    if missing and missing ~= "" then GuildHelper.Sync:DropTarget(self.PREFIX, missing) end
end

function Share:OnMessage(message, channel, sender)
    if type(message) ~= "string" or type(sender) ~= "string" or not GuildHelper:CanAccessValues(message, sender) then return end
    if channel == "CHANNEL" then
        local parts = {strsplit("~", message)}
        local reqid, guild, realm, faction = parts[2], parts[3], parts[4], parts[5]
        if parts[1] == "R" and reqid and reqid ~= "" and guild ~= GetGuildInfo("player") then
            if realm and realm ~= "" and not self:RealmsMatch(realm, self:GetOwnRealm()) then return end
            if faction and faction ~= "" and faction ~= self:GetOwnFaction() then return end
            self:OnRequest(reqid, sender)
        end
    elseif channel == "GUILD" then
        local reqid, developer = message:match("^C~(%w+)~(.+)$")
        if reqid then
            self.claims[reqid] = true
            if self:IsDeveloperName(developer) then self.answered[GuildHelper.Groups:Name(developer)] = time() end
        end
    elseif channel == "WHISPER" then
        local id = message:match("^G~(%w+)$")
        if id then
            self:OnDetail(id, sender)
        elseif strsub(message, 1, 2) == "S~" and self:IsDeveloperName(sender) and IsInGuild() then
            self:OnTag(message, sender)
        else
            self:OnData(message, sender)
        end
    end
end

Share.events = CreateFrame("Frame")
Share.events:RegisterEvent("PLAYER_LOGIN")
Share.events:RegisterEvent("PLAYER_GUILD_UPDATE")
Share.events:RegisterEvent("GUILD_ROSTER_UPDATE")
Share.events:RegisterEvent("CHAT_MSG_ADDON")
Share.events:RegisterEvent("CHAT_MSG_SYSTEM")
Share.events:RegisterEvent("PLAYER_REGEN_ENABLED")
if C_EventUtils and C_EventUtils.IsEventValid and C_EventUtils.IsEventValid("ADDON_RESTRICTION_STATE_CHANGED") then
    pcall(Share.events.RegisterEvent, Share.events, "ADDON_RESTRICTION_STATE_CHANGED")
end
Share.events:SetScript("OnEvent", function(_, event, a1, a2, a3, a4)
    if event == "CHAT_MSG_ADDON" then
        if a1 == Share.PREFIX then Share:OnMessage(a2, a3, a4) end
    elseif event == "CHAT_MSG_SYSTEM" then
        Share:OnSystemMessage(a1)
    elseif event == "PLAYER_REGEN_ENABLED" or event == "ADDON_RESTRICTION_STATE_CHANGED" then
        if Share.pendingMembership and not GuildHelper.Bridge:IsChannelRestricted() then Share:UpdateMembership() end
    elseif event == "PLAYER_LOGIN" then
        if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
            C_ChatInfo.RegisterAddonMessagePrefix(Share.PREFIX)
        elseif RegisterAddonMessagePrefix then
            RegisterAddonMessagePrefix(Share.PREFIX)
        end

        GuildHelper:AddSlash("ghdevfb", function() Share:Request() end)
        C_Timer.After(15, function()
            Share.ready = true
            Share:UpdateMembership()
        end)
    elseif event == "PLAYER_GUILD_UPDATE" and a1 and a1 ~= "player" then
        return
    elseif Share.ready then
        Share:UpdateMembership()
    end
end)
