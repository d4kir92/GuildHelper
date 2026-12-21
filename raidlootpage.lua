local _, GuildHelper = ...
local RaidLoot = GuildHelper.RaidLoot
local Theme = GuildHelper.Theme
local Members = GuildHelper.Members
local Groups = GuildHelper.Groups
local Dashboard = GuildHelper.Dashboard
local Window = GuildHelper.Window

function RaidLoot:CreateScrollCard(parent, titleKey)
    local card = Dashboard:CreateCard(parent, titleKey)
    local scroll = CreateFrame("ScrollFrame", nil, card)
    scroll:SetPoint("TOPLEFT", card, "TOPLEFT", 10, -40)
    scroll:SetPoint("BOTTOMRIGHT", card, "BOTTOMRIGHT", -12, 10)
    local body = CreateFrame("Frame", nil, scroll)
    body:SetSize(300, 1)
    scroll:SetScrollChild(body)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(sel, delta)
        sel:SetVerticalScroll(min(max(sel:GetVerticalScroll() - delta * 30, 0), sel:GetVerticalScrollRange()))
    end)
    scroll:SetScript("OnSizeChanged", function(_, width) body:SetWidth(max(1, width)) end)
    if GuildHelper.Feedback and GuildHelper.Feedback.AddThumb then GuildHelper.Feedback:AddThumb(scroll, 2) end
    card.scroll = scroll
    card.body = body
    card.rows = {}

    return card
end

function RaidLoot:Build(parent)
    if self.panel and self.panel:GetParent() == parent then return end
    local panel = CreateFrame("Frame", nil, parent)
    panel:SetPoint("TOPLEFT", parent, "TOPLEFT", Window.PADDING, -110)
    panel:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -Window.MARGIN, Members.BOTTOM)
    self.panel = panel
    self.backRaidBtn = Members:CreatePill(panel, GuildHelper:Trans("LID_RAIDLOOTBACK"))
    self.backRaidBtn:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, 0)
    self.backRaidBtn:SetScript("OnClick", function() self:ReturnToPlannedRaid() end)
    self.backRaidBtn:Hide()
    self.subPills = {}
    self.subTabDefs = {
        {value = "sr", label = "LID_RAIDLOOTSR"},
        {value = "roll", label = "LID_RAIDLOOTROLL"},
        {value = "check", label = "LID_RAIDLOOTCHECK"},
    }
    for _, tab in ipairs(self.subTabDefs) do
        local pill = Members:CreatePill(panel, GuildHelper:Trans(tab.label))
        pill:SetScript("OnClick", function()
            self.subTab = tab.value
            self:Refresh()
        end)
        self.subPills[tab.value] = pill
    end
    self.manageSRBtn = Members:CreatePill(panel, GuildHelper:Trans("LID_RAIDLOOTDISABLE"))
    self.manageSRBtn:SetPoint("TOPRIGHT", panel, "TOPRIGHT", 0, 0)
    self.manageSRBtn:SetScript("OnClick", function()
        if GuildHelper.Window then GuildHelper.Window:SelectPage("management") end
    end)
    self.manageSRBtn:HookScript("OnEnter", function(sel)
        GameTooltip:SetOwner(sel, "ANCHOR_TOP")
        GameTooltip:SetText(GuildHelper:Trans("LID_RAIDLOOTDISABLE"), 1, 1, 1)
        GameTooltip:AddLine(GuildHelper:Trans("LID_RAIDLOOTDISABLETIP"), 0.8, 0.8, 0.8, true)
        GameTooltip:Show()
    end)
    self.manageSRBtn:HookScript("OnLeave", function() GameTooltip:Hide() end)
    self.manageSRBtn:Hide()

    self:BuildSRTab(panel)
    self:BuildRollTab(panel)
    self:BuildCheckTab(panel)
    panel:Hide()
end

function RaidLoot:BuildSRTab(panel)
    local view = CreateFrame("Frame", nil, panel)
    view:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, -36)
    view:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", 0, 0)
    self.srView = view

    local bar = CreateFrame("Frame", nil, view)
    bar:SetPoint("TOPLEFT", view, "TOPLEFT", 0, 0)
    bar:SetPoint("TOPRIGHT", view, "TOPRIGHT", 0, 0)
    bar:SetHeight(76)
    Theme:Panel(bar, "panel", "border", 8)

    self.raidSelect = Members:CreateSelect(bar, "")
    self.raidSelect:SetPoint("TOPLEFT", bar, "TOPLEFT", 12, -8)
    self.raidSelect:SetScript("OnClick", function(button)
        Members:OpenMenu(button, self:GetRaidChoices(), self.selectedRaid, function(value)
            self.selectedRaid = value
            self:Refresh()
        end)
    end)

    self.limitSelect = Members:CreateSelect(bar, "")
    self.limitSelect:SetPoint("LEFT", self.raidSelect, "RIGHT", 8, 0)
    self.limitSelect:SetScript("OnClick", function(button)
        if not GuildHelper:IsGuildOfficer() then return end
        local list = self:GetRaidList(self.selectedRaid, true)
        local opts = {
            {value = 1, label = "SR: 1"},
            {value = 2, label = "SR: 2"},
            {value = 3, label = "SR: 3"},
        }
        Members:OpenMenu(button, opts, list and list.limit or 1, function(value)
            self:SetRaidConfig(self.selectedRaid, value, list and list.locked)
        end)
    end)

    self.lockBtn = Members:CreatePill(bar, "")
    self.lockBtn:SetPoint("LEFT", self.limitSelect, "RIGHT", 8, 0)
    self.lockBtn:SetScript("OnClick", function()
        local list = self:GetRaidList(self.selectedRaid, true)
        if list then self:SetRaidConfig(self.selectedRaid, list.limit, not list.locked) end
    end)

    self.clearSRBtn = Members:CreateButton(bar, "LID_RAIDLOOTCLEAR")
    self.clearSRBtn:SetSize(96, 26)
    self.clearSRBtn:SetPoint("TOPRIGHT", bar, "TOPRIGHT", -12, -8)
    self.clearSRBtn:SetScript("OnClick", function() self:ClearRaidSR(self.selectedRaid) end)

    self.srBox = Groups:CreateBox(bar, 120)
    self.srBox:SetPoint("TOPLEFT", bar, "TOPLEFT", 12, -42)
    self.srBox:SetPoint("RIGHT", bar, "RIGHT", -132, 0)
    self.srPlaceholder = Theme:Text(self.srBox, 12.5, "muted")
    self.srPlaceholder:SetPoint("LEFT", self.srBox, "LEFT", Theme:IsNative() and 2 or 8, 0)
    Theme:SetTrans(self.srPlaceholder, "LID_RAIDLOOTITEMHINT")
    self.srBox:SetScript("OnTextChanged", function(box)
        self.srPlaceholder:SetShown((box:GetText() or "") == "")
    end)
    local function doAdd()
        local ok, err = self:AddSoftReserve(self.selectedRaid, self.srBox:GetText())
        if ok then
            self.srBox:SetText("")
            self.srBox:ClearFocus()
        elseif err and UIErrorsFrame then
            UIErrorsFrame:AddMessage(GuildHelper:Trans(err), 1, 0.3, 0.3)
        end
    end
    self.srBox:SetScript("OnEnterPressed", doAdd)

    self.srAddBtn = Members:CreateButton(bar, "LID_RAIDLOOTRESERVE", true)
    self.srAddBtn:SetSize(112, 26)
    self.srAddBtn:SetPoint("LEFT", self.srBox, "RIGHT", 8, 0)
    self.srAddBtn:SetScript("OnClick", doAdd)

    self.srCard = self:CreateScrollCard(view, "LID_RAIDLOOTSR")
    self.srCard:SetPoint("TOPLEFT", bar, "BOTTOMLEFT", 0, -10)
    self.srCard:SetPoint("BOTTOMRIGHT", view, "BOTTOMRIGHT", 0, 0)
    self.srEmpty = Theme:Text(self.srCard, 12.5, "muted")
    self.srEmpty:SetPoint("TOPLEFT", self.srCard, "TOPLEFT", 14, -44)
    Theme:SetTrans(self.srEmpty, "LID_RAIDLOOTEMPTY")
end

function RaidLoot:BuildRollTab(panel)
    local view = CreateFrame("Frame", nil, panel)
    view:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, -36)
    view:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", 0, 0)
    self.rollView = view

    local bar = CreateFrame("Frame", nil, view)
    bar:SetPoint("TOPLEFT", view, "TOPLEFT", 0, 0)
    bar:SetPoint("TOPRIGHT", view, "TOPRIGHT", 0, 0)
    bar:SetHeight(76)
    Theme:Panel(bar, "panel", "border", 8)

    self.rollBox = Groups:CreateBox(bar, 120)
    self.rollBox:SetPoint("TOPLEFT", bar, "TOPLEFT", 12, -10)
    self.rollBox:SetPoint("RIGHT", bar, "RIGHT", -240, 0)
    self.rollPlaceholder = Theme:Text(self.rollBox, 12.5, "muted")
    self.rollPlaceholder:SetPoint("LEFT", self.rollBox, "LEFT", Theme:IsNative() and 2 or 8, 0)
    Theme:SetTrans(self.rollPlaceholder, "LID_RAIDLOOTITEMHINT")
    self.rollBox:SetScript("OnTextChanged", function(box)
        self.rollPlaceholder:SetShown((box:GetText() or "") == "")
    end)

    self.rollMode = "SR"
    self.rollModePill = Members:CreateSelect(bar, "SR")
    self.rollModePill:SetPoint("LEFT", self.rollBox, "RIGHT", 8, 0)
    self.rollModePill:SetScript("OnClick", function(button)
        local opts = {}
        if self:IsSoftReserveEnabled() then
            tinsert(opts, {value = "SR", label = "SR / MS"})
        end
        tinsert(opts, {value = "MS", label = "MS (1-100)"})
        tinsert(opts, {value = "OS", label = "OS (1-99)"})
        Members:OpenMenu(button, opts, self.rollMode, function(value)
            self.rollMode = value
            self:Refresh()
        end)
    end)

    self.rollStartBtn = Members:CreateButton(bar, "LID_RAIDLOOTSTARTROLL", true)
    self.rollStartBtn:SetSize(110, 26)
    self.rollStartBtn:SetPoint("TOPRIGHT", bar, "TOPRIGHT", -12, -10)
    self.rollStartBtn:SetScript("OnClick", function()
        if self:StartRoll(self.rollBox:GetText(), self.rollMode, self.ROLLDEFAULTSEC) then
            self.rollBox:ClearFocus()
        end
    end)

    local function bindTip(btn, titleKey, descKey)
        btn:HookScript("OnEnter", function(sel)
            GameTooltip:SetOwner(sel, "ANCHOR_CURSOR")
            GameTooltip:SetText(GuildHelper:Trans(titleKey), 1, 1, 1)
            GameTooltip:AddLine(GuildHelper:Trans(descKey), 0.8, 0.8, 0.8, true)
            GameTooltip:Show()
        end)
        btn:HookScript("OnLeave", function() GameTooltip:Hide() end)
    end

    self.announceWinBtn = Members:CreateButton(bar, "LID_RAIDLOOTANNOUNCEWIN", true)
    self.announceWinBtn:SetSize(160, 26)
    self.announceWinBtn:SetPoint("TOPLEFT", bar, "TOPLEFT", 12, -44)
    self.announceWinBtn:SetScript("OnClick", function() self:AnnounceWinner(false) end)
    bindTip(self.announceWinBtn, "LID_RAIDLOOTANNOUNCEWIN", "LID_RAIDLOOTANNOUNCEWINTIP")

    self.announceP1Btn = Members:CreateButton(bar, "LID_RAIDLOOTANNOUNCEP1")
    self.announceP1Btn:SetSize(160, 26)
    self.announceP1Btn:SetPoint("LEFT", self.announceWinBtn, "RIGHT", 8, 0)
    self.announceP1Btn:SetScript("OnClick", function() self:AnnounceWinner(true) end)
    bindTip(self.announceP1Btn, "LID_RAIDLOOTANNOUNCEP1", "LID_RAIDLOOTANNOUNCEP1TIP")

    self.clearRollBtn = Members:CreateButton(bar, "LID_RAIDLOOTCLEAR")
    self.clearRollBtn:SetSize(90, 26)
    self.clearRollBtn:SetPoint("LEFT", self.announceP1Btn, "RIGHT", 8, 0)
    self.clearRollBtn:SetScript("OnClick", function() self:ClearRoll() end)

    self.resetP1Btn = Members:CreateButton(bar, "LID_RAIDLOOTRESETP1")
    self.resetP1Btn:SetSize(110, 26)
    self.resetP1Btn:SetPoint("TOPRIGHT", bar, "TOPRIGHT", -12, -44)
    self.resetP1Btn:SetScript("OnClick", function() self:ResetPlusOne(false) end)
    bindTip(self.resetP1Btn, "LID_RAIDLOOTRESETP1", "LID_RAIDLOOTRESETP1TIP")
    bindTip(self.rollModePill, "LID_RAIDLOOTROLL", "LID_RAIDLOOTMODETIP")

    self.rollCard = self:CreateScrollCard(view, "LID_RAIDLOOTROLL")
    self.rollCard:SetPoint("TOPLEFT", bar, "BOTTOMLEFT", 0, -10)
    self.rollCard:SetPoint("BOTTOMRIGHT", view, "BOTTOMRIGHT", 0, 0)
    self.rollHeader = Theme:Text(self.rollCard, 13, "text")
    self.rollHeader:SetPoint("TOPLEFT", self.rollCard, "TOPLEFT", 14, -38)
    self.rollCard.scroll:SetPoint("TOPLEFT", self.rollCard, "TOPLEFT", 10, -64)
end

function RaidLoot:BuildCheckTab(panel)
    local view = CreateFrame("Frame", nil, panel)
    view:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, -36)
    view:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", 0, 0)
    self.checkView = view

    self.runCheckBtn = Members:CreateButton(view, "LID_RAIDLOOTRUNCHECK", true)
    self.runCheckBtn:SetSize(156, 26)
    self.runCheckBtn:SetPoint("TOPLEFT", view, "TOPLEFT", 0, 0)
    self.runCheckBtn:SetScript("OnClick", function() self:RunRaidCheck() end)

    self.checkHint = Theme:Text(view, 12, "muted")
    self.checkHint:SetPoint("LEFT", self.runCheckBtn, "RIGHT", 12, 0)
    self.checkHint:SetPoint("RIGHT", view, "RIGHT", -8, 0)
    self.checkHint:SetJustifyH("LEFT")
    Theme:SetTrans(self.checkHint, "LID_RAIDLOOTCHECKHINT")

    self.checkCard = self:CreateScrollCard(view, "LID_RAIDLOOTCHECK")
    self.checkCard:SetPoint("TOPLEFT", view, "TOPLEFT", 0, -36)
    self.checkCard:SetPoint("BOTTOMRIGHT", view, "BOTTOMRIGHT", 0, 0)
end

function RaidLoot:GetListRow(card, index)
    local row = card.rows[index]
    if row then return row end
    row = CreateFrame("Frame", nil, card.body)
    row:SetHeight(28)
    row.stripe = row:CreateTexture(nil, "BACKGROUND")
    row.stripe:SetAllPoints(row)
    row.stripe:SetColorTexture(0.5, 0.5, 0.5, 0.08)
    row.stripe:SetShown(index % 2 == 0)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(18, 18)
    row.icon:SetPoint("LEFT", row, "LEFT", 6, 0)
    row.left = Theme:Text(row, 12.5, "text")
    row.left:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
    row.left:SetJustifyH("LEFT")
    row.left:SetWordWrap(false)
    row.right = Theme:Text(row, 12, "muted")
    row.right:SetPoint("RIGHT", row, "RIGHT", -36, 0)
    row.right:SetJustifyH("RIGHT")
    row.btn = Members:CreatePill(row, "×")
    row.btn:SetSize(24, 22)
    row.btn:SetPoint("RIGHT", row, "RIGHT", -4, 0)
    card.rows[index] = row

    return row
end

function RaidLoot:RefreshSR()
    local list = self:GetRaidList(self.selectedRaid, false)
    local isOfficer = GuildHelper:IsGuildOfficer()
    local choices = self:GetRaidChoices()
    local selectedLabel = choices[1].label
    for _, c in ipairs(choices) do
        if c.value == self.selectedRaid then selectedLabel = c.label end
    end
    Members:SetPillText(self.raidSelect, selectedLabel)
    Members:SetPillText(self.limitSelect, "SR: " .. tostring(list and list.limit or 1))
    self.limitSelect:SetEnabled(isOfficer)
    self.limitSelect:SetAlpha(isOfficer and 1 or 0.5)
    Members:SetPillText(self.lockBtn, GuildHelper:Trans(list and list.locked and "LID_RAIDLOOTUNLOCK" or "LID_RAIDLOOTLOCK"))
    Members:SetPillActive(self.lockBtn, list ~= nil and list.locked == true)
    self.lockBtn:SetShown(isOfficer)
    self.clearSRBtn:SetShown(isOfficer)
    self.srAddBtn:SetEnabled(not (list and list.locked) or isOfficer)

    local entries = {}
    for playerKey, slot in pairs(list and list.items or {}) do
        for idx, item in ipairs(slot.list or {}) do
            tinsert(entries, {playerKey = playerKey, playerName = slot.name or playerKey, index = idx, item = item})
        end
    end
    table.sort(entries, function(a, b)
        if strlower(a.item.name or "") ~= strlower(b.item.name or "") then
            return strlower(a.item.name or "") < strlower(b.item.name or "")
        end

        return strlower(a.playerName or "") < strlower(b.playerName or "")
    end)

    local ownKey = self:OwnKey()
    for i, entry in ipairs(entries) do
        local row = self:GetListRow(self.srCard, i)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", self.srCard.body, "TOPLEFT", 0, -(i - 1) * 28)
        row:SetPoint("TOPRIGHT", self.srCard.body, "TOPRIGHT", 0, -(i - 1) * 28)
        row.icon:SetTexture(self:GetItemIcon(entry.item.id))
        row.icon:Show()
        row.left:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
        row.left:SetText(entry.item.name or "?")
        local member = Members:FindByName(entry.playerName)
        local pName = member and Members:ClassColorText(member, entry.playerName) or entry.playerName
        local p1 = self:GetPlusOne(entry.playerName)
        row.right:SetText(pName .. (p1 > 0 and ("  |cffffcc44(+" .. p1 .. ")|r") or ""))
        local canRemove = isOfficer or (entry.playerKey == ownKey and not (list and list.locked))
        row.btn:SetShown(canRemove)
        Members:SetPillText(row.btn, "×")
        row.btn:SetWidth(24)
        row.btn:SetScript("OnClick", function() self:RemoveSoftReserve(self.selectedRaid, entry.playerKey, entry.index) end)
        row:Show()
    end
    for i = #entries + 1, #self.srCard.rows do self.srCard.rows[i]:Hide() end
    self.srCard.body:SetHeight(max(1, #entries * 28))
    self.srEmpty:SetShown(#entries == 0)
end

function RaidLoot:RefreshRoll()
    Members:SetPillText(self.rollModePill, self.rollMode)
    local active = self.activeRoll
    local sorted = self:GetSortedRolls()
    local isOfficer = GuildHelper:IsGuildOfficer()
    self.announceWinBtn:SetEnabled(active ~= nil and #sorted > 0)
    self.announceP1Btn:SetEnabled(active ~= nil and #sorted > 0 and isOfficer)
    self.clearRollBtn:SetEnabled(active ~= nil)
    self.resetP1Btn:SetShown(isOfficer)

    if active then
        local srInfo = #active.reservers > 0 and ("  ·  SR: " .. table.concat(active.reservers, ", ")) or ""
        self.rollHeader:SetText(active.itemLink .. "  (" .. active.mode .. ")" .. srInfo)
    else
        self.rollHeader:SetText(GuildHelper:Trans("LID_RAIDLOOTNOROLL"))
    end

    for i, r in ipairs(sorted) do
        local row = self:GetListRow(self.rollCard, i)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", self.rollCard.body, "TOPLEFT", 0, -(i - 1) * 28)
        row:SetPoint("TOPRIGHT", self.rollCard.body, "TOPRIGHT", 0, -(i - 1) * 28)
        row.icon:Hide()
        row.left:SetPoint("LEFT", row, "LEFT", 8, 0)
        local member = Members:FindByName(r.name)
        local cname = member and Members:ClassColorText(member, r.name) or r.name
        local badge = r.isSR and " |cff00ff96[SR]|r" or ""
        local p1 = r.plusOne > 0 and (" |cffffcc44(+" .. r.plusOne .. ")|r") or ""
        row.left:SetText(format("#%d  %s%s%s", i, cname, badge, p1))
        row.right:SetText(format("|cffffffff%d|r (%d-%d)", r.roll, r.minVal, r.maxVal))
        row.btn:Hide()
        row:Show()
    end
    for i = #sorted + 1, #self.rollCard.rows do self.rollCard.rows[i]:Hide() end
    self.rollCard.body:SetHeight(max(1, #sorted * 28))
end

function RaidLoot:RefreshCheck()
    local rows = self:GetRaidCheckRows()
    for i, entry in ipairs(rows) do
        local row = self:GetListRow(self.checkCard, i)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", self.checkCard.body, "TOPLEFT", 0, -(i - 1) * 28)
        row:SetPoint("TOPRIGHT", self.checkCard.body, "TOPRIGHT", 0, -(i - 1) * 28)
        row.icon:Hide()
        row.left:SetPoint("LEFT", row, "LEFT", 8, 0)
        local member = Members:FindByName(entry.name)
        row.left:SetText(member and Members:ClassColorText(member, entry.name) or entry.name)
        local c = entry.check
        if c then
            local att = (c.attunes and c.attunes ~= "") and c.attunes or "–"
            row.right:SetText(format("Attune: %s · Flask: %d · Pot: %d · Food: %d · Buffs: %d", att, c.flasks or 0, c.pots or 0, c.food or 0, c.buffs or 0))
        else
            row.right:SetText(GuildHelper:Trans("LID_RAIDLOOTNOANSWER"))
        end
        local showWhisper = not Members:IsSelf(member)
        row.btn:SetShown(showWhisper)
        if showWhisper then
            Members:SetPillText(row.btn, GuildHelper:Trans("LID_WHISPER"))
            row.btn:SetScript("OnClick", function()
                if ChatFrame_SendTell then ChatFrame_SendTell(entry.name) elseif ChatFrameUtil and ChatFrameUtil.SendTell then ChatFrameUtil.SendTell(entry.name) end
            end)
        end
        row:Show()
    end
    for i = #rows + 1, #self.checkCard.rows do self.checkCard.rows[i]:Hide() end
    self.checkCard.body:SetHeight(max(1, #rows * 28))
end

function RaidLoot:Show(parent)
    self:Build(parent)
    self.panel:Show()
    self:RequestSync()
    self:Refresh()
end

function RaidLoot:Hide()
    if self.panel then self.panel:Hide() end
end

function RaidLoot:Refresh()
    if not self.panel or not self.panel:IsShown() then return end
    local srEnabled = self:IsSoftReserveEnabled()
    if not srEnabled then
        if self.subTab == "sr" then self.subTab = "roll" end
        if self.rollMode == "SR" then self.rollMode = "MS" end
    end
    local prev
    if self.backRaidBtn then
        local showBack = self.returnToRaid ~= nil
        self.backRaidBtn:SetShown(showBack)
        if showBack then
            Members:SetPillText(self.backRaidBtn, GuildHelper:Trans("LID_RAIDLOOTBACK"))
            self.backRaidBtn:ClearAllPoints()
            self.backRaidBtn:SetPoint("TOPLEFT", self.panel, "TOPLEFT", 0, 0)
            prev = self.backRaidBtn
        end
    end
    for _, tab in ipairs(self.subTabDefs or {}) do
        local pill = self.subPills[tab.value]
        if pill then
            local visible = tab.value ~= "sr" or srEnabled
            pill:SetShown(visible)
            if visible then
                Members:SetPillText(pill, GuildHelper:Trans(tab.label))
                pill:ClearAllPoints()
                if prev then
                    pill:SetPoint("LEFT", prev, "RIGHT", 8, 0)
                else
                    pill:SetPoint("TOPLEFT", self.panel, "TOPLEFT", 0, 0)
                end
                Members:SetPillActive(pill, self.subTab == tab.value)
                prev = pill
            end
        end
    end
    if self.manageSRBtn then
        local showManage = srEnabled and self.subTab == "sr" and GuildHelper:IsGuildOfficer()
        self.manageSRBtn:SetShown(showManage)
        if showManage then
            Members:SetPillText(self.manageSRBtn, GuildHelper:Trans("LID_RAIDLOOTDISABLE"))
        end
    end
    self.srView:SetShown(srEnabled and self.subTab == "sr")
    self.rollView:SetShown(self.subTab == "roll")
    self.checkView:SetShown(self.subTab == "check")
    if srEnabled and self.subTab == "sr" then
        self:RefreshSR()
    elseif self.subTab == "roll" then
        self:RefreshRoll()
    else
        self:RefreshCheck()
    end
end

Window:OnRebuild(function() RaidLoot.panel = nil end)
Theme:OnRefresh(function() RaidLoot:Refresh() end)
if hooksecurefunc and ChatEdit_InsertLink then
    hooksecurefunc("ChatEdit_InsertLink", function(text)
        if type(text) ~= "string" then return end
        if RaidLoot.srBox and RaidLoot.srBox:HasFocus() then RaidLoot.srBox:Insert(text) end
        if RaidLoot.rollBox and RaidLoot.rollBox:HasFocus() then RaidLoot.rollBox:Insert(text) end
    end)
end
