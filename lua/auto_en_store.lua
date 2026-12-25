-- rime-auto-en: Dynamic English auto-learning storage module
-- Persists learned English words and frequencies to <user_data_dir>/auto_en_user.tsv
-- No manual dictionary editing or redeployment required.

local M = {
    entries = {},
    loaded = false,
    loaded_path = nil,
    cfg = {
        data_file = "auto_en_user.tsv",
        min_word_len = 3,
        max_word_len = 40,
        max_candidates = 3,
        short_prefix_min_count = 3,
    },
}

function M.configure(opts)
    if type(opts) ~= "table" then return end
    for k, v in pairs(opts) do
        if v ~= nil then
            M.cfg[k] = v
        end
    end
end

local function get_data_path()
    local ok, dir = pcall(function() return rime_api.get_user_data_dir() end)
    if not ok or type(dir) ~= "string" or #dir == 0 then
        ok, dir = pcall(function() return rime_api:get_user_data_dir() end)
    end
    if not ok or type(dir) ~= "string" or #dir == 0 then
        local home = os.getenv("HOME") or os.getenv("USERPROFILE") or "."
        dir = home .. "/.local/share/fcitx5/rime"
    end
    return dir .. "/" .. (M.cfg.data_file or "auto_en_user.tsv")
end

function M.is_valid_word(w)
    if type(w) ~= "string" then return false end
    local len = #w
    local min_len = M.cfg.min_word_len or 3
    local max_len = M.cfg.max_word_len or 40
    if len < min_len or len > max_len then return false end
    -- Must start with an ASCII letter; allow letters, digits, '_', '-', '.'
    if not w:match("^[A-Za-z][A-Za-z0-9_%-%.]*$") then return false end
    -- Must contain at least 2 ASCII letters
    if not w:match("[A-Za-z].*[A-Za-z]") then return false end
    -- Exclude common Rime/rime-ice special function prefixes
    if w:match("^uU[a-z]+$")
        or w:match("^cC")
        or w:match("^U[0-9a-f]+$")
        or w:match("^R[0-9%.]+$")
        or w:match("^N[0-9]+$")
    then
        return false
    end
    -- Exclude repeated single-letter noise (e.g., aaa, hhhh)
    if w:lower():match("^(%a)%1+$") then return false end
    return true
end

function M.load(force)
    local path = get_data_path()
    if M.loaded and M.loaded_path == path and not force then return end
    M.loaded = true
    M.loaded_path = path
    local f = io.open(path, "r")
    if not f then
        M.entries = {}
        return
    end
    local entries = {}
    for line in f:lines() do
        local word, cnt_s, upd_s = line:match("^([^\t]+)\t(%d+)\t?(%d*)$")
        if word and M.is_valid_word(word) then
            entries[word] = {
                word = word,
                lower = word:lower(),
                count = tonumber(cnt_s) or 1,
                updated = tonumber(upd_s) or 0,
            }
        end
    end
    f:close()
    M.entries = entries
end

function M.save()
    local path = get_data_path()
    local list = {}
    for _, e in pairs(M.entries) do
        table.insert(list, e)
    end
    table.sort(list, function(a, b)
        if a.count ~= b.count then return a.count > b.count end
        if a.updated ~= b.updated then return a.updated > b.updated end
        return a.word < b.word
    end)
    local tmp = path .. ".tmp"
    local f = io.open(tmp, "w")
    if not f then return false end
    for _, e in ipairs(list) do
        f:write(string.format("%s\t%d\t%d\n", e.word, e.count, e.updated))
    end
    f:close()
    os.rename(tmp, path)
    return true
end

function M.record(word)
    if not M.is_valid_word(word) then return false end
    M.load()
    local now = os.time() or 0
    local e = M.entries[word]
    if e then
        e.count = e.count + 1
        e.updated = now
    else
        M.entries[word] = {
            word = word,
            lower = word:lower(),
            count = 1,
            updated = now,
        }
    end
    M.save()
    return true
end

function M.remove(word)
    if type(word) ~= "string" or #word == 0 then return false end
    M.load()
    if M.entries[word] then
        M.entries[word] = nil
        M.save()
        return true
    end
    local wlower = word:lower()
    if M.entries[wlower] then
        M.entries[wlower] = nil
        M.save()
        return true
    end
    for k, e in pairs(M.entries) do
        if e.lower == wlower then
            M.entries[k] = nil
            M.save()
            return true
        end
    end
    return false
end

function M.get_meta(word)
    if type(word) ~= "string" then return nil end
    M.load()
    if M.entries[word] then return M.entries[word] end
    local wlower = word:lower()
    if M.entries[wlower] then return M.entries[wlower] end
    for _, e in pairs(M.entries) do
        if e.lower == wlower then return e end
    end
    return nil
end

local function format_display_word(entry, code)
    -- Preserve original casing for mixed/upper-case proper nouns (e.g., FastAPI, PyTorch)
    if entry.word ~= entry.lower then
        if code:match("^%u%u+") then
            return entry.word:upper()
        end
        return entry.word
    end
    -- Adapt lower-case words to user capitalization
    if code:match("^%u%u+") then
        return entry.word:upper()
    elseif code:match("^%u") then
        return entry.word:sub(1, 1):upper() .. entry.word:sub(2)
    end
    return entry.word
end

function M.match(code)
    M.load()
    if type(code) ~= "string" or #code < 2 then return {} end
    if not code:match("^[A-Za-z][A-Za-z0-9_%-%.]*$") then return {} end

    local clower = code:lower()
    local clen = #code
    local short_min = M.cfg.short_prefix_min_count or 3
    local max_cands = M.cfg.max_candidates or 3
    local hits = {}

    for _, e in pairs(M.entries) do
        if e.lower:sub(1, clen) == clower then
            -- 2-char prefix only matches exact words or high-frequency words
            if clen >= 3 or e.lower == clower or e.count >= short_min then
                table.insert(hits, e)
            end
        end
    end

    if #hits == 0 then return {} end

    table.sort(hits, function(a, b)
        local a_exact = (a.lower == clower)
        local b_exact = (b.lower == clower)
        if a_exact ~= b_exact then return a_exact end
        if a_exact and (a.word == code) ~= (b.word == code) then
            return a.word == code
        end
        if a.count ~= b.count then return a.count > b.count end
        if a.updated ~= b.updated then return a.updated > b.updated end
        if #a.word ~= #b.word then return #a.word < #b.word end
        return a.word < b.word
    end)

    local res = {}
    local seen = {}
    for _, e in ipairs(hits) do
        local disp = format_display_word(e, code)
        if not seen[disp] then
            seen[disp] = true
            table.insert(res, {
                word = disp,
                count = e.count,
                exact = (e.lower == clower),
            })
            if #res >= max_cands then break end
        end
    end
    return res
end

return M
