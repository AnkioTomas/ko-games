--[[--
启动器：保证全局只有一个游戏界面（菜单、月读首页入口都走这里）。
--]]
local M = {}

local hosts = {}

local function hostFor(kind)
    kind = kind or "koreader"
    for _, h in pairs(hosts) do h:closeScreen() end
    local host = hosts[kind] or require("kogames.host." .. kind).new()
    hosts[kind] = host
    return host
end

function M.open(kind)
    return require("kogames.lobby").new(hostFor(kind)):show()
end

--- 置顶的游戏定义列表（菜单、月读首页入口用）
function M.pinned(kind)
    kind = kind or "koreader"
    local host = hosts[kind] or require("kogames.host." .. kind).new()
    hosts[kind] = host
    local Registry = require("kogames.registry")
    local out = {}
    for _, id in ipairs(host:getSetting("pinned", {})) do
        local def = Registry.get(id)
        if def then out[#out + 1] = def end
    end
    return out
end

--- 卡片列表用：置顶游戏优先，不够用注册表顺序补齐到 count 个。
--- 只 require 填满卡片所需的游戏，避免月读首页一刷就把全表塞进内存。
function M.picks(kind, count)
    local Registry = require("kogames.registry")
    local out = M.pinned(kind)
    local seen = {}
    for _, d in ipairs(out) do seen[d.id] = true end
    if #out < count then
        for _, name in ipairs(Registry.LIST) do
            if #out >= count then break end
            local def = Registry.load(name)
            if def and not seen[def.id] then
                seen[def.id] = true
                out[#out + 1] = def
            end
        end
    end
    while #out > count do out[#out] = nil end
    return out
end

--- 直接打开某个游戏，返回即关闭界面
function M.play(kind, id)
    local def = require("kogames.registry").get(id)
    if not def then return end
    return require("kogames.registry").launch(hostFor(kind), def, nil)
end

return M
