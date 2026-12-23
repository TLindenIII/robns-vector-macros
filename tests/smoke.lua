-- Execute from the VectorMacros project directory with Lua 5.1.
local VM = {}
for _, file in ipairs({ "Data.lua", "Search.lua", "Macros.lua" }) do
    assert(loadfile(file))("VectorMacros", VM)
end
assert(VM.indexData.count == 30454)
assert(VM.indexData.dimensions == 96)

local start = os.clock()
local catalog = VM.GetCatalog()
assert(catalog.available == VM.indexData.count and catalog.indexed == catalog.available)
assert(catalog.byID[VM.QuestionIcon])
local function search(query, source)
    local job = VM.NewSearch(query, source)
    while not job:Step(800) do end
    return job.result
end

local function checkQuery(query, needle)
    local begin = os.clock()
    local results = search(query, catalog)
    assert(#results == catalog.available)
    local found = false
    local examples = {}
    for i = 1, 12 do
        local name = results[i].name:lower()
        if name:find(needle, 1, true) then found = true end
        if i <= 5 then examples[i] = results[i].name end
    end
    assert(found, "Expected a relevant icon for " .. query .. ": " .. table.concat(examples, ", "))
    print(string.format("Query %-22s %0.3fs  %s", query, os.clock() - begin, table.concat(examples, ", ")))
    return results
end
print(string.format("Parsed %d embeddings in %.3fs", catalog.indexed, os.clock() - start))
local skulls = checkQuery("a flaming skull", "skull")
local potions = checkQuery("red potion", "potion")
checkQuery("crossed swords", "sword")
checkQuery("a blue lightning bolt", "lightning")
assert(skulls[1].id ~= potions[1].id)
assert(#search(tostring(skulls[1].id), catalog) == 1)
assert(#search("zzzxqvxyz", catalog) == 0)
assert(search("", catalog)[1].id == VM.QuestionIcon)

local released = false
local stock = { VM.QuestionIcon, skulls[1].id, potions[1].id, potions[1].id, "ZZCustomIcon", 99999999 }
IconDataProviderMixin, IconDataProviderExtraType = {}, { Spellbook = 2 }
function CreateAndInitFromMixin()
    return {
        GetNumIcons = function() return #stock end,
        GetIconByIndex = function(_, i) return stock[i] end,
        Release = function() released = true end,
    }
end
local live = VM.GetCatalog(true)
assert(released and live.live and live.available == 5 and live.indexed == 3)
assert(live.byID[99999999] and #live.unknown == 1)
assert(live.byID["Interface\\Icons\\ZZCustomIcon"].texture == "Interface\\Icons\\ZZCustomIcon")
assert(search("ZZCustomIcon", live)[1].name == "ZZCustomIcon")

Constants = { MacroConsts = { MAX_ACCOUNT_MACROS = 120, MAX_CHARACTER_MACROS = 30 } }
local accounts, characters = {}, {}
local combat, picked = false, nil
function InCombatLockdown() return combat end
local function tab(id) return id > 120 and characters or accounts, id > 120 and id - 120 or id end
function GetNumMacros() return #accounts, #characters end
function GetMacroInfo(id)
    local macros, slot = tab(id)
    local macro = macros[slot]
    if macro then return macro.name, macro.icon, macro.body end
end
C_Macro = { GetSelectedMacroIcon = function(id) local _, icon = GetMacroInfo(id); return icon end }
function CreateMacro(name, icon, body, character)
    local macros = character and characters or accounts
    macros[#macros + 1] = { name = name, icon = icon, body = body }
    return #macros + (character and 120 or 0)
end
function EditMacro(id, name, icon, body)
    local macros, slot = tab(id)
    local macro = assert(macros[slot])
    macro.name, macro.icon, macro.body = name, icon or macro.icon, body
    table.sort(macros, function(a, b) return a.name < b.name end)
    for i, item in ipairs(macros) do if item == macro then return id > 120 and i + 120 or i end end
end
function DeleteMacro(id)
    local macros, slot = tab(id)
    table.remove(macros, slot)
end
function PickupMacro(id) picked = id end

local first = assert(VM.SaveMacro("account", nil, { name = "Test", icon = skulls[1].id, body = "/cast Fireball" }))
local second = assert(VM.SaveMacro("account", nil, { name = "Other", icon = VM.QuestionIcon, body = "/say Hi" }))
local character = assert(VM.SaveMacro("character", nil, { name = "Personal", icon = VM.QuestionIcon, body = "/cast Blink" }))
assert(first.id == 1 and second.id == 2 and character.id == 121)
local renamed = assert(VM.SaveMacro("account", first, { name = "Zulu", icon = potions[1].id, body = first.body }))
assert(renamed.id == 2)
assert(VM.ResolveMacro(second).id == 1)
assert(VM.Pickup(second) and picked == 1)
assert(VM.RemoveMacro(second))
assert(#VM.ListMacros("account") == 1 and #VM.ListMacros("character") == 1)
assert(VM.ResolveMacro(renamed).id == 1)
assert(not VM.SaveMacro("account", first, { name = "Oops", body = "/cast Fireball", icon = VM.QuestionIcon }))
assert(not VM.SaveMacro("account", nil, { name = "Long", body = string.rep("a", 256) }))
combat = true
assert(not VM.SaveMacro("account", nil, { name = "Locked", body = "" }))
assert(not VM.RemoveMacro(renamed))
assert(not VM.Pickup(renamed))
combat = false

local methods = {}
local function widget(name, parent, kind)
    local result = setmetatable({
        name = name, shown = true, text = "", width = 1600, height = 900,
        parent = parent, kind = kind, children = {}, points = {},
    }, { __index = methods })
    if name then _G[name] = result end
    if parent then parent.children[#parent.children + 1] = result end
    return result
end
function methods:CreateTexture() return widget(nil, self, "Texture") end
function methods:CreateFontString() return widget(nil, self, "FontString") end
function methods:SetScript(event, fn) self[event] = fn end
function methods:SetText(text) self.text = text; if self.OnTextChanged then self:OnTextChanged() end end
function methods:GetText() return self.text end
function methods:SetSize(w, h) self.width, self.height = w, h end
function methods:SetPoint(...) self.points[#self.points + 1] = { ... } end
function methods:ClearAllPoints() self.points = {} end
function methods:GetWidth() return self.width end
function methods:GetHeight() return self.height end
function methods:GetLeft() return self.left or 100 end
function methods:GetTop() return self.top or 500 end
function methods:GetEffectiveScale() return (self.scale or 1) * (self.parent and self.parent:GetEffectiveScale() or 1) end
function methods:SetSnapToPixelGrid(value) self.pixelSnap = value end
function methods:SetTexelSnappingBias(value) self.snapBias = value end
function methods:SetWidth(w) self.width = w end
function methods:SetHeight(h) self.height = h end
function methods:GetName() return self.name end
function methods:HasFocus() return self.focused end
function methods:SetFocus() self.focused = true; if self.OnEditFocusGained then self:OnEditFocusGained() end end
function methods:ClearFocus() self.focused = false; if self.OnEditFocusLost then self:OnEditFocusLost() end end
function methods:SetShown(shown) if shown then self:Show() else self:Hide() end end
function methods:Show() if not self.shown then self.shown = true; if self.OnShow then self:OnShow() end end end
function methods:Hide() if self.shown then self.shown = false; if self.OnHide then self:OnHide() end end end
function methods:IsShown() return self.shown end
function methods:SetEnabled(enabled) self.enabled = enabled end
function methods:SetAlpha(alpha) self.alpha = alpha end
function methods:SetBackdropColor(...) self.backgroundColor = { ... } end
function methods:SetBackdropBorderColor(...) self.borderColor = { ... } end
function methods:SetColorTexture(...) self.textureColor = { ... } end
function methods:SetFont(font, size) self.font, self.fontSize = font, size end
function methods:GetFont() return self.font or "Fonts\\FRIZQT__.TTF", self.fontSize or 14 end
function methods:GetLineHeight() return 14 end
function methods:GetUnboundedStringWidth() return #self.text * 7 end
function methods:CalculateScreenAreaFromCharacterSpan(index)
    local row, column = 0, 0
    local columns = math.max(1, math.floor(self.width / 7))
    for i = 1, index - 1 do
        if self.text:sub(i, i) == "\n" then
            row, column = row + 1, 0
        else
            column = column + 1
            if column >= columns then row, column = row + 1, 0 end
        end
    end
    return { { left = 100 + column * 7, bottom = 200 - row * 14, width = 7, height = 14 } }
end
function methods:SetBlinkSpeed(speed) self.blinkSpeed = speed end
function methods:SetAltArrowKeyMode(mode) self.altArrowMode = mode end
function methods:SetHistoryLines(lines) self.historyLines = lines end
function methods:EnableMouse(enabled) self.mouseEnabled = enabled end
function methods:SetScrollChild(child) self.scrollChild = child end
function methods:SetCursorPosition(position) self.cursorPosition = position end
function methods:GetCursorPosition() return self.cursorPosition or 0 end
function methods:SetTextColor(...) self.textColor = { ... } end
function methods:SetGradient(...) self.gradient = { ... } end
function methods:SetTexture(texture) self.texture = texture end
function methods:SetHighlightTexture(texture) self.highlight = widget(); self.highlight.texture = texture end
function methods:GetHighlightTexture() return self.highlight end
function methods:GetFrameLevel() return 1 end
function methods:SetVerticalScroll(value)
    self.offset = value
    if self.OnVerticalScroll then self:OnVerticalScroll(value) end
end
function methods:GetVerticalScroll() return self.offset or 0 end
function methods:GetVerticalScrollRange() return self.scrollRange or 500 end
for _, name in ipairs({
    "SetBackdrop", "SetJustifyH", "SetJustifyV", "SetWordWrap", "SetNonSpaceWrap",
    "SetAutoFocus", "SetMaxLetters", "EnableMouseWheel",
    "SetAllPoints", "SetTexCoord", "SetVertexColor", "RegisterForDrag",
    "SetMultiLine", "SetFontObject", "SetTextInsets", "SetMaxBytes",
    "SetFrameLevel", "SetFrameStrata", "SetClampedToScreen", "SetMovable",
    "SetScale", "RegisterEvent",
}) do methods[name] = function() end end
local failScrollFrame = false
local outlineEvents
function CreateFrame(kind, name, parent, template)
    if kind == "ScrollFrame" and failScrollFrame then
        failScrollFrame = false
        error("simulated client UI creation failure")
    end
    assert(kind ~= "Slider", "The macro editor should use the client's scroll frame template")
    local control = widget(name, parent, kind)
    control.template = template
    if kind == "Frame" and not parent and not name then outlineEvents = control end
    return control
end
function CreateColor(...) return { ... } end
UIParent, GameTooltip = widget(), widget()
local pixelFactor = .8
PixelUtil = { GetPixelToUIUnitFactor = function() return pixelFactor end }
function methods:SetScale(value) self.scale = value end
local function assertOutline(frame, pixels)
    local expected = pixels * pixelFactor / frame:GetEffectiveScale()
    for _, side in ipairs({ "left", "right", "top", "bottom" }) do
        local line = assert(frame.outline[side])
        local size = (side == "left" or side == "right") and line:GetWidth() or line:GetHeight()
        assert(math.abs(size - expected) < .00001 and line.pixelSnap and line.snapBias == 0, "uneven " .. side .. " border")
        assert(line.textureColor[4] == 1)
    end
    assert(frame.borderColor[4] == 0)
end
UISpecialFrames, StaticPopupDialogs, SlashCmdList = {}, {}, {}
function StaticPopup_Show(key, _, _, action) StaticPopupDialogs[key].OnAccept(nil, action) end
local now = 1
function GetTime() return now end
local mouseX, mouseY = 0, 0
function GetCursorPosition() return mouseX, mouseY end
local timers, after = {}, {}
C_Timer = {
    NewTicker = function(_, callback)
        local timer = { callback = callback, Cancel = function(self) self.cancelled = true end }
        timers[#timers + 1] = timer
        return timer
    end,
    After = function(_, callback) after[#after + 1] = callback end,
}
local function flushAfter()
    local pending = after; after = {}
    for _, callback in ipairs(pending) do callback() end
end
local function advance(dt)
    now = now + dt
    for _, timer in ipairs(timers) do if not timer.cancelled then timer.callback() end end
end
function debugprofilestop() return os.clock() * 1000 end

assert(loadfile("UI.lua"))("VectorMacros", VM)
failScrollFrame = true
SlashCmdList.VECTORMACROS("")
assert(VectorMacrosFrame and not VectorMacrosFrame:IsShown())
assert(#UISpecialFrames == 0, "A partially constructed window must not be published")

local realGetCatalog = VM.GetCatalog
VM.GetCatalog = function() error("simulated icon catalog loading failure") end
SlashCmdList.VECTORMACROS("")
local window = assert(VectorMacrosFrame2)
assert(window:IsShown() and window.original.name == "Zulu")
assert(window.macroRows[1].macro.name == "Zulu" and window.catalogDirty)
assert(window.resultsText:GetText() == "Icon catalog could not load.")
VM.GetCatalog = realGetCatalog
VectorMacros_Toggle()
VectorMacros_Toggle()
assert(window:IsShown() and window.catalog and not window.catalogDirty)
assert(#UISpecialFrames == 1)
assert(window.backgroundColor[1] == .105 and window.backgroundColor[2] == .085)
assertOutline(window, 2)
assert(window.outline.left.textureColor[1] == .94 and window.outline.left.textureColor[2] == .79)
assert(window.width == 1000 and window.height == 596)
local header, panels = nil, {}
for _, child in ipairs(window.children) do
    if child.skinKind == "header" then header = child end
    if child.skinKind == "paper" then panels[#panels + 1] = child end
end
assert(header and header.width == 986 and header.height == 61)
assert(header.points[1][2] == 7 and header.points[1][3] == -6)
assertOutline(header, 1)
assert(#panels == 3)
assert(panels[1].points[1][2] == 7 and panels[1].width == 236)
assert(panels[2].points[1][2] == 249 and panels[2].width == 346)
assert(panels[3].points[1][2] == 601 and panels[3].width == 392)
for _, region in ipairs(panels) do
    assert(region.height == 516 and region.points[1][3] == -72)
    assertOutline(region, 1)
end
pixelFactor = .55
outlineEvents:OnEvent("DISPLAY_SIZE_CHANGED")
assertOutline(window, 2)
assertOutline(header, 1)
pixelFactor = .8
outlineEvents:OnEvent("UI_SCALE_CHANGED")
local logoPath = "Interface\\AddOns\\VectorMacros\\Media\\Logo"
local logo, suiteTitle
for _, child in ipairs(header.children) do
    if child.texture == logoPath then logo = child end
    if child.text == "Robn's Vector Macros" then suiteTitle = child end
end
assert(logo and logo.width == 57 and logo.height == 57)
assert(suiteTitle and suiteTitle.fontSize == 25)
local toc = assert(io.open("VectorMacros.toc", "r"))
local metadata = toc:read("*a"); toc:close()
assert(metadata:find("## IconTexture: " .. logoPath, 1, true))
assert(metadata:find("## Title: Robn's Vector Macros", 1, true))
assert(metadata:find("## AddonCompartmentFunc: VectorMacros_Toggle", 1, true))
local image = assert(io.open("Media/Logo.tga", "rb"))
local imageHeader = image:read(18); image:close()
assert(imageHeader:byte(13) == 128 and imageHeader:byte(14) == 0)
assert(imageHeader:byte(15) == 128 and imageHeader:byte(16) == 0 and imageHeader:byte(17) == 32)
assert(window.macroPrevious.points[1][3] == -481 and window.place.points[1][3] == -481
    and window.iconPrevious.points[1][3] == -481)
assert(window.cells[1].points[1][2] == 14 and window.search.holder.points[1][2] == 14)
assert(window.editorTitle.font == "Fonts\\FRIZQT__.TTF" and window.editorTitle.fontSize == 19)
assert(window.account.backgroundColor[1] == .31 and window.character.backgroundColor[1] == .205)
assert(window.save.backgroundColor[2] == .36 and window.delete.label.textColor[1] == .94)
assertOutline(window.save, 1)
assertOutline(window.name.holder, 1)
assert(window.scroll.template == "UIPanelScrollFrameTemplate")
assert(window.scroll.scrollChild == window.editorContent and window.body.parent == window.editorContent)
assert(window.body.mouseEnabled and window.body.altArrowMode == false and window.body.historyLines == 0)
local layer, caret, ruler
for _, child in ipairs(window.scroll.parent.children) do
    for _, region in ipairs(child.children) do
        if region.kind == "Texture" and region.textureColor and region.textureColor[1] == .94 then
            layer, caret = child, region
        end
        if child == layer and region.kind == "FontString" then ruler = region end
    end
end
assert(layer and caret and not caret:IsShown() and window.body.blinkSpeed == .5)
local originalBody = window.body:GetText()
local multiline = "/cast One\n/cast Two\n/cast Three"
window.body:SetText(multiline)
window.body:SetCursorPosition(0)
window.body:SetFocus()
assert(caret:IsShown() and #timers > 0 and not window.body.OnUpdate)
advance(.6)
assert(not caret:IsShown())
advance(.5)
assert(caret:IsShown())
-- The client can change its insertion position without delivering a cursor event.
window.body:SetCursorPosition(#"/cast One\n/cast T")
advance(.05)
assert(caret:IsShown() and caret.points[1][4] == 53 and caret.points[1][5] == -18)
window.body:SetCursorPosition(#"/cast One\n/cast Two\n/cast ")
advance(.05)
assert(caret.points[1][4] == 46 and caret.points[1][5] == -32)
advance(.6)
assert(not caret:IsShown())
assert(ruler)
ruler.CalculateScreenAreaFromCharacterSpan = false
window.body:SetCursorPosition(#"/cast One\n/cast Two")
advance(.05)
assert(caret.points[1][4] == 67 and caret.points[1][5] == -18)
ruler.CalculateScreenAreaFromCharacterSpan = nil
local scrollHeight = window.scroll:GetHeight()
window.scroll:SetHeight(27)
window.body:SetCursorPosition(#"/cast One\n/cast Two\n/cast ")
advance(.05)
assert(window.scroll:GetVerticalScroll() == 19 and caret.points[1][5] == -13)
window.scroll:SetHeight(scrollHeight)
window.scroll:SetVerticalScroll(0)
advance(.6)
assert(not caret:IsShown())
window.body:SetText(multiline .. "!")
advance(.05)
assert(caret:IsShown())
local function click(x, y)
    local scale = window.scroll:GetEffectiveScale()
    mouseX = (window.scroll:GetLeft() + x) * scale
    mouseY = (window.scroll:GetTop() - y) * scale
    window.body:OnMouseDown("LeftButton")
    window.body:OnMouseUp("LeftButton")
end
click(25, 25) -- Third character of the second line, without using Right Arrow.
assert(window.body:GetCursorPosition() == #"/cast One\n/ca")
assert(caret.points[1][4] == 25 and caret.points[1][5] == -18)
window.body:OnKeyDown("DOWN")
window.body:OnArrowPressed("DOWN")
flushAfter()
assert(window.body:GetCursorPosition() == #"/cast One\n/cast Two\n/ca")
assert(caret.points[1][4] == 25 and caret.points[1][5] == -32)
window.body:OnArrowPressed("UP")
flushAfter()
assert(window.body:GetCursorPosition() == #"/cast One\n/ca")
window.body:OnKeyDown("UP")
flushAfter()
assert(window.body:GetCursorPosition() == #"/ca")
click(50, 39)
assert(window.body:GetCursorPosition() == #"/cast One\n/cast Two\n/cast T")
window.body:ClearFocus()
advance(.05)
assert(not caret:IsShown() and timers[#timers].cancelled)
window.body:SetText(originalBody)
window.body:SetCursorPosition(0)
window.search:SetFocus()
assert(window.search.holder.outline.left.textureColor[1] == .94)
window.search:ClearFocus()
assert(window.search.holder.outline.left.textureColor[1] == .42)
local function finish()
    now = now + 1
    local n = 0
    while window.OnUpdate do
        window:OnUpdate()
        n = n + 1
        assert(n < 500, "Search did not complete")
    end
end
finish()
assert(#window.results == live.available)
window.character:OnClick()
assert(window.scope == "character" and window.original.id == 121)
assert(window.character.backgroundColor[1] == .31 and window.account.backgroundColor[1] == .205)
window.search:SetText("red potion")
finish()
assert(#window.results >= 3)
window.cells[1]:OnClick()
assert(window.cells[1].selectedMark:IsShown() and window.cells[1].outline.left.textureColor[1] == .94)
window.body:SetText("/cast Flash Heal")
window.save:OnClick()
assert(VM.ReadMacro(121).body == "/cast Flash Heal")
window.place:OnClick()
assert(picked == 121)
combat = true
window:OnEvent("PLAYER_REGEN_DISABLED")
assert(not window.save.enabled and not window.delete.enabled and not window.place.enabled)
combat = false
window:OnEvent("PLAYER_REGEN_ENABLED")
window.delete:OnClick()
assert(window.confirm:IsShown() and window.confirm.heading:GetText() == "Delete macro")
window.confirm.cancel:OnClick()
assert(#VM.ListMacros("character") == 1 and not window.confirm:IsShown())
window.delete:OnClick()
window.confirm.accept:OnClick()
assert(#VM.ListMacros("character") == 0 and window.original == nil)
window.name:SetText("Heal")
window.body:SetText("/cast Heal")
window.save:OnClick()
assert(#VM.ListMacros("character") == 1 and window.original.name == "Heal")
window.body:SetText("/cast Greater Heal")
window.account:OnClick()
assert(window.confirm:IsShown() and window.confirm.heading:GetText() == "Discard changes")
window.confirm.cancel:OnClick()
assert(window.scope == "character" and window.body:GetText() == "/cast Greater Heal")
window.account:OnClick()
window.confirm.accept:OnClick()
assert(window.scope == "account" and VM.ReadMacro(121).body == "/cast Heal")
SlashCmdList.VECTORMACROS("audit")
assert(#VectorMacrosDB.missingIconIDs == 1)
VectorMacros_Toggle()
assert(not window:IsShown() and not window.OnUpdate)
print("Vector Macros smoke passed: real CLIP index, client catalog, create/edit/delete, slot safety, combat, BiS Ledger theme, confirmations, audit")
