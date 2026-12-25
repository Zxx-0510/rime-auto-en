-- rime-auto-en: Key & commit listener processor
-- 1. Auto-learn new English words committed via Enter (preserving original casing)
-- 2. Boost frequency when selecting any valid English word from candidates
-- 3. Forget a learned word via Ctrl+Delete / Ctrl+k (configurable via auto_en/forget_keys)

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
        min_word_len = get_int_or_nil(config, "auto_en/min_word_len"),
        max_word_len = get_int_or_nil(config, "auto_en/max_word_len"),
    })

    env.forget_keys = {
        ["Control+Delete"] = true,
        ["Control+KP_Delete"] = true,
        ["Control+k"] = true,
    }
    local list = config and config:get_list("auto_en/forget_keys")
    if list and list.size > 0 then
        env.forget_keys = {}
        for i = 0, list.size - 1 do
            local item = list:get_value_at(i)
            if item and item.value and #item.value > 0 then
                env.forget_keys[item.value] = true
            end
        end
    end

    store.load()
    env.just_recorded_raw = nil
    env.commit_conn = env.engine.context.commit_notifier:connect(function(ctx)
        local text = ctx:get_commit_text()
        if not text or #text == 0 then return end
        if env.just_recorded_raw == text then
            env.just_recorded_raw = nil
            return
        end
        env.just_recorded_raw = nil
        if store.is_valid_word(text) then
            store.record(text)
        end
    end)
end

function M.fini(env)
    if env.commit_conn then
        env.commit_conn:disconnect()
        env.commit_conn = nil
    end
end

function M.func(key, env)
    if key:release() then return 2 end
    local context = env.engine.context
    if not context:is_composing() then return 2 end

    local repr = key:repr()

    -- One-key forget for highlighted candidate
    if context:has_menu() and env.forget_keys[repr] then
        local cand = context:get_selected_candidate()
        if cand and store.remove(cand.text) then
            context:refresh_non_confirmed_composition()
            return 1 -- kAccepted
        end
    end

    -- Auto-learn English word when committing raw input with Enter in Chinese mode
    if repr == "Return" or repr == "KP_Enter" then
        if not context:get_option("ascii_mode") then
            local raw = context.input
            if store.is_valid_word(raw) then
                store.record(raw)
                env.just_recorded_raw = raw
            end
        end
        return 2 -- kNoop: let express_editor commit the raw input normally
    end

    env.just_recorded_raw = nil
    return 2
end

return M
