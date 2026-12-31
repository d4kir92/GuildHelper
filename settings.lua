local _, GuildHelper = ...
local Theme = GuildHelper.Theme
local Window = GuildHelper.Window
local Members = GuildHelper.Members
local Settings = {}
GuildHelper.Settings = Settings
Settings.WIDTH = 480
Settings.PILLWIDTH = 180
function Settings:GetLanguageOptions()
    local options = {
        {
            value = "auto",
            label = GuildHelper:Trans("LID_LANGAUTO")
        }
    }

    for _, lang in ipairs(GuildHelper.LANGUAGECODES) do
        tinsert(options, {
            value = lang,
            label = GuildHelper:Trans("LID_LANG" .. strupper(lang))
        })
    end

    return options
end

function Settings:GetDesignOptions()
    local options = {}
    for _, key in ipairs(Theme.ORDER) do
        if not Theme.DESIGNS[key].daylight or Theme:GetDaylightAPI() then
            tinsert(options, {
                value = key,
                label = GuildHelper:Trans(Theme.DESIGNS[key].label)
            })
        end
    end

    return options
end

function Settings:CreateRow(parent, y, label, desc, isSelect)
    local pill = isSelect and Members:CreateSelect(parent, "") or Members:CreatePill(parent, "")
    pill:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -18, y - 4)
    local title = Theme:Text(parent, 14, "text")
    title:SetPoint("TOPLEFT", parent, "TOPLEFT", 18, y)
    title:SetPoint("RIGHT", pill, "LEFT", -12, 0)
    Theme:SetTrans(title, label)
    local sub = Theme:Text(parent, 12, "muted")
    sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -5)
    sub:SetPoint("RIGHT", pill, "LEFT", -12, 0)
    Theme:SetTrans(sub, desc)

    return pill
end

function Settings:SetPill(pill, label, minWidth)
    Members:SetPillText(pill, label)
    pill.naturalWidth = max(minWidth or self.PILLWIDTH, pill:GetWidth())
    pill:SetWidth(pill.naturalWidth)
end

function Settings:CreateCheck(parent)
    if Theme:IsNative() then
        local native = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
        native:SetSize(26, 26)

        return native
    end

    local check = CreateFrame("Button", nil, parent)
    check:SetSize(20, 20)
    check.fill, check.border = Theme:Panel(check, "control", "border", 5)
    check.mark = CreateFrame("Frame", nil, check)
    check.mark:SetPoint("TOPLEFT", check, "TOPLEFT", 5, -5)
    check.mark:SetPoint("BOTTOMRIGHT", check, "BOTTOMRIGHT", -5, 5)
    Theme:Round(check.mark, "accent", 3)
    check.SetChecked = function(sel, value)
        sel.checked = value == true
        sel.mark:SetShown(sel.checked)
        Theme:SetKey(sel.border, sel.checked and "accent" or "border")
    end

    check.GetChecked = function(sel) return sel.checked == true end
    check:SetChecked(false)

    return check
end

Settings.CELLTOP = 42
Settings.CELLGAPX = 36
Settings.CELLGAPY = 18
Settings.CELLINSET = 18
Settings.CELLLABEL = 24
Settings.CONTROLMAX = 360
function Settings:CreateCell(parent, measure)
    local cell = CreateFrame("Frame", nil, parent)
    cell:SetSize(1, 1)
    cell.Measure = measure
    tinsert(self.cells, cell)

    return cell
end

function Settings:CreateCellTitle(cell, key)
    local title = Theme:Text(cell, 14, "text")
    title:SetPoint("TOPLEFT", cell, "TOPLEFT", 0, 0)
    Theme:SetTrans(title, key)

    return title
end

function Settings:CreateSpecRow(parent, slot)
    local Specs = GuildHelper.Specs
    local cell
    local title
    local role
    local spec
    cell = self:CreateCell(parent, function()
        local controls = (role.naturalWidth or role:GetWidth()) + 8 + (spec.naturalWidth or spec:GetWidth())

        return max(title:GetStringWidth(), controls), Settings.CELLLABEL + max(role:GetHeight(), spec:GetHeight())
    end)

    cell.Fit = function(_, width)
        local roleWidth = role.naturalWidth or role:GetWidth()
        local specWidth = spec.naturalWidth or spec:GetWidth()
        local half = floor((width - 8) / 2)
        if half >= roleWidth and half >= specWidth then
            role:SetWidth(half)
            spec:SetWidth(width - 8 - half)

            return
        end

        local extra = max(0, width - 8 - roleWidth - specWidth)
        local roleExtra = floor(extra / 2)
        role:SetWidth(roleWidth + roleExtra)
        spec:SetWidth(specWidth + extra - roleExtra)
    end

    title = self:CreateCellTitle(cell, Specs.SLOTS[slot])
    role = Members:CreateSelect(cell, "")
    role:SetPoint("TOPLEFT", cell, "TOPLEFT", 0, -self.CELLLABEL)
    spec = Members:CreateSelect(cell, "")
    spec:SetPoint("LEFT", role, "RIGHT", 8, 0)
    role:SetScript("OnClick", function(sel)
        Members:OpenMenu(sel, Specs:GetRoleOptions(), Specs:GetOwn()[slot].role, function(value)
            Specs:SetOwn(slot, "role", value)
            Settings:Update()
        end)
    end)

    spec:SetScript("OnClick", function(sel)
        Members:OpenMenu(sel, Specs:GetSpecOptions(), Specs:GetOwn()[slot].spec, function(value)
            Specs:SetOwnSpec(slot, value)
            Settings:Update()
        end)
    end)

    return {
        role = role,
        spec = spec
    }
end

function Settings:CreateCharacterPanel(content)
    local panel = CreateFrame("Frame", nil, content)
    panel:SetPoint("TOPLEFT", content, "TOPLEFT", Window.PADDING, -76)
    panel:SetPoint("TOPRIGHT", content, "TOPRIGHT", -Window.MARGIN, -76)
    panel:SetHeight(120)
    Theme:Panel(panel, "panel", "border", 9)
    self.characterPanel = panel
    self.cells = {}
    local header = Theme:Text(panel, 11, "muted")
    header:SetPoint("TOPLEFT", panel, "TOPLEFT", self.CELLINSET, -16)
    Theme:SetTrans(header, "LID_CHARACTER", true)
    self:CreateTwitchRow(panel)
    self:CreateMainCell(panel)
    self.specRows = {self:CreateSpecRow(panel, 1), self:CreateSpecRow(panel, 2)}
    panel:SetScript("OnSizeChanged", function() Settings:QueueLayoutCharacter() end)

    return panel
end

function Settings:CreateMainCell(panel)
    local check
    local title
    local sub
    local cell = self:CreateCell(panel, function()
        local textX = check:GetWidth() + 8

        return textX + max(title:GetStringWidth(), sub:GetStringWidth()), max(check:GetHeight(), title:GetStringHeight() + 5 + sub:GetStringHeight())
    end)

    check = self:CreateCheck(cell)
    check:SetPoint("TOPLEFT", cell, "TOPLEFT", -2, 0)
    check:SetScript("OnClick", function()
        GuildHelper.Specs:SetMain(not GuildHelper.Specs:IsMain())
        Settings:Update()
    end)

    title = Theme:Text(cell, 14, "text")
    title:SetPoint("TOPLEFT", cell, "TOPLEFT", check:GetWidth() + 10, 0)
    Theme:SetTrans(title, "LID_MAINCHAR")
    sub = Theme:Text(cell, 12, "muted")
    sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -5)
    Theme:SetTrans(sub, "LID_MAINCHARDESC")
    self.mainCheck = check
end

function Settings:QueueLayoutCharacter()
    if self.layoutQueued then return end
    self.layoutQueued = true
    C_Timer.After(0, function()
        Settings.layoutQueued = nil
        Settings:LayoutCharacter()
    end)
end

function Settings:LayoutCharacter()
    local panel = self.characterPanel
    if not panel or not self.cells then return end
    local width = panel:GetWidth()
    if not width or width <= 0 then return end
    local inset = self.CELLINSET
    local count = #self.cells
    if count == 0 then return end
    local cellWidth = 1
    local rowHeight = 1
    for _, cell in ipairs(self.cells) do
        local w, h = cell:Measure()
        cellWidth = max(cellWidth, ceil(w))
        rowHeight = max(rowHeight, ceil(h))
    end

    local avail = width - inset * 2
    local maxCols = min(count, max(1, floor((avail + self.CELLGAPX) / (cellWidth + self.CELLGAPX))))
    local rows = ceil(count / maxCols)
    local cols = ceil(count / rows)
    local colWidth = max(cellWidth, floor((avail - (cols - 1) * self.CELLGAPX) / cols))
    local controlWidth = min(colWidth, max(cellWidth, self.CONTROLMAX))
    for index, cell in ipairs(self.cells) do
        local col = (index - 1) % cols
        local row = floor((index - 1) / cols)
        cell:SetSize(colWidth, rowHeight)
        cell:ClearAllPoints()
        cell:SetPoint("TOPLEFT", panel, "TOPLEFT", inset + col * (colWidth + self.CELLGAPX), -self.CELLTOP - row * (rowHeight + self.CELLGAPY))
        if cell.Fit then cell:Fit(controlWidth) end
    end

    local height = self.CELLTOP + rows * rowHeight + (rows - 1) * self.CELLGAPY + inset
    if abs(panel:GetHeight() - height) > 0.5 then panel:SetHeight(height) end
end

function Settings:UpdateCharacter()
    if not self.mainCheck then return end
    local Specs = GuildHelper.Specs
    self.mainCheck:SetChecked(Specs:IsMain())
    local none = GuildHelper:Trans("LID_NONE")
    for slot, row in ipairs(self.specRows) do
        local entry = Specs:GetOwn()[slot]
        self:SetPill(row.role, Specs:Format({
            role = entry.role
        }) or none, 120)

        self:SetPill(row.spec, Specs:Format({
            spec = entry.spec,
            icon = entry.icon
        }) or none, 140)
    end

    if not self.twitchBox:HasFocus() then self.twitchBox:SetText(Specs:GetTwitch()) end
    self:LayoutCharacter()
end

function Settings:CreateTwitchRow(parent)
    local box
    local title
    local cell = self:CreateCell(parent, function()
        local offset = box.border and 0 or 6

        return max(title:GetStringWidth(), offset + box.naturalWidth), Settings.CELLLABEL + box:GetHeight()
    end)

    cell.Fit = function(_, width) box:SetWidth(max(box.naturalWidth, width - (box.border and 0 or 6))) end

    title = self:CreateCellTitle(cell, "LID_TWITCHNAME")
    if Theme:IsNative() then
        box = Theme:FlatNative(CreateFrame("EditBox", nil, cell, "InputBoxTemplate"))
        box:SetSize(206, 24)
        box.naturalWidth = 206
        box:SetPoint("TOPLEFT", cell, "TOPLEFT", 6, -self.CELLLABEL)
    else
        box = CreateFrame("EditBox", nil, cell)
        box:SetSize(212, 28)
        box.naturalWidth = 212
        box:SetPoint("TOPLEFT", cell, "TOPLEFT", 0, -self.CELLLABEL)
        box:SetTextInsets(10, 10, 0, 0)
        box.fill, box.border = Theme:Panel(box, "control", "border", 7)
        Theme:Track(box, "text", "text", 12.5)
    end

    box:SetAutoFocus(false)
    box:SetMaxLetters(25)
    box:SetScript("OnEnterPressed", function(sel) sel:ClearFocus() end)
    box:SetScript("OnEscapePressed", function(sel)
        sel:SetText(GuildHelper.Specs:GetTwitch())
        sel:ClearFocus()
    end)

    box:SetScript("OnEditFocusGained", function(sel) if sel.border then Theme:SetKey(sel.border, "accent") end end)
    box:SetScript("OnEditFocusLost", function(sel)
        if sel.border then Theme:SetKey(sel.border, "border") end
        if (sel:GetText() or "") ~= GuildHelper.Specs:GetTwitch() then GuildHelper.Specs:SetTwitch(sel:GetText()) end
        sel:SetText(GuildHelper.Specs:GetTwitch())
    end)

    self.twitchBox = box
end

Settings.MAPWIDTH = 340
Settings.MAPROW = 40
Settings.MAPOPTIONS = {
    {
        key = "GUILDMEMBERPINS",
        default = true,
        label = "LID_GUILDMEMBERPINS",
        desc = "LID_GUILDMEMBERPINSDESC"
    },
    {
        key = "GUILDMEMBERLEVEL",
        default = false,
        label = "LID_GUILDMEMBERLEVEL",
        desc = "LID_GUILDMEMBERLEVELDESC",
        requires = "GUILDMEMBERPINS"
    },
    {
        key = "GUILDMEMBERNAME",
        default = false,
        label = "LID_GUILDMEMBERNAME",
        desc = "LID_GUILDMEMBERNAMEDESC",
        requires = "GUILDMEMBERPINS"
    },
    {
        key = "GUILDMEMBERZONES",
        default = true,
        label = "LID_GUILDMEMBERZONES",
        desc = "LID_GUILDMEMBERZONESDESC",
        requires = "GUILDMEMBERPINS"
    }
}

function Settings:GetPositionShareOptions()
    return {
        {value = "OFF", label = GuildHelper:Trans("LID_SHAREMODE_OFF")},
        {value = "SAFE", label = GuildHelper:Trans("LID_SHAREMODE_SAFE")},
        {value = "ALWAYS", label = GuildHelper:Trans("LID_SHAREMODE_ALWAYS")}
    }
end

if GuildHelper.ApplyInstanceGroupPos then
    tinsert(Settings.MAPOPTIONS, {
        key = "INSTANCEGROUPPOS",
        default = true,
        label = "LID_INSTANCEGROUPPOS",
        desc = "LID_INSTANCEGROUPPOSDESC",
        added = "2026-11-29"
    })
end

Settings.INVITEOPTIONS = {
    {
        key = "GUILDINVITELINKS",
        default = true,
        label = "LID_GUILDINVITELINKS",
        desc = "LID_GUILDINVITELINKSDESC"
    },
    {
        key = "GUILDINVITEKEYWORD",
        default = false,
        label = "LID_GUILDINVITEKEYWORD",
        desc = "LID_GUILDINVITEKEYWORDDESC"
    }
}

Settings.DISPLAYOPTIONS = {
    {
        key = "MMBTN",
        default = true,
        label = "LID_SHOWMINIMAP",
        desc = "LID_SHOWMINIMAPDESC",
        display = true
    },
    {
        key = "SHOWILVL",
        default = false,
        label = "LID_SHOWILVL",
        desc = "LID_SHOWILVLDESC",
        display = true
    },
    {
        key = "STRONGCLASSCOLORS",
        default = false,
        label = "LID_STRONGCLASSCOLORS",
        display = true
    }
}

function Settings:GetMapOption(key)
    if key == "NOTIFYLOGALL" then
        self:GetNotificationOptions()
        for _, option in ipairs(self.logNotificationOptions) do
            if not self:GetMapOption(option.key) then return false end
        end

        return true
    end
    if key == "CHATLOGALL" then
        self:GetChatOptions()
        for _, option in ipairs(self.logChatOptions) do
            if not self:GetMapOption(option.key) then return false end
        end

        return true
    end
    for _, list in ipairs({self.MAPOPTIONS, self.INVITEOPTIONS, self.DISPLAYOPTIONS, self:GetNotificationOptions(), self:GetChatOptions()}) do
        for _, option in ipairs(list) do
            if option.key == key then return GuildHelper:GetConfig(key, option.default) == true end
        end
    end

    return false
end

function Settings:IsMapOptionEnabled(option)
    return option.requires == nil or self:GetMapOption(option.requires)
end

function Settings:ToggleMapOption(option)
    if option.master then
        if option.key == "CHATLOGALL" then
            self:ToggleChatLogNotifications()
        else
            self:ToggleLogNotifications()
        end
        return
    end
    if self:IsMapOptionEnabled(option) then
        GuildHelper:SetConfig(option.key, not self:GetMapOption(option.key))
        if option.key == "NOTIFYMUTEALL" and GuildHelper.Notifications then
            GuildHelper.Notifications:SetMutedAll(self:GetMapOption("NOTIFYMUTEALL"))
        end
        if option.key == "HCDEATHPINS" and GuildHelper.Hardcore then
            GuildHelper.Hardcore:RefreshMapPins()
        end
        if option.key == "MMBTN" then GuildHelper:SetMinimapVisible(self:GetMapOption("MMBTN")) end
        if option.key == "STRONGCLASSCOLORS" then
            Theme:Refresh()
            if GuildHelper.GuildMap then GuildHelper.GuildMap.Refresh() end
        end
        if GuildHelper.GuildMap and not option.invite and not option.display then
            GuildHelper:SetSharedSetting(option.key, self:GetMapOption(option.key))
            if option.key == "INSTANCEGROUPPOS" then GuildHelper:ApplyInstanceGroupPos() end
            GuildHelper.GuildMap.Refresh()
        end
    end

    self:Update()
end

function Settings:ShowMapTooltip(owner, option)
    GameTooltip:SetOwner(owner, "ANCHOR_CURSOR")
    GameTooltip:SetText(GuildHelper:Trans(option.label), 1, 1, 1)
    if option.desc then GameTooltip:AddLine(GuildHelper:Trans(option.desc), 0.8, 0.8, 0.8, true) end
    GameTooltip:Show()
end

function Settings:CreateMapRow(panel, index, option)
    local row = CreateFrame("Button", nil, panel)
    row:SetPoint("TOPLEFT", panel, "TOPLEFT", 10, -36 - (index - 1) * self.MAPROW)
    row:SetPoint("RIGHT", panel, "RIGHT", -10, 0)
    row:SetHeight(self.MAPROW)
    local check = self:CreateCheck(row)
    check:SetPoint("LEFT", row, "LEFT", 6, 0)
    local title = Theme:Text(row, 13, "text")
    if option.added and GuildHelper.UI and GuildHelper.UI.IsNew and GuildHelper.UI:IsNew(option.added) then
        local badge = Theme:Text(row, 11, "accent")
        badge:SetPoint("LEFT", row, "LEFT", 38, 0)
        badge.ghFormat = "[%s]"
        Theme:SetTrans(badge, "LID_NEW")
        title:SetPoint("LEFT", badge, "RIGHT", 6, 0)
    else
        title:SetPoint("LEFT", row, "LEFT", 38, 0)
    end
    title:SetPoint("RIGHT", row, "RIGHT", -8, 0)
    Theme:SetTrans(title, option.label)
    for _, frame in ipairs({row, check}) do
        frame:SetScript("OnClick", function() Settings:ToggleMapOption(option) end)
        frame:SetScript("OnEnter", function() Settings:ShowMapTooltip(row, option) end)
        frame:SetScript("OnLeave", function() if GameTooltip:IsOwned(row) then GameTooltip:Hide() end end)
    end

    return {
        option = option,
        row = row,
        check = check
    }
end

function Settings:CreateMapPanel(content, anchor)
    if GuildHelper.GuildMap == nil then return end
    local panel = CreateFrame("Frame", nil, content)
    panel:SetPoint("TOPLEFT", anchor, "TOPRIGHT", 16, 0)
    self.mapBaseHeight = 48 + #self.MAPOPTIONS * self.MAPROW + 58
    panel:SetSize(self.MAPWIDTH, self.mapBaseHeight)
    Theme:Panel(panel, "panel", "border", 9)
    local header = Theme:Text(panel, 11, "muted")
    header:SetPoint("TOPLEFT", panel, "TOPLEFT", 18, -16)
    Theme:SetTrans(header, "LID_WORLDMAP", true)
    self.mapPanel = panel
    self.mapRows = {}
    for index, option in ipairs(self.MAPOPTIONS) do
        self.mapRows[index] = self:CreateMapRow(panel, index, option)
    end

    local shareY = -36 - #self.MAPOPTIONS * self.MAPROW
    local shareRow = CreateFrame("Frame", nil, panel)
    shareRow:SetPoint("TOPLEFT", panel, "TOPLEFT", 10, shareY)
    shareRow:SetPoint("RIGHT", panel, "RIGHT", -10, 0)
    shareRow:SetHeight(50)
    shareRow:EnableMouse(true)
    shareRow:SetScript("OnEnter", function(sel)
        Settings:ShowMapTooltip(sel, {label = "LID_GUILDMEMBERSHARE", desc = "LID_GUILDMEMBERSHAREDESC"})
    end)
    shareRow:SetScript("OnLeave", function() if GameTooltip:IsOwned(shareRow) then GameTooltip:Hide() end end)

    local shareTitle = Theme:Text(shareRow, 13, "text")
    shareTitle:SetPoint("TOPLEFT", shareRow, "TOPLEFT", 8, -2)
    shareTitle:SetPoint("TOPRIGHT", shareRow, "TOPRIGHT", -8, -2)
    shareTitle:SetJustifyH("LEFT")
    Theme:SetTrans(shareTitle, "LID_GUILDMEMBERSHARE")

    local sharePill = Members:CreateSelect(shareRow, "")
    sharePill:SetPoint("TOPLEFT", shareRow, "TOPLEFT", 8, -22)
    sharePill:SetScript("OnClick", function(sel)
        Members:OpenMenu(sel, Settings:GetPositionShareOptions(), GuildHelper:GetPositionShareMode(), function(value)
            GuildHelper:SetPositionShareMode(value)
        end)
    end)
    self.mapSharePill = sharePill

    local pwdBox = CreateFrame("Frame", nil, panel)
    pwdBox:SetPoint("TOPLEFT", shareRow, "BOTTOMLEFT", 0, -6)
    pwdBox:SetPoint("TOPRIGHT", shareRow, "BOTTOMRIGHT", 0, -6)
    pwdBox:SetHeight(124)
    pwdBox:Hide()
    self.guildPwdBox = pwdBox

    local pwdDivider = Theme:Line(pwdBox, "divider")
    pwdDivider:SetPoint("TOPLEFT", pwdBox, "TOPLEFT", 6, 0)
    pwdDivider:SetPoint("TOPRIGHT", pwdBox, "TOPRIGHT", -6, 0)

    local pwdTitle = Theme:Text(pwdBox, 13, "text")
    pwdTitle:SetPoint("TOPLEFT", pwdBox, "TOPLEFT", 8, -10)
    pwdTitle:SetPoint("TOPRIGHT", pwdBox, "TOPRIGHT", -8, -10)
    pwdTitle:SetJustifyH("LEFT")
    self.guildPwdTitle = pwdTitle

    local pwdStatus = Theme:Text(pwdBox, 11, "muted")
    pwdStatus:SetPoint("TOPLEFT", pwdTitle, "BOTTOMLEFT", 0, -3)
    pwdStatus:SetPoint("TOPRIGHT", pwdBox, "TOPRIGHT", -8, -26)
    pwdStatus:SetJustifyH("LEFT")
    pwdStatus:SetWordWrap(true)
    self.guildPwdStatus = pwdStatus

    local clearBtn = Members:CreateButton(pwdBox, "LID_GUILDPASSWORDCLEAR", false)
    clearBtn:SetHeight(24)
    clearBtn:SetPoint("TOPRIGHT", pwdBox, "TOPRIGHT", -8, -46)
    self.guildPwdClear = clearBtn

    local saveBtn = Members:CreateButton(pwdBox, "LID_GUILDPASSWORDSAVE", true)
    saveBtn:SetHeight(24)
    saveBtn:SetPoint("RIGHT", clearBtn, "LEFT", -4, 0)
    self.guildPwdSave = saveBtn

    local edit = CreateFrame("EditBox", nil, pwdBox, Theme:IsNative() and "InputBoxTemplate" or nil)
    edit:SetPoint("TOPLEFT", pwdBox, "TOPLEFT", 8, -46)
    edit:SetPoint("RIGHT", saveBtn, "LEFT", -6, 0)
    edit:SetHeight(24)
    if not Theme:IsNative() then
        edit:SetTextInsets(8, 8, 0, 0)
        edit.fill, edit.border = Theme:Panel(edit, "control", "border", 6)
        Theme:Track(edit, "text", "text", 12)
    end

    edit:SetAutoFocus(false)
    edit:SetMaxLetters(32)
    edit:SetScript("OnEnterPressed", function(sel)
        sel:ClearFocus()
        GuildHelper:SaveGuildPassword(sel:GetText(), GuildHelper:IsPlayerGuildMaster())
    end)
    edit:SetScript("OnEscapePressed", function(sel)
        sel:ClearFocus()
        Settings:UpdateMap()
    end)
    self.guildPwdEdit = edit

    saveBtn:SetScript("OnClick", function()
        edit:ClearFocus()
        GuildHelper:SaveGuildPassword(edit:GetText(), GuildHelper:IsPlayerGuildMaster())
    end)
    clearBtn:SetScript("OnClick", function()
        edit:ClearFocus()
        GuildHelper:SaveGuildPassword("", GuildHelper:IsPlayerGuildMaster())
    end)

    local useRow = CreateFrame("Button", nil, pwdBox)
    useRow:SetPoint("TOPLEFT", pwdBox, "TOPLEFT", 0, -78)
    useRow:SetPoint("TOPRIGHT", pwdBox, "TOPRIGHT", 0, -78)
    useRow:SetHeight(34)
    local useCheck = self:CreateCheck(useRow)
    useCheck:SetPoint("LEFT", useRow, "LEFT", 6, 0)
    local useLabel = Theme:Text(useRow, 12.5, "text")
    useLabel:SetPoint("LEFT", useRow, "LEFT", 36, 0)
    useLabel:SetPoint("RIGHT", useRow, "RIGHT", -8, 0)
    useLabel:SetJustifyH("LEFT")
    useLabel:SetWordWrap(true)
    Theme:SetTrans(useLabel, "LID_GUILDPASSWORDUSE")
    for _, frame in ipairs({useRow, useCheck}) do
        frame:SetScript("OnClick", function()
            if not Settings.guildPwdUseEnabled then return end
            local _, usePwd = GuildHelper:GetGuildPasswordState()
            GuildHelper:SetUseGuildPassword(not usePwd)
        end)
        frame:SetScript("OnEnter", function(sel)
            Settings:ShowMapTooltip(sel, {label = "LID_GUILDPASSWORDUSE", desc = "LID_GUILDPASSWORDUSEDESC"})
        end)
        frame:SetScript("OnLeave", function() if GameTooltip:IsOwned(useRow) or GameTooltip:IsOwned(useCheck) then GameTooltip:Hide() end end)
    end

    self.guildPwdUseRow = useRow
    self.guildPwdUseCheck = useCheck
end

function Settings:CreateInvitePanel(content, anchor)
    if GuildHelper.GuildInvite == nil then return end
    local panel = CreateFrame("Frame", nil, content)
    if self.mapPanel then
        panel:SetPoint("TOPLEFT", self.mapPanel, "BOTTOMLEFT", 0, -16)
    else
        panel:SetPoint("TOPLEFT", anchor, "TOPRIGHT", 16, 0)
    end

    panel:SetSize(self.MAPWIDTH, 48 + (#self.INVITEOPTIONS + 1) * self.MAPROW)
    Theme:Panel(panel, "panel", "border", 9)
    local header = Theme:Text(panel, 11, "muted")
    header:SetPoint("TOPLEFT", panel, "TOPLEFT", 18, -16)
    Theme:SetTrans(header, "LID_GUILDINVITES", true)
    self.inviteRows = {}
    for index, option in ipairs(self.INVITEOPTIONS) do
        option.invite = true
        self.inviteRows[index] = self:CreateMapRow(panel, index, option)
    end

    local y = -36 - #self.INVITEOPTIONS * self.MAPROW
    local box = CreateFrame("EditBox", nil, panel, Theme:IsNative() and "InputBoxTemplate" or nil)
    box:SetSize(130, 26)
    box:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -18, y - 7)
    if not Theme:IsNative() then
        box:SetTextInsets(10, 10, 0, 0)
        box.fill, box.border = Theme:Panel(box, "control", "border", 7)
        Theme:Track(box, "text", "text", 12.5)
    end

    box:SetAutoFocus(false)
    box:SetMaxLetters(30)
    box:SetScript("OnEnterPressed", function(sel) sel:ClearFocus() end)
    box:SetScript("OnEscapePressed", function(sel)
        sel:SetText(GuildHelper:GetConfig("GUILDINVITEWORD", ""))
        sel:ClearFocus()
    end)

    box:SetScript("OnEditFocusLost", function(sel) GuildHelper:SetConfig("GUILDINVITEWORD", strtrim(sel:GetText() or "")) end)
    local title = Theme:Text(panel, 13, "text")
    title:SetPoint("LEFT", panel, "TOPLEFT", 54, y - 20)
    title:SetPoint("RIGHT", box, "LEFT", -10, 0)
    Theme:SetTrans(title, "LID_GUILDINVITEWORD")
    self.invitePanel = panel
    self.inviteWord = box
end

function Settings:CreateDiscordPanel(content, anchor)
    local url = "https://discord.gg/m5dsYVnUWU"
    local panel = CreateFrame("Frame", nil, content)
    if self.invitePanel then
        panel:SetPoint("TOPLEFT", self.invitePanel, "BOTTOMLEFT", 0, -16)
    elseif self.mapPanel then
        panel:SetPoint("TOPLEFT", self.mapPanel, "BOTTOMLEFT", 0, -16)
    else
        panel:SetPoint("TOPLEFT", anchor, "TOPRIGHT", 16, 0)
    end

    panel:SetSize(self.MAPWIDTH, 78)
    Theme:Panel(panel, "panel", "border", 9)
    local header = Theme:Text(panel, 11, "muted")
    header:SetPoint("TOPLEFT", panel, "TOPLEFT", 18, -14)
    header:SetText("DISCORD")
    local box = CreateFrame("EditBox", "GuildHelperSettingsDiscord", panel, Theme:IsNative() and "InputBoxTemplate" or nil)
    box:SetPoint("TOPLEFT", panel, "TOPLEFT", 18, -36)
    box:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -18, -36)
    box:SetHeight(26)
    if not Theme:IsNative() then
        box:SetTextInsets(10, 10, 0, 0)
        box.fill, box.border = Theme:Panel(box, "control", "border", 7)
        Theme:Track(box, "text", "text", 12.5)
    end

    box:SetAutoFocus(false)
    box:SetText(url)
    if box.SetCursorPosition then box:SetCursorPosition(0) end
    box:SetScript("OnTextChanged", function(sel, userInput)
        if userInput then
            sel:SetText(url)
            sel:HighlightText()
        end
    end)

    box:SetScript("OnEditFocusGained", function(sel)
        sel:SetText(url)
        sel:HighlightText()
    end)

    box:SetScript("OnEditFocusLost", function(sel)
        if sel:GetText() ~= url then sel:SetText(url) end
        sel:HighlightText(0, 0)
    end)

    box:SetScript("OnEscapePressed", function(sel) sel:ClearFocus() end)
    box:SetScript("OnEnterPressed", function(sel) sel:ClearFocus() end)
    self.discordPanel = panel
    self.discordBox = box

    return panel
end

function Settings:CreateTabArrow(parent, iconName, onClick)
    local btn = CreateFrame("Button", nil, parent)
    btn:SetSize(22, 22)
    btn.bg = Theme:Panel(btn, "control", "border", 5)
    btn.icon = Theme:Icon(btn, iconName, 11, "text")
    btn.icon:SetPoint("CENTER", btn, "CENTER", 0, 0)
    btn:SetScript("OnEnter", function(sel)
        if sel:IsEnabled() then Theme:SetKey(sel.bg, "hover") end
    end)
    btn:SetScript("OnLeave", function(sel) Theme:SetKey(sel.bg, "control") end)
    btn:SetScript("OnClick", onClick)

    return btn
end

function Settings:CreateTabsPanel(content, anchor)
    local panel = CreateFrame("Frame", nil, content)
    if self.discordPanel then
        panel:SetPoint("TOPLEFT", self.discordPanel, "BOTTOMLEFT", 0, -16)
    elseif self.invitePanel then
        panel:SetPoint("TOPLEFT", self.invitePanel, "BOTTOMLEFT", 0, -16)
    elseif self.mapPanel then
        panel:SetPoint("TOPLEFT", self.mapPanel, "BOTTOMLEFT", 0, -16)
    else
        panel:SetPoint("TOPLEFT", anchor, "TOPRIGHT", 16, 0)
    end

    local count = #Window.NAV
    panel:SetSize(self.MAPWIDTH, 76 + count * self.MAPROW + 12)
    Theme:Panel(panel, "panel", "border", 9)
    local header = Theme:Text(panel, 11, "muted")
    header:SetPoint("TOPLEFT", panel, "TOPLEFT", 18, -14)
    Theme:SetTrans(header, "LID_SETTINGSTABS", true)

    local btnW = floor((self.MAPWIDTH - 48) / 3)
    local allBtn = Members:CreateButton(panel, "LID_TABPRESETALL")
    allBtn:SetPoint("TOPLEFT", panel, "TOPLEFT", 18, -36)
    allBtn:SetSize(btnW, 26)
    allBtn:SetScript("OnClick", function()
        Window:ApplyTabPreset("all")
        Settings:UpdateTabs()
    end)

    local groupsBtn = Members:CreateButton(panel, "LID_TABPRESETGROUPS")
    groupsBtn:SetPoint("LEFT", allBtn, "RIGHT", 6, 0)
    groupsBtn:SetSize(btnW, 26)
    groupsBtn:SetScript("OnClick", function()
        Window:ApplyTabPreset("groups")
        Settings:UpdateTabs()
    end)

    local resetBtn = Members:CreateButton(panel, "LID_TABPRESETRESET")
    resetBtn:SetPoint("LEFT", groupsBtn, "RIGHT", 6, 0)
    resetBtn:SetSize(self.MAPWIDTH - 36 - btnW * 2 - 12, 26)
    resetBtn:SetScript("OnClick", function()
        Window:ApplyTabPreset("reset")
        Settings:UpdateTabs()
    end)

    self.tabRows = {}
    for index = 1, count do
        local row = CreateFrame("Button", nil, panel)
        row:SetPoint("TOPLEFT", panel, "TOPLEFT", 10, -72 - (index - 1) * self.MAPROW)
        row:SetPoint("RIGHT", panel, "RIGHT", -10, 0)
        row:SetHeight(self.MAPROW)
        local check = self:CreateCheck(row)
        check:SetPoint("LEFT", row, "LEFT", 6, 0)
        local icon = row:CreateTexture(nil, "ARTWORK")
        icon:SetSize(16, 16)
        icon:SetPoint("LEFT", row, "LEFT", 34, 0)
        local down = self:CreateTabArrow(row, "arrowdown", function()
            if row.tabKey and Window:MoveTab(row.tabKey, 1) then Settings:UpdateTabs() end
        end)
        down:SetPoint("RIGHT", row, "RIGHT", -6, 0)
        local up = self:CreateTabArrow(row, "arrowup", function()
            if row.tabKey and Window:MoveTab(row.tabKey, -1) then Settings:UpdateTabs() end
        end)
        up:SetPoint("RIGHT", down, "LEFT", -4, 0)
        local title = Theme:Text(row, 13, "text")
        title:SetPoint("LEFT", icon, "RIGHT", 8, 0)
        title:SetPoint("RIGHT", up, "LEFT", -6, 0)
        title:SetJustifyH("LEFT")
        local function toggle()
            if row.tabKey and Window:CanHideTab(row.tabKey) then
                Window:SetTabHidden(row.tabKey, not Window:IsTabHidden(row.tabKey))
                Settings:UpdateTabs()
            end
        end
        row:SetScript("OnClick", toggle)
        check:SetScript("OnClick", toggle)
        tinsert(self.tabRows, {row = row, check = check, icon = icon, title = title, up = up, down = down})
    end

    self.tabsPanel = panel

    return panel
end

function Settings:CreateCongratsPanel(content, anchor)
    local Log = GuildHelper.Log
    if not Log or not Log.GetCongratsOptions then return nil end
    local options = Log:GetCongratsOptions()
    if #options == 0 then return nil end
    local totalWidth = self.WIDTH + 16 + self.MAPWIDTH
    local inputWidth = self.WIDTH - 36
    local previewX = self.WIDTH + 16
    local panel = CreateFrame("Frame", nil, content)
    panel:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -16)
    panel:SetSize(totalWidth, 100)
    Theme:Panel(panel, "panel", "border", 9)
    local header = Theme:Text(panel, 11, "muted")
    header:SetPoint("TOPLEFT", panel, "TOPLEFT", 18, -14)
    Theme:SetTrans(header, "LID_CONGRATSSETTINGS", true)
    local previewHeader = Theme:Text(panel, 11, "muted")
    previewHeader:SetPoint("TOPLEFT", panel, "TOPLEFT", previewX, -14)
    Theme:SetTrans(previewHeader, "LID_CONGRATSPREVIEW", true)
    local desc = Theme:Text(panel, 11.5, "muted")
    desc:SetPoint("TOPLEFT", panel, "TOPLEFT", 18, -32)
    desc:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -18, -32)
    desc:SetJustifyH("LEFT")
    desc:SetWordWrap(true)
    Theme:SetTrans(desc, "LID_CONGRATSSETTINGSDESC")

    self.congratsRows = {}
    local y = -66
    for _, option in ipairs(options) do
        local label = Theme:Text(panel, 12, "text")
        label:SetPoint("TOPLEFT", panel, "TOPLEFT", 18, y)
        Theme:SetTrans(label, option.label)
        local tokens = Theme:Text(panel, 11, "muted")
        tokens:SetPoint("TOPRIGHT", panel, "TOPLEFT", 18 + inputWidth, y)
        tokens:SetText(Log:GetCongratsTokenHint(option))

        local box = CreateFrame("EditBox", nil, panel, Theme:IsNative() and "InputBoxTemplate" or nil)
        box:SetPoint("TOPLEFT", panel, "TOPLEFT", 18, y - 18)
        box:SetSize(inputWidth, 26)
        if not Theme:IsNative() then
            box:SetTextInsets(10, 10, 0, 0)
            box.fill, box.border = Theme:Panel(box, "control", "border", 7)
            Theme:Track(box, "text", "text", 12.5)
        end
        box:SetAutoFocus(false)
        box:SetMaxLetters(200)

        local placeholder = Theme:Text(box, 12, "muted")
        placeholder:SetPoint("LEFT", box, "LEFT", Theme:IsNative() and 6 or 10, 0)
        placeholder:SetPoint("RIGHT", box, "RIGHT", -10, 0)
        placeholder:SetJustifyH("LEFT")
        placeholder:SetWordWrap(false)

        local previewBox = CreateFrame("Frame", nil, panel)
        previewBox:SetPoint("TOPLEFT", panel, "TOPLEFT", previewX, y - 18)
        previewBox:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -18, y - 18)
        previewBox:SetHeight(26)
        Theme:Panel(previewBox, "card", "divider", 7)
        previewBox:EnableMouse(true)
        local previewText = Theme:Text(previewBox, 12, "text")
        previewText:SetPoint("LEFT", previewBox, "LEFT", 10, 0)
        previewText:SetPoint("RIGHT", previewBox, "RIGHT", -10, 0)
        previewText:SetJustifyH("LEFT")
        previewText:SetWordWrap(false)

        local optKey = option.key
        local function syncRow(sel)
            local text = sel:GetText() or ""
            local isEmpty = strtrim(text) == ""
            placeholder:SetShown(text == "")
            local rendered = Log:PreviewCongrats(option, text)
            previewText:SetText(rendered)
            if isEmpty then
                previewText:SetTextColor(0.45, 0.82, 0.45)
            else
                previewText:SetTextColor(0.25, 1, 0.25)
            end
        end
        box:SetScript("OnTextChanged", function(sel) syncRow(sel) end)
        box:SetScript("OnEnterPressed", function(sel) sel:ClearFocus() end)
        box:SetScript("OnEscapePressed", function(sel)
            sel:SetText(Log:GetCustomCongratsTemplate(optKey))
            syncRow(sel)
            sel:ClearFocus()
        end)
        box:SetScript("OnEditFocusLost", function(sel)
            Log:SetCustomCongratsTemplate(optKey, sel:GetText())
            sel:SetText(Log:GetCustomCongratsTemplate(optKey))
            syncRow(sel)
        end)
        box:SetScript("OnEnter", function(sel)
            GameTooltip:SetOwner(sel, "ANCHOR_CURSOR")
            GameTooltip:SetText(GuildHelper:Trans(option.label), 1, 1, 1)
            GameTooltip:AddLine(Log:GetDefaultCongratsTemplate(option), 0.7, 0.7, 0.7, true)
            GameTooltip:AddLine(Log:GetCongratsTokenHint(option), 0.4, 0.85, 1, true)
            GameTooltip:Show()
        end)
        box:SetScript("OnLeave", function() GameTooltip:Hide() end)
        previewBox:SetScript("OnEnter", function(sel)
            GameTooltip:SetOwner(sel, "ANCHOR_CURSOR")
            GameTooltip:SetText(GuildHelper:Trans("LID_CONGRATSPREVIEW"), 1, 1, 1)
            GameTooltip:AddLine(Log:PreviewCongrats(option, box:GetText()), 0.25, 1, 0.25, true)
            GameTooltip:Show()
        end)
        previewBox:SetScript("OnLeave", function() GameTooltip:Hide() end)

        tinsert(self.congratsRows, {option = option, box = box, placeholder = placeholder, preview = previewText, sync = syncRow})
        y = y - 54
    end

    panel:SetHeight(-y + 12)
    self.congratsPanel = panel

    return panel
end

function Settings:UpdateCongrats()
    local Log = GuildHelper.Log
    if not Log or not self.congratsRows then return end
    for _, entry in ipairs(self.congratsRows) do
        local defaultText = Log:GetDefaultCongratsTemplate(entry.option)
        entry.placeholder:SetText(defaultText)
        if not entry.box:HasFocus() then
            entry.box:SetText(Log:GetCustomCongratsTemplate(entry.option.key))
        end
        entry.sync(entry.box)
    end
end

function Settings:UpdateBodyHeight()
    if not self.body then return end
    local rightHeight = 0
    if self.mapPanel then rightHeight = rightHeight + self.mapPanel:GetHeight() + 16 end
    if self.invitePanel then rightHeight = rightHeight + self.invitePanel:GetHeight() + 16 end
    if self.discordPanel then rightHeight = rightHeight + self.discordPanel:GetHeight() + 16 end
    if self.tabsPanel then rightHeight = rightHeight + self.tabsPanel:GetHeight() + 16 end
    local leftHeight = 330 + 16
    if self.notificationPanel then leftHeight = leftHeight + self.notificationPanel:GetHeight() + 16 end
    local topHeight = max(leftHeight, rightHeight)
    local total = topHeight
    if self.congratsPanel then
        self.congratsPanel:ClearAllPoints()
        self.congratsPanel:SetPoint("TOPLEFT", self.body, "TOPLEFT", 0, -topHeight)
        total = topHeight + self.congratsPanel:GetHeight() + 16
    end
    self.body:SetHeight(max(630, total))
end

function Settings:UpdateTabs()
    if not self.tabRows then return end
    local available = {}
    for _, key in ipairs(Window:GetTabOrder()) do
        if Window:IsNavAvailable(key) then tinsert(available, key) end
    end
    local firstMovable, lastMovable = nil, nil
    for index, key in ipairs(available) do
        if Window:CanMoveTab(key) then
            firstMovable = firstMovable or index
            lastMovable = index
        end
    end
    for index, entry in ipairs(self.tabRows) do
        local key = available[index]
        if key then
            entry.row.tabKey = key
            entry.row:Show()
            entry.icon:SetTexture("Interface\\Icons\\" .. (Window.NAVICONS[key] or "INV_Misc_QuestionMark"))
            Theme:SetTrans(entry.title, Window:GetNavLabel(key))
            local canHide = Window:CanHideTab(key)
            local hidden = Window:IsTabHidden(key)
            entry.check:SetChecked(not hidden)
            entry.check:SetEnabled(canHide)
            entry.check:SetAlpha(canHide and 1 or 0.45)
            entry.title:SetAlpha(canHide and (hidden and 0.5 or 1) or 0.75)
            entry.icon:SetAlpha(hidden and 0.45 or 1)
            local movable = Window:CanMoveTab(key)
            entry.up:SetShown(movable)
            entry.down:SetShown(movable)
            if movable then
                local canUp = firstMovable ~= nil and index > firstMovable
                local canDown = lastMovable ~= nil and index < lastMovable
                entry.up:SetEnabled(canUp)
                entry.up:SetAlpha(canUp and 1 or 0.25)
                entry.down:SetEnabled(canDown)
                entry.down:SetAlpha(canDown and 1 or 0.25)
            end
        else
            entry.row.tabKey = nil
            entry.row:Hide()
        end
    end
    if self.tabsPanel then
        self.tabsPanel:SetHeight(76 + #available * self.MAPROW + 12)
        self:UpdateBodyHeight()
    end
end

function Settings:UpdateMap()
    for _, rows in ipairs({self.mapRows or {}, self.inviteRows or {}, self.displayRows or {}, self.notificationRows or {}}) do
        for _, entry in ipairs(rows) do
            if entry.check and entry.option then
                entry.check:SetChecked(self:GetMapOption(entry.option.key))
            end
            if entry.chatCheck and entry.chatOption then
                entry.chatCheck:SetChecked(self:GetMapOption(entry.chatOption.key))
            end
            if entry.option then
                entry.row:SetAlpha(self:IsMapOptionEnabled(entry.option) and 1 or 0.45)
            end
        end
    end

    if self.mapSharePill and GuildHelper.GetPositionShareMode then
        self:SetPill(self.mapSharePill, Members:GetOptionLabel(self:GetPositionShareOptions(), GuildHelper:GetPositionShareMode()), 210)
    end

    if self.guildPwdBox and GuildHelper.GetGuildPasswordState then
        local pwd, usePwd, activeTag, isGM, guildKey = GuildHelper:GetGuildPasswordState()
        local hasActive = type(activeTag) == "string" and activeTag ~= ""
        local showGM = guildKey ~= nil and isGM
        local showMember = guildKey ~= nil and not isGM and hasActive
        local showBox = showGM or showMember
        self.guildPwdBox:SetShown(showBox)
        if showBox then
            Theme:SetTrans(self.guildPwdTitle, showGM and "LID_GUILDPASSWORDSETUP" or "LID_GUILDPASSWORDENTER")
            if self.guildPwdEdit and not self.guildPwdEdit:HasFocus() then self.guildPwdEdit:SetText(pwd) end
            local matches = false
            if pwd ~= "" and guildKey ~= nil then
                if isGM or not hasActive then
                    matches = true
                else
                    matches = GuildHelper:ComputeGuildPasswordTag(guildKey, pwd) == activeTag
                end
            end

            if showGM then
                if pwd ~= "" then
                    self.guildPwdStatus:SetText("|cff40ff60" .. GuildHelper:Trans("LID_GUILDPASSWORDSTATUS_GMACTIVE") .. "|r")
                else
                    self.guildPwdStatus:SetText("|cffaaaaaa" .. GuildHelper:Trans("LID_GUILDPASSWORDSTATUS_GMOFF") .. "|r")
                end
            else
                if pwd == "" then
                    self.guildPwdStatus:SetText("|cffaaaaaa" .. GuildHelper:Trans("LID_GUILDPASSWORDSTATUS_OPTIONAL") .. "|r")
                elseif matches then
                    self.guildPwdStatus:SetText("|cff40ff60" .. GuildHelper:Trans("LID_GUILDPASSWORDSTATUS_MATCH") .. "|r")
                else
                    self.guildPwdStatus:SetText("|cffff5555" .. GuildHelper:Trans("LID_GUILDPASSWORDSTATUS_MISMATCH") .. "|r")
                end
            end

            local showUse = (showGM and pwd ~= "") or showMember
            self.guildPwdUseEnabled = matches
            if self.guildPwdUseRow then
                self.guildPwdUseRow:SetShown(showUse)
                self.guildPwdUseRow:SetAlpha(matches and 1 or 0.45)
            end
            if self.guildPwdUseCheck then self.guildPwdUseCheck:SetChecked(usePwd and matches) end
            self.guildPwdBox:SetHeight(showUse and 120 or 82)
            if self.mapPanel then self.mapPanel:SetHeight((self.mapBaseHeight or 260) + (showUse and 128 or 90)) end
        elseif self.mapPanel then
            self.mapPanel:SetHeight(self.mapBaseHeight or 260)
        end

        if self.UpdateBodyHeight then self:UpdateBodyHeight() end
    end

    if self.inviteWord and not self.inviteWord:HasFocus() then
        self.inviteWord:SetText(GuildHelper:GetConfig("GUILDINVITEWORD", ""))
        self.inviteWord:SetAlpha(self:GetMapOption("GUILDINVITEKEYWORD") and 1 or 0.45)
    end
end

function Settings:UpdateWindowKey()
    if not self.keyPill then return end
    local key = GuildHelper:GetConfig("WINDOWKEY", "SHIFT-J")
    self:SetPill(self.keyPill, self.capturingKey and GuildHelper:Trans("LID_PRESSKEY") or (key == "" and NOT_BOUND or GetBindingText(key, "KEY_")))
end

function Settings:StopKeyCapture()
    self.capturingKey = false
    if self.keyPill then self.keyPill:EnableKeyboard(false) end
    self:UpdateWindowKey()
end

function Settings:CreateWindowKey(panel)
    self.keyPill = self:CreateRow(panel, -254, "LID_WINDOWKEY", "LID_WINDOWKEYDESC")
    self.keyPill:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    self.keyPill:SetScript("OnClick", function(sel, button)
        if button == "RightButton" then
            GuildHelper:SetConfig("WINDOWKEY", "")
            GuildHelper:ApplyWindowKey()
            Settings:StopKeyCapture()
            return
        end

        Settings.capturingKey = true
        sel:EnableKeyboard(true)
        sel:SetPropagateKeyboardInput(false)
        Settings:UpdateWindowKey()
    end)

    self.keyPill:SetScript("OnKeyDown", function(_, key)
        if key == "ESCAPE" then
            Settings:StopKeyCapture()
            return
        end

        if key == "LSHIFT" or key == "RSHIFT" or key == "LCTRL" or key == "RCTRL" or key == "LALT" or key == "RALT" then return end
        if IsShiftKeyDown() then key = "SHIFT-" .. key end
        if IsControlKeyDown() then key = "CTRL-" .. key end
        if IsAltKeyDown() then key = "ALT-" .. key end
        GuildHelper:SetConfig("WINDOWKEY", key)
        GuildHelper:ApplyWindowKey()
        Settings:StopKeyCapture()
    end)

    self.keyPill:SetScript("OnHide", function() Settings:StopKeyCapture() end)
    self.keyPill:EnableKeyboard(false)
end

function Settings:Update()
    self:UpdateCharacter()
    if self.langPill == nil then return end
    self:SetPill(self.langPill, Members:GetOptionLabel(self:GetLanguageOptions(), GuildHelper:GetConfig("LANGUAGE", "auto")))
    self:SetPill(self.designPill, Members:GetOptionLabel(self:GetDesignOptions(), GuildHelper:GetDesign()))
    self:UpdateWindowKey()
    self:UpdateMap()
    self:UpdateTabs()
    self:UpdateCongrats()
end

function Settings:CreateDualNotifyRow(panel, y, option, chatOption)
    local row = CreateFrame("Button", nil, panel)
    row:SetPoint("TOPLEFT", panel, "TOPLEFT", 10 + (option.indent or 0) * 20, y)
    row:SetPoint("RIGHT", panel, "RIGHT", -10, 0)
    row:SetHeight(self.MAPROW)

    local chatCheck
    if chatOption then
        chatCheck = self:CreateCheck(row)
        chatCheck:SetPoint("CENTER", row, "RIGHT", -32, 0)
        chatCheck:SetScript("OnClick", function() Settings:ToggleMapOption(chatOption) end)
        chatCheck:SetScript("OnEnter", function(sel) Settings:ShowMapTooltip(sel, chatOption) end)
        chatCheck:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end

    local popupCheck
    if not option.chatOnly then
        popupCheck = self:CreateCheck(row)
        popupCheck:SetPoint("CENTER", row, "RIGHT", -96, 0)
        popupCheck:SetScript("OnClick", function() Settings:ToggleMapOption(option) end)
        popupCheck:SetScript("OnEnter", function(sel) Settings:ShowMapTooltip(sel, option) end)
        popupCheck:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end

    local title = Theme:Text(row, 13, "text")
    local badgeAdded = option.added or (chatOption and chatOption.added)
    if badgeAdded and GuildHelper.UI and GuildHelper.UI.IsNew and GuildHelper.UI:IsNew(badgeAdded) then
        local badge = Theme:Text(row, 11, "accent")
        badge:SetPoint("LEFT", row, "LEFT", 8, 0)
        badge.ghFormat = "[%s]"
        Theme:SetTrans(badge, "LID_NEW", true)
        title:SetPoint("LEFT", badge, "RIGHT", 6, 0)
    else
        title:SetPoint("LEFT", row, "LEFT", 8, 0)
    end
    title:SetPoint("RIGHT", row, "RIGHT", -126, 0)
    title:SetJustifyH("LEFT")
    title:SetWordWrap(false)
    Theme:SetTrans(title, option.label)
    row:SetScript("OnEnter", function(sel) Settings:ShowMapTooltip(sel, option) end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)

    return {row = row, check = popupCheck, chatCheck = chatCheck, option = not option.chatOnly and option or nil, chatOption = chatOption}
end

function Settings:FindChatOption(key)
    if not key then return nil end
    for _, opt in ipairs(self:GetChatOptions()) do
        if opt.key == key then return opt end
    end
    if self.chatLogAllOption and self.chatLogAllOption.key == key then return self.chatLogAllOption end

    return nil
end

function Settings:CreateNotificationPanel(content, anchor)
    local panel = CreateFrame("Frame", nil, content)
    panel:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -16)
    panel:SetSize(self.WIDTH, 282)
    Theme:Panel(panel, "panel", "border", 9)
    local header = Theme:Text(panel, 11, "muted")
    header:SetPoint("TOPLEFT", panel, "TOPLEFT", 18, -16)
    Theme:SetTrans(header, "LID_NOTIFICATIONS", true)
    self:GetNotificationOptions()
    self:GetChatOptions()
    self.notificationRows = {}
    local y, group = -36, nil
    if self.whatsNew then
        self.whatsNew:AddSettingsCheckbox({
            AddCheckbox = function(_, options) return Settings:CreateWhatsNewRow(panel, y, options) end
        })
        y = y - self.MAPROW - 4
    end
    local layout = self:GetNotificationLayout()
    local dualGroup = {}
    for _, option in ipairs(layout) do
        if option.chatKey or option.chatOnly then dualGroup[option.group] = true end
    end
    for _, option in ipairs(layout) do
        if option.group ~= group then
            group = option.group
            local sub = Theme:Text(panel, 12, "text")
            sub:SetPoint("TOPLEFT", panel, "TOPLEFT", 18, y - 6)
            Theme:SetTrans(sub, group)
            if dualGroup[group] then
                local popHead = Theme:Text(panel, 11, "muted")
                popHead:SetPoint("CENTER", panel, "TOPRIGHT", -106, y - 12)
                Theme:SetTrans(popHead, "LID_NOTIFYPOPUPCOL")
                local chatHead = Theme:Text(panel, 11, "muted")
                chatHead:SetPoint("CENTER", panel, "TOPRIGHT", -42, y - 12)
                Theme:SetTrans(chatHead, "LID_NOTIFYCHATCOL")
            end
            y = y - 26
        end
        local entry
        if option.chatKey or option.chatOnly then
            local chatOpt = self:FindChatOption(option.chatKey or option.key)
            entry = self:CreateDualNotifyRow(panel, y, option, chatOpt)
        else
            entry = self:CreateMapRow(panel, 1, option)
            entry.row:ClearAllPoints()
            entry.row:SetPoint("TOPLEFT", panel, "TOPLEFT", 10 + (option.indent or 0) * 20, y)
            entry.row:SetPoint("RIGHT", panel, "RIGHT", -10, 0)
        end
        y = y - self.MAPROW
        tinsert(self.notificationRows, entry)
    end

    local position = Members:CreateButton(panel, "LID_NOTIFICATIONPOSITION")
    position:SetPoint("TOPLEFT", panel, "TOPLEFT", 18, y - 6)
    panel:SetHeight(-y + 6 + 32 + 4 + 32 + 16)
    position:SetWidth(self.WIDTH - 36)
    position:SetScript("OnClick", function()
        GuildHelper.Notifications:SetEditing(not GuildHelper.Notifications.editing)
    end)

    local test = Members:CreateButton(panel, "LID_NOTIFICATIONTEST")
    test:SetPoint("TOPLEFT", position, "BOTTOMLEFT", 0, -4)
    test:SetWidth(self.WIDTH - 36)
    test:SetScript("OnClick", function() GuildHelper.Notifications:Test() end)

    return panel
end

function Settings:GetNotificationOptions()
    if self.notificationOptions then return self.notificationOptions end
    local Notifications = GuildHelper.Notifications
    self.notificationOptions, self.newNotificationOptions, self.logNotificationOptions, self.holdNotificationOptions = {}, {}, {}, {}
    self.muteAllOption = {key = "NOTIFYMUTEALL", default = false, label = "LID_NOTIFYMUTEALL", desc = "LID_NOTIFYMUTEALLDESC", display = true, added = Notifications.MUTEADDED, group = "LID_NOTIFYGENERAL"}
    tinsert(self.notificationOptions, self.muteAllOption)
    for _, kind in ipairs(Notifications.HOLDKINDS) do
        local option = {key = "NOTIFYHOLD" .. kind, default = true, label = "LID_NOTIFYHOLD" .. kind, desc = "LID_NOTIFYHOLDDESC", display = true, added = Notifications.HOLDADDED, group = "LID_NOTIFYHOLD"}
        tinsert(self.holdNotificationOptions, option)
        tinsert(self.notificationOptions, option)
    end
    for _, group in ipairs(Notifications.GROUPS) do
        for _, kind in ipairs(group.kinds) do
            local added = (Notifications.ADDED_BY_KIND and Notifications.ADDED_BY_KIND[kind]) or group.added or Notifications.ADDED
            local option = {key = "NOTIFY" .. kind, chatKey = "CHAT" .. kind, default = false, label = "LID_NOTIFICATION" .. kind, display = true, added = added, group = group.label}
            tinsert(self.newNotificationOptions, option)
            tinsert(self.notificationOptions, option)
        end
        if group.label == "LID_GROUPFINDER" then
            local watchOpt = {key = "NOTIFYWATCH", chatKey = "CHATWATCH", default = false, label = "LID_NOTIFYWATCH", desc = "LID_NOTIFYWATCHDESC", display = true, added = Notifications.MUTEADDED, group = group.label}
            tinsert(self.newNotificationOptions, watchOpt)
            tinsert(self.notificationOptions, watchOpt)
        elseif group.label == "LID_EVENTS" then
            local reminderOpt = {key = "NOTIFYEVENTREMINDER", chatKey = "CHATEVENTREMINDER", default = false, label = "LID_NOTIFYEVENTREMINDER", desc = "LID_NOTIFYEVENTREMINDERDESC", display = true, added = Notifications.MUTEADDED, group = group.label}
            tinsert(self.newNotificationOptions, reminderOpt)
            tinsert(self.notificationOptions, reminderOpt)
        end
    end
    self.maxLevelNotifyOption = {key = "NOTIFYMAXLEVEL", chatKey = "MAXLEVELCHAT", default = false, label = "LID_MAXLEVELCHAT", desc = "LID_MAXLEVELCHATDESC", display = true, added = Notifications.MUTEADDED, group = "LID_GUILDLOG", indent = 1}
    tinsert(self.logNotificationOptions, self.maxLevelNotifyOption)
    tinsert(self.notificationOptions, self.maxLevelNotifyOption)
    for _, option in ipairs(GuildHelper.Log and GuildHelper.Log:GetNotifyOptions() or {}) do
        option.group, option.indent = "LID_GUILDLOG", 1
        option.chatKey = option.key:gsub("^NOTIFY", "CHAT")
        tinsert(self.logNotificationOptions, option)
        tinsert(self.notificationOptions, option)
    end
    self.hcNotificationOptions = {
        {key = "NOTIFYHCSOS", chatKey = "CHATHCSOS", default = false, label = "LID_HCSOSNOTIFY", display = true, added = Notifications.MUTEADDED, group = "LID_HARDCORE"},
        {key = "HCDANGERWARN", default = true, label = "LID_HCDANGEROPT", display = true, added = Notifications.MUTEADDED, group = "LID_HARDCORE"},
        {key = "HCDEATHPINS", default = true, label = "LID_HCDEATHPINSOPT", display = true, added = Notifications.MUTEADDED, group = "LID_HARDCORE"}
    }
    for _, option in ipairs(self.hcNotificationOptions) do
        tinsert(self.notificationOptions, option)
    end
    self.logAllOption = {key = "NOTIFYLOGALL", chatKey = "CHATLOGALL", label = "LID_NOTIFYLOGALL", display = true, added = Notifications.ADDED, group = "LID_GUILDLOG", master = true}

    return self.notificationOptions
end

function Settings:GetNotificationLayout()
    local list = {}
    if self.muteAllOption then tinsert(list, self.muteAllOption) end
    for _, option in ipairs(self.holdNotificationOptions) do tinsert(list, option) end
    for _, option in ipairs(self.newNotificationOptions) do tinsert(list, option) end
    if #self.logNotificationOptions > 0 then tinsert(list, self.logAllOption) end
    for _, option in ipairs(self.logNotificationOptions) do tinsert(list, option) end
    if GuildHelper.Hardcore and GuildHelper.Hardcore:IsActive() then
        for _, option in ipairs(self.hcNotificationOptions or {}) do tinsert(list, option) end
    end

    return list
end

function Settings:GetChatOptions()
    if self.chatOptions then return self.chatOptions end
    local Notifications = GuildHelper.Notifications
    self.chatOptions, self.newChatOptions, self.logChatOptions = {}, {}, {}
    for _, group in ipairs(Notifications.GROUPS) do
        for _, kind in ipairs(group.kinds) do
            local key = "CHAT" .. kind
            local option = {key = key, default = Notifications.CHAT_DEFAULT_ON[key] == true, label = "LID_NOTIFICATION" .. kind, display = true, added = Notifications.MUTEADDED, group = group.label}
            tinsert(self.newChatOptions, option)
            tinsert(self.chatOptions, option)
        end
        if group.label == "LID_GROUPFINDER" then
            local watchOpt = {key = "CHATWATCH", default = Notifications.CHAT_DEFAULT_ON.CHATWATCH == true, label = "LID_NOTIFYWATCH", desc = "LID_NOTIFYWATCHDESC", display = true, added = Notifications.MUTEADDED, group = group.label}
            tinsert(self.newChatOptions, watchOpt)
            tinsert(self.chatOptions, watchOpt)
        elseif group.label == "LID_EVENTS" then
            local reminderOpt = {key = "CHATEVENTREMINDER", default = Notifications.CHAT_DEFAULT_ON.CHATEVENTREMINDER == true, label = "LID_NOTIFYEVENTREMINDER", desc = "LID_NOTIFYEVENTREMINDERDESC", display = true, added = Notifications.MUTEADDED, group = group.label}
            tinsert(self.newChatOptions, reminderOpt)
            tinsert(self.chatOptions, reminderOpt)
        end
    end
    self.maxLevelChatOption = {key = "MAXLEVELCHAT", default = true, label = "LID_MAXLEVELCHAT", desc = "LID_MAXLEVELCHATDESC", display = true, added = Notifications.MUTEADDED, group = "LID_GUILDLOG", indent = 1}
    tinsert(self.logChatOptions, self.maxLevelChatOption)
    tinsert(self.chatOptions, self.maxLevelChatOption)
    for _, option in ipairs(GuildHelper.Log and GuildHelper.Log:GetChatOptions() or {}) do
        option.group, option.indent = "LID_GUILDLOG", 1
        tinsert(self.logChatOptions, option)
        tinsert(self.chatOptions, option)
    end
    self.hcChatOptions = {
        {key = "CHATHCSOS", default = false, label = "LID_HCSOSNOTIFY", display = true, added = Notifications.MUTEADDED, group = "LID_HARDCORE"}
    }
    for _, option in ipairs(self.hcChatOptions) do
        tinsert(self.chatOptions, option)
    end
    self.chatLogAllOption = {key = "CHATLOGALL", label = "LID_NOTIFYLOGALL", display = true, added = Notifications.MUTEADDED, group = "LID_GUILDLOG", master = true}

    return self.chatOptions
end

function Settings:GetChatLayout()
    self:GetChatOptions()
    local list = {}
    for _, option in ipairs(self.newChatOptions or {}) do tinsert(list, option) end
    if #(self.logChatOptions or {}) > 0 then tinsert(list, self.chatLogAllOption) end
    for _, option in ipairs(self.logChatOptions or {}) do tinsert(list, option) end
    if GuildHelper.Hardcore and GuildHelper.Hardcore:IsActive() then
        for _, option in ipairs(self.hcChatOptions or {}) do tinsert(list, option) end
    end

    return list
end

function Settings:CreateWhatsNewRow(panel, y, options)
    local entry = self:CreateMapRow(panel, 1, {key = "WHATSNEWROW", label = options.label})
    entry.row:ClearAllPoints()
    entry.row:SetPoint("TOPLEFT", panel, "TOPLEFT", 10, y)
    entry.row:SetPoint("RIGHT", panel, "RIGHT", -10, 0)
    local checked = options.value == true
    entry.check:SetChecked(checked)
    local proxy = {}
    function proxy:SetChecked(value)
        checked = value == true
        entry.check:SetChecked(checked)
    end

    function proxy:GetChecked()
        return checked
    end

    for _, frame in ipairs({entry.row, entry.check}) do
        frame:SetScript("OnClick", function()
            proxy:SetChecked(not checked)
            options.func(checked)
        end)
        frame:SetScript("OnEnter", nil)
    end

    return proxy
end

function Settings:GetWhatsNewSettings()
    local elements = {}
    local top = {settingLabel = "LID_NOTIFICATIONS", level = 1}
    local groups = {}
    self:GetNotificationOptions()
    for _, option in ipairs(self:GetNotificationLayout()) do
        if option.added and not option.chatOnly then
            local key = option.key
            groups[option.group] = groups[option.group] or {settingLabel = option.group, category = top, level = 2}
            tinsert(elements, {
                settingLabel = option.label,
                added = option.added,
                indent = option.indent,
                category = groups[option.group],
                checkbox = {
                    GetChecked = function() return Settings:GetMapOption(key) end,
                    SetChecked = function(_, value)
                        if Settings:GetMapOption(key) ~= (value == true) then Settings:ToggleMapOption(option) end
                    end
                },
                setting = {label = option.label, added = option.added}
            })
        end
    end

    local chatTop = {settingLabel = "LID_CHATMESSAGES", level = 1}
    local chatGroups = {}
    for _, option in ipairs(self:GetChatLayout()) do
        if option.added then
            local key = option.key
            chatGroups[option.group] = chatGroups[option.group] or {settingLabel = option.group, category = chatTop, level = 2}
            tinsert(elements, {
                settingLabel = option.label,
                added = option.added,
                indent = option.indent,
                category = chatGroups[option.group],
                checkbox = {
                    GetChecked = function() return Settings:GetMapOption(key) end,
                    SetChecked = function(_, value)
                        if Settings:GetMapOption(key) ~= (value == true) then Settings:ToggleMapOption(option) end
                    end
                },
                setting = {label = option.label, added = option.added}
            })
        end
    end

    if GuildHelper:IsGuildOfficer() then
        local mgmt = {settingLabel = "LID_MANAGEMENT", level = 1}
        local officerCat = {settingLabel = "LID_MANAGEMENTOFFICERSETTINGS", category = mgmt, level = 2}
        tinsert(elements, {
            settingLabel = "LID_GUILDLINKSWHATSNEW",
            whatsNew = "LID_GUILDLINKSWHATSNEWDESC",
            added = "2026-12-21",
            category = officerCat,
        })
        tinsert(elements, {
            settingLabel = "LID_GUILDCOMMWHATSNEW",
            whatsNew = "LID_GUILDCOMMWHATSNEWDESC",
            added = "2026-12-21",
            category = officerCat,
        })
        tinsert(elements, {
            settingLabel = "LID_GUILDSRWHATSNEW",
            whatsNew = "LID_GUILDSRWHATSNEWDESC",
            added = "2026-12-21",
            category = officerCat,
        })
    end

    return {elements = elements}
end

function Settings:InitWhatsNew()
    if self.whatsNew or not GuildHelper.CreateUIWhatsNew then return end
    GHTAB = GHTAB or {}
    GHTAB.WHATSNEW = GHTAB.WHATSNEW or {}
    self.whatsNew = GuildHelper:CreateUIWhatsNew({
        name = "GuildHelperWhatsNew",
        title = "GuildHelper",
        db = GHTAB.WHATSNEW,
        since = GuildHelper.Notifications.ADDED,
        getSettings = function() return Settings:GetWhatsNewSettings() end
    })
end

function Settings:ToggleLogNotifications()
    local enable = false
    for _, option in ipairs(self.logNotificationOptions or {}) do
        if not self:GetMapOption(option.key) then enable = true end
    end
    for _, option in ipairs(self.logNotificationOptions or {}) do GuildHelper:SetConfig(option.key, enable) end
    self:UpdateMap()
end

function Settings:ToggleChatLogNotifications()
    local enable = false
    for _, option in ipairs(self.logChatOptions or {}) do
        if not self:GetMapOption(option.key) then enable = true end
    end
    for _, option in ipairs(self.logChatOptions or {}) do GuildHelper:SetConfig(option.key, enable) end
    self:UpdateMap()
end

function Settings:Build(content)
    Window:CreatePageTitle(content, "LID_SETTINGS")
    local scroll = CreateFrame("ScrollFrame", nil, content)
    scroll:SetPoint("TOPLEFT", content, "TOPLEFT", Window.PADDING, -80)
    scroll:SetPoint("BOTTOMRIGHT", content, "BOTTOMRIGHT", -Window.PADDING, Window.PADDING)
    local body = CreateFrame("Frame", nil, scroll)
    body:SetSize(self.WIDTH + 16 + self.MAPWIDTH, 630)
    scroll:SetScrollChild(body)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(sel, delta)
        sel:SetVerticalScroll(min(max(sel:GetVerticalScroll() - delta * 40, 0), sel:GetVerticalScrollRange()))
    end)

    scroll:SetScript("OnScrollRangeChanged", function(sel)
        sel:SetVerticalScroll(min(sel:GetVerticalScroll(), sel:GetVerticalScrollRange()))
    end)
    GuildHelper.Feedback:AddThumb(scroll, 2)

    local panel = CreateFrame("Frame", nil, body)
    panel:SetPoint("TOPLEFT", body, "TOPLEFT", 0, 0)
    panel:SetSize(self.WIDTH, 330)
    Theme:Panel(panel, "panel", "border", 9)
    self.langPill = self:CreateRow(panel, -20, "LID_LANGUAGE", "LID_LANGUAGEDESC", true)
    self.langPill:SetScript("OnClick", function(sel)
        Members:OpenMenu(sel, Settings:GetLanguageOptions(), GuildHelper:GetConfig("LANGUAGE", "auto"), function(value) GuildHelper:SetLanguage(value) end)
    end)

    local line = Theme:Line(panel, "divider")
    line:SetHeight(1)
    line:SetPoint("TOPLEFT", panel, "TOPLEFT", 1, -66)
    line:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -1, -66)
    self.designPill = self:CreateRow(panel, -86, "LID_DESIGN", "LID_DESIGNDESC", true)
    self.designPill:SetScript("OnClick", function(sel)
        Members:OpenMenu(sel, Settings:GetDesignOptions(), GuildHelper:GetDesign(), function(value) GuildHelper:SetDesign(value) end)
    end)

    local displayLine = Theme:Line(panel, "divider")
    displayLine:SetHeight(1)
    displayLine:SetPoint("TOPLEFT", panel, "TOPLEFT", 1, -132)
    displayLine:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -1, -132)
    self.displayRows = {}
    for index, option in ipairs(self.DISPLAYOPTIONS) do
        local entry = self:CreateMapRow(panel, index, option)
        entry.row:ClearAllPoints()
        entry.row:SetPoint("TOPLEFT", panel, "TOPLEFT", 10, -132 - (index - 1) * 36)
        entry.row:SetPoint("RIGHT", panel, "RIGHT", -10, 0)
        entry.row:SetHeight(36)
        self.displayRows[index] = entry
    end

    self:CreateWindowKey(panel)
    self:CreateMapPanel(body, panel)
    self:CreateInvitePanel(body, panel)
    self:CreateDiscordPanel(body, panel)
    self:CreateTabsPanel(body, panel)
    local notifications = self:CreateNotificationPanel(body, panel)
    self:CreateCongratsPanel(body, notifications)
    self.body = body
    self.notificationPanel = notifications
    self:UpdateBodyHeight()
    if not self.hooked then
        self.hooked = true
        Theme:OnRefresh(function() Settings:Update() end)
    end

    content.OnPageShow = function() Settings:Update() end
    content.OnPageHide = function()
        Settings:StopKeyCapture()
        if Members.menu then Members.menu:Hide() end
    end
end

Settings.SETUPWIDTH = 520
Settings.SETUPHEIGHT = 290
function Settings:CreateSetup()
    local frame = Window.frame
    local popup = CreateFrame("Frame", nil, frame)
    popup:SetAllPoints(frame)
    popup:SetFrameLevel(frame:GetFrameLevel() + 50)
    popup:EnableMouse(true)
    local dim = popup:CreateTexture(nil, "BACKGROUND")
    dim:SetAllPoints(popup)
    dim:SetColorTexture(0, 0, 0, 0.55)
    local box = Window:CreateStyledFrame(nil, popup)
    box:SetSize(self.SETUPWIDTH, self.SETUPHEIGHT)
    box:SetPoint("CENTER", popup, "CENTER", 0, 0)
    box:SetFrameLevel(popup:GetFrameLevel() + 1)
    box:EnableMouse(true)
    box:SetMovable(true)
    box:SetClampedToScreen(true)
    box:RegisterForDrag("LeftButton")
    box:SetScript("OnDragStart", box.StartMoving)
    box:SetScript("OnDragStop", box.StopMovingOrSizing)
    Window:SetupMainFrame(box)
    if box.CloseButton then box.CloseButton:Hide() end
    local title = Theme:Text(box, 18, "text")
    title:SetPoint("TOPLEFT", box, "TOPLEFT", 24, -24)
    title:SetPoint("RIGHT", box, "RIGHT", -24, 0)
    title:SetJustifyH("LEFT")
    Theme:SetTrans(title, "LID_SETUPTITLE")
    local desc = Theme:Text(box, 12.5, "muted")
    desc:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -8)
    desc:SetPoint("RIGHT", box, "RIGHT", -24, 0)
    desc:SetJustifyH("LEFT")
    desc:SetWordWrap(true)
    Theme:SetTrans(desc, "LID_SETUPDESC")
    local panel = CreateFrame("Frame", nil, box)
    panel:SetPoint("TOPLEFT", box, "TOPLEFT", 16, -94)
    panel:SetPoint("TOPRIGHT", box, "TOPRIGHT", -16, -94)
    panel:SetHeight(132)
    Theme:Panel(panel, "panel", "border", 9)
    popup.langPill = self:CreateRow(panel, -20, "LID_LANGUAGE", "LID_LANGUAGEDESC", true)
    popup.langPill:SetScript("OnClick", function(sel)
        Members:OpenMenu(sel, Settings:GetLanguageOptions(), GuildHelper:GetConfig("LANGUAGE", "auto"), function(value) GuildHelper:SetLanguage(value) end)
    end)

    local line = Theme:Line(panel, "divider")
    line:SetHeight(1)
    line:SetPoint("TOPLEFT", panel, "TOPLEFT", 1, -66)
    line:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -1, -66)
    popup.designPill = self:CreateRow(panel, -86, "LID_DESIGN", "LID_DESIGNDESC", true)
    popup.designPill:SetScript("OnClick", function(sel)
        Members:OpenMenu(sel, Settings:GetDesignOptions(), GuildHelper:GetDesign(), function(value) GuildHelper:SetDesign(value) end)
    end)

    local done = Members:CreateButton(box, "LID_SETUPDONE", true)
    done:SetWidth(150)
    done:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -16, 16)
    done:SetScript("OnClick", function() Settings:FinishSetup() end)
    popup:Hide()
    self.setup = popup

    return popup
end

function Settings:UpdateSetup()
    local popup = self.setup
    if popup == nil then return end
    self:SetPill(popup.langPill, Members:GetOptionLabel(self:GetLanguageOptions(), GuildHelper:GetConfig("LANGUAGE", "auto")))
    self:SetPill(popup.designPill, Members:GetOptionLabel(self:GetDesignOptions(), GuildHelper:GetDesign()))
end

function Settings:ShowSetup()
    if GuildHelper:GetConfig("SETUPDONE", false) or Window.frame == nil then return end
    if not self.setupHooked then
        self.setupHooked = true
        Theme:OnRefresh(function() Settings:UpdateSetup() end)
    end

    local popup = self.setup or self:CreateSetup()
    popup:Show()
    self:UpdateSetup()
end

function Settings:FinishSetup()
    GuildHelper:SetConfig("SETUPDONE", true)
    if Members.menu then Members.menu:Hide() end
    if self.setup then self.setup:Hide() end
end

Window:OnRebuild(function()
    Settings.setup = nil
    Settings.mainCheck = nil
    Settings.langPill = nil
    Settings.mapPanel = nil
    Settings.mapSharePill = nil
    Settings.guildPwdBox = nil
    Settings.guildPwdTitle = nil
    Settings.guildPwdStatus = nil
    Settings.guildPwdEdit = nil
    Settings.guildPwdSave = nil
    Settings.guildPwdClear = nil
    Settings.guildPwdUseRow = nil
    Settings.guildPwdUseCheck = nil
    Settings.tabsPanel = nil
    Settings.tabRows = nil
    Settings.congratsPanel = nil
    Settings.congratsRows = nil
    Settings.body = nil
    Settings.notificationPanel = nil
end)

Window:SetPageBuilder("settings", function(content) Settings:Build(content) end)

Settings.events = CreateFrame("Frame")
Settings.events:RegisterEvent("PLAYER_LOGIN")
Settings.events:RegisterEvent("PLAYER_ENTERING_WORLD")
Settings.events:RegisterEvent("PLAYER_GUILD_UPDATE")
Settings.events:RegisterEvent("GUILD_ROSTER_UPDATE")
Settings.events:SetScript("OnEvent", function(sel, event)
    if event == "PLAYER_LOGIN" then
        Settings:InitWhatsNew()
        return
    end
    if event == "PLAYER_GUILD_UPDATE" or event == "GUILD_ROSTER_UPDATE" then
        Settings:UpdateMap()
        return
    end
    sel:UnregisterEvent("PLAYER_ENTERING_WORLD")
    C_Timer.After(4, function()
        if Settings.whatsNew and not InCombatLockdown() then Settings.whatsNew:ShowIfNew() end
    end)
end)
GuildHelper:AddSlash("ghwhatsnew", function()
    if not Settings.whatsNew then return end
    wipe(GHTAB.WHATSNEW.seen or {})
    GHTAB.WHATSNEW.enabled = nil
    Settings.whatsNew:ShowIfNew()
end)
