local _, GuildHelper = ...
local Sync = GuildHelper.Sync
local SyncDebug = {}
GuildHelper.SyncDebug = SyncDebug
SyncDebug.WIDTH = 460
SyncDebug.ROWHEIGHT = 20
SyncDebug.TOP = 54
SyncDebug.REFRESH = 0.5
SyncDebug.COLUMNS = {
    {"sent", "Sent", -150},
    {"received", "Received", -80},
    {"empty", "Empty", -18},
}

SyncDebug.ROWS = {
    {"bundle", "Login bundle (QB)"},
    {"map", "Guild map position"},
    {"info", "Info: item level, professions (I)"},
    {"specs", "Specs, main, Twitch (S/T/M)"},
    {"account", "Account characters (A)"},
    {"avatar", "Avatar (R)"},
    {"version", "Version (V)"},
    {"layer", "Layer (L)"},
    {"history", "Online history (H)"},
    {"recipes", "Recipes (P)"},
    {"query", "Info request (Q)"},
    {"events", "Events (EV)"},
    {"requests", "Wanted & Giveaway (RQ)"},
    {"guildlog", "Guild log (GL)"},
    {"raidhistory", "Raid history (RH)"},
    {"raidloot", "Raid loot & SR (RL)"},
    {"hardcore", "Hardcore (HC)"},
    {"polls", "Polls (PL)"},
    {"bank", "Guild bank (BK)"},
    {"groups", "Groups (F)"},
    {"orders", "Crafting orders (O)"},
    {"bridge", "Bridge (BR/GR)"},
    {"feedback", "Feedback"},
    {"unknown", "Other GuildHelper"},
    {"addons", "Other addons", true},
    {"none", "No addon message before", true},
}

function SyncDebug:CreateRow(frame, index, row)
    local y = -self.TOP - (index - 1) * self.ROWHEIGHT
    local line = {key = row[1]}
    if not row[3] then
        local check = CreateFrame("CheckButton", nil, frame, "UICheckButtonTemplate")
        check:SetSize(22, 22)
        check:SetPoint("TOPLEFT", frame, "TOPLEFT", 10, y + 1)
        check:SetScript("OnClick", function(sel)
            Sync:SetMuted(line.key, not sel:GetChecked())
            SyncDebug:Update()
        end)

        line.check = check
    end

    line.label = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    line.label:SetPoint("TOPLEFT", frame, "TOPLEFT", 36, y - 4)
    line.label:SetText(row[2])
    line.values = {}
    for _, column in ipairs(self.COLUMNS) do
        local text = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        text:SetPoint("TOPRIGHT", frame, "TOPRIGHT", column[3], y - 4)
        text:SetJustifyH("RIGHT")
        line.values[column[1]] = text
    end

    return line
end

function SyncDebug:CreateButton(frame, label, x, onClick)
    local button = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    button:SetSize(100, 22)
    button:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", x, 10)
    button:SetText(label)
    button:SetScript("OnClick", onClick)

    return button
end

function SyncDebug:SetAll(muted)
    for _, row in ipairs(self.ROWS) do
        if not row[3] then Sync:SetMuted(row[1], muted) end
    end

    self:Update()
end

function SyncDebug:Create()
    local rows = #self.ROWS + 1
    local frame = CreateFrame("Frame", nil, UIParent, "BasicFrameTemplateWithInset")
    frame:SetSize(self.WIDTH, self.TOP + (rows + 1) * self.ROWHEIGHT + 50)
    frame:SetPoint("CENTER")
    frame:SetFrameStrata("DIALOG")
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    if frame.TitleText then frame.TitleText:SetText("GuildHelper addon messages") end
    local hint = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    hint:SetPoint("TOPLEFT", frame, "TOPLEFT", 14, -32)
    hint:SetText("Checkbox = send to guild")
    for _, column in ipairs(self.COLUMNS) do
        local header = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        header:SetPoint("TOPRIGHT", frame, "TOPRIGHT", column[3], -32)
        header:SetText(column[2])
    end

    self.lines = {}
    for index, row in ipairs(self.ROWS) do
        self.lines[index] = self:CreateRow(frame, index, row)
    end

    self.total = self:CreateRow(frame, rows, {"total", "Total", true})
    self.total.label:SetFontObject("GameFontNormalSmall")
    local force = CreateFrame("CheckButton", nil, frame, "UICheckButtonTemplate")
    force:SetSize(22, 22)
    force:SetPoint("TOPLEFT", frame, "TOPLEFT", 10, -self.TOP - rows * self.ROWHEIGHT - 4)
    force:SetScript("OnClick", function(sel) GuildHelper:SetConfig("SYNCFORCEBUNDLE", sel:GetChecked() and true or nil) end)
    local forceLabel = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    forceLabel:SetPoint("LEFT", force, "RIGHT", 4, 0)
    forceLabel:SetText("Bundle at login even if old versions are online")
    self.force = force
    self:CreateButton(frame, "All on", 12, function() SyncDebug:SetAll(false) end)
    self:CreateButton(frame, "All off", 118, function() SyncDebug:SetAll(true) end)
    self:CreateButton(frame, "Reset", 224, function()
        wipe(Sync.stats)
        SyncDebug:Update()
    end)

    local elapsed = 0
    frame:SetScript("OnUpdate", function(_, delta)
        elapsed = elapsed + delta
        if elapsed < SyncDebug.REFRESH then return end
        elapsed = 0
        SyncDebug:Update()
    end)

    frame:SetScript("OnShow", function() Sync.reportEmpty = true end)
    frame:SetScript("OnHide", function() Sync.reportEmpty = nil end)
    self.frame = frame
end

function SyncDebug:Update()
    if self.frame == nil then return end
    self.force:SetChecked(GuildHelper:GetConfig("SYNCFORCEBUNDLE", false) == true)
    local totals = {sent = 0, received = 0, empty = 0}
    for _, line in ipairs(self.lines) do
        if line.check then line.check:SetChecked(not Sync.muted[line.key]) end
        local stats = Sync.stats[line.key]
        for _, column in ipairs(self.COLUMNS) do
            local value = stats and stats[column[1]] or 0
            totals[column[1]] = totals[column[1]] + value
            line.values[column[1]]:SetText(value)
            if column[1] == "empty" and value > 0 then
                line.values[column[1]]:SetTextColor(1, 0.5, 0)
            else
                line.values[column[1]]:SetTextColor(1, 1, 1)
            end
        end
    end

    for _, column in ipairs(self.COLUMNS) do
        self.total.values[column[1]]:SetText(totals[column[1]])
    end
end

function SyncDebug:Toggle()
    if self.frame == nil then
        self:Create()
        Sync.reportEmpty = true
    elseif self.frame:IsShown() then
        self.frame:Hide()

        return
    else
        self.frame:Show()
    end

    self:Update()
end
