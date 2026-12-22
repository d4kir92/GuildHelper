local _, GuildHelper = ...
local Sync = GuildHelper.Sync
local Theme = GuildHelper.Theme
local Window = GuildHelper.Window
local Members = GuildHelper.Members
local Groups = GuildHelper.Groups
local Dashboard = GuildHelper.Dashboard

local Polls = {
    MAXOPTIONS = 6,
    REQUESTCOOLDOWN = 90,
    ANSWERCOOLDOWN = 300,
    REPLAYCLOSEDDAYS = 7,
    DURATIONS = {1, 3, 7, 14},
    selected = nil,
    composing = false,
    heardPoll = {},
}

GuildHelper.Polls = Polls

function Polls:Now()
    return GetServerTime and GetServerTime() or time()
end

function Polls:CleanText(text, limit)
    if type(text) ~= "string" then return "" end
    text = text:gsub("[~|;%c\r\n]", " "):gsub("%s+", " ")
    text = strtrim(text)
    if limit and #text > limit then text = strsub(text, 1, limit) end

    return text
end

function Polls:OwnKey()
    return Groups:Name(Sync:GetOwnName() or UnitName("player"))
end

function Polls:OwnName()
    return Sync:GetOwnName() or UnitName("player") or "?"
end

function Polls:GetStore()
    local guild = Sync:GetGuildKey()
    if guild ~= self.guild then
        self.guild = guild
        self.selected = nil
        self.composing = false
        self.lastRequest = nil
        self.lastAnswer = nil
    end
    if not guild then return nil end
    GHTAB = GHTAB or {}
    GHTAB.POLLS = GHTAB.POLLS or {}
    local store = GHTAB.POLLS[guild]
    if type(store) ~= "table" then
        store = {}
        GHTAB.POLLS[guild] = store
    end
    store.items = type(store.items) == "table" and store.items or {}
    store.deleted = type(store.deleted) == "table" and store.deleted or {}

    return store
end

function Polls:IsOpen(poll)
    if not poll or poll.closed then return false end
    if poll.expires and poll.expires > 0 and self:Now() >= poll.expires then return false end

    return true
end

function Polls:HasVoted(poll, key)
    key = key or self:OwnKey()
    local vote = poll and key and poll.votes and poll.votes[key]
    if not vote or type(vote.choices) ~= "table" then return false end

    return next(vote.choices) ~= nil
end

function Polls:CountUnvoted()
    local store = self:GetStore()
    if not store then return 0 end
    local count = 0
    for _, poll in pairs(store.items) do
        if self:IsOpen(poll) and not self:HasVoted(poll) then count = count + 1 end
    end

    return count
end

function Polls:UpdateUnread()
    if Window and Window.UpdateNavCount then Window:UpdateNavCount("polls", self:CountUnvoted()) end
end

function Polls:GetList()
    local store = self:GetStore()
    local list = {}
    for _, poll in pairs(store and store.items or {}) do tinsert(list, poll) end
    table.sort(list, function(a, b)
        local openA, openB = self:IsOpen(a), self:IsOpen(b)
        if openA ~= openB then return openA end
        if (a.created or 0) ~= (b.created or 0) then return (a.created or 0) > (b.created or 0) end

        return tostring(a.id) > tostring(b.id)
    end)

    return list
end

function Polls:CanCreate()
    if not IsInGuild() then return false end
    if GuildHelper.Bridge and GuildHelper.Bridge:IsPollLocked() then
        return GuildHelper:IsGuildOfficer()
    end

    return true
end

function Polls:CanManage(poll)
    if not poll then return false end
    if GuildHelper:IsGuildOfficer() then return true end

    return poll.author ~= nil and poll.author == self:OwnKey()
end

function Polls:CreatePoll(title, options, multi, days, force)
    if not force and not self:CanCreate() then return nil end
    local store = self:GetStore()
    if not store then return nil end
    title = self:CleanText(title, 90)
    local cleanOpts = {}
    for _, opt in ipairs(options or {}) do
        local c = self:CleanText(opt, 50)
        if c ~= "" and #cleanOpts < self.MAXOPTIONS then tinsert(cleanOpts, c) end
    end
    if title == "" or #cleanOpts < 2 then return nil end
    local now = self:Now()
    local dur = max(1, min(30, tonumber(days) or 7))
    local id = format("%x%06x", now, random(0, 0xffffff))
    local poll = {
        id = id,
        title = title,
        author = self:OwnKey(),
        authorName = self:OwnName(),
        created = now,
        expires = now + dur * 86400,
        multi = multi == true,
        closed = false,
        rev = now,
        options = cleanOpts,
        votes = {},
    }
    store.items[id] = poll
    self:BroadcastPoll(poll)
    self.selected = id
    self.composing = false
    self:Changed()

    return id
end

function Polls:Vote(pollId, optionIndex)
    local store = self:GetStore()
    local poll = store and store.items[pollId]
    local ownKey = self:OwnKey()
    if not poll or not ownKey or not self:IsOpen(poll) then return false end
    if not poll.options or not poll.options[optionIndex] then return false end
    poll.votes = poll.votes or {}
    local vote = poll.votes[ownKey] or {name = self:OwnName(), rev = 0, choices = {}}
    if poll.multi then
        vote.choices[optionIndex] = not vote.choices[optionIndex] and true or nil
    else
        local had = vote.choices[optionIndex] == true
        wipe(vote.choices)
        if not had then vote.choices[optionIndex] = true end
    end
    vote.name = self:OwnName()
    vote.rev = max(self:Now(), (vote.rev or 0) + 1)
    poll.votes[ownKey] = vote
    self:BroadcastVote(pollId, ownKey, vote)
    self:Changed()

    return true
end

function Polls:SetClosed(pollId, closed)
    local store = self:GetStore()
    local poll = store and store.items[pollId]
    if not poll or not self:CanManage(poll) then return false end
    poll.closed = closed == true
    poll.rev = max(self:Now(), (poll.rev or 0) + 1)
    self:BroadcastPoll(poll)
    self:Changed()

    return true
end

function Polls:DeletePoll(pollId)
    local store = self:GetStore()
    local poll = store and store.items[pollId]
    if not store or not poll or not self:CanManage(poll) then return false end
    local now = self:Now()
    store.items[pollId] = nil
    store.deleted[pollId] = now
    if self.selected == pollId then self.selected = nil end
    if IsInGuild() then Sync:Send(format("PL~D~%s~%d", pollId, now), "pl:d:" .. pollId) end
    self:Changed()

    return true
end

function Polls:CountVotes(poll)
    local counts, voters, totalVoters = {}, {}, 0
    for i = 1, #(poll.options or {}) do
        counts[i] = 0
        voters[i] = {}
    end
    for voterKey, vote in pairs(poll.votes or {}) do
        local any = false
        for idx, on in pairs(vote.choices or {}) do
            if on and counts[idx] ~= nil then
                counts[idx] = counts[idx] + 1
                tinsert(voters[idx], vote.name or voterKey)
                any = true
            end
        end
        if any then totalVoters = totalVoters + 1 end
    end
    for i = 1, #voters do table.sort(voters[i]) end

    return counts, voters, totalVoters
end

function Polls:EncodeChoices(choices)
    local out = {}
    for i = 1, self.MAXOPTIONS do
        if choices and choices[i] then tinsert(out, tostring(i)) end
    end

    return table.concat(out, ",")
end

function Polls:DecodeChoices(text, maxOpt)
    local choices = {}
    if type(text) ~= "string" or text == "" then return choices end
    for token in (text .. ","):gmatch("(%d+),") do
        local idx = tonumber(token)
        if idx and idx >= 1 and idx <= (maxOpt or self.MAXOPTIONS) then choices[idx] = true end
    end

    return choices
end

function Polls:BroadcastPoll(poll)
    if not IsInGuild() or not poll then return end
    local opts = table.concat(poll.options or {}, ";")
    local msg = format("PL~P~%s~%d~%d~%d~%d~%d~%s~%s~%s",
        poll.id, poll.rev or poll.created or 0, poll.created or 0, poll.expires or 0,
        poll.multi and 1 or 0, poll.closed and 1 or 0,
        self:CleanText(poll.authorName or "", 30), self:CleanText(poll.title or "", 70), opts)
    if #msg <= 253 then Sync:Send(msg, "pl:p:" .. poll.id) end
end

function Polls:BroadcastVote(pollId, voterKey, vote)
    if not IsInGuild() or not pollId or not voterKey or not vote then return end
    local msg = format("PL~V~%s~%s~%d~%s~%s", pollId, voterKey, vote.rev or self:Now(), self:CleanText(vote.name or voterKey, 30), self:EncodeChoices(vote.choices))
    if #msg <= 253 then Sync:Send(msg, "pl:v:" .. pollId .. ":" .. voterKey) end
end

function Polls:RequestSync()
    if not IsInGuild() then return end
    local now = GetTime()
    if self.lastRequest and now - self.lastRequest < self.REQUESTCOOLDOWN then return end
    self.lastRequest = now
    Sync:Send("PL~Q", "pl:q")
end

function Polls:AnswerQuery(asked)
    if not IsInGuild() then return end
    local now = GetTime()
    if self.lastAnswer and now - self.lastAnswer < self.ANSWERCOOLDOWN then return end
    self.lastAnswer = now
    local store = self:GetStore()
    if not store then return end
    local ownKey = self:OwnKey()
    local cutoff = self:Now() - self.REPLAYCLOSEDDAYS * 86400
    for _, poll in pairs(store.items) do
        local relevant = self:IsOpen(poll) or (poll.rev or poll.created or 0) >= cutoff
        if relevant then
            local canShare = GuildHelper:IsGuildOfficer() or (ownKey and poll.author == ownKey)
            if canShare and (self.heardPoll[poll.id] or 0) < (asked or 0) then
                self:BroadcastPoll(poll)
            end
            if ownKey and poll.votes and poll.votes[ownKey] then self:BroadcastVote(poll.id, ownKey, poll.votes[ownKey]) end
        end
    end
end

function Polls:OnMessage(message, sender)
    if type(message) ~= "string" then return end
    local store = self:GetStore()
    if not store then return end
    if message == "PL~Q" then
        local now = GetTime()
        if self.answerPending or (self.lastAnswer and now - self.lastAnswer < self.ANSWERCOOLDOWN) then return end
        self.answerPending = true
        local asked = now
        local delay = Sync and Sync.ScaleJitter and Sync:ScaleJitter(3, 12, 0.35, 45) or random(3, 12)
        C_Timer.After(delay, function()
            Polls.answerPending = nil
            Polls:AnswerQuery(asked)
        end)

        return
    end
    local dId, dStamp = message:match("^PL~D~([^~]+)~(%d+)$")
    if dId then
        local senderKey = Groups:Name(sender)
        local cur = store.items[dId]
        local isOfficer = not GuildHelper.Bridge or GuildHelper.Bridge:IsOfficerName(sender)
        local isAuthor = cur ~= nil and cur.author ~= nil and cur.author == senderKey
        if not isOfficer and not isAuthor then return end
        store.items[dId] = nil
        store.deleted[dId] = tonumber(dStamp) or self:Now()
        if self.selected == dId then self.selected = nil end
        self:Changed()

        return
    end
    local pId, pRev, pCreated, pExp, pMulti, pClosed, pAuthor, pTitle, pOpts =
        message:match("^PL~P~([^~]+)~(%d+)~(%d+)~(%d+)~([01])~([01])~([^~]*)~([^~]+)~(.*)$")
    if pId then
        self.heardPoll[pId] = GetTime()
        local senderKey = Groups:Name(sender)
        local isOfficer = not GuildHelper.Bridge or GuildHelper.Bridge:IsOfficerName(sender)
        if GuildHelper.Bridge and GuildHelper.Bridge:IsPollLocked() and not isOfficer then return end
        local rev = tonumber(pRev) or 0
        if store.deleted[pId] and store.deleted[pId] >= rev then return end
        local cur = store.items[pId]
        if cur and (cur.rev or 0) >= rev then return end
        if cur and not isOfficer and cur.author ~= senderKey then return end
        local opts = {}
        for opt in (pOpts .. ";"):gmatch("([^;]*);") do
            local c = self:CleanText(opt, 50)
            if c ~= "" and #opts < self.MAXOPTIONS then tinsert(opts, c) end
        end
        if #opts < 2 then return end
        local pollAuthor = (cur and cur.author) or (isOfficer and ((pAuthor ~= "" and Groups:Name(pAuthor)) or senderKey) or senderKey)
        local poll = {
            id = pId,
            title = self:CleanText(pTitle, 90),
            author = pollAuthor,
            authorName = pAuthor ~= "" and pAuthor or sender,
            created = tonumber(pCreated) or rev,
            expires = tonumber(pExp) or 0,
            multi = pMulti == "1",
            closed = pClosed == "1",
            rev = rev,
            options = opts,
            votes = cur and cur.votes or {},
        }
        store.items[pId] = poll
        local notifications = GuildHelper.Notifications
        if not cur and not poll.closed and poll.author ~= self:OwnKey() and notifications and poll.created >= (notifications.started or 0) - 60 then
            notifications:NewPoll(poll)
        end
        self:Changed()

        return
    end
    local vId, vKey, vRev, vName, vChoices = message:match("^PL~V~([^~]+)~([^~]+)~(%d+)~([^~]*)~(.*)$")
    if vId then
        local senderKey = Groups:Name(sender)
        if senderKey ~= vKey then return end
        local poll = store.items[vId]
        if not poll then return end
        local rev = tonumber(vRev) or 0
        poll.votes = poll.votes or {}
        local cur = poll.votes[vKey]
        if cur and (cur.rev or 0) >= rev then return end
        poll.votes[vKey] = {
            name = vName ~= "" and vName or sender,
            rev = rev,
            choices = self:DecodeChoices(vChoices, #poll.options),
        }
        self:Changed()
    end
end

function Polls:Build(content)
    self.content = content
    Window:CreatePageTitle(content, "LID_POLLS")
    self.newBtn = Members:CreateButton(content, "LID_POLLCREATE", true)
    self.newBtn:SetWidth(148)
    self.newBtn:SetPoint("TOPRIGHT", content, "TOPRIGHT", -Window.MARGIN - 42, -22)
    self.newBtn:SetScript("OnClick", function()
        self.composing = true
        self:Refresh()
    end)

    self.listCard = Dashboard:CreateCard(content, "LID_POLLS")
    self.listCard:SetPoint("TOPLEFT", content, "TOPLEFT", Window.PADDING, -70)
    self.listCard:SetPoint("BOTTOMLEFT", content, "BOTTOMLEFT", Window.PADDING, Members.BOTTOM)
    self.listCard:SetWidth(280)
    self.listScroll = CreateFrame("ScrollFrame", nil, self.listCard)
    self.listScroll:SetPoint("TOPLEFT", self.listCard, "TOPLEFT", 8, -36)
    self.listScroll:SetPoint("BOTTOMRIGHT", self.listCard, "BOTTOMRIGHT", -10, 10)
    self.listBody = CreateFrame("Frame", nil, self.listScroll)
    self.listBody:SetSize(250, 1)
    self.listScroll:SetScrollChild(self.listBody)
    self.listScroll:EnableMouseWheel(true)
    self.listScroll:SetScript("OnMouseWheel", function(sel, delta)
        sel:SetVerticalScroll(min(max(sel:GetVerticalScroll() - delta * 36, 0), sel:GetVerticalScrollRange()))
    end)
    self.listScroll:SetScript("OnSizeChanged", function(_, width) self.listBody:SetWidth(max(1, width)) end)
    if GuildHelper.Feedback and GuildHelper.Feedback.AddThumb then GuildHelper.Feedback:AddThumb(self.listScroll, 2) end
    self.listRows = {}
    self.listEmpty = Theme:Text(self.listCard, 12.5, "muted")
    self.listEmpty:SetPoint("TOPLEFT", self.listCard, "TOPLEFT", 14, -42)
    Theme:SetTrans(self.listEmpty, "LID_POLLEMPTY")

    self.detailCard = Dashboard:CreateCard(content, "LID_FBDETAIL")
    self.detailCard:SetPoint("TOPLEFT", self.listCard, "TOPRIGHT", 12, 0)
    self.detailCard:SetPoint("BOTTOMRIGHT", content, "BOTTOMRIGHT", -Window.MARGIN, Members.BOTTOM)

    self.detailView = CreateFrame("Frame", nil, self.detailCard)
    self.detailView:SetAllPoints()
    self.detailTitle = Theme:Text(self.detailView, 16, "text")
    self.detailTitle:SetPoint("TOPLEFT", self.detailView, "TOPLEFT", 16, -42)
    self.detailTitle:SetPoint("RIGHT", self.detailView, "RIGHT", -180, 0)
    self.detailTitle:SetWordWrap(true)
    self.detailMeta = Theme:Text(self.detailView, 12, "muted")
    self.detailMeta:SetPoint("TOPLEFT", self.detailTitle, "BOTTOMLEFT", 0, -6)
    self.closePollBtn = Members:CreateButton(self.detailView, "LID_POLLCLOSE")
    self.closePollBtn:SetSize(84, 24)
    self.closePollBtn:SetPoint("TOPRIGHT", self.detailView, "TOPRIGHT", -94, -38)
    self.closePollBtn:SetScript("OnClick", function()
        local store = self:GetStore()
        local poll = store and self.selected and store.items[self.selected]
        if poll then self:SetClosed(poll.id, not poll.closed) end
    end)
    self.deletePollBtn = Members:CreateButton(self.detailView, "LID_FBDELETE")
    self.deletePollBtn:SetSize(76, 24)
    self.deletePollBtn:SetPoint("TOPRIGHT", self.detailView, "TOPRIGHT", -12, -38)
    self.deletePollBtn:SetScript("OnClick", function()
        if self.selected then self:DeletePoll(self.selected) end
    end)
    self.optionRows = {}

    self.formView = CreateFrame("Frame", nil, self.detailCard)
    self.formView:SetAllPoints()
    self.formView:Hide()
    local qLabel = Groups:Text(self.formView, "LID_POLLQUESTION", 16, -42)
    self.qBox = Groups:CreateBox(self.formView, 90)
    self.qBox:SetPoint("TOPLEFT", qLabel, "BOTTOMLEFT", 0, -4)
    self.qBox:SetPoint("RIGHT", self.formView, "RIGHT", -16, 0)
    self.optBoxes = {}
    for i = 1, self.MAXOPTIONS do
        local box = Groups:CreateBox(self.formView, 50)
        box:SetPoint("TOPLEFT", self.formView, "TOPLEFT", 16, -102 - (i - 1) * 34)
        box:SetPoint("RIGHT", self.formView, "RIGHT", -16, 0)
        local ph = Theme:Text(box, 12, "muted")
        ph:SetPoint("LEFT", box, "LEFT", Theme:IsNative() and 2 or 8, 0)
        ph:SetText(format(GuildHelper:Trans("LID_POLLOPTION"), i))
        box:SetScript("OnTextChanged", function(sel) ph:SetShown((sel:GetText() or "") == "") end)
        self.optBoxes[i] = box
    end
    self.multiCheck = GuildHelper.Settings:CreateCheck(self.formView)
    self.multiCheck:SetPoint("TOPLEFT", self.formView, "TOPLEFT", 16, -314)
    self.multiCheck:SetScript("OnClick", function(sel) sel:SetChecked(not sel:GetChecked()) end)
    local mLabel = Theme:Text(self.formView, 12.5, "text")
    mLabel:SetPoint("LEFT", self.multiCheck, "RIGHT", 8, 0)
    Theme:SetTrans(mLabel, "LID_POLLMULTI")

    self.formDays = 7
    self.daysPill = Members:CreateSelect(self.formView, "7d")
    self.daysPill:SetPoint("LEFT", mLabel, "RIGHT", 18, 0)
    self.daysPill:SetScript("OnClick", function(btn)
        local opts = {}
        for _, d in ipairs(self.DURATIONS) do
            tinsert(opts, {value = d, label = format(GuildHelper:Trans("LID_POLLDAYS"), d)})
        end
        Members:OpenMenu(btn, opts, self.formDays, function(val)
            self.formDays = val
            Members:SetPillText(self.daysPill, format(GuildHelper:Trans("LID_POLLDAYS"), val))
        end)
    end)

    local submit = Members:CreateButton(self.formView, "LID_POLLCREATE", true)
    submit:SetSize(130, 26)
    submit:SetPoint("BOTTOMRIGHT", self.formView, "BOTTOMRIGHT", -16, 16)
    submit:SetScript("OnClick", function()
        local opts = {}
        for i = 1, self.MAXOPTIONS do tinsert(opts, self.optBoxes[i]:GetText()) end
        if self:CreatePoll(self.qBox:GetText(), opts, self.multiCheck:GetChecked(), self.formDays) then
            self.qBox:SetText("")
            for i = 1, self.MAXOPTIONS do self.optBoxes[i]:SetText("") end
            self.multiCheck:SetChecked(false)
        end
    end)
    local cancel = Members:CreateButton(self.formView, "LID_FBCANCEL")
    cancel:SetSize(100, 26)
    cancel:SetPoint("RIGHT", submit, "LEFT", -8, 0)
    cancel:SetScript("OnClick", function()
        self.composing = false
        self:Refresh()
    end)

    content.OnPageShow = function()
        self:RequestSync()
        self:Refresh()
    end
    self:Refresh()
end

function Polls:Refresh()
    self:UpdateUnread()
    if not self.content or not self.content:IsVisible() then return end
    local canCreate = self:CanCreate()
    if not canCreate and self.composing then self.composing = false end
    self.newBtn:SetShown(canCreate)
    local list = self:GetList()
    if not self.selected and list[1] then self.selected = list[1].id end
    self.listEmpty:SetShown(#list == 0)

    for i, poll in ipairs(list) do
        local row = self.listRows[i]
        if not row then
            row = CreateFrame("Button", nil, self.listBody)
            row:SetHeight(42)
            row.bg = Theme:Round(row, "navActive", 6)
            row.title = Theme:Text(row, 12.5, "text")
            row.title:SetPoint("TOPLEFT", row, "TOPLEFT", 10, -5)
            row.title:SetPoint("RIGHT", row, "RIGHT", -10, 0)
            row.title:SetWordWrap(false)
            row.sub = Theme:Text(row, 11, "muted")
            row.sub:SetPoint("TOPLEFT", row.title, "BOTTOMLEFT", 0, -2)
            row:SetScript("OnClick", function(sel)
                self.selected = sel.pollId
                self.composing = false
                self:Refresh()
            end)
            self.listRows[i] = row
        end
        row.pollId = poll.id
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", self.listBody, "TOPLEFT", 0, -(i - 1) * 44)
        row:SetPoint("TOPRIGHT", self.listBody, "TOPRIGHT", 0, -(i - 1) * 44)
        row.bg:SetShown(poll.id == self.selected and not self.composing)
        local _, _, voters = self:CountVotes(poll)
        local open = self:IsOpen(poll)
        local status = open and GuildHelper:Trans("LID_POLLOPEN") or GuildHelper:Trans("LID_POLLCLOSED")
        row.title:SetText(poll.title)
        Theme:SetKey(row.title, (open and not self:HasVoted(poll)) and "accent" or "text")
        row.sub:SetText(format("%s · %d %s", status, voters, GuildHelper:Trans("LID_POLLVOTES")))
        row:Show()
    end
    for i = #list + 1, #self.listRows do self.listRows[i]:Hide() end
    if self.listBody then self.listBody:SetHeight(max(1, #list * 44)) end

    self.formView:SetShown(self.composing)
    self.detailView:SetShown(not self.composing)
    if self.composing then
        Members:SetPillText(self.daysPill, format(GuildHelper:Trans("LID_POLLDAYS"), self.formDays))

        return
    end

    local store = self:GetStore()
    local poll = store and self.selected and store.items[self.selected]
    local canManage = self:CanManage(poll)
    self.closePollBtn:SetShown(canManage)
    self.deletePollBtn:SetShown(canManage)
    if not poll then
        self.detailTitle:SetText(GuildHelper:Trans("LID_POLLSELECT"))
        self.detailMeta:SetText("")
        for _, r in ipairs(self.optionRows) do r:Hide() end

        return
    end

    local open = self:IsOpen(poll)
    local counts, voters, totalVoters = self:CountVotes(poll)
    local ownVote = poll.votes and poll.votes[self:OwnKey() or ""]
    Theme:SetTrans(self.closePollBtn.text, poll.closed and "LID_POLLREOPEN" or "LID_POLLCLOSE")
    self.detailTitle:SetText(poll.title)
    local authorName = (Members and Members:DevTag(nil, poll.authorName) or "") .. (poll.authorName or "?")
    self.detailMeta:SetText(format("%s · %d %s · %s", authorName, totalVoters, GuildHelper:Trans("LID_POLLVOTES"), open and GuildHelper:Trans("LID_POLLOPEN") or GuildHelper:Trans("LID_POLLCLOSED")))

    local maxVotes = max(1, totalVoters)
    for i, opt in ipairs(poll.options or {}) do
        local row = self.optionRows[i]
        if not row then
            row = CreateFrame("Button", nil, self.detailView)
            row:SetHeight(34)
            row.bg = Theme:Round(row, "control", 6)
            row.bar = row:CreateTexture(nil, "ARTWORK")
            row.bar:SetPoint("TOPLEFT", row, "TOPLEFT", 2, -2)
            row.bar:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 2, 2)
            row.bar:SetColorTexture(0.25, 0.72, 0.55, 0.35)
            row.label = Theme:Text(row, 12.5, "text")
            row.label:SetPoint("LEFT", row, "LEFT", 12, 0)
            row.label:SetPoint("RIGHT", row, "RIGHT", -90, 0)
            row.label:SetJustifyH("LEFT")
            row.pct = Theme:Text(row, 12, "muted")
            row.pct:SetPoint("RIGHT", row, "RIGHT", -12, 0)
            row:SetScript("OnClick", function(sel) self:Vote(sel.pollId, sel.optIndex) end)
            row:SetScript("OnEnter", function(sel)
                if not sel.voters or #sel.voters == 0 then return end
                GameTooltip:SetOwner(sel, "ANCHOR_TOP")
                GameTooltip:SetText(sel.optText or "")
                GameTooltip:AddLine(table.concat(sel.voters, ", "), 0.85, 0.85, 0.85, true)
                GameTooltip:Show()
            end)
            row:SetScript("OnLeave", function() GameTooltip:Hide() end)
            self.optionRows[i] = row
        end
        row.pollId = poll.id
        row.optIndex = i
        row.optText = opt
        row.voters = voters[i]
        local picked = ownVote and ownVote.choices and ownVote.choices[i] == true
        local c = counts[i] or 0
        local pct = totalVoters > 0 and floor(c * 100 / maxVotes + 0.5) or 0
        row:ClearAllPoints()
        if i == 1 then
            row:SetPoint("TOPLEFT", self.detailMeta, "BOTTOMLEFT", 0, -14)
        else
            row:SetPoint("TOPLEFT", self.optionRows[i - 1], "BOTTOMLEFT", 0, -6)
        end
        row:SetPoint("RIGHT", self.detailView, "RIGHT", -16, 0)
        row:SetEnabled(open)
        row.label:SetText((picked and "|cff00ff96✓|r " or "") .. opt)
        row.pct:SetText(format("%d (%d%%)", c, pct))
        local fullW = max(200, (self.detailView:GetWidth() or 400) - 36)
        row.bar:SetWidth(max(1, fullW * pct / 100))
        row.bar:SetShown(c > 0)
        row:Show()
    end
    for i = #(poll.options or {}) + 1, #self.optionRows do self.optionRows[i]:Hide() end
end

function Polls:Changed()
    self:Refresh()
end

GuildHelper:AddSlash("ghpolltest", function()
    if not GuildHelper:IsDeveloper() then return end
    local id = Polls:CreatePoll("Nächster Raid-Termin?", {"Mittwoch 20:00", "Donnerstag 20:00", "Sonntag 19:00"}, true, 7, true)
    GuildHelper:MSG(id and "Test poll created." or "Could not create test poll.")
end)

Window:SetPageBuilder("polls", function(content) Polls:Build(content) end)
Window:OnRebuild(function() Polls.content = nil end)
Theme:OnRefresh(function() Polls:Refresh() end)

Polls.events = CreateFrame("Frame")
Polls.events:RegisterEvent("PLAYER_LOGIN")
Polls.events:RegisterEvent("PLAYER_GUILD_UPDATE")
Polls.events:SetScript("OnEvent", function(_, event, arg1)
    if event == "PLAYER_GUILD_UPDATE" and arg1 and arg1 ~= "player" then return end
    Polls:GetStore()
    if event == "PLAYER_LOGIN" then C_Timer.After(14, function() Polls:RequestSync() end) end
    Polls:UpdateUnread()
end)
