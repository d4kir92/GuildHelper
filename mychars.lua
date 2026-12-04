local _, GuildHelper = ...
local Theme = GuildHelper.Theme
local Window = GuildHelper.Window
local Members = GuildHelper.Members
local MyChars = {}
GuildHelper.MyChars = MyChars
MyChars.GAP = 44
MyChars.HEADERHEIGHT = 36
MyChars.ROWHEIGHT = 35
MyChars.NAMEX = 15
MyChars.MINNAME = 150
MyChars.HBAR = 10
MyChars.SCROLLSTEP = 80
MyChars.COLUMNS = {
    {key = "level", label = "LID_LVL", width = 40, size = 13},
    {key = "name", label = "LID_NAME"},
    {key = "ilvl", label = "LID_ILVL", width = 48, size = 13},
    {key = "zone", label = "LID_ZONE", width = 122, color = "navText"},
    {key = "isMain", label = "LID_MAINQ", width = 50},
    {key = "mainSpec", label = "LID_MAINSPECSHORT", width = 72, size = 12, color = "navText"},
    {key = "secondSpec", label = "LID_SECONDSPECSHORT", width = 72, size = 12, color = "navText"},
    {key = "professions", label = "LID_PROFESSIONS", width = 84, size = 13},
    {key = "rank", label = "LID_RANK", width = 92, size = 13},
    {key = "note", label = "LID_NOTE", width = 150, size = 12, color = "navText"},
    {key = "officerNote", label = "LID_OFFICERNOTE", width = 150, size = 12, color = "navText", officer = true},
    {key = "twitch", label = "LID_TWITCH", width = 110},
    {key = "lastOnline", label = "LID_LASTSEEN", width = 90, size = 12, color = "muted"},
    {key = "version", label = "LID_ADDONVERSION", width = 62, size = 12},
    {key = "money", label = "LID_GOLD", width = 140, stats = true},
    {key = "played", label = "LID_PLAYEDTOTAL", width = 110, stats = true},
    {key = "playedLevel", label = "LID_PLAYEDLEVEL", width = 110, stats = true},
}

MyChars.list = {}
MyChars.rows = {}
MyChars.offset = 0
MyChars.hscroll = 0
MyChars.numVisible = 0
MyChars.sortKey = "name"
MyChars.sortAsc = true
MyChars.COLUMNX = {}
MyChars.COLUMNW = {}
MyChars.COLUMNSHOWN = {}
MyChars.session = {}
function MyChars:GetOwnEntry()
    local sync = GuildHelper.Sync
    local guildKey, name = sync:GetGuildKey(), sync:GetOwnName()
    if not guildKey or type(name) ~= "string" or name == "" then return nil end
    local key = sync:GetKey(name)
    local chars = GuildHelper.Specs:GetAccountChars()[guildKey]
    if chars == nil or chars[key] == nil then
        GuildHelper.Specs:RecordCharacter()
        chars = GuildHelper.Specs:GetAccountChars()[guildKey]
    end

    return chars and chars[key]
end

function MyChars:GetSessionPlayed()
    local session = self.session
    if session.played == nil then return nil end
    local elapsed = max(0, time() - session.playedAt)

    return session.played + elapsed, session.playedLevel + elapsed
end

function MyChars:SaveStats()
    if IsLoggedIn and not IsLoggedIn() then return end
    local session = self.session
    if session.money == nil and session.played == nil then return end
    local entry = self:GetOwnEntry()
    if entry == nil then return end
    if session.money then entry.money = session.money end
    local played, playedLevel = self:GetSessionPlayed()
    if played then entry.played, entry.playedLevel = played, playedLevel end
end

function MyChars:RequestPlayed()
    if self.playedRequested or RequestTimePlayed == nil then return end
    self.playedRequested = true
    local muted = {}
    for index = 1, NUM_CHAT_WINDOWS or 10 do
        local frame = _G["ChatFrame" .. index]
        if frame and frame.IsEventRegistered and frame:IsEventRegistered("TIME_PLAYED_MSG") then
            frame:UnregisterEvent("TIME_PLAYED_MSG")
            tinsert(muted, frame)
        end
    end

    self.muted = muted
    C_Timer.After(10, function() MyChars:RestoreChat() end)
    RequestTimePlayed()
end

function MyChars:RestoreChat()
    local muted = self.muted
    if muted == nil then return end
    self.muted = nil
    for _, frame in ipairs(muted) do
        frame:RegisterEvent("TIME_PLAYED_MSG")
    end
end

function MyChars:OnEvent(event, ...)
    local session = self.session
    if event == "TIME_PLAYED_MSG" then
        local total, level = ...
        if type(total) == "number" and type(level) == "number" then
            session.played, session.playedLevel, session.playedAt = total, level, time()
            self:SaveStats()
        end

        if self.muted then C_Timer.After(0, function() MyChars:RestoreChat() end) end
        self:QueueRefresh()

        return
    end

    if event == "PLAYER_LEVEL_UP" then
        local played = self:GetSessionPlayed()
        if played then session.played, session.playedLevel, session.playedAt = played, 0, time() end
        self:QueueRefresh()

        return
    end

    if event == "PLAYER_LOGOUT" then
        self:SaveStats()

        return
    end

    if event == "GUILD_ROSTER_UPDATE" then
        self:QueueRefresh()

        return
    end

    if GetMoney then session.money = GetMoney() end
    if event == "PLAYER_ENTERING_WORLD" then C_Timer.After(5, function() MyChars:RequestPlayed() end) end
    self:QueueRefresh()
end

function MyChars:IsVisible()
    return self.content ~= nil and self.content:IsVisible()
end

function MyChars:QueueRefresh()
    if not self:IsVisible() or self.refreshQueued then return end
    self.refreshQueued = true
    C_Timer.After(0.3, function()
        MyChars.refreshQueued = nil
        MyChars:Refresh()
    end)
end

function MyChars:GetMoney(char)
    if Members:IsSelf(char.member) and self.session.money then return self.session.money end

    return char.stats and char.stats.money
end

function MyChars:GetPlayed(char)
    if Members:IsSelf(char.member) then
        local played, playedLevel = self:GetSessionPlayed()
        if played then return played, playedLevel end
    end

    local stats = char.stats

    return stats and stats.played, stats and stats.playedLevel
end

function MyChars:Collect()
    wipe(self.list)
    local guildKey = GuildHelper.Sync:GetGuildKey()
    local chars = guildKey and GuildHelper.Specs:GetAccountChars()[guildKey]
    for _, member in ipairs(Members.list) do
        local stats = chars and chars[member.key]
        if stats or Members:IsSelf(member) then
            local char = {member = member, stats = stats}
            char.money = self:GetMoney(char)
            char.played, char.playedLevel = self:GetPlayed(char)
            tinsert(self.list, char)
        end
    end
end

function MyChars:GetSortValue(char, key)
    if key == "money" or key == "played" or key == "playedLevel" then return char[key] or -1 end

    return Members:GetSortValue(char.member, key)
end

function MyChars:Sort()
    local key, asc = self.sortKey, self.sortAsc
    local values = {}
    for _, char in ipairs(self.list) do
        values[char] = self:GetSortValue(char, key)
    end

    table.sort(self.list, function(a, b)
        local va, vb = values[a], values[b]
        if va == vb then return a.member.key < b.member.key end
        if asc then return va < vb end

        return va > vb
    end)
end

function MyChars:Refresh()
    if not self:IsVisible() then return end
    Members:ScanIfNeeded()
    self:SaveStats()
    self:Collect()
    self:Sort()
    self:Update()
end

function MyChars:FormatMoney(money)
    if type(money) ~= "number" then return "–" end
    local coins = C_CurrencyInfo and C_CurrencyInfo.GetCoinTextureString or GetCoinTextureString
    if coins then return coins(money, 12) end

    return format("%dg %ds %dc", floor(money / 10000), floor(money / 100) % 100, money % 100)
end

function MyChars:FormatPlayed(seconds)
    if type(seconds) ~= "number" then return "–" end
    if SecondsToTime then return SecondsToTime(seconds, true, false, 2) end

    return format("%dd %dh", floor(seconds / 86400), floor(seconds / 3600) % 24)
end

function MyChars:FormatProfessions(data)
    local professions = GuildHelper.Sync:GetPrimaryProfessions(data)
    local text = ""
    for index = 1, min(2, #professions) do
        text = text .. GuildHelper.Specs:GetIconString(professions[index].icon, nil, 18)
    end

    return text
end

function MyChars:ToggleMain(member)
    if member == nil then return end
    local Specs = GuildHelper.Specs
    Specs:SetMain(not Specs:IsMainName(member.name), member.name)
    GuildHelper.Settings:Update()
    self:Refresh()
end

function MyChars:CreateRow(index)
    local row = CreateFrame("Button", nil, self.child)
    row:SetHeight(self.ROWHEIGHT)
    local y = -self.HEADERHEIGHT - 1 - (index - 1) * self.ROWHEIGHT
    row:SetPoint("TOPLEFT", self.child, "TOPLEFT", 0, y)
    row:SetPoint("TOPRIGHT", self.child, "TOPRIGHT", 0, y)
    row.bg = Theme:Background(row, "rowHover")
    row.bg:Hide()
    row.line = Theme:Line(row, "divider")
    row.line:SetHeight(1)
    row.line:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 0)
    row.line:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", 0, 0)
    row.avatar = Members:CreateAvatar(row, 22, 11)
    row.cells = {}
    for _, column in ipairs(self.COLUMNS) do
        row.cells[column.key] = Theme:Text(row, column.key == "name" and 13.5 or column.size or 12.5, column.key ~= "name" and (column.color or "text") or nil)
    end

    row.badge = CreateFrame("Frame", nil, row)
    row.badge:SetHeight(18)
    Theme:Round(row.badge, "onlineBg", 9)
    row.badge.text = Theme:Text(row.badge, 11, "online")
    row.badge.text:SetPoint("CENTER", row.badge, "CENTER", 0, 0)
    row.mainCheck = GuildHelper.Settings:CreateCheck(row)
    row.mainCheck:SetScript("OnClick", function() MyChars:ToggleMain(row.member) end)
    row.mainCheck:SetScript("OnEnter", function() row:GetScript("OnEnter")(row) end)
    row.mainCheck:SetScript("OnLeave", function() row:GetScript("OnLeave")(row) end)
    row:RegisterForClicks("AnyUp")
    row:SetScript("OnClick", function(sel, button)
        if sel.member == nil or button ~= "RightButton" then return end
        GameTooltip:Hide()
        Members:OpenPlayerMenu(sel.member, sel)
    end)

    row:SetScript("OnEnter", function(sel)
        sel.bg:SetShown(sel.member ~= nil)
        Members:ShowTooltip(sel)
    end)

    row:SetScript("OnLeave", function(sel)
        sel.bg:Hide()
        GameTooltip:Hide()
    end)

    self:LayoutRow(row)

    return row
end

function MyChars:LayoutRow(row)
    local pos, width, shown = self.COLUMNX, self.COLUMNW, self.COLUMNSHOWN
    for key, cell in pairs(row.cells) do
        local visible = shown[key] == true and key ~= "isMain"
        cell:SetShown(visible)
        if visible then
            local offset = key == "name" and 28 or 0
            cell:ClearAllPoints()
            cell:SetPoint("LEFT", row, "LEFT", pos[key] + offset, 0)
            cell:SetWidth(max(1, width[key] - offset - 8))
        end
    end

    row.mainCheck:SetShown(shown.isMain == true)
    row.mainCheck:ClearAllPoints()
    row.mainCheck:SetPoint("LEFT", row, "LEFT", pos.isMain or 0, 0)
    row.avatar:ClearAllPoints()
    row.avatar:SetPoint("LEFT", row, "LEFT", pos.name or self.NAMEX, 0)
    row.badge:ClearAllPoints()
    row.badge:SetPoint("LEFT", row, "LEFT", (pos.lastOnline or 0) - 2, 0)
end

function MyChars:FillRow(row, char, store)
    local member = char.member
    row.member = member
    local data = Members:GetData(member, store)
    local dataArg = data or false
    local cells = row.cells
    local r, g, b = Members:GetClassColor(member)
    Members:FillAvatar(row.avatar, member, data, r, g, b)
    cells.name:SetText(Members:StatusName(member))
    cells.name:SetTextColor(r, g, b)
    cells.level:SetText(member.level)
    cells.ilvl:SetText(Members:GetItemLevel(member, dataArg) or "–")
    cells.zone:SetText(member.zone)
    row.mainCheck:SetChecked(GuildHelper.Specs:IsMainName(member.name))
    local specs = data and data.specs
    cells.mainSpec:SetText((specs and GuildHelper.Specs:FormatIcons(specs[1])) or "–")
    cells.secondSpec:SetText((specs and GuildHelper.Specs:FormatIcons(specs[2])) or "–")
    cells.professions:SetText(self:FormatProfessions(data))
    cells.rank:SetText(member.rank)
    cells.note:SetText(member.note)
    cells.officerNote:SetText(member.officerNote)
    local twitch = Members:GetTwitchName(member, dataArg)
    cells.twitch:SetText(twitch ~= "" and twitch or "–")
    local version = Members:GetAddonVersion(member, dataArg)
    cells.version:SetText(version or "–")
    Theme:SetKey(cells.version, version and Members:GetVersionColor(member, version) or "muted")
    cells.money:SetText(self:FormatMoney(char.money))
    cells.played:SetText(self:FormatPlayed(char.played))
    cells.playedLevel:SetText(self:FormatPlayed(char.playedLevel))
    row.badge:SetShown(member.online and self.COLUMNSHOWN.lastOnline == true)
    if member.online then
        cells.lastOnline:SetText("")
        row.badge.text:SetText(GuildHelper:Trans("LID_ONLINE"))
        row.badge:SetWidth(floor(row.badge.text:GetStringWidth() + 16))
    else
        cells.lastOnline:SetText(Members:FormatLastOnline(member))
    end

    row.bg:SetShown(row:IsMouseOver())
end

function MyChars:GetColumns()
    local list = {}
    local officer = Members:CanViewOfficerNote()
    for _, column in ipairs(self.COLUMNS) do
        if not column.officer or officer then tinsert(list, column) end
    end

    return list
end

function MyChars:LayoutColumns()
    local view = floor((self.scroll:GetWidth() or 0) + 0.5)
    local height = floor((self.scroll:GetHeight() or 0) + 0.5)
    local officer = Members:CanViewOfficerNote()
    local sig = format("%d:%d:%d:%d", view, height, #self.rows, officer and 1 or 0)
    if self.layoutSig == sig then return end
    self.layoutSig = sig
    local columns = self:GetColumns()
    local fixed = 0
    for _, column in ipairs(columns) do
        fixed = fixed + (column.width or 0)
    end

    local nameWidth = max(self.MINNAME, view - self.NAMEX - 14 - fixed)
    local x = self.NAMEX
    wipe(self.COLUMNSHOWN)
    for _, column in ipairs(columns) do
        local width = column.width or nameWidth
        self.COLUMNX[column.key], self.COLUMNW[column.key], self.COLUMNSHOWN[column.key] = x, width, true
        x = x + width
    end

    for _, header in ipairs(self.headers) do
        local key = header.column.key
        local visible = self.COLUMNSHOWN[key] == true
        header:SetShown(visible)
        if visible then
            header:ClearAllPoints()
            header:SetPoint("TOPLEFT", self.child, "TOPLEFT", self.COLUMNX[key], 0)
            header:SetSize(max(1, self.COLUMNW[key] - 6), self.HEADERHEIGHT)
        end
    end

    self.totalWidth = x + 14
    self.child:SetSize(max(view, self.totalWidth), max(1, height))
    for _, row in ipairs(self.rows) do
        self:LayoutRow(row)
    end

    self:SetHorizontal(self.hscroll)
end

function MyChars:LayoutRows()
    local height = self.scroll:GetHeight() or 0
    self.numVisible = max(0, floor((height - self.HEADERHEIGHT - 2 - self.HBAR) / self.ROWHEIGHT))
    for index = #self.rows + 1, self.numVisible do
        self.rows[index] = self:CreateRow(index)
    end

    for index = self.numVisible + 1, #self.rows do
        self.rows[index].member = nil
        self.rows[index]:Hide()
    end
end

function MyChars:GetMaxHorizontal()
    return max(0, (self.totalWidth or 0) - (self.scroll:GetWidth() or 0))
end

function MyChars:SetHorizontal(value)
    local maxValue = self:GetMaxHorizontal()
    self.hscroll = min(max(floor(value + 0.5), 0), maxValue)
    self.scroll:SetHorizontalScroll(self.hscroll)
    local thumb = self.hthumb
    if maxValue <= 0 then
        thumb:Hide()

        return
    end

    local track = self.panel:GetWidth() - 12
    local width = max(24, track * (self.scroll:GetWidth() or 0) / self.totalWidth)
    thumb:SetWidth(width)
    thumb:ClearAllPoints()
    thumb:SetPoint("BOTTOMLEFT", self.panel, "BOTTOMLEFT", 6 + (track - width) * self.hscroll / maxValue, 4)
    thumb:Show()
end

function MyChars:SetOffset(value)
    local maxOffset = max(0, #self.list - self.numVisible)
    local offset = min(max(floor(value + 0.5), 0), maxOffset)
    if offset == self.offset then return end
    self.offset = offset
    self:UpdateRows()
end

function MyChars:OnWheel(delta)
    local maxOffset = max(0, #self.list - self.numVisible)
    if IsShiftKeyDown() or maxOffset == 0 then
        self:SetHorizontal(self.hscroll - delta * self.SCROLLSTEP)
    else
        self:SetOffset(self.offset - delta * 3)
    end
end

function MyChars:GetTrackHeight()
    return self.panel:GetHeight() - self.HEADERHEIGHT - 12 - self.HBAR
end

function MyChars:UpdateScrollBar()
    local thumb = self.thumb
    local total, visible = #self.list, self.numVisible
    local maxOffset = max(0, total - visible)
    if maxOffset == 0 then
        thumb:Hide()

        return
    end

    local track = self:GetTrackHeight()
    local height = max(24, track * visible / total)
    thumb:SetHeight(height)
    thumb:ClearAllPoints()
    thumb:SetPoint("TOPRIGHT", self.panel, "TOPRIGHT", -4, -self.HEADERHEIGHT - 6 - (track - height) * self.offset / maxOffset)
    thumb:Show()
end

function MyChars:UpdateRows()
    if not self:IsVisible() then return end
    self.offset = min(max(self.offset, 0), max(0, #self.list - self.numVisible))
    local store = GuildHelper.Sync:GetStore()
    for index, row in ipairs(self.rows) do
        local char = index <= self.numVisible and self.list[self.offset + index]
        if char then
            self:FillRow(row, char, store)
            row:Show()
        else
            row.member = nil
            row:Hide()
        end
    end

    self:UpdateScrollBar()
end

function MyChars:UpdateHeaders()
    for _, header in ipairs(self.headers) do
        Theme:SetKey(header.text, header.column.key == self.sortKey and "accent" or "muted")
        header.text:SetText(strupper(GuildHelper:Trans(header.column.label)))
    end
end

function MyChars:UpdateSummary()
    self.count:SetText(#self.list > 0 and tostring(#self.list) or "")
    local money, played = 0, 0
    for _, char in ipairs(self.list) do
        money = money + (char.money or 0)
        played = played + (char.played or 0)
    end

    if #self.list == 0 then
        self.totals:SetText("")
    else
        local muted = Theme:GetHex("muted")
        self.totals:SetText(format("%s%s:|r  %s      %s%s:|r  %s", muted, GuildHelper:Trans("LID_GOLD"), self:FormatMoney(money), muted, GuildHelper:Trans("LID_PLAYEDTOTAL"), self:FormatPlayed(played)))
    end

    self.empty:SetShown(#self.list == 0)
end

function MyChars:Update()
    if not self:IsVisible() or self.panel == nil then return end
    self:LayoutColumns()
    self:UpdateRows()
    self:UpdateHeaders()
    self:UpdateSummary()
end

function MyChars:ShowHeaderTooltip(header)
    if not header.column.stats then return end
    GameTooltip:SetOwner(header, "ANCHOR_TOP")
    GameTooltip:AddLine(GuildHelper:Trans(header.column.label), 1, 1, 1)
    GameTooltip:AddLine(GuildHelper:Trans("LID_MYCHARSSTATSHINT"), 0.8, 0.8, 0.8, true)
    GameTooltip:Show()
end

function MyChars:CreateHeaders()
    self.headers = {}
    for _, column in ipairs(self.COLUMNS) do
        local header = CreateFrame("Button", nil, self.child)
        header:SetHeight(self.HEADERHEIGHT)
        header.column = column
        header.text = Theme:Text(header, 11, "muted")
        header.text:SetPoint("LEFT", header, "LEFT", 0, 0)
        header:SetScript("OnClick", function()
            if MyChars.sortKey == column.key then
                MyChars.sortAsc = not MyChars.sortAsc
            else
                MyChars.sortKey, MyChars.sortAsc = column.key, true
            end

            MyChars:Sort()
            MyChars:Update()
        end)

        header:SetScript("OnEnter", function(sel) MyChars:ShowHeaderTooltip(sel) end)
        header:SetScript("OnLeave", function() GameTooltip:Hide() end)
        tinsert(self.headers, header)
    end

    local line = Theme:Line(self.child, "border")
    line:SetHeight(1)
    line:SetPoint("TOPLEFT", self.child, "TOPLEFT", 0, -self.HEADERHEIGHT)
    line:SetPoint("TOPRIGHT", self.child, "TOPRIGHT", 0, -self.HEADERHEIGHT)
end

function MyChars:CreateThumbs()
    local thumb = CreateFrame("Button", nil, self.panel)
    thumb:SetWidth(4)
    thumb:SetFrameLevel(self.scroll:GetFrameLevel() + 5)
    Theme:Round(thumb, "thumb", 2)
    Theme:BindScrollDrag(thumb, function()
        local track = MyChars:GetTrackHeight() - thumb:GetHeight()

        return MyChars.offset, max(0, #MyChars.list - MyChars.numVisible), track
    end, function(value) MyChars:SetOffset(value) end)

    thumb:Hide()
    self.thumb = thumb
    local hthumb = CreateFrame("Button", nil, self.panel)
    hthumb:SetHeight(4)
    hthumb:SetHitRectInsets(0, 0, -4, -4)
    hthumb:SetFrameLevel(self.scroll:GetFrameLevel() + 5)
    Theme:Round(hthumb, "thumb", 2)
    hthumb:SetScript("OnMouseDown", function(sel, button)
        if button ~= "LeftButton" then return end
        local scale = sel:GetEffectiveScale()
        local startX = GetCursorPosition() / scale
        local startValue = MyChars.hscroll
        sel:SetScript("OnUpdate", function()
            if not IsMouseButtonDown("LeftButton") then return sel:SetScript("OnUpdate", nil) end
            local travel = MyChars.panel:GetWidth() - 12 - sel:GetWidth()
            if travel <= 0 then return end
            MyChars:SetHorizontal(startValue + (GetCursorPosition() / scale - startX) / travel * MyChars:GetMaxHorizontal())
        end)
    end)

    hthumb:SetScript("OnMouseUp", function(sel) sel:SetScript("OnUpdate", nil) end)
    hthumb:SetScript("OnHide", function(sel) sel:SetScript("OnUpdate", nil) end)
    hthumb:Hide()
    self.hthumb = hthumb
end

function MyChars:Build(content, anchor)
    self.content = content
    local panel = CreateFrame("Frame", nil, content)
    panel:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -self.GAP)
    panel:SetPoint("BOTTOMRIGHT", content, "BOTTOMRIGHT", -Window.MARGIN, Members.BOTTOM)
    Theme:Panel(panel, "panel", "border", 9)
    panel:EnableMouseWheel(true)
    panel:SetScript("OnMouseWheel", function(_, delta) MyChars:OnWheel(delta) end)
    self.panel = panel
    local title = Theme:Text(content, 11, "muted")
    title:SetPoint("BOTTOMLEFT", panel, "TOPLEFT", 0, 10)
    Theme:SetTrans(title, "LID_MYCHARSLIST", true)
    self.count = Theme:Text(content, 11, "muted")
    self.count:SetPoint("LEFT", title, "RIGHT", 8, 0)
    self.totals = Theme:Text(content, 12.5, "text")
    self.totals:SetPoint("BOTTOMRIGHT", panel, "TOPRIGHT", 0, 9)
    local scroll = CreateFrame("ScrollFrame", nil, panel)
    scroll:SetPoint("TOPLEFT", panel, "TOPLEFT", 1, -1)
    scroll:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -1, 1)
    self.scroll = scroll
    local child = CreateFrame("Frame", nil, scroll)
    child:SetSize(1, 1)
    scroll:SetScrollChild(child)
    self.child = child
    self:CreateHeaders()
    self:CreateThumbs()
    self.empty = Theme:Text(panel, 13, "muted")
    self.empty:SetPoint("TOPLEFT", panel, "TOPLEFT", 20, -self.HEADERHEIGHT - 20)
    self.empty:SetPoint("RIGHT", panel, "RIGHT", -20, 0)
    self.empty:SetWordWrap(true)
    Theme:SetTrans(self.empty, "LID_MYCHARSEMPTY")
    self.empty:Hide()
    scroll:SetScript("OnSizeChanged", function()
        MyChars:LayoutRows()
        MyChars:Update()
    end)

    self:LayoutRows()
end

function MyChars:Reset()
    self.content = nil
    self.panel = nil
    self.scroll = nil
    self.child = nil
    self.headers = nil
    self.thumb = nil
    self.hthumb = nil
    self.rows = {}
    self.numVisible = 0
    self.layoutSig = nil
    self.hscroll = 0
end

Window:OnRebuild(function() MyChars:Reset() end)
Theme:OnRefresh(function() MyChars:Update() end)
GuildHelper.Sync:OnUpdate(function() MyChars:QueueRefresh() end)
MyChars.events = CreateFrame("Frame")
for _, event in ipairs({"PLAYER_ENTERING_WORLD", "PLAYER_MONEY", "TIME_PLAYED_MSG", "PLAYER_LEVEL_UP", "PLAYER_LOGOUT", "GUILD_ROSTER_UPDATE"}) do
    pcall(MyChars.events.RegisterEvent, MyChars.events, event)
end

MyChars.events:SetScript("OnEvent", function(_, event, ...) MyChars:OnEvent(event, ...) end)
Window:SetPageBuilder("chars", function(content, entry)
    Window:CreatePageTitle(content, entry.label)
    local panel = GuildHelper.Settings:CreateCharacterPanel(content)
    MyChars:Build(content, panel)
    content.OnPageShow = function()
        GuildHelper.Settings:UpdateCharacter()
        Members:RequestRoster()
        MyChars:Refresh()
    end

    content.OnPageHide = function() if Members.menu then Members.menu:Hide() end end
end)
