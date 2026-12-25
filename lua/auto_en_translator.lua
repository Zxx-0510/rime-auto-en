-- rime-auto-en: Dynamic English prefix completion translator

local store = require("auto_en_store")

local M = {}

local function get_int_or_nil(config, key)
    if not config then return nil end
    local ok, v = pcall(function() return config:get_int(key) end)
    if ok and type(v) == "number" and v > 0 then return v end
    return nil
end

local function get_str_or_nil(config, key)
    if not config then return nil end
    local ok, v = pcall(function() return config:get_string(key) end)
    if ok and type(v) == "string" and #v > 0 then return v end
    return nil
end

function M.init(env)
    local config = env.engine.schema.config
    store.configure({
        data_file = get_str_or_nil(config, "auto_en/data_file"),
        max_candidates = get_int_or_nil(config, "auto_en/max_candidates"),
        short_prefix_min_count = get_int_or_nil(config, "auto_en/short_prefix_min_count"),
    })
    store.load()
end

function M.func(input, seg, env)
    if not input or #input < 2 then return end
    if not input:match("^[A-Za-z][A-Za-z0-9_%-%.]*$") then return end

    local matches = store.match(input)
    for i, item in ipairs(matches) do
        local cand = Candidate("auto_en", seg.start, seg._end, item.word, "")
        -- Assign high quality so candidates survive into auto_en_filter ahead of long Chinese lists
        cand.quality = 50 - (i * 0.1)
        yield(cand)
    end
end

return M
