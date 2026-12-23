local _, VM = ...

local function limits()
    local constants = Constants and Constants.MacroConsts or {}
    return constants.MAX_ACCOUNT_MACROS or MAX_ACCOUNT_MACROS or 120,
        constants.MAX_CHARACTER_MACROS or MAX_CHARACTER_MACROS or 30
end

function VM.MacroLimits(scope)
    local accountMax, characterMax = limits()
    return scope == "character" and characterMax or accountMax
end

function VM.MacroLength()
    local constants = Constants and Constants.MacroConsts or {}
    return constants.MAX_MACRO_LENGTH or MAX_MACRO_LENGTH or 255
end

function VM.NameLength()
    local constants = Constants and Constants.MacroConsts or {}
    return constants.MAX_MACRO_NAME_LENGTH or MAX_MACRO_NAME_LENGTH or 16
end

function VM.Locked()
    return InCombatLockdown and InCombatLockdown()
end

function VM.ReadMacro(id, scope)
    if not id or not GetMacroInfo then return end
    local ok, name, icon, body = pcall(GetMacroInfo, id)
    if not ok or name == nil then return end
    local selectedIcon = icon
    if C_Macro and C_Macro.GetSelectedMacroIcon then
        local selectedOK, texture = pcall(C_Macro.GetSelectedMacroIcon, id)
        if selectedOK and texture then selectedIcon = texture end
    end
    local accountMax = limits()
    return {
        id = id, scope = scope or (id > accountMax and "character" or "account"),
        name = name, icon = selectedIcon or VM.QuestionIcon,
        displayIcon = icon or selectedIcon or VM.QuestionIcon, body = body or "",
    }
end

function VM.ListMacros(scope)
    local entries = {}
    if not GetNumMacros then return entries end
    local ok, accountCount, characterCount = pcall(GetNumMacros)
    if not ok then return entries end
    local accountMax = limits()
    local count = scope == "character" and characterCount or accountCount
    local offset = scope == "character" and accountMax or 0
    for i = 1, count or 0 do
        local macro = VM.ReadMacro(offset + i, scope)
        if macro then entries[#entries + 1] = macro end
    end
    return entries
end

local function matches(macro, original)
    return macro and macro.name == original.name and macro.body == original.body
        and VM.IconID(macro.icon) == VM.IconID(original.icon)
end

-- Macro slots are reordered by the game when macro names change. Resolve
-- a draft's original contents immediately before modifying any real slot.
function VM.ResolveMacro(original)
    if not original then return nil end
    local current = VM.ReadMacro(original.id, original.scope)
    if matches(current, original) then return current end
    local found
    for _, macro in ipairs(VM.ListMacros(original.scope)) do
        if matches(macro, original) then
            if found then return nil end
            found = macro
        end
    end
    return found
end

local function checkDraft(draft, original)
    local name = draft.name or ""
    local body = draft.body or ""
    local characters = strlenutf8 and strlenutf8(name) or #name
    if name == "" and not original then return nil, "Enter a macro name." end
    if name:find('"', 1, true) or name:find("[\r\n]") then
        return nil, "Macro names cannot contain quotes or line breaks."
    end
    if characters > VM.NameLength() then
        return nil, "Macro names can contain at most " .. VM.NameLength() .. " characters."
    end
    if #body > VM.MacroLength() then
        return nil, "Macro text exceeds " .. VM.MacroLength() .. " bytes."
    end
    return name, body
end

function VM.SaveMacro(scope, original, draft)
    if VM.Locked() then return nil, "Macros can be saved after combat." end
    local name, body = checkDraft(draft, original)
    if not name then return nil, body end
    local icon = draft.icon or VM.QuestionIcon
    local ok, id
    if original then
        local current = VM.ResolveMacro(original)
        if not current then return nil, "This macro changed elsewhere. Select it again before saving." end
        if not EditMacro then return nil, "The macro edit API is unavailable." end
        local replacement = VM.IconID(current.icon) ~= VM.IconID(icon) and icon or nil
        ok, id = pcall(EditMacro, current.id, name, replacement, body)
    else
        if #VM.ListMacros(scope) >= VM.MacroLimits(scope) then
            return nil, "This macro list is full."
        end
        if not CreateMacro then return nil, "The macro creation API is unavailable." end
        ok, id = pcall(CreateMacro, name, icon, body, scope == "character")
    end
    if not ok then return nil, "The game could not save the macro." end
    if type(id) == "number" and id > 0 then
        local saved = VM.ReadMacro(id, scope)
        if saved and saved.name == name and saved.body == body
            and VM.IconID(saved.icon) == VM.IconID(icon) then return saved end
    end
    -- Some API implementations return nil. Verify the actual persisted entry
    -- before reporting success, and avoid trusting an ambiguous name match.
    local found
    for _, macro in ipairs(VM.ListMacros(scope)) do
        if macro.name == name and macro.body == body and VM.IconID(macro.icon) == VM.IconID(icon) then
            if found then return nil, "The game did not return a unique saved macro." end
            found = macro
        end
    end
    if found then return found end
    return nil, "The game did not confirm the macro was saved."
end

function VM.RemoveMacro(original)
    if VM.Locked() then return false, "Macros can be deleted after combat." end
    local current = VM.ResolveMacro(original)
    if not current then return false, "This macro changed elsewhere. Select it again before deleting." end
    if not DeleteMacro then return false, "The macro delete API is unavailable." end
    local before = #VM.ListMacros(original.scope)
    local ok = pcall(DeleteMacro, current.id)
    if not ok or #VM.ListMacros(original.scope) >= before then
        return false, "The game did not confirm the macro was deleted."
    end
    return true
end

function VM.Pickup(original)
    if VM.Locked() then return false, "Macros can be placed on action bars after combat." end
    local current = VM.ResolveMacro(original)
    if not current then return false, "Select the updated macro first." end
    if not PickupMacro then return false, "The macro pickup API is unavailable." end
    local ok = pcall(PickupMacro, current.id)
    if not ok then return false, "The game could not pick up the macro." end
    return true
end
