local _, VM = ...

local byte, floor, lower = string.byte, math.floor, string.lower
local stopWords = {
    a = true, an = true, the = true, of = true, with = true, ["and"] = true,
    ["in"] = true, on = true, ["for"] = true, is = true, like = true, by = true,
    show = true, me = true, find = true, want = true, icon = true, icons = true,
    picture = true, image = true, something = true, looks = true, depicting = true,
}

function VM.Normalize(text)
    return lower((tostring(text or ""):gsub("(%l)(%u)", "%1 %2"):gsub("(%u)(%u%l)", "%1 %2")
        :gsub("[^%w]+", " "):gsub("^%s+", ""):gsub("%s+$", "")))
end

local function basename(value)
    return (tostring(value):match("[^/\\]+$") or tostring(value)):gsub("%.[bB][lL][pP]$", "")
end

local function texturePath(value)
    if type(value) == "string" and not tonumber(value) and not value:find("[/\\]") then
        return "Interface\\Icons\\" .. value
    end
    return value
end

local function loadIndex()
    if VM.index then return VM.index end
    local index = { byID = {}, byName = {}, terms = {}, indexed = 0 }
    local data = VM.indexData
    if data then
        for id, name, vector in data.icons:gmatch("(%d+)\t([^\t\n]*)\t([^\n]+)") do
            id = tonumber(id)
            if #vector == data.dimensions then
                local entry = { id = id, texture = id, name = name, key = VM.Normalize(name), vector = vector }
                index.byID[id] = entry
                index.byName[lower(name)] = entry
                index.indexed = index.indexed + 1
            end
        end
        for term, vector in data.terms:gmatch("([^\t\n]+)\t([^\n]+)") do
            if #vector == data.dimensions then index.terms[term] = vector end
        end
        -- The decoded strings and scales are all subsequent searches need.
        data.icons, data.terms = nil, nil
    end
    VM.index = index
    return index
end

local function fileID(value)
    if type(value) == "number" then return value ~= 0 and value or nil end
    if type(value) ~= "string" or value == "" then return nil end
    local numeric = tonumber(value)
    if numeric and numeric ~= 0 then return numeric end
    local api = GetFileIDFromPath or (C_Texture and C_Texture.GetFileIDFromPath)
    if api then
        local ok, id = pcall(api, texturePath(value))
        if ok and type(id) == "number" and id ~= 0 then return id end
    end
    return nil
end

VM.QuestionIcon = 134400

function VM.IconID(value)
    local id = fileID(value)
    if id then return id end
    if type(value) == "string" then
        local entry = loadIndex().byName[lower(basename(value))]
        if entry then return entry.id end
    end
    return texturePath(value)
end

function VM.GetCatalog(refresh)
    if VM.catalog and not refresh then return VM.catalog end
    local index = loadIndex()
    local catalog = { entries = {}, byID = {}, indexed = 0, available = 0, unknown = {}, live = false }
    local function add(value)
        if type(value) ~= "number" and type(value) ~= "string" then return end
        if value == 0 or value == "" then return end
        local id = fileID(value)
        local known = id and index.byID[id]
        if not known and type(value) == "string" then
            known = index.byName[lower(basename(value))]
        end
        id = known and known.id or id or texturePath(value)
        if catalog.byID[id] then return end
        local entry = known or {
            id = id, texture = id,
            name = basename(value), key = VM.Normalize(basename(value)),
        }
        catalog.byID[id] = entry
        catalog.entries[#catalog.entries + 1] = entry
        if entry.vector then
            catalog.indexed = catalog.indexed + 1
        elseif type(id) == "number" and id > 0 then
            catalog.unknown[#catalog.unknown + 1] = id
        end
    end
    add(VM.QuestionIcon)
    -- Use the same provider as Blizzard's macro picker, including character
    -- spellbook/talent icons and loose custom textures. Older API versions
    -- can still enumerate the four stock icon collections directly.
    local readProvider
    if CreateAndInitFromMixin and IconDataProviderMixin and IconDataProviderExtraType then
        local ok, provider = pcall(CreateAndInitFromMixin, IconDataProviderMixin, IconDataProviderExtraType.Spellbook)
        if ok and provider then
            readProvider = pcall(function()
                for i = 1, provider:GetNumIcons() do add(provider:GetIconByIndex(i)) end
            end)
            pcall(provider.Release, provider)
        end
    end
    if not readProvider then
        for _, apiName in ipairs({ "GetMacroIcons", "GetMacroItemIcons", "GetLooseMacroIcons", "GetLooseMacroItemIcons" }) do
            local api = _G[apiName]
            if type(api) == "function" then
                local values = {}
                local ok, returned = pcall(api, values)
                if not ok then ok, returned = pcall(api) end
                if ok then
                    if type(returned) == "table" then values = returned end
                    for _, icon in pairs(values) do add(icon) end
                end
            end
        end
    end
    catalog.live = #catalog.entries > 1
    if not catalog.live then
        -- Retain the embedded catalog if enumeration is temporarily unavailable.
        for id in pairs(index.byID) do add(id) end
    end
    table.sort(catalog.entries, function(a, b)
        if a.id == VM.QuestionIcon then return b.id ~= VM.QuestionIcon end
        if b.id == VM.QuestionIcon then return false end
        if type(a.id) == "number" and type(b.id) == "number" then return a.id < b.id end
        if type(a.id) ~= type(b.id) then return type(a.id) == "number" end
        return tostring(a.id) < tostring(b.id)
    end)
    catalog.available = #catalog.entries
    VM.catalog = catalog
    return catalog
end

local function termVector(terms, token)
    if terms[token] then return terms[token], token end
    local singular = token:gsub("ies$", "y"):gsub("s$", "")
    if singular ~= token and terms[singular] then return terms[singular], singular end
    if #token > 4 then
        local stem = token:gsub("ing$", ""):gsub("ed$", "")
        if stem ~= token and terms[stem] then return terms[stem], stem end
    end
end

local function encodeQuery(query, index)
    local data = VM.indexData
    local normalized = VM.Normalize(query)
    local queryWords, seen = {}, {}
    for word in normalized:gmatch("%w+") do
        if not stopWords[word] then queryWords[#queryWords + 1] = word end
    end
    local lexicalWords, vectors, weights, total = {}, {}, {}, 0
    local function add(vector, weight)
        vectors[#vectors + 1] = vector
        weights[#weights + 1] = weight
        total = total + weight
    end
    for _, word in ipairs(queryWords) do
        local vector, token = termVector(index.terms, word)
        local lexical = token or word
        if not seen[lexical] then
            seen[lexical] = true
            lexicalWords[#lexicalWords + 1] = lexical
            if vector then add(vector, 1) end
        end
    end
    -- Complete phrases preserve interactions such as green fire, red skull
    -- and crossed swords. Unseen phrases compose their individual word vectors.
    local usedPhrases = {}
    for length = 4, 2, -1 do
        for start = 1, #queryWords - length + 1 do
            local phrase = table.concat(queryWords, " ", start, start + length - 1)
            if index.terms[phrase] and not usedPhrases[phrase] then
                add(index.terms[phrase], length * 1.4)
                usedPhrases[phrase] = true
            end
        end
    end
    if total == 0 or not data then return nil, lexicalWords, normalized end
    local combined, offset = {}, 0
    for dim = 1, data.dimensions do
        local value = 0
        for row, vector in ipairs(vectors) do
            value = value + (byte(vector, dim) - data.zero) * weights[row]
        end
        combined[dim] = value * data.scales[dim] / total
        offset = offset + combined[dim] * data.zero
    end
    return combined, lexicalWords, normalized, offset
end

local function lexicalScore(entry, words, phrase)
    if #words == 0 then return 0 end
    local key, matches = entry.key, 0
    for _, word in ipairs(words) do
        if key:find(word, 1, true) then matches = matches + 1 end
    end
    if matches == 0 then return 0 end
    local score = 0.045 * matches / #words
    if #words > 1 and key:find(phrase, 1, true) then score = score + 0.035 end
    return score
end

-- Score results in a time-sliced scan. Buckets give millesimal ordering
-- without allocating and sorting a table for every icon.
local Search = {}
Search.__index = Search

function VM.NewSearch(text, catalog)
    catalog = catalog or VM.GetCatalog()
    local query = (text or ""):match("^%s*(.-)%s*$")
    if query == "" then return setmetatable({ result = catalog.entries, done = true }, Search) end
    local numeric = tonumber(query:match("^#?(%d+)$"))
    if numeric then
        local entry = catalog.byID[numeric]
        return setmetatable({ result = entry and { entry } or {}, done = true }, Search)
    end
    local vector, terms, phrase, offset = encodeQuery(query, loadIndex())
    return setmetatable({
        catalog = catalog, vector = vector, terms = terms, phrase = phrase, offset = offset,
        position = 1, buckets = {}, keys = {},
    }, Search)
end

function Search:Step(maxItems)
    if self.done then return true end
    local entries, vector, data = self.catalog.entries, self.vector, VM.indexData
    local finish = math.min(self.position + (maxItems or 400) - 1, #entries)
    local dimensions = data and data.dimensions or 0
    for i = self.position, finish do
        local entry = entries[i]
        local lexical = lexicalScore(entry, self.terms, self.phrase)
        local score
        if vector and entry.vector then
            local similarity, packed = -self.offset, entry.vector
            -- Reading eight packed values at once avoids millions of Lua
            -- string.byte calls on a full-size icon catalog.
            local lastBlock = dimensions - dimensions % 8
            for dim = 1, lastBlock, 8 do
                local a, b, c, d, e, f, g, h = byte(packed, dim, dim + 7)
                similarity = similarity + a * vector[dim] + b * vector[dim + 1]
                    + c * vector[dim + 2] + d * vector[dim + 3]
                    + e * vector[dim + 4] + f * vector[dim + 5]
                    + g * vector[dim + 6] + h * vector[dim + 7]
            end
            for dim = lastBlock + 1, dimensions do
                similarity = similarity + byte(packed, dim) * vector[dim]
            end
            score = similarity + lexical
        elseif lexical > 0 then
            score = lexical
        end
        if score then
            local bucketKey = floor(score * 2000 + 0.5)
            local bucket = self.buckets[bucketKey]
            if not bucket then
                bucket = {}
                self.buckets[bucketKey] = bucket
                self.keys[#self.keys + 1] = bucketKey
            end
            bucket[#bucket + 1] = entry
        end
    end
    self.position = finish + 1
    if self.position <= #entries then return false end
    table.sort(self.keys, function(a, b) return a > b end)
    local results = {}
    for _, key in ipairs(self.keys) do
        for _, entry in ipairs(self.buckets[key]) do results[#results + 1] = entry end
    end
    self.buckets, self.keys = nil, nil
    self.result, self.done = results, true
    return true
end

function Search:Progress()
    if self.done then return 1 end
    return (self.position - 1) / math.max(1, #self.catalog.entries)
end
