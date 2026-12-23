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

local function attachEditorCaret(root, box)
    local body, scroll = root.body, root.scroll
    -- Render above the viewport so changes to the caret are independent of
    -- the scroll child's cached rendering and editbox script handlers.
    local layer = CreateFrame("Frame", nil, box)
    layer:SetAllPoints(scroll)
    layer:SetFrameLevel(box:GetFrameLevel() + 4)
    layer:EnableMouse(false)

    local caret = layer:CreateTexture(nil, "OVERLAY")
    caret:SetColorTexture(unpack(colors.gold))
    caret:SetSize(2, 14)
    caret:Hide()

    local ruler = layer:CreateFontString(nil, "ARTWORK")
    ruler:SetFontObject(GameFontHighlight)
    ruler:SetPoint("TOPLEFT", 4, -4)
    ruler:SetWidth(body:GetWidth() - 8)
    ruler:SetJustifyH("LEFT")
    ruler:SetJustifyV("TOP")
    ruler:SetWordWrap(true)
    ruler:SetNonSpaceWrap(true)
    ruler:SetAlpha(0)

    local function characterArea(index)
        if not ruler.CalculateScreenAreaFromCharacterSpan then return end
        local ok, areas = pcall(ruler.CalculateScreenAreaFromCharacterSpan, ruler, index, index)
        return ok and areas and areas[1] or nil
    end

    local function textWidth(text)
        ruler:SetText((text:gsub("|", "||")))
        return ruler:GetUnboundedStringWidth() or 0
    end

    -- If the client omits or delays cursor events, locate the current byte
    -- offset using the same font and wrapping width as the actual editbox.
    local function measurePosition(text, position)
        local prefix = text:sub(1, position)
        local before = prefix:gsub("|", "||")
        local after = text:sub(position + 1):gsub("|", "||")
        ruler:SetText(".")
        local origin = characterArea(1)
        local _, fontHeight = ruler:GetFont()
        local lineHeight = (ruler.GetLineHeight and ruler:GetLineHeight()) or fontHeight or 14
        lineHeight = math.max(12, lineHeight, fontHeight or 0)
        ruler:SetText(before .. "." .. after)
        local marker = characterArea(#before + 1)
        local _, hardLines = prefix:gsub("\n", "")
        if origin and marker then
            local left = 4 + marker.left - origin.left
            local top = 4 + origin.bottom - marker.bottom
            if left >= 0 and left <= body:GetWidth() and top + 3 >= 4 + hardLines * lineHeight * .7 then
                return left, top, lineHeight
            end
        end

        -- Keep explicit line breaks and word wrapping usable on clients
        -- that cannot return FontString character areas.
        local line, row = "", 0
        local available = body:GetWidth() - 8
        for character in prefix:gmatch(".[\128-\191]*") do
            if character == "\n" then
                line, row = "", row + 1
            else
                local nextLine = line .. character
                if line ~= "" and textWidth(nextLine) > available then
                    local space = line:match("^.*() ")
                    nextLine = space and line:sub(space + 1) .. character or character
                    row = row + 1
                end
                line = nextLine
            end
        end
        return 4 + textWidth(line), 4 + row * lineHeight, lineHeight
    end

    local layoutText, boundaries, positions
    local function layout(text)
        if layoutText == text then return end
        layoutText, boundaries, positions = text, { 0 }, {}
        local offset = 0
        for character in text:gmatch(".[\128-\191]*") do
            offset = offset + #character
            boundaries[#boundaries + 1] = offset
        end
    end

    local function positionAt(text, offset)
        layout(text)
        local position = positions[offset]
        if not position then
            local left, top, height = measurePosition(text, offset)
            position = { left = left, top = top, height = height }
            positions[offset] = position
        end
        return position
    end

    local function positionAtPoint(text, x, y)
        layout(text)
        local best, bestY, bestX = 0, math.huge, math.huge
        local last = positionAt(text, #text)
        if y >= last.top + last.height then return #text end
        for _, offset in ipairs(boundaries) do
            local position = positionAt(text, offset)
            local dy = math.abs(position.top + position.height / 2 - y)
            local dx = math.abs(position.left - x)
            if dy < bestY - .1 or (math.abs(dy - bestY) <= .1 and dx < bestX) then
                best, bestY, bestX = offset, dy, dx
            end
        end
        return best
    end

    local lastText, lastPosition, lastScroll, lastChange
    local preferredX, lastVertical, verticalText
    local ticker
    local function updateCaret(force)
        if not body:HasFocus() then caret:Hide(); return end
        local text = body:GetText()
        local offset = math.max(0, math.min(#text, body:GetCursorPosition()))
        local position = positionAt(text, offset)
        local moved = force or lastText ~= text or lastPosition ~= offset
        if moved then
            lastChange = GetTime()
            local offset = scroll:GetVerticalScroll()
            if position.top < offset then
                scroll:SetVerticalScroll(position.top)
            elseif position.top + position.height > offset + scroll:GetHeight() then
                scroll:SetVerticalScroll(math.min(scroll:GetVerticalScrollRange(), position.top + position.height - scroll:GetHeight()))
            end
        end
        lastText, lastPosition = text, offset
        local scrollOffset = scroll:GetVerticalScroll()
        local visibleTop = math.max(0, position.top - scrollOffset)
        local visibleBottom = math.min(scroll:GetHeight(), position.top + position.height - scrollOffset)
        if moved or scrollOffset ~= lastScroll then
            caret:ClearAllPoints()
            caret:SetPoint("TOPLEFT", layer, "TOPLEFT", position.left, -visibleTop)
            caret:SetHeight(math.max(1, visibleBottom - visibleTop))
            lastScroll = scrollOffset
        end
        caret:SetShown(visibleBottom > visibleTop and (GetTime() - (lastChange or GetTime())) % 1 < .5)
    end

    local function hideCaret()
        if ticker then ticker:Cancel(); ticker = nil end
        layer:SetScript("OnUpdate", nil)
        lastPosition, lastVertical = nil, nil
        caret:Hide()
    end

    local function startCaret()
        updateCaret(true)
        if not ticker then
            if C_Timer and C_Timer.NewTicker then
                ticker = C_Timer.NewTicker(.05, function() updateCaret() end)
            else
                layer:SetScript("OnUpdate", function() updateCaret() end)
            end
        end
    end

    local function place(offset, vertical)
        if not body:HasFocus() then body:SetFocus() end
        if not vertical then lastVertical = nil end
        body:SetCursorPosition(offset)
        startCaret()
    end

    local function moveVertical(key, text, offset)
        local current = positionAt(text, offset)
        if lastVertical ~= offset or verticalText ~= text then preferredX = current.left end
        local direction = key == "UP" and -1 or 1
        local best, bestY, bestX = nil, math.huge, math.huge
        for _, candidate in ipairs(boundaries) do
            local position = positionAt(text, candidate)
            local dy = (position.top - current.top) * direction
            local dx = math.abs(position.left - preferredX)
            if dy > current.height * .4 and (dy < bestY - .1 or (math.abs(dy - bestY) <= .1 and dx < bestX)) then
                best, bestY, bestX = candidate, dy, dx
            end
        end
        if best then
            lastVertical, verticalText = best, text
            place(best, true)
        end
    end

    -- Both native key scripts can fire for the same arrow. Handle the
    -- request once after the client's own cursor processing has finished.
    local pendingArrow
    local function queueArrow(self, key)
        if key ~= "UP" and key ~= "DOWN" then return end
        if (IsShiftKeyDown and IsShiftKeyDown()) or (IsControlKeyDown and IsControlKeyDown())
            or (IsAltKeyDown and IsAltKeyDown()) then return end
        if pendingArrow then return end
        local text = self:GetText()
        local offset = self:GetCursorPosition()
        if lastText == text and lastPosition and lastPosition ~= offset then
            local previous, current = positionAt(text, lastPosition), positionAt(text, offset)
            local direction = key == "UP" and -1 or 1
            if (current.top - previous.top) * direction > previous.height * .4 then offset = lastPosition end
        end
        local request = {}
        pendingArrow = request
        local function finishArrow()
            if pendingArrow ~= request then return end
            pendingArrow = nil
            if self:HasFocus() and self:GetText() == text then moveVertical(key, text, offset) end
        end
        if C_Timer and C_Timer.After then C_Timer.After(0, finishArrow) else finishArrow() end
    end

    local function mousePosition()
        local x, y = GetCursorPosition()
        local scale = scroll:GetEffectiveScale()
        return x / scale - scroll:GetLeft(), scroll:GetTop() - y / scale
    end

    local function clickAt(x, y)
        if x < 0 or y < 0 or x > scroll:GetWidth() or y > scroll:GetHeight() then return end
        local offset = positionAtPoint(body:GetText(), x, y + scroll:GetVerticalScroll())
        place(offset)
    end

    local pressX, pressY
    body:SetScript("OnMouseDown", function(_, button)
        if button == "LeftButton" then pressX, pressY = mousePosition() end
    end)
    body:SetScript("OnMouseUp", function(_, button)
        if button ~= "LeftButton" or not pressX then return end
        local x, y = mousePosition()
        local dragged = math.abs(x - pressX) > 4 or math.abs(y - pressY) > 4
        pressX, pressY = nil, nil
        if not dragged and not (IsShiftKeyDown and IsShiftKeyDown()) then clickAt(x, y) end
    end)
    box:EnableMouse(true)
    box:SetScript("OnMouseDown", function(_, button)
        if button == "LeftButton" then clickAt(mousePosition()) end
    end)
    root.editorContent:EnableMouse(true)
    root.editorContent:SetScript("OnMouseDown", function(_, button)
        if button == "LeftButton" then clickAt(mousePosition()) end
    end)
    layer:SetScript("OnHide", hideCaret)
    body:SetScript("OnEditFocusGained", function()
        enterHover(box)
        startCaret()
    end)
    body:SetScript("OnEditFocusLost", function()
        leaveHover(box)
        pendingArrow = nil
        hideCaret()
    end)
    body:SetScript("OnHide", hideCaret)
    body:SetScript("OnArrowPressed", queueArrow)
    body:SetScript("OnKeyDown", queueArrow)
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
    -- A real scroll child supplies the full clickable area. Multiline
    -- editboxes otherwise manage their own height and may only hit-test
    -- the first line even though subsequent text is visible.
    root.editorContent = CreateFrame("Frame", nil, root.scroll)
    root.editorContent:SetSize(contentWidth - 36, 248)
    root.scroll:SetScrollChild(root.editorContent)
    root.body = CreateFrame("EditBox", nil, root.editorContent)
    root.body:SetMultiLine(true)
    root.body:SetAutoFocus(false)
    root.body:EnableMouse(true)
    root.body:SetAltArrowKeyMode(false)
    root.body:SetHistoryLines(0)
    root.body:SetFontObject(GameFontHighlight)
    root.body:SetBlinkSpeed(.5)
    color(root.body, colors.white)
    root.body:SetTextInsets(4, 4, 4, 4)
    root.body:SetWidth(contentWidth - 36)
    root.body:SetHeight(248)
    root.body:SetPoint("TOPLEFT", root.editorContent, "TOPLEFT", 0, 0)
    root.body:SetPoint("BOTTOMRIGHT", root.editorContent, "BOTTOMRIGHT", 0, 0)
    root.body:SetMaxBytes(VM.MacroLength())
    attachEditorCaret(root, box)
    root.body:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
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
        root.editorContent:SetHeight(math.max(248, (newlines + math.ceil(#text / 28) + 1) * 17))
        if root.scroll.UpdateScrollChildRect then root.scroll:UpdateScrollChildRect() end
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
