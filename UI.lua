local _, VM = ...

local WINDOW_WIDTH = 1000
local OUTER_INSET, PANEL_GAP, PANEL_TOP, PANEL_HEIGHT = 7, 6, 72, 516
local WINDOW_HEIGHT = PANEL_TOP + PANEL_HEIGHT + 8
local PANEL_PADDING = 14
local MACRO_WIDTH, EDITOR_WIDTH = 236, 346
local ICON_WIDTH = WINDOW_WIDTH - 2 * OUTER_INSET - 2 * PANEL_GAP - MACRO_WIDTH - EDITOR_WIDTH
local EDITOR_X = OUTER_INSET + MACRO_WIDTH + PANEL_GAP
local ICON_X = EDITOR_X + EDITOR_WIDTH + PANEL_GAP
local FOOTER_HEIGHT = 27
local FOOTER_Y = -(PANEL_HEIGHT - FOOTER_HEIGHT - 8)
local GRID_COLUMNS, GRID_ROWS, CELL = 8, 8, 46
local PAGE_SIZE, MACRO_ROWS = GRID_COLUMNS * GRID_ROWS, 12
local frame, buildingFrame
local buildAttempts = 0
local WHITE = "Interface\\Buttons\\WHITE8X8"
local LOGO = "Interface\\AddOns\\VectorMacros\\Media\\Logo"
local TITLE = "Robn's Vector Macros"
local FONT = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
local unpack = unpack or table.unpack

-- Match the active Dark theme in BiS Ledger, including its header, typography,
-- outlined controls, and semantic action colors.
local colors = {
    base = { .105, .085, .070, 1 }, panel = { .145, .118, .096, 1 }, raised = { .205, .166, .127, 1 },
    edge = { .42, .33, .23, 1 }, gold = { .94, .79, .54, 1 }, muted = { .76, .69, .58, 1 },
    white = { .95, .90, .81, 1 }, green = { .52, .80, .61, 1 }, selected = { .31, .25, .16, 1 },
    red = { .94, .58, .49, 1 }, header = { .16, .095, .06, 1 },
    headerText = { 1, .88, .68, 1 }, headerMuted = { .92, .82, .65, 1 },
    primaryFill = { .18, .36, .25, 1 }, primaryInk = { 1, .96, .84, 1 },
}
local flatBackdrop = { bgFile = WHITE, edgeFile = WHITE, edgeSize = 1, tileEdge = false }

local outlinedFrames = setmetatable({}, { __mode = "k" })

-- Physical pixels keep the four edges equally thick even at fractional UI scales.
local function sizeOutline(control)
    local factor = PixelUtil and PixelUtil.GetPixelToUIUnitFactor and PixelUtil.GetPixelToUIUnitFactor()
    local scale = control:GetEffectiveScale()
    local pixel = factor and factor > 0 and factor < math.huge and scale and scale > 0 and factor / scale or 1
    local thickness = control.outlinePixels * pixel
    if control.outlineWidth == thickness then return end
    control.outlineWidth = thickness
    control.outline.left:SetWidth(thickness)
    control.outline.right:SetWidth(thickness)
    control.outline.top:SetHeight(thickness)
    control.outline.bottom:SetHeight(thickness)
end

local function refreshOutlines()
    for control in pairs(outlinedFrames) do sizeOutline(control) end
end

local function color(region, values)
    region:SetTextColor(unpack(values))
end

local function tintBorder(control, value)
    if control.outline then
        control:SetBackdropBorderColor(0, 0, 0, 0)
        sizeOutline(control)
        for _, line in pairs(control.outline) do
            line:SetColorTexture(unpack(value))
            if line.SetTexelSnappingBias then line:SetTexelSnappingBias(0) end
            if line.SetSnapToPixelGrid then line:SetSnapToPixelGrid(true) end
        end
    else
        control:SetBackdropBorderColor(unpack(value))
    end
end

local function outline(control, pixels)
    if control.outline then return end
    control.outline = {}
    control.outlinePixels = pixels or 1
    outlinedFrames[control] = true
    local edges = {
        { "left", "TOPLEFT", "BOTTOMLEFT" },
        { "right", "TOPRIGHT", "BOTTOMRIGHT" },
        { "top", "TOPLEFT", "TOPRIGHT" },
        { "bottom", "BOTTOMLEFT", "BOTTOMRIGHT" },
    }
    for _, edge in ipairs(edges) do
        local line = control:CreateTexture(nil, "OVERLAY", nil, 2)
        line:SetPoint(edge[2], control, edge[2])
        line:SetPoint(edge[3], control, edge[3])
        control.outline[edge[1]] = line
    end
end

local outlineEvents = CreateFrame("Frame")
outlineEvents:RegisterEvent("UI_SCALE_CHANGED")
outlineEvents:RegisterEvent("DISPLAY_SIZE_CHANGED")
outlineEvents:SetScript("OnEvent", refreshOutlines)

local function paintGradient(control, background)
    if not CreateColor or (control.skinKind ~= "header" and control.skinKind ~= "paper") then return end
    if not control.skinGradient then
        local gradient = control:CreateTexture(nil, "BACKGROUND", nil, 1)
        gradient:SetPoint("TOPLEFT", control, "TOPLEFT", 1, -1)
        gradient:SetPoint("BOTTOMRIGHT", control, "BOTTOMRIGHT", -1, 1)
        gradient:SetColorTexture(1, 1, 1, 1)
        control.skinGradient = gradient
    end
    local gradient = control.skinGradient
    if not gradient.SetGradient then gradient:Hide(); return end
    local function tone(red, green, blue)
        local function clamp(value) return math.max(0, math.min(1, value)) end
        return CreateColor(clamp(background[1] + red), clamp(background[2] + green), clamp(background[3] + blue), 1)
    end
    if control.skinKind == "header" then
        gradient:SetGradient("VERTICAL", tone(-.015, -.015, -.015), tone(.10, .075, .04))
    else
        gradient:SetGradient("VERTICAL", tone(-.018, -.025, -.025), tone(.025, .020, .016))
    end
    gradient:Show()
end

local function paint(control, background, border)
    control.themeBorder = border or colors.edge
    if not control.skinBackdrop then
        control:SetBackdrop(flatBackdrop)
        control.skinBackdrop = true
    end
    control:SetBackdropColor(unpack(background or colors.panel))
    paintGradient(control, background or colors.panel)
    outline(control, control.skinKind == "outer" and 2 or 1)
    tintBorder(control, control.hovered and colors.gold or control.themeBorder)
end

local function enterHover(control)
    control.hovered = true
    tintBorder(control, colors.gold)
end

local function leaveHover(control)
    control.hovered = nil
    tintBorder(control, control.themeBorder or colors.edge)
end

local function enable(control, enabled)
    control:SetEnabled(enabled)
    control:SetAlpha(enabled and 1 or .38)
    if not enabled then leaveHover(control) end
end

local function label(parent, text, x, y, size, tint, justify)
    local line = parent:CreateFontString(nil, "OVERLAY")
    line:SetFont(FONT, size or 12)
    color(line, tint or colors.white)
    line:SetJustifyH(justify or "LEFT")
    line:SetWordWrap(false)
    line:SetPoint("TOPLEFT", x, y)
    line:SetText(text)
    return line
end

local function button(parent, text, width, height, x, y, action)
    local control = CreateFrame("Button", nil, parent, "BackdropTemplate")
    control:SetSize(width, height)
    control:SetPoint("TOPLEFT", x, y)
    paint(control, colors.raised)
    control.label = control:CreateFontString(nil, "OVERLAY")
    control.label:SetFont(FONT, 12)
    control.label:SetJustifyH("CENTER")
    control.label:SetPoint("LEFT", 4, 0)
    control.label:SetPoint("RIGHT", -4, 0)
    control.label:SetText(text)
    color(control.label, colors.white)
    control:SetScript("OnClick", action)
    control:SetScript("OnEnter", enterHover)
    control:SetScript("OnLeave", leaveHover)
    control:SetScript("OnHide", leaveHover)
    return control
end

local function updateHint(field)
    if field.hint then field.hint:SetShown(field:GetText() == "" and not field:HasFocus()) end
end

local function input(parent, width, x, y, placeholder)
    local holder = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    holder:SetSize(width, 28)
    holder:SetPoint("TOPLEFT", x, y)
    paint(holder, colors.base)
    local field = CreateFrame("EditBox", nil, holder)
    field:SetPoint("TOPLEFT", 7, -3)
    field:SetPoint("BOTTOMRIGHT", -7, 3)
    field:SetFontObject(GameFontHighlight)
    color(field, colors.white)
    field:SetAutoFocus(false)
    field:SetMaxLetters(255)
    field.holder = holder
    field:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    if placeholder then
        field.hint = label(holder, placeholder, 7, -7, 11, colors.muted)
    end
    field:SetScript("OnEditFocusGained", function(self) enterHover(holder); updateHint(self) end)
    field:SetScript("OnEditFocusLost", function(self) leaveHover(holder); updateHint(self) end)
    updateHint(field)
    holder:EnableMouse(true)
    holder:SetScript("OnMouseDown", function() field:SetFocus() end)
    return field
end

local function panel(parent, x, width, background)
    local region = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    region:SetSize(width, PANEL_HEIGHT)
    region:SetPoint("TOPLEFT", x, -PANEL_TOP)
    region.skinKind = "paper"
    paint(region, background or colors.panel)
    return region
end

local function setStatus(text, isError)
    frame.status:SetText(text or "")
    color(frame.status, isError and colors.red or colors.headerMuted)
end

local function reportError(operation, detail)
    print("|cffefc98a" .. TITLE .. "|r: " .. operation .. ": " .. tostring(detail))
end

local function dirty()
    if not frame then return false end
    local original = frame.original
    return frame.name:GetText() ~= (original and original.name or "")
        or frame.body:GetText() ~= (original and original.body or "")
        or VM.IconID(frame.draftIcon) ~= VM.IconID(original and original.icon or VM.QuestionIcon)
end

local function showConfirmation(title, description, accept, cancel, action)
    local confirm = frame.confirm
    frame.name:ClearFocus()
    frame.body:ClearFocus()
    frame.filter:ClearFocus()
    frame.search:ClearFocus()
    confirm.heading:SetText(title)
    confirm.description:SetText(description)
    confirm.accept.label:SetText(accept)
    confirm.cancel.label:SetText(cancel)
    confirm.callback = action
    confirm:Show()
end

local function guarded(action)
    if not dirty() then action(); return end
    showConfirmation("Discard changes", "Discard the unsaved changes to this macro?", "Discard", "Keep editing", action)
end

local refreshList, refreshGrid, updateEditor, loadDraft, refreshCatalog, queueSearch

local function changeScope(scope)
    if frame.scope == scope then return end
    guarded(function()
        frame.scope = scope
        frame.macroPage = 1
        frame.filter:SetText("")
        local macros = VM.ListMacros(scope)
        loadDraft(macros[1])
        refreshList()
    end)
end

local function selectMacro(macro)
    if frame.original and macro.id == frame.original.id and macro.name == frame.original.name
        and macro.body == frame.original.body and VM.IconID(macro.icon) == VM.IconID(frame.original.icon) then
        return
    end
    guarded(function()
        loadDraft(macro)
        refreshList()
    end)
end

local function pickup()
    if not frame.original then return end
    if dirty() then
        setStatus("Save your changes before placing this macro on your action bar.", true)
        return
    end
    local ok, message = VM.Pickup(frame.original)
    setStatus(ok and "Drop the macro on an action bar." or message, not ok)
end

refreshList = function()
    local macros = VM.ListMacros(frame.scope)
    local query = VM.Normalize(frame.filter:GetText())
    local filtered = {}
    for _, macro in ipairs(macros) do
        local icon = frame.catalog and frame.catalog.byID[VM.IconID(macro.displayIcon)]
        local searchable = VM.Normalize(macro.name .. " " .. macro.body .. " " .. (icon and icon.name or "") .. " " .. tostring(macro.displayIcon))
        if query == "" or searchable:find(query, 1, true) then filtered[#filtered + 1] = macro end
    end
    local pages = math.max(1, math.ceil(#filtered / MACRO_ROWS))
    frame.macroPage = math.max(1, math.min(frame.macroPage, pages))
    frame.macroCount:SetText(string.format("%d / %d %s", #macros, VM.MacroLimits(frame.scope),
        frame.scope == "character" and "character" or "account"))
    frame.macroPager:SetText(string.format("%d / %d", frame.macroPage, pages))
    enable(frame.macroPrevious, frame.macroPage > 1)
    enable(frame.macroNext, frame.macroPage < pages)
    local accountSelected = frame.scope == "account"
    paint(frame.account, accountSelected and colors.selected or colors.raised, accountSelected and colors.gold or colors.edge)
    paint(frame.character, not accountSelected and colors.selected or colors.raised, not accountSelected and colors.gold or colors.edge)
    color(frame.account.label, accountSelected and colors.gold or colors.white)
    color(frame.character.label, not accountSelected and colors.gold or colors.white)
    for i, row in ipairs(frame.macroRows) do
        local macro = filtered[(frame.macroPage - 1) * MACRO_ROWS + i]
        row.macro = macro
        if macro then
            local selected = frame.original and macro.id == frame.original.id
            paint(row, selected and colors.selected or colors.panel, selected and colors.gold or colors.edge)
            color(row.text, selected and colors.gold or colors.white)
            row.icon:SetTexture(macro.displayIcon)
            row.text:SetText(macro.name == "" and "(unnamed)" or macro.name:gsub("|", "||"))
            row:Show()
        else
            row:Hide()
        end
    end
    frame.empty:SetShown(#filtered == 0)
    frame.empty:SetText(query == "" and "No macros in this list." or "No matching macros.")
    updateEditor()
end

updateEditor = function()
    frame.counter:SetText(string.format("%d / %d", #frame.body:GetText(), VM.MacroLength()))
    local selected = frame.catalog and frame.catalog.byID[VM.IconID(frame.draftIcon)]
    frame.iconName:SetText(selected and selected.name:gsub("|", "||") or tostring(frame.draftIcon))
    frame.preview:SetTexture(frame.draftIcon)
    frame.save.label:SetText(frame.original and "Save changes" or "Create macro")
    frame.editorTitle:SetText(frame.original and "Edit macro" or "New macro")
    frame.editorScope:SetText(frame.scope == "character" and "Character macro" or "Account-wide macro")
    local locked = VM.Locked()
    enable(frame.save, not locked and dirty() and (frame.original ~= nil or frame.name:GetText() ~= ""))
    enable(frame.delete, not locked and frame.original ~= nil)
    enable(frame.place, not locked and frame.original ~= nil and not dirty())
end

loadDraft = function(macro)
    frame.original = macro
    frame.draftIcon = macro and macro.icon or VM.QuestionIcon
    frame.name:SetText(macro and macro.name or "")
    frame.body:SetText(macro and macro.body or "")
    frame.body:SetCursorPosition(0)
    frame.scroll:SetVerticalScroll(0)
    frame.name:ClearFocus()
    frame.body:ClearFocus()
    setStatus("")
    updateEditor()
    refreshGrid()
end

refreshGrid = function()
    local results = frame.results or {}
    local pages = math.max(1, math.ceil(#results / PAGE_SIZE))
    frame.iconPage = math.max(1, math.min(frame.iconPage, pages))
    local start = (frame.iconPage - 1) * PAGE_SIZE
    for i, cell in ipairs(frame.cells) do
        local entry = results[start + i]
        cell.entry = entry
        if entry then
            cell.icon:SetTexture(entry.texture)
            local selected = VM.IconID(entry.texture) == VM.IconID(frame.draftIcon)
            paint(cell, selected and colors.selected or colors.raised, selected and colors.gold or colors.edge)
            cell.selectedMark:SetShown(selected)
            cell:Show()
        else
            cell:Hide()
        end
    end
    frame.iconPager:SetText(string.format("Page %d / %d", frame.iconPage, pages))
    enable(frame.iconPrevious, frame.iconPage > 1)
    enable(frame.iconNext, frame.iconPage < pages)
end

local function finishSearch()
    frame.results = frame.job.result
    frame.job = nil
    frame.iconPage = 1
    local query = frame.search:GetText():match("%S")
    local count = #frame.results
    if count == 0 then
        frame.resultsText:SetText("No matching icons. Try another description.")
    elseif query then
        frame.resultsText:SetText(string.format("%d ranked results · best matches first", count))
    else
        frame.resultsText:SetText(string.format("%d available icons", count))
    end
    refreshGrid()
end

local function searchUpdate(self)
    if self.searchAt and GetTime() >= self.searchAt then
        self.searchAt = nil
        self.job = VM.NewSearch(self.search:GetText(), self.catalog)
    end
    if self.job then
        local started = debugprofilestop and debugprofilestop()
        repeat
            if self.job:Step(400) then finishSearch(); break end
        until not started or debugprofilestop() - started >= 3
        if self.job then
            self.resultsText:SetText(string.format("Ranking icons… %d%%", math.floor(self.job:Progress() * 100)))
        end
    end
    if not self.searchAt and not self.job then self:SetScript("OnUpdate", nil) end
end

queueSearch = function(immediate)
    if not frame.catalog then return end
    frame.job = nil
    frame.searchAt = GetTime() + (immediate and 0 or .17)
    frame.resultsText:SetText("Searching…")
    frame:SetScript("OnUpdate", searchUpdate)
end

refreshCatalog = function(refresh)
    frame.catalog = VM.GetCatalog(refresh)
    local catalog = frame.catalog
    if catalog.live then
        frame.coverage:SetText(string.format("CLIP coverage: %d / %d client icons", catalog.indexed, catalog.available))
    else
        frame.coverage:SetText(string.format("Offline index: %d icons", catalog.indexed))
    end
    queueSearch(true)
end

local function save()
    frame.name:ClearFocus()
    frame.body:ClearFocus()
    frame.mutating = true
    local saved, message = VM.SaveMacro(frame.scope, frame.original, {
        name = frame.name:GetText(), body = frame.body:GetText(), icon = frame.draftIcon,
    })
    frame.mutating = false
    if not saved then setStatus(message, true); return end
    loadDraft(saved)
    refreshList()
    setStatus("Saved " .. saved.name:gsub("|", "||") .. ".")
end

local function delete()
    local original = frame.original
    if not original then return end
    showConfirmation("Delete macro", 'Delete the macro "' .. original.name:gsub("|", "||") .. '"?', "Delete", "Cancel", function()
        frame.mutating = true
        local removed, message = VM.RemoveMacro(original)
        frame.mutating = false
        if not removed then setStatus(message, true); return end
        loadDraft(nil)
        refreshList()
        setStatus("Macro deleted.")
    end)
end

local function createMacroPanel(root)
    local region = panel(root, OUTER_INSET, MACRO_WIDTH, colors.base)
    local contentWidth = MACRO_WIDTH - 2 * PANEL_PADDING
    local tabWidth = (contentWidth - PANEL_GAP) / 2
    label(region, "Your macros", PANEL_PADDING, -9, 19, colors.gold)
    root.account = button(region, "Account", tabWidth, 27, PANEL_PADDING, -43, function() changeScope("account") end)
    root.character = button(region, "Character", tabWidth, 27, PANEL_PADDING + tabWidth + PANEL_GAP, -43, function() changeScope("character") end)
    root.filter = input(region, contentWidth, PANEL_PADDING, -77, "Filter name, command, icon")
    root.filter:SetScript("OnTextChanged", function(self)
        updateHint(self)
        root.macroPage = 1
        if root.original or root.initialized then refreshList() end
    end)
    root.macroCount = label(region, "", PANEL_PADDING, -112, 11, colors.muted)
    root.empty = label(region, "", PANEL_PADDING, -157, 12, colors.muted)
    root.macroRows = {}
    for i = 1, MACRO_ROWS do
        local row = CreateFrame("Button", nil, region, "BackdropTemplate")
        row:SetSize(contentWidth, 25)
        row:SetPoint("TOPLEFT", PANEL_PADDING, -133 - (i - 1) * 28)
        paint(row, colors.panel)
        row.icon = row:CreateTexture(nil, "ARTWORK")
        row.icon:SetSize(22, 22)
        row.icon:SetPoint("LEFT", 2, 0)
        row.icon:SetTexCoord(.05, .95, .05, .95)
        row.text = label(row, "", 31, -6, 12, colors.white)
        row.text:SetWidth(contentWidth - 35)
        row.text:SetJustifyH("LEFT")
        row:RegisterForDrag("LeftButton")
        row:SetScript("OnClick", function(self) if self.macro then selectMacro(self.macro) end end)
        row:SetScript("OnDragStart", function(self)
            if self.macro then
                local ok, message = VM.Pickup(self.macro)
                setStatus(ok and "Drop the macro on an action bar." or message, not ok)
            end
        end)
        row:SetScript("OnEnter", function(self)
            enterHover(self)
            if not self.macro then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText((self.macro.name:gsub("|", "||")))
            GameTooltip:AddLine(self.macro.body:gsub("|", "||"), colors.white[1], colors.white[2], colors.white[3], true)
            GameTooltip:AddLine("Drag to an action bar.", colors.green[1], colors.green[2], colors.green[3])
            GameTooltip:Show()
        end)
        row:SetScript("OnLeave", function(self) leaveHover(self); GameTooltip:Hide() end)
        row:SetScript("OnHide", leaveHover)
        root.macroRows[i] = row
    end
    root.macroPrevious = button(region, "<", 32, FOOTER_HEIGHT, PANEL_PADDING, FOOTER_Y, function()
        root.macroPage = root.macroPage - 1; refreshList()
    end)
    root.macroPager = label(region, "", 50, FOOTER_Y - 7, 11, colors.muted, "CENTER")
    root.macroPager:SetWidth(30)
    root.macroNext = button(region, ">", 32, FOOTER_HEIGHT, 84, FOOTER_Y, function()
        root.macroPage = root.macroPage + 1; refreshList()
    end)
    local new = button(region, "+ New", MACRO_WIDTH - PANEL_PADDING - 122, FOOTER_HEIGHT, 122, FOOTER_Y, function()
        guarded(function()
            loadDraft(nil)
            refreshList()
            root.name:SetFocus()
        end)
    end)
    paint(new, colors.primaryFill)
    color(new.label, colors.primaryInk)
    region:EnableMouseWheel(true)
    region:SetScript("OnMouseWheel", function(_, delta)
        root.macroPage = root.macroPage - delta
        refreshList()
    end)
end

local function createEditor(root)
    local region = panel(root, EDITOR_X, EDITOR_WIDTH)
    local contentWidth = EDITOR_WIDTH - 2 * PANEL_PADDING
    root.editorTitle = label(region, "New macro", PANEL_PADDING, -9, 19, colors.gold)
    root.editorScope = label(region, "", 14, -38, 11, colors.muted)
    local iconFrame = CreateFrame("Frame", nil, region, "BackdropTemplate")
    iconFrame:SetSize(56, 56)
    iconFrame:SetPoint("TOPLEFT", 14, -61)
    paint(iconFrame, colors.raised, colors.gold)
    root.preview = iconFrame:CreateTexture(nil, "ARTWORK")
    root.preview:SetPoint("TOPLEFT", 2, -2)
    root.preview:SetPoint("BOTTOMRIGHT", -2, 2)
    root.preview:SetTexCoord(.05, .95, .05, .95)
    label(region, "Name", 83, -61, 12, colors.muted)
    root.name = input(region, EDITOR_WIDTH - PANEL_PADDING - 83, 83, -79)
    root.name:SetMaxLetters(VM.NameLength())
    root.name:SetScript("OnEnterPressed", function(self) self:ClearFocus(); root.body:SetFocus() end)
    root.iconName = label(region, "", 83, -111, 11, colors.muted)
    root.iconName:SetWidth(EDITOR_WIDTH - PANEL_PADDING - 83)
    root.iconName:SetJustifyH("LEFT")
    label(region, "Macro commands", 14, -143, 12, colors.gold)
    local box = CreateFrame("Frame", nil, region, "BackdropTemplate")
    box:SetSize(contentWidth, 259)
    box:SetPoint("TOPLEFT", 14, -162)
    paint(box, colors.base)
    -- Use the client's own scroll frame and scrollbar for multiline editboxes.
    -- The surrounding editor retains the Ledger backdrop, border and font.
    root.scroll = CreateFrame("ScrollFrame", nil, box, "UIPanelScrollFrameTemplate")
    root.scroll:SetPoint("TOPLEFT", 3, -5)
    root.scroll:SetPoint("BOTTOMRIGHT", -27, 5)
    root.body = CreateFrame("EditBox", nil, root.scroll)
    root.body:SetMultiLine(true)
    root.body:SetAutoFocus(false)
    root.body:SetFontObject(GameFontHighlight)
    color(root.body, colors.white)
    root.body:SetTextInsets(4, 4, 4, 4)
    root.body:SetWidth(contentWidth - 36)
    root.body:SetHeight(248)
    root.body:SetMaxBytes(VM.MacroLength())
    root.scroll:SetScrollChild(root.body)
    box:EnableMouse(true)
    box:SetScript("OnMouseDown", function() root.body:SetFocus() end)
    root.body:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    root.body:SetScript("OnEditFocusGained", function() enterHover(box) end)
    root.body:SetScript("OnEditFocusLost", function() leaveHover(box) end)
    root.body:SetScript("OnCursorChanged", function(_, _, y, _, height)
        local offset = root.scroll:GetVerticalScroll()
        local top = -y
        if top < offset then
            root.scroll:SetVerticalScroll(math.max(0, top))
        elseif top + height > offset + root.scroll:GetHeight() then
            root.scroll:SetVerticalScroll(math.min(root.scroll:GetVerticalScrollRange(), top + height - root.scroll:GetHeight()))
        end
    end)
    root.counter = label(region, "", 15, -429, 11, colors.muted)
    root.counter:SetJustifyH("LEFT")
    root.save = button(region, "Create macro", contentWidth, 28, PANEL_PADDING, FOOTER_Y + 32, save)
    paint(root.save, colors.primaryFill)
    color(root.save.label, colors.primaryInk)
    local actionWidth = (contentWidth - PANEL_GAP) / 2
    root.place = button(region, "Place on bar", actionWidth, FOOTER_HEIGHT, PANEL_PADDING, FOOTER_Y, pickup)
    root.delete = button(region, "Delete", actionWidth, FOOTER_HEIGHT, PANEL_PADDING + actionWidth + PANEL_GAP, FOOTER_Y, delete)
    color(root.delete.label, colors.red)
    root.name:SetScript("OnTextChanged", function() updateEditor() end)
    root.body:SetScript("OnTextChanged", function(self)
        local text = self:GetText()
        local _, newlines = text:gsub("\n", "")
        self:SetHeight(math.max(248, (newlines + math.ceil(#text / 28) + 1) * 17))
        updateEditor()
    end)
end

local function createIconPanel(root)
    local region = panel(root, ICON_X, ICON_WIDTH)
    label(region, "Find an icon", PANEL_PADDING, -9, 19, colors.gold)
    root.search = input(region, ICON_WIDTH - 2 * PANEL_PADDING, PANEL_PADDING, -43, "Describe an image or enter a file ID")
    root.search:SetMaxLetters(120)
    root.search:SetScript("OnTextChanged", function(self) updateHint(self); queueSearch(false) end)
    root.search:SetScript("OnEnterPressed", function(self) self:ClearFocus(); queueSearch(true) end)
    root.resultsText = label(region, "", 14, -77, 12, colors.white)
    root.coverage = label(region, "", 14, -94, 11, colors.muted)
    root.cells = {}
    for i = 1, PAGE_SIZE do
        local cell = CreateFrame("Button", nil, region, "BackdropTemplate")
        cell:SetSize(CELL - 4, CELL - 4)
        cell:SetPoint("TOPLEFT", PANEL_PADDING + ((i - 1) % GRID_COLUMNS) * CELL, -112 - math.floor((i - 1) / GRID_COLUMNS) * CELL)
        paint(cell, colors.raised)
        cell.icon = cell:CreateTexture(nil, "ARTWORK")
        cell.icon:SetPoint("TOPLEFT", 2, -2)
        cell.icon:SetPoint("BOTTOMRIGHT", -2, 2)
        cell.icon:SetTexCoord(.06, .94, .06, .94)
        cell.selectedMark = cell:CreateTexture(nil, "OVERLAY", nil, 3)
        cell.selectedMark:SetPoint("BOTTOMLEFT", 3, 3)
        cell.selectedMark:SetPoint("BOTTOMRIGHT", -3, 3)
        cell.selectedMark:SetHeight(2)
        cell.selectedMark:SetColorTexture(unpack(colors.gold))
        cell.selectedMark:Hide()
        cell:SetScript("OnClick", function(self)
            if not self.entry then return end
            root.draftIcon = self.entry.texture
            root.search:ClearFocus()
            updateEditor()
            refreshGrid()
        end)
        cell:SetScript("OnEnter", function(self)
            enterHover(self)
            local entry = self.entry
            if not entry then return end
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText((entry.name:gsub("|", "||")))
            GameTooltip:AddLine("File ID: " .. tostring(entry.id), colors.white[1], colors.white[2], colors.white[3])
            if not entry.vector then GameTooltip:AddLine("Texture lacks a visual embedding.", colors.muted[1], colors.muted[2], colors.muted[3]) end
            GameTooltip:Show()
        end)
        cell:SetScript("OnLeave", function(self) leaveHover(self); GameTooltip:Hide() end)
        cell:SetScript("OnHide", leaveHover)
        root.cells[i] = cell
    end
    root.iconPrevious = button(region, "<", 38, FOOTER_HEIGHT, PANEL_PADDING, FOOTER_Y, function()
        root.iconPage = root.iconPage - 1; refreshGrid()
    end)
    root.iconPager = label(region, "", 59, FOOTER_Y - 7, 11, colors.muted, "CENTER")
    root.iconPager:SetWidth(109)
    root.iconNext = button(region, ">", 38, FOOTER_HEIGHT, 172, FOOTER_Y, function()
        root.iconPage = root.iconPage + 1; refreshGrid()
    end)
    button(region, "Clear search", 120, FOOTER_HEIGHT, ICON_WIDTH - PANEL_PADDING - 120, FOOTER_Y, function() root.search:SetText("") end)
    region:EnableMouseWheel(true)
    region:SetScript("OnMouseWheel", function(_, delta)
        root.iconPage = root.iconPage - delta
        refreshGrid()
    end)
end

local function createConfirmation(root)
    local confirm = CreateFrame("Frame", nil, root)
    confirm:SetAllPoints(root)
    confirm:SetFrameStrata("FULLSCREEN_DIALOG")
    confirm:SetFrameLevel(root:GetFrameLevel() + 120)
    confirm:EnableMouse(true)
    local shade = confirm:CreateTexture(nil, "BACKGROUND")
    shade:SetAllPoints()
    shade:SetColorTexture(0, 0, 0, .45)
    local dialog = CreateFrame("Frame", nil, confirm, "BackdropTemplate")
    dialog:SetSize(390, 137)
    dialog:SetPoint("CENTER")
    paint(dialog, colors.raised, colors.gold)
    confirm.heading = label(dialog, "", 12, -12, 19, colors.gold)
    confirm.description = label(dialog, "", 12, -44, 12, colors.white)
    confirm.description:SetWidth(366)
    confirm.description:SetWordWrap(true)
    confirm.accept = button(dialog, "", 100, 27, 278, -99, function()
        local callback = confirm.callback
        confirm:Hide()
        if callback then callback() end
    end)
    color(confirm.accept.label, colors.red)
    confirm.cancel = button(dialog, "", 115, 27, 155, -99, function() confirm:Hide() end)
    confirm:SetScript("OnHide", function(self) self.callback = nil end)
    confirm:Hide()
    root.confirm = confirm
end

local function createWindow()
    buildAttempts = buildAttempts + 1
    local name = buildAttempts == 1 and "VectorMacrosFrame" or "VectorMacrosFrame" .. buildAttempts
    local root = CreateFrame("Frame", name, UIParent, "BackdropTemplate")
    buildingFrame = root
    root:Hide()
    root:SetSize(WINDOW_WIDTH, WINDOW_HEIGHT)
    root:SetPoint("CENTER")
    root:SetFrameStrata("DIALOG")
    root:SetClampedToScreen(true)
    root:SetMovable(true)
    root:EnableMouse(true)
    root.skinKind = "outer"
    paint(root, colors.base, colors.gold)
    local header = CreateFrame("Frame", nil, root, "BackdropTemplate")
    header:SetPoint("TOPLEFT", OUTER_INSET, -6)
    header:SetSize(WINDOW_WIDTH - 2 * OUTER_INSET, 61)
    header.skinKind = "header"
    paint(header, colors.header)
    header:EnableMouse(true)
    header:RegisterForDrag("LeftButton")
    header:SetScript("OnDragStart", function() root:StartMoving() end)
    header:SetScript("OnDragStop", function() root:StopMovingOrSizing() end)
    local logo = header:CreateTexture(nil, "ARTWORK")
    logo:SetSize(57, 57)
    logo:SetPoint("LEFT", 8, 0)
    logo:SetTexCoord(0, 1, 0, 1)
    logo:SetTexture(LOGO)
    label(header, TITLE, 73, -16, 25, colors.headerText)
    local close = button(header, "X", 30, 30, WINDOW_WIDTH - 2 * OUTER_INSET - 41, -15, function() root:Hide() end)
    paint(close, colors.header)
    color(close.label, colors.headerText)
    root.status = label(header, "", 385, -24, 12, colors.headerMuted)
    root.status:SetWidth(WINDOW_WIDTH - 2 * OUTER_INSET - 440)
    root.status:SetJustifyH("LEFT")
    root.scope, root.macroPage, root.iconPage, root.draftIcon = "account", 1, 1, VM.QuestionIcon
    createMacroPanel(root)
    createEditor(root)
    createIconPanel(root)
    createConfirmation(root)

    root:RegisterEvent("UPDATE_MACROS")
    root:RegisterEvent("PLAYER_REGEN_DISABLED")
    root:RegisterEvent("PLAYER_REGEN_ENABLED")
    root:RegisterEvent("SPELLS_CHANGED")
    root:SetScript("OnEvent", function(self, event)
        if event == "SPELLS_CHANGED" then
            self.catalogDirty = true
            return
        end
        if not self:IsShown() or self.mutating then return end
        if event == "UPDATE_MACROS" then
            if self.original then
                local current = VM.ResolveMacro(self.original)
                if current then
                    self.original = current
                elseif not dirty() then
                    loadDraft(nil)
                    setStatus("The selected macro changed. Select it from the list to edit it.")
                else
                    setStatus("The selected macro changed elsewhere. Reselect it before saving.", true)
                end
            end
            refreshList()
        else
            updateEditor()
            if event == "PLAYER_REGEN_DISABLED" then setStatus("Macro changes are unavailable in combat.") end
            if event == "PLAYER_REGEN_ENABLED" then setStatus("") end
        end
    end)
    root:SetScript("OnShow", function(self)
        local scale = math.min(1, (UIParent:GetWidth() - 18) / WINDOW_WIDTH, (UIParent:GetHeight() - 18) / WINDOW_HEIGHT)
        self:SetScale(math.max(.5, scale))
        refreshOutlines()
        if not self.initialized then
            loadDraft(VM.ListMacros("account")[1])
            self.initialized = true
            refreshList()
            local ok, err = pcall(refreshCatalog, false)
            if not ok then
                self.catalogDirty = true
                self.resultsText:SetText("Icon catalog could not load.")
                setStatus("The icon catalog could not load. Details are in chat.", true)
                reportError("Icon catalog", err)
            end
        else
            if self.original and not VM.ResolveMacro(self.original) then
                if not dirty() then loadDraft(nil) else setStatus("This macro changed while the window was closed.", true) end
            end
            if self.catalogDirty then
                self.catalogDirty = nil
                local ok, err = pcall(refreshCatalog, true)
                if not ok then
                    self.catalogDirty = true
                    self.resultsText:SetText("Icon catalog could not load.")
                    setStatus("The icon catalog could not load. Details are in chat.", true)
                    reportError("Icon catalog", err)
                end
            else
                queueSearch(true)
            end
        end
        refreshList()
    end)
    root:SetScript("OnHide", function(self)
        self.search:ClearFocus()
        self.filter:ClearFocus()
        self.name:ClearFocus()
        self.body:ClearFocus()
        self.confirm:Hide()
        self.searchAt, self.job = nil, nil
        self:SetScript("OnUpdate", nil)
    end)
    if UISpecialFrames then table.insert(UISpecialFrames, root:GetName()) end
    frame, buildingFrame = root, nil
    return root
end

function VectorMacros_Toggle()
    if not frame then
        local ok, err = pcall(createWindow)
        if not ok then
            if buildingFrame then buildingFrame:Hide(); buildingFrame = nil end
            reportError("Could not open the window", err)
            return
        end
    end
    if frame:IsShown() then frame:Hide() else frame:Show() end
end

local function slash(message)
    if (message or ""):match("^%s*audit%s*$") then
        local catalog = VM.GetCatalog(true)
        VectorMacrosDB = VectorMacrosDB or {}
        VectorMacrosDB.missingIconIDs = catalog.unknown
        print(string.format("|cffefc98a%s|r: %d of %d %s icons are embedded (%d unmatched file IDs recorded).",
            TITLE, catalog.indexed, catalog.available, catalog.live and "client" or "offline", #catalog.unknown))
        if frame and frame:IsShown() then refreshCatalog(false) end
        return
    end
    VectorMacros_Toggle()
end

SLASH_VECTORMACROS1 = "/vm"
SLASH_VECTORMACROS2 = "/vectormacros"
SlashCmdList.VECTORMACROS = slash
