--[[--
游戏注册表。新增游戏 = games/<id>/main.lua（素材放 games/<id>/assets/，icon.svg 为大厅图标） + 在 LIST 里加一行。
游戏模块：{ id, title, icon, tier, desc, new = function(ctx) -> { start = fn, stop? = fn } }
tier：A 纯静态点按（墨水屏最佳）/ B 回合慢节奏 / C 实时（需实测刷新率）。
加载失败的游戏在大厅隐藏，不拖垮其它游戏。

按需 require：月读首页 / 顶部菜单只拉够填卡片的几个，不要一上来把三十个游戏（含象棋 AI 表）全塞进内存。
--]]
local Registry = {}
local ROOT = (debug.getinfo(1, "S").source:match("^@(.*/)[^/]*$") or "./")

Registry.LIST = { "g2048", "minesweeper", "sudoku", "gomoku", "xiangqi",
    "chess", "go9", "checkers", "sokoban", "klondike",
    "freecell", "spider", "tetris", "snake", "connect4",
    "reversi", "fifteen",
    "goldminer", "lianliankan", "match3",
    "tictactoe",
    "doudizhu", "paodekuai", "bubbleshooter", "dino", "mario", "flappy", "breakout" }

-- name → def|false；id → def；all() 结果缓存
local by_name, by_id, all_cache = {}, {}, nil

local function loadOne(name, quiet)
    local hit = by_name[name]
    if hit ~= nil then return hit or nil end
    local ok, def = pcall(require, "kogames.games." .. name .. ".main")
    if ok and type(def) == "table" and def.id then
        def.assets = ROOT .. "games/" .. name .. "/assets/"
        def.art = def.assets .. "icon.svg"
        by_name[name] = def
        by_id[def.id] = def
        all_cache = nil
        return def
    end
    by_name[name] = false
    -- quiet：get(id) 用 id 当目录名试探时，失败是常态，别刷日志
    if not ok and not quiet then
        print("kogames: failed to load " .. name .. ": " .. tostring(def))
    end
    return nil
end

--- 只加载 name 对应的那一个；已加载过则直接返回。
function Registry.load(name)
    return loadOne(name)
end

--- 已加载数量（测试 / 诊断用）
function Registry.loadedCount()
    local n = 0
    for _, v in pairs(by_name) do
        if v then n = n + 1 end
    end
    return n
end

function Registry.all()
    if all_cache then return all_cache end
    local out = {}
    for _, name in ipairs(Registry.LIST) do
        local def = loadOne(name)
        if def then out[#out + 1] = def end
    end
    all_cache = out
    return out
end

function Registry.get(id)
    local hit = by_id[id]
    if hit then return hit end
    -- 目录名碰巧等于 id 时走快路径（对不上是常态，安静失败）
    local def = loadOne(id, true)
    if def and def.id == id then return def end
    for _, name in ipairs(Registry.LIST) do
        def = loadOne(name)
        if def and def.id == id then return def end
    end
end

--- 按注册表顺序取最多 count 个已成功加载的定义（不预加载后面的游戏）。
function Registry.take(count)
    local out = {}
    for _, name in ipairs(Registry.LIST) do
        if #out >= count then break end
        local def = loadOne(name)
        if def then out[#out + 1] = def end
    end
    return out
end

--- 启动一个游戏；exit 为返回大厅的回调。
function Registry.launch(host, def, exit)
    local ctx = require("kogames.ctx").new(host, def, exit)
    local game = def.new(ctx)
    ctx.pause_game, ctx.render_game = game.pause, game.render
    ctx.on_closed = function() if game.stop then game.stop() end end
    game.start()
    return game
end

return Registry
