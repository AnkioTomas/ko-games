--[[--
专家档可选月读 AI 对手：在合法着法里挑一手。未配置 / 失败 / 超时一律回落本地着法。
用法：
  AiOpp.pick(ctx, {
    system = "...", user = "...",
    parse = function(result) return move_or_nil end,  -- 必须返回合法着，非法当失败
    fallback = local_move,
    timeout = 8,  -- 秒；到期用 fallback
    on_done = function(move) ... end,
  })
--]]
local M = {}

function M.available(host)
    return type(host.ai) == "function" and host:ai() ~= nil
end

function M.pick(ctx, opts)
    local fallback = opts.fallback
    local done, finished = opts.on_done, false
    local function finish(move)
        if finished then return end
        finished = true
        done(move or fallback)
    end
    local ai = type(ctx.host.ai) == "function" and ctx.host:ai() or nil
    if not ai or not opts.parse then return finish(fallback) end
    local handle
    local function cancel()
        if handle and handle.cancel then pcall(handle.cancel, handle) end
    end
    handle = ai.json({
        { role = "system", content = opts.system },
        { role = "user", content = opts.user },
    }, function(result, err)
        cancel()
        if finished then return end
        if not result or err then return finish(fallback) end
        local ok, move = pcall(opts.parse, result)
        if ok and move ~= nil then return finish(move) end
        finish(fallback)
    end)
    ctx.host:schedule(opts.timeout or 8, function()
        cancel()
        finish(fallback)
    end)
end

return M
