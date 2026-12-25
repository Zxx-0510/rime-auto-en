-- rime-auto-en: Smart ranking filter (place right before uniquifier)
-- 1. No full Chinese word for the input (e.g. "fastap", "kubec"): learned English at #1.
-- 2. Full Chinese word exists (e.g. "shang" -> "上"):
--    - Exact match with count >= promote_exact_min_count (default 2): English at #1.
--    - Otherwise: keep Chinese at #1 and place English at #2 without hijacking Space.

local store = require("auto_en_store")

local M = {}

function M.init(env)
    local config = env.engine.schema.config
    local ok, v = pcall(function() return config:get_int("auto_en/promote_exact_min_count") end)
    env.promote_exact_min_count = (ok and type(v) == "number" and v > 0) and v or 2
end

local function is_auto_en_cand(cand)
    if cand.type == "auto_en" then return true end
    local g = cand:get_genuine()
    return g and g.type == "auto_en"
end

local function is_full_zh_word(cand, code_len)
    if not cand then return false end
    if cand.text:match("^[%w%p%s]+$") then return false end
    if (cand._end - cand.start) < code_len then return false end
    local g = cand:get_genuine()
    local ctype = g and g.type or cand.type
    if ctype == "sentence" then return false end
    return true
end

function M.func(input, env)
    local code = env.engine.context.input
    if not code or #code < 2 or not code:match("^[A-Za-z][A-Za-z0-9_%-%.]*$") then
        for cand in input:iter() do
            yield(cand)
        end
        return
    end

    local auto_cands = {}
    local normal_cands = {}
    local scanned = 0

    for cand in input:iter() do
        scanned = scanned + 1
        if is_auto_en_cand(cand) then
            table.insert(auto_cands, cand)
        else
            table.insert(normal_cands, cand)
        end
        if scanned >= 40 then
            break
        end
    end

    if #auto_cands == 0 then
        for _, cand in ipairs(normal_cands) do
            yield(cand)
        end
        for cand in input:iter() do
            yield(cand)
        end
        return
    end

    local clower = code:lower()
    local top_cand = auto_cands[1]
    local top_exact = (top_cand.text:lower() == clower)
    local meta = store.get_meta(top_cand.text)
    local top_count = meta and meta.count or 1

    local first_normal = normal_cands[1]
    local has_full_zh = is_full_zh_word(first_normal, #code)
    local promote_min = env.promote_exact_min_count or 2

    local put_first = false
    if not has_full_zh then
        if first_normal and first_normal.text:lower() == clower and (not top_exact) and top_count < 2 then
            put_first = false
        else
            put_first = true
        end
    else
        if top_exact and top_count >= promote_min then
            put_first = true
        else
            put_first = false
        end
    end

    if put_first or not first_normal then
        for _, cand in ipairs(auto_cands) do
            yield(cand)
        end
        for _, cand in ipairs(normal_cands) do
            yield(cand)
        end
    else
        yield(first_normal)
        for _, cand in ipairs(auto_cands) do
            yield(cand)
        end
        for i = 2, #normal_cands do
            yield(normal_cands[i])
        end
    end

    for cand in input:iter() do
        yield(cand)
    end
end

return M
