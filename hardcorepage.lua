local _, GuildHelper = ...
local Theme = GuildHelper.Theme
local Window = GuildHelper.Window
local Members = GuildHelper.Members
local Dashboard = GuildHelper.Dashboard
local Groups = GuildHelper.Groups
local Feedback = GuildHelper.Feedback
local Hardcore = GuildHelper.Hardcore
local Page = {
    TABS = {
        {key = "graveyard", label = "LID_HCGRAVEYARD"},
        {key = "lockouts", label = "LID_HCLOCKOUTS"},
        {key = "sos", label = "LID_HCSOSESCORT"},
        {key = "race", label = "LID_HCRACE"}
    },
    tab = "graveyard",
    deathQuery = "",
    raceQuery = "",
    raceOnlySF = false,
    selectedDungeon = nil,
    DEATHROW = 54,
    ROW = 28
}

GuildHelper.HardcorePage = Page

function Page:ColorName(name, classFile)
    local color = classFile and RAID_CLASS_COLORS and RAID_CLASS_COLORS[classFile]
    if not color then
        local member = Members:FindByName(name)
        if member and member.classFile and RAID_CLASS_COLORS then color = RAID_CLASS_COLORS[member.classFile] end
    end

    if color then return format("|cff%02x%02x%02x%s|r", color.r * 255, color.g * 255, color.b * 255, name or "?") end

    return name or "?"
end

function Page:CreateScrollList(card, topOffset, bottomOffset)
    local scroll = CreateFrame("ScrollFrame", nil, card)
    scroll:SetPoint("TOPLEFT", card, "TOPLEFT", 10, -(topOffset or 36))
    scroll:SetPoint("BOTTOMRIGHT", card, "BOTTOMRIGHT", -16, bottomOffset or 8)
    local body = CreateFrame("Frame", nil, scroll)
    body:SetSize(max(1, scroll:GetWidth()), 1)
    scroll:SetScrollChild(body)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(sel, delta)
        sel:SetVerticalScroll(min(max(sel:GetVerticalScroll() - delta * 40, 0), sel:GetVerticalScrollRange()))
    end)
    scroll:SetScript("OnSizeChanged", function(_, width) body:SetWidth(max(1, width)) end)
    scroll:SetScript("OnScrollRangeChanged", function(sel)
        sel:SetVerticalScroll(min(sel:GetVerticalScroll(), sel:GetVerticalScrollRange()))
    end)
    if Feedback and Feedback.AddThumb then Feedback:AddThumb(scroll, -4) end

    return scroll, body
end

function Page:BuildGraveyard(parent)
    local view = CreateFrame("Frame", nil, parent)
    view:SetAllPoints(parent)
    self.views.graveyard = view

    local left = Dashboard:CreateCard(view, "LID_HCGRAVEYARD")
    left:SetPoint("TOPLEFT", view, "TOPLEFT", 0, 0)
    left:SetPoint("BOTTOMLEFT", view, "BOTTOMLEFT", 0, 0)
    left:SetWidth(330)

    local search = Groups:CreateBox(left, 50)
    search:SetPoint("TOPLEFT", left, "TOPLEFT", 12, -32)
    search:SetPoint("TOPRIGHT", left, "TOPRIGHT", -12, -32)
    search:SetHeight(26)
    local ph = Theme:Text(search, 11.5, "muted")
    ph:SetPoint("LEFT", search, "LEFT", Theme:IsNative() and 6 or 9, 0)
    Theme:SetTrans(ph, "LID_HCDEATHSEARCH")
    search:SetScript("OnTextChanged", function(sel)
        local text = sel:GetText() or ""
        ph:SetShown(text == "")
        if self.deathQuery == text then return end
        self.deathQuery = text
        self:RefreshGraveyard()
    end)
    self.deathSearch = search

    local scroll, body = self:CreateScrollList(left, 64, 8)
    self.deathScroll, self.deathBody, self.deathRows = scroll, body, {}
    self.deathEmpty = Theme:Text(left, 12, "muted")
    self.deathEmpty:SetPoint("TOPLEFT", left, "TOPLEFT", 14, -76)
    self.deathEmpty:SetPoint("RIGHT", left, "RIGHT", -14, 0)
    self.deathEmpty:SetJustifyH("LEFT")
    self.deathEmpty:SetWordWrap(true)
    Theme:SetTrans(self.deathEmpty, "LID_HCDEATHSEMPTY")

    local stats = Dashboard:CreateCard(view, "LID_HCSTATS")
    stats:SetPoint("TOPLEFT", left, "TOPRIGHT", 12, 0)
    stats:SetPoint("TOPRIGHT", view, "TOPRIGHT", 0, 0)
    stats:SetHeight(112)
    self.statsText = Theme:Text(stats, 12, "text")
    self.statsText:SetPoint("TOPLEFT", stats, "TOPLEFT", 16, -34)
    self.statsText:SetPoint("BOTTOMRIGHT", stats, "BOTTOMRIGHT", -16, 10)
    self.statsText:SetJustifyH("LEFT")
    self.statsText:SetJustifyV("TOP")
    self.statsText:SetWordWrap(true)

    local detail = Dashboard:CreateCard(view, "LID_FBDETAIL")
    detail:SetPoint("TOPLEFT", stats, "BOTTOMLEFT", 0, -12)
    detail:SetPoint("BOTTOMRIGHT", view, "BOTTOMRIGHT", 0, 0)

    local deleteBtn = Members:CreateButton(detail, "LID_FBDELETE")
    deleteBtn:SetPoint("TOPRIGHT", detail, "TOPRIGHT", -10, -6)
    deleteBtn:SetSize(88, 24)
    deleteBtn:SetScript("OnClick", function()
        if Hardcore.selectedDeath then Hardcore:DeleteDeath(Hardcore.selectedDeath) end
    end)
    deleteBtn:Hide()
    self.deathDeleteBtn = deleteBtn

    self.deathTitle = Theme:Text(detail, 16, "text")
    self.deathTitle:SetPoint("TOPLEFT", detail, "TOPLEFT", 16, -36)
    self.deathTitle:SetPoint("RIGHT", detail, "RIGHT", -16, 0)

    self.deathInfo = Theme:Text(detail, 12.5, "muted")
    self.deathInfo:SetPoint("TOPLEFT", self.deathTitle, "BOTTOMLEFT", 0, -8)
    self.deathInfo:SetPoint("RIGHT", detail, "RIGHT", -16, 0)
    self.deathInfo:SetJustifyH("LEFT")
    self.deathInfo:SetWordWrap(true)

    local lineTitle = Theme:Text(detail, 11, "muted")
    lineTitle:SetPoint("TOPLEFT", self.deathInfo, "BOTTOMLEFT", 0, -18)
    Theme:SetTrans(lineTitle, "LID_HCLINEAGE", true)
    self.lineageTitle = lineTitle

    self.lineageText = Theme:Text(detail, 12.5, "text")
    self.lineageText:SetPoint("TOPLEFT", lineTitle, "BOTTOMLEFT", 0, -6)
    self.lineageText:SetPoint("RIGHT", detail, "RIGHT", -16, 0)
    self.lineageText:SetJustifyH("LEFT")
    self.lineageText:SetWordWrap(true)

    local linkBtn = Members:CreateButton(detail, "LID_HCLINKSUCCESSOR", true)
    linkBtn:SetPoint("TOPLEFT", self.lineageText, "BOTTOMLEFT", 0, -12)
    linkBtn:SetWidth(180)
    linkBtn:SetScript("OnClick", function(sel) self:OpenSuccessorMenu(sel) end)
    self.linkSuccessorBtn = linkBtn

    self.deathDetailEmpty = Theme:Text(detail, 12, "muted")
    self.deathDetailEmpty:SetPoint("TOPLEFT", detail, "TOPLEFT", 16, -42)
    self.deathDetailEmpty:SetPoint("RIGHT", detail, "RIGHT", -16, 0)
    Theme:SetTrans(self.deathDetailEmpty, "LID_HCDEATHSELECT")
end

function Page:OpenSuccessorMenu(button)
    local store = Hardcore:GetStore()
    local death = store and Hardcore.selectedDeath and store.deaths[Hardcore.selectedDeath]
    if not death then return end
    local options = {{value = "", label = GuildHelper:Trans("LID_NONE")}}
    local seen = {}
    for _, member in ipairs(Members.list or {}) do
        local name = member.short or member.name
        if name and Hardcore:MemberKey(name) ~= Hardcore:MemberKey(death.name) and not seen[member.key] then
            seen[member.key] = true
            tinsert(options, {value = name, label = name .. " (Lvl " .. (member.level or 1) .. ")"})
        end
    end

    Members:OpenMenu(button, options, Hardcore:GetSuccessor(death.name) or "", function(value)
        Hardcore:LinkSuccessor(death.name, value)
        self:RefreshGraveyard()
    end)
end

function Page:GetDeathRow(index)
    local row = self.deathRows[index]
    if row then return row end
    row = CreateFrame("Button", nil, self.deathBody)
    row:SetPoint("TOPLEFT", self.deathBody, "TOPLEFT", 0, -(index - 1) * self.DEATHROW)
    row:SetPoint("TOPRIGHT", self.deathBody, "TOPRIGHT", 0, -(index - 1) * self.DEATHROW)
    row:SetHeight(self.DEATHROW - 4)
    row.selectedBg = Theme:Round(row, "rowSelected", 6)
    row.selectedBg:SetShown(false)
    row.hoverBg = Theme:Round(row, "rowHover", 6)
    row.hoverBg:SetShown(false)
    row.title = Theme:Text(row, 13, "text")
    row.title:SetPoint("TOPLEFT", row, "TOPLEFT", 10, -7)
    row.title:SetPoint("RIGHT", row, "RIGHT", -10, 0)
    row.sub = Theme:Text(row, 11, "muted")
    row.sub:SetPoint("TOPLEFT", row, "TOPLEFT", 10, -27)
    row.sub:SetPoint("RIGHT", row, "RIGHT", -10, 0)
    row:SetScript("OnEnter", function(sel) if sel.deathId ~= Hardcore.selectedDeath then sel.hoverBg:SetShown(true) end end)
    row:SetScript("OnLeave", function(sel) sel.hoverBg:SetShown(false) end)
    row:SetScript("OnClick", function(sel)
        Hardcore.selectedDeath = sel.deathId
        self:RefreshGraveyard()
    end)
    self.deathRows[index] = row

    return row
end

function Page:RefreshGraveyard()
    local deaths = Hardcore:GetDeaths(self.deathQuery)
    local selected
    for _, death in ipairs(deaths) do
        if death.id == Hardcore.selectedDeath then
            selected = death
            break
        end
    end

    if not selected then
        selected = deaths[1]
        Hardcore.selectedDeath = selected and selected.id or nil
    end

    for index, death in ipairs(deaths) do
        local row = self:GetDeathRow(index)
        row.deathId = death.id
        local sf = death.selfFound and ("|cff66ccff[" .. GuildHelper:Trans("LID_HCSFSHORT") .. "]|r ") or ""
        row.title:SetText("† " .. sf .. self:ColorName(death.name, death.class) .. "  |cff999999Lvl " .. (death.level or 1) .. "|r")
        local info = (death.zone ~= "" and death.zone or "?")
        if death.killer and death.killer ~= "" then info = info .. " · " .. death.killer end
        row.sub:SetText(info .. " · " .. date("%d.%m.%Y", death.time or 0))
        row.selectedBg:SetShown(death.id == Hardcore.selectedDeath)
        row.hoverBg:SetShown(false)
        row:Show()
    end

    for index = #deaths + 1, #self.deathRows do self.deathRows[index]:Hide() end
    self.deathBody:SetHeight(max(1, #deaths * self.DEATHROW))
    self.deathEmpty:SetShown(#deaths == 0)

    local stats = Hardcore:GetDeathStats()
    local statLines = {format(GuildHelper:Trans("LID_HCSTATSUMMARY"), stats.total, stats.avgLevel)}
    if #stats.zones > 0 then
        local topZ = {}
        for i = 1, min(3, #stats.zones) do tinsert(topZ, stats.zones[i].name .. " (" .. stats.zones[i].count .. ")") end
        tinsert(statLines, GuildHelper:Trans("LID_HCDEADLIESTZONES") .. ": " .. table.concat(topZ, ", "))
    end

    if #stats.killers > 0 then
        local topK = {}
        for i = 1, min(3, #stats.killers) do tinsert(topK, stats.killers[i].name .. " (" .. stats.killers[i].count .. ")") end
        tinsert(statLines, GuildHelper:Trans("LID_HCDEADLIESTKILLERS") .. ": " .. table.concat(topK, ", "))
    end

    self.statsText:SetText(table.concat(statLines, "\n"))

    local has = selected ~= nil
    self.deathTitle:SetShown(has)
    self.deathInfo:SetShown(has)
    self.lineageTitle:SetShown(has)
    self.lineageText:SetShown(has)
    self.linkSuccessorBtn:SetShown(has)
    self.deathDetailEmpty:SetShown(not has)
    self.deathDeleteBtn:SetShown(has and (selected.test == true or GuildHelper:IsGuildOfficer()))
    if not has then return end

    local sf = selected.selfFound and ("|cff66ccff[" .. GuildHelper:Trans("LID_HCSFSHORT") .. "]|r ") or ""
    self.deathTitle:SetText("† " .. sf .. self:ColorName(selected.name, selected.class) .. " — " .. format(GuildHelper:Trans("LID_LEVELNUM"), selected.level or 1))
    local details = {
        GuildHelper:Trans("LID_ZONE") .. ": " .. (selected.zone ~= "" and selected.zone or "–"),
        GuildHelper:Trans("LID_HCKILLER") .. ": " .. (selected.killer ~= "" and selected.killer or "–"),
        GuildHelper:Trans("LID_HCSURVIVAL") .. ": " .. Hardcore:FormatPlayed(selected.played),
        date("%d.%m.%Y %H:%M", selected.time or 0)
    }
    self.deathInfo:SetText(table.concat(details, "\n"))

    local chain = Hardcore:GetLineageChain(selected.name)
    local chainParts = {}
    for _, node in ipairs(chain) do
        local label = format("#%d %s", node.life, node.name)
        if node.dead and node.death then label = label .. " †(" .. (node.death.level or 1) .. ")" end
        tinsert(chainParts, label)
    end

    self.lineageText:SetText(#chainParts > 0 and table.concat(chainParts, "  →  ") or "–")
end

function Page:BuildLockouts(parent)
    local view = CreateFrame("Frame", nil, parent)
    view:SetAllPoints(parent)
    view:Hide()
    self.views.lockouts = view

    local top = Dashboard:CreateCard(view, "LID_HCOWNLOCKOUTS")
    top:SetPoint("TOPLEFT", view, "TOPLEFT", 0, 0)
    top:SetPoint("TOPRIGHT", view, "TOPRIGHT", 0, 0)
    top:SetHeight(96)
    self.ownLockoutsText = Theme:Text(top, 12.5, "text")
    self.ownLockoutsText:SetPoint("TOPLEFT", top, "TOPLEFT", 16, -34)
    self.ownLockoutsText:SetPoint("BOTTOMRIGHT", top, "BOTTOMRIGHT", -16, 10)
    self.ownLockoutsText:SetJustifyH("LEFT")
    self.ownLockoutsText:SetJustifyV("TOP")
    self.ownLockoutsText:SetWordWrap(true)

    local bottom = Dashboard:CreateCard(view, "LID_HCGUILDLOCKOUTS")
    bottom:SetPoint("TOPLEFT", top, "BOTTOMLEFT", 0, -12)
    bottom:SetPoint("BOTTOMRIGHT", view, "BOTTOMRIGHT", 0, 0)

    local selectBtn = Members:CreateSelect(bottom, GuildHelper:Trans("LID_HCLOCKOUTPICK"))
    selectBtn:SetPoint("TOPRIGHT", bottom, "TOPRIGHT", -12, -8)
    selectBtn:SetScript("OnClick", function(sel) self:OpenDungeonLockoutMenu(sel) end)
    self.lockoutDungeonSelect = selectBtn

    self.lockoutSummary = Theme:Text(bottom, 12, "muted")
    self.lockoutSummary:SetPoint("TOPLEFT", bottom, "TOPLEFT", 16, -36)
    self.lockoutSummary:SetPoint("RIGHT", bottom, "RIGHT", -16, 0)

    local scroll, body = self:CreateScrollList(bottom, 60, 8)
    self.lockoutScroll, self.lockoutBody, self.lockoutRows = scroll, body, {}
end

function Page:GetLockoutDungeonOptions()
    local list = {{value = "", label = GuildHelper:Trans("LID_FBALL")}}
    local activities = Groups and Groups.GetModeActivities and Groups:GetModeActivities("L") or {}
    for _, opt in ipairs(activities) do
        if not opt.header and opt.label then
            tinsert(list, {value = opt.label, label = opt.label, mapID = opt.mapID, minLevel = opt.level, maxLevel = opt.maxLevel})
        end
    end

    return list
end

function Page:OpenDungeonLockoutMenu(button)
    local options = self:GetLockoutDungeonOptions()
    Members:OpenMenu(button, options, self.selectedDungeon and self.selectedDungeon.value or "", function(value)
        self.selectedDungeon = nil
        for _, opt in ipairs(options) do
            if opt.value == value and value ~= "" then
                self.selectedDungeon = opt
                break
            end
        end

        self:RefreshLockouts()
    end)
end

function Page:GetLockoutRow(index)
    local row = self.lockoutRows[index]
    if row then return row end
    row = CreateFrame("Button", nil, self.lockoutBody)
    row:SetPoint("TOPLEFT", self.lockoutBody, "TOPLEFT", 0, -(index - 1) * self.ROW)
    row:SetPoint("TOPRIGHT", self.lockoutBody, "TOPRIGHT", 0, -(index - 1) * self.ROW)
    row:SetHeight(self.ROW - 2)
    row.stripe = row:CreateTexture(nil, "BACKGROUND")
    row.stripe:SetAllPoints(row)
    row.stripe:SetColorTexture(0.5, 0.5, 0.5, 0.06)
    row.stripe:SetShown(index % 2 == 0)
    row.right = Theme:Text(row, 12, "muted")
    row.right:SetPoint("RIGHT", row, "RIGHT", -10, 0)
    row.right:SetJustifyH("RIGHT")
    row.left = Theme:Text(row, 12.5, "text")
    row.left:SetPoint("LEFT", row, "LEFT", 8, 0)
    row.left:SetPoint("RIGHT", row.right, "LEFT", -10, 0)
    row:SetScript("OnClick", function(sel) if sel.member then Members:Focus(sel.member) end end)
    self.lockoutRows[index] = row

    return row
end

function Page:RefreshLockouts()
    local ownList = Hardcore:GetMemberLockouts(Hardcore:OwnDisplayName())
    local now = Hardcore:Now()
    if #ownList == 0 then
        self.ownLockoutsText:SetText(GuildHelper:Trans("LID_HCLOCKOUTNONE"))
    else
        local parts = {}
        for _, item in ipairs(ownList) do
            tinsert(parts, format("%s (%s)", item.name, Hardcore:FormatRemaining(item.resetAt - now)))
        end

        self.ownLockoutsText:SetText(table.concat(parts, "  ·  "))
    end

    local chosen = self.selectedDungeon
    Members:SetPillText(self.lockoutDungeonSelect, chosen and chosen.label or GuildHelper:Trans("LID_HCLOCKOUTPICK"))
    local entries = {}
    if chosen then
        local free, locked = Hardcore:GetDungeonLockoutSummary(chosen.mapID, chosen.label, chosen.minLevel, chosen.maxLevel)
        self.lockoutSummary:SetText(format(GuildHelper:Trans("LID_HCLOCKOUTSUMMARY"), #free, #locked))
        for _, item in ipairs(free) do
            tinsert(entries, {
                member = item.member,
                left = Hardcore:SelfFoundTag(item.member) .. self:ColorName(item.member.short, item.member.classFile) .. "  |cff999999Lvl " .. item.member.level .. "|r",
                right = Theme:GetHex("online") .. GuildHelper:Trans("LID_HCLOCKOUTFREE") .. "|r"
            })
        end

        for _, item in ipairs(locked) do
            tinsert(entries, {
                member = item.member,
                left = Hardcore:SelfFoundTag(item.member) .. self:ColorName(item.member.short, item.member.classFile) .. "  |cff999999Lvl " .. item.member.level .. "|r",
                right = "|cffff6666" .. GuildHelper:Trans("LID_HCLOCKOUTLOCKED") .. " (" .. Hardcore:FormatRemaining(item.info.resetAt - now) .. ")|r"
            })
        end
    else
        local count = 0
        for _, member in ipairs(Members.list or {}) do
            if member.online and (member.level or 0) < 60 then
                local list = Hardcore:GetMemberLockouts(member)
                if #list > 0 then
                    count = count + 1
                    local names = {}
                    for _, item in ipairs(list) do
                        tinsert(names, item.name .. " (" .. Hardcore:FormatRemaining(item.resetAt - now) .. ")")
                    end

                    tinsert(entries, {
                        member = member,
                        left = Hardcore:SelfFoundTag(member) .. self:ColorName(member.short, member.classFile) .. "  |cff999999Lvl " .. member.level .. "|r",
                        right = table.concat(names, ", ")
                    })
                end
            end
        end

        self.lockoutSummary:SetText(format(GuildHelper:Trans("LID_HCLOCKOUTACTIVE"), count))
    end

    for index, item in ipairs(entries) do
        local row = self:GetLockoutRow(index)
        row.member = item.member
        row.left:SetText(item.left)
        row.right:SetText(item.right)
        row:Show()
    end

    for index = #entries + 1, #self.lockoutRows do
        self.lockoutRows[index].member = nil
        self.lockoutRows[index]:Hide()
    end

    self.lockoutBody:SetHeight(max(1, #entries * self.ROW))
end

function Page:BuildSOS(parent)
    local view = CreateFrame("Frame", nil, parent)
    view:SetAllPoints(parent)
    view:Hide()
    self.views.sos = view

    local actionCard = Dashboard:CreateCard(view, "LID_HCSOSACTIONS")
    actionCard:SetPoint("TOPLEFT", view, "TOPLEFT", 0, 0)
    actionCard:SetPoint("TOPRIGHT", view, "TOPRIGHT", 0, 0)
    actionCard:SetHeight(98)

    local noteBox = Groups:CreateBox(actionCard, 60)
    noteBox:SetPoint("TOPLEFT", actionCard, "TOPLEFT", 14, -34)
    noteBox:SetPoint("TOPRIGHT", actionCard, "TOPRIGHT", -14, -34)
    noteBox:SetHeight(26)
    local ph = Theme:Text(noteBox, 11.5, "muted")
    ph:SetPoint("LEFT", noteBox, "LEFT", Theme:IsNative() and 6 or 9, 0)
    Theme:SetTrans(ph, "LID_HCSOSNOTE")
    noteBox:SetScript("OnTextChanged", function(sel) ph:SetShown((sel:GetText() or "") == "") end)
    self.sosNoteBox = noteBox

    local sosBtn = Members:CreateButton(actionCard, "LID_HCSOSBUTTON", true)
    sosBtn:SetPoint("TOPLEFT", noteBox, "BOTTOMLEFT", 0, -6)
    sosBtn:SetWidth(150)
    sosBtn:SetScript("OnClick", function()
        if Hardcore:SendSOS(noteBox:GetText(), "S") then
            noteBox:SetText("")
            noteBox:ClearFocus()
        end
    end)

    local escortBtn = Members:CreateButton(actionCard, "LID_HCESCORTBUTTON")
    escortBtn:SetPoint("LEFT", sosBtn, "RIGHT", 8, 0)
    escortBtn:SetWidth(160)
    escortBtn:SetScript("OnClick", function()
        if Hardcore:SendSOS(noteBox:GetText(), "E") then
            noteBox:SetText("")
            noteBox:ClearFocus()
        end
    end)

    local cancelBtn = Members:CreateButton(actionCard, "LID_FBCANCEL")
    cancelBtn:SetPoint("LEFT", escortBtn, "RIGHT", 8, 0)
    cancelBtn:SetWidth(100)
    cancelBtn:SetScript("OnClick", function() Hardcore:CancelSOS() end)
    self.sosCancelBtn = cancelBtn

    local left = Dashboard:CreateCard(view, "LID_HCSOSACTIVE")
    left:SetPoint("TOPLEFT", actionCard, "BOTTOMLEFT", 0, -12)
    left:SetPoint("BOTTOMRIGHT", view, "BOTTOM", -6, 0)
    self.sosScroll, self.sosBody = self:CreateScrollList(left, 34, 8)
    self.sosRows = {}
    self.sosEmpty = Theme:Text(left, 12, "muted")
    self.sosEmpty:SetPoint("TOPLEFT", left, "TOPLEFT", 14, -42)
    Theme:SetTrans(self.sosEmpty, "LID_HCSOSNONE")

    local right = Dashboard:CreateCard(view, "LID_HCNEARBY")
    right:SetPoint("TOPLEFT", actionCard, "BOTTOM", 6, -12)
    right:SetPoint("BOTTOMRIGHT", view, "BOTTOMRIGHT", 0, 0)
    self.nearbyTitle = right.title
    self.nearbyScroll, self.nearbyBody = self:CreateScrollList(right, 34, 8)
    self.nearbyRows = {}
    self.nearbyEmpty = Theme:Text(right, 12, "muted")
    self.nearbyEmpty:SetPoint("TOPLEFT", right, "TOPLEFT", 14, -42)
    Theme:SetTrans(self.nearbyEmpty, "LID_HCNEARBYNONE")
end

function Page:GetSOSRow(index)
    local row = self.sosRows[index]
    if row then return row end
    row = CreateFrame("Frame", nil, self.sosBody)
    row:SetPoint("TOPLEFT", self.sosBody, "TOPLEFT", 0, -(index - 1) * 52)
    row:SetPoint("TOPRIGHT", self.sosBody, "TOPRIGHT", 0, -(index - 1) * 52)
    row:SetHeight(48)
    Theme:Panel(row, "control", "border", 6)
    row.invite = Members:CreateButton(row, "LID_INVITE")
    row.invite:SetPoint("RIGHT", row, "RIGHT", -8, 0)
    row.invite:SetSize(84, 24)
    row.invite:SetScript("OnClick", function() if row.playerName then Members:InviteName(row.playerName) end end)
    row.text = Theme:Text(row, 12, "text")
    row.text:SetPoint("TOPLEFT", row, "TOPLEFT", 10, -6)
    row.text:SetPoint("BOTTOMRIGHT", row.invite, "BOTTOMLEFT", -8, 6)
    row.text:SetJustifyH("LEFT")
    row.text:SetJustifyV("MIDDLE")
    row.text:SetWordWrap(true)
    self.sosRows[index] = row

    return row
end

function Page:GetNearbyRow(index)
    local row = self.nearbyRows[index]
    if row then return row end
    row = CreateFrame("Button", nil, self.nearbyBody)
    row:SetPoint("TOPLEFT", self.nearbyBody, "TOPLEFT", 0, -(index - 1) * self.ROW)
    row:SetPoint("TOPRIGHT", self.nearbyBody, "TOPRIGHT", 0, -(index - 1) * self.ROW)
    row:SetHeight(self.ROW - 2)
    row.hoverBg = Theme:Round(row, "rowHover", 5)
    row.hoverBg:SetShown(false)
    row.right = Theme:Text(row, 11.5, "muted")
    row.right:SetPoint("RIGHT", row, "RIGHT", -10, 0)
    row.left = Theme:Text(row, 12.5, "text")
    row.left:SetPoint("LEFT", row, "LEFT", 8, 0)
    row.left:SetPoint("RIGHT", row.right, "LEFT", -8, 0)
    row:SetScript("OnEnter", function(sel) sel.hoverBg:SetShown(true) end)
    row:SetScript("OnLeave", function(sel) sel.hoverBg:SetShown(false) end)
    row:SetScript("OnClick", function(sel) if sel.member then Members:Focus(sel.member) end end)
    self.nearbyRows[index] = row

    return row
end

function Page:RefreshSOS()
    local ownKey = Hardcore:OwnKey()
    self.sosCancelBtn:SetShown(ownKey ~= nil and Hardcore.sos[ownKey] ~= nil)
    local alerts = Hardcore:GetActiveSOS()
    for index, alert in ipairs(alerts) do
        local row = self:GetSOSRow(index)
        row.playerName = alert.name
        local tag = alert.kind == "E" and "|cff66ccff[" .. GuildHelper:Trans("LID_HCESCORTTAG") .. "]|r " or "|cffff4444[SOS]|r "
        local line1 = tag .. self:ColorName(alert.name, alert.class) .. format(" (Lvl %d · %d%% HP) — %s", alert.level or 1, alert.hpPct or 100, alert.zone or "")
        if alert.note and alert.note ~= "" then line1 = line1 .. "\n|cffcccccc" .. alert.note .. "|r" end
        row.text:SetText(line1)
        row.invite:SetShown(alert.key ~= ownKey)
        row:Show()
    end

    for index = #alerts + 1, #self.sosRows do self.sosRows[index]:Hide() end
    self.sosBody:SetHeight(max(1, #alerts * 52))
    self.sosEmpty:SetShown(#alerts == 0)

    local nearby, zone = Hardcore:GetNearbyGuildies()
    if zone ~= "" then
        self.nearbyTitle:SetText(strupper(GuildHelper:Trans("LID_HCNEARBY") .. " — " .. zone))
    end

    for index, member in ipairs(nearby) do
        local row = self:GetNearbyRow(index)
        row.member = member
        row.left:SetText(Hardcore:SelfFoundTag(member) .. self:ColorName(member.short, member.classFile))
        row.right:SetText(format(GuildHelper:Trans("LID_LEVELNUM"), member.level or 1))
        row.hoverBg:SetShown(false)
        row:Show()
    end

    for index = #nearby + 1, #self.nearbyRows do
        self.nearbyRows[index].member = nil
        self.nearbyRows[index]:Hide()
    end

    self.nearbyBody:SetHeight(max(1, #nearby * self.ROW))
    self.nearbyEmpty:SetShown(#nearby == 0)
end

function Page:BuildRace(parent)
    local view = CreateFrame("Frame", nil, parent)
    view:SetAllPoints(parent)
    view:Hide()
    self.views.race = view

    local msCard = Dashboard:CreateCard(view, "LID_HCMILESTONES")
    msCard:SetPoint("TOPLEFT", view, "TOPLEFT", 0, 0)
    msCard:SetPoint("TOPRIGHT", view, "TOPRIGHT", 0, 0)
    msCard:SetHeight(110)
    self.milestonesText = Theme:Text(msCard, 12.5, "text")
    self.milestonesText:SetPoint("TOPLEFT", msCard, "TOPLEFT", 16, -34)
    self.milestonesText:SetPoint("BOTTOMRIGHT", msCard, "BOTTOMRIGHT", -16, 10)
    self.milestonesText:SetJustifyH("LEFT")
    self.milestonesText:SetJustifyV("TOP")
    self.milestonesText:SetWordWrap(true)

    local board = Dashboard:CreateCard(view, "LID_HCRACE")
    board:SetPoint("TOPLEFT", msCard, "BOTTOMLEFT", 0, -12)
    board:SetPoint("BOTTOMRIGHT", view, "BOTTOMRIGHT", 0, 0)

    local search = Groups:CreateBox(board, 50)
    search:SetPoint("TOPLEFT", board, "TOPLEFT", 12, -32)
    search:SetSize(220, 26)
    local ph = Theme:Text(search, 11.5, "muted")
    ph:SetPoint("LEFT", search, "LEFT", Theme:IsNative() and 6 or 9, 0)
    Theme:SetTrans(ph, "LID_RAIDHISTATTENDSEARCH")
    search:SetScript("OnTextChanged", function(sel)
        local text = sel:GetText() or ""
        ph:SetShown(text == "")
        if self.raceQuery == text then return end
        self.raceQuery = text
        self:RefreshRace()
    end)
    self.raceSearch = search

    local sfCheck = GuildHelper.Settings:CreateCheck(board)
    sfCheck:SetPoint("LEFT", search, "RIGHT", 14, 0)
    local sfLabel = Theme:Text(board, 12.5, "text")
    sfLabel:SetPoint("LEFT", sfCheck, "RIGHT", 6, 0)
    Theme:SetTrans(sfLabel, "LID_HCSFONLY")
    sfCheck:SetScript("OnClick", function(btn)
        if not Theme:IsNative() then btn:SetChecked(not btn:GetChecked()) end
        self.raceOnlySF = btn:GetChecked()
        self:RefreshRace()
    end)
    self.raceSFCheck = sfCheck

    self.raceScroll, self.raceBody = self:CreateScrollList(board, 64, 8)
    self.raceRows = {}
end

function Page:GetRaceRow(index)
    local row = self.raceRows[index]
    if row then return row end
    row = CreateFrame("Button", nil, self.raceBody)
    row:SetPoint("TOPLEFT", self.raceBody, "TOPLEFT", 0, -(index - 1) * self.ROW)
    row:SetPoint("TOPRIGHT", self.raceBody, "TOPRIGHT", 0, -(index - 1) * self.ROW)
    row:SetHeight(self.ROW - 2)
    row.stripe = row:CreateTexture(nil, "BACKGROUND")
    row.stripe:SetAllPoints(row)
    row.stripe:SetColorTexture(0.5, 0.5, 0.5, 0.06)
    row.stripe:SetShown(index % 2 == 0)
    row.hoverBg = Theme:Round(row, "rowHover", 5)
    row.hoverBg:SetShown(false)
    row.zone = Theme:Text(row, 11.5, "muted")
    row.zone:SetPoint("RIGHT", row, "RIGHT", -10, 0)
    row.zone:SetWidth(180)
    row.zone:SetJustifyH("RIGHT")
    row.level = Theme:Text(row, 12.5, "accent")
    row.level:SetPoint("RIGHT", row.zone, "LEFT", -12, 0)
    row.level:SetWidth(64)
    row.level:SetJustifyH("RIGHT")
    row.name = Theme:Text(row, 12.5, "text")
    row.name:SetPoint("LEFT", row, "LEFT", 8, 0)
    row.name:SetPoint("RIGHT", row.level, "LEFT", -10, 0)
    row:SetScript("OnEnter", function(sel) sel.hoverBg:SetShown(true) end)
    row:SetScript("OnLeave", function(sel) sel.hoverBg:SetShown(false) end)
    row:SetScript("OnClick", function(sel) if sel.member then Members:Focus(sel.member) end end)
    self.raceRows[index] = row

    return row
end

function Page:RefreshRace()
    local store = Hardcore:GetStore()
    local ms = store and store.milestones or {}
    local lines = {}
    local order = {
        {key = "L60", label = "LID_HCFIRST60"},
        {key = "SF60", label = "LID_HCFIRSTSF60"},
        {key = "L50", label = "LID_HCFIRST50"},
        {key = "L40", label = "LID_HCFIRST40"},
        {key = "L30", label = "LID_HCFIRST30"},
        {key = "L20", label = "LID_HCFIRST20"}
    }
    for _, item in ipairs(order) do
        local entry = ms[item.key]
        if entry then
            tinsert(lines, GuildHelper:Trans(item.label) .. ": " .. self:ColorName(entry.name, entry.class) .. "  |cff888888(" .. date("%d.%m.%Y", entry.time or 0) .. ")|r")
        end
    end

    self.milestonesText:SetText(#lines > 0 and table.concat(lines, "   ·   ") or GuildHelper:Trans("LID_HCMILESTONESNONE"))

    local list = Hardcore:GetRaceLeaderboard(self.raceOnlySF, self.raceQuery)
    for index, entry in ipairs(list) do
        local row = self:GetRaceRow(index)
        row.member = entry.member
        local sf = entry.selfFound and ("|cff66ccff[" .. GuildHelper:Trans("LID_HCSFSHORT") .. "]|r ") or ""
        local life = entry.life > 1 and (" |cff888888(" .. format(GuildHelper:Trans("LID_HCLIFENUM"), entry.life) .. ")|r") or ""
        row.name:SetText(format("#%d  %s%s%s", index, sf, self:ColorName(entry.name, entry.class), life))
        row.level:SetText(format(GuildHelper:Trans("LID_LEVELNUM"), entry.level))
        row.zone:SetText(entry.online and (entry.zone ~= "" and entry.zone or GuildHelper:Trans("LID_ONLINE")) or GuildHelper:Trans("LID_GROUPOFFLINE"))
        row.hoverBg:SetShown(false)
        row:Show()
    end

    for index = #list + 1, #self.raceRows do
        self.raceRows[index].member = nil
        self.raceRows[index]:Hide()
    end

    self.raceBody:SetHeight(max(1, #list * self.ROW))
end

function Page:Build(content)
    self.content = content
    self.views = {}
    self.tabPills = {}
    local title = Window:CreatePageTitle(content, "LID_HARDCORE")
    local prev = title
    for index, tab in ipairs(self.TABS) do
        local pill = Members:CreatePill(content, GuildHelper:Trans(tab.label))
        pill.tabKey = tab.key
        pill.labelKey = tab.label
        pill:SetPoint("LEFT", prev, "RIGHT", index == 1 and 20 or 6, 0)
        pill:SetScript("OnClick", function()
            self.tab = tab.key
            self:Refresh()
        end)
        self.tabPills[tab.key] = pill
        prev = pill
    end

    local body = CreateFrame("Frame", nil, content)
    body:SetPoint("TOPLEFT", content, "TOPLEFT", Window.PADDING, -72)
    body:SetPoint("BOTTOMRIGHT", content, "BOTTOMRIGHT", -Window.MARGIN, 12)
    self.body = body

    self:BuildGraveyard(body)
    self:BuildLockouts(body)
    self:BuildSOS(body)
    self:BuildRace(body)

    content.OnPageShow = function()
        Hardcore:RequestSync()
        Hardcore:ScanOwnLockouts(false)
        Page:Refresh()
    end
    content.OnPageHide = function()
        if Page.deathSearch then Page.deathSearch:ClearFocus() end
        if Page.sosNoteBox then Page.sosNoteBox:ClearFocus() end
        if Page.raceSearch then Page.raceSearch:ClearFocus() end
    end
    self:Refresh()
end

function Page:Refresh()
    if not self.content or not self.content:IsVisible() then return end
    for key, pill in pairs(self.tabPills or {}) do
        Members:SetPillText(pill, GuildHelper:Trans(pill.labelKey))
        Members:SetPillActive(pill, self.tab == key)
    end

    for key, view in pairs(self.views or {}) do
        view:SetShown(key == self.tab)
    end

    if self.tab == "graveyard" then
        self:RefreshGraveyard()
    elseif self.tab == "lockouts" then
        self:RefreshLockouts()
    elseif self.tab == "sos" then
        self:RefreshSOS()
    elseif self.tab == "race" then
        self:RefreshRace()
    end
end

Window:SetPageBuilder("hardcore", function(content) Page:Build(content) end)
Window:OnRebuild(function() Page.content = nil end)
Theme:OnRefresh(function() Page:Refresh() end)
