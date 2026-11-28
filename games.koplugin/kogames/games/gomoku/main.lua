--[[--
五子棋（自由规则，15×15）。玩家执黑先行，对手是启发式评分 AI；可悔棋。
--]]
local T = require("kogames.l10n")
local N = 15
local EMPTY, HUMAN, AI = 0, 1, 2

local Core = {}

Core.LEVELS = {
    { name = T("简单"), noise = 80, moon = false },
    { name = T("普通"), noise = 8, moon = false },
    { name = T("困难"), noise = 0, moon = false },
    { name = T("专家"), noise = 0, moon = true },
}

function Core.fresh(level)
    local s = { board = {}, moves = {}, winner = nil, level = level or 2 }
    for i = 1, N * N do s.board[i] = EMPTY end
    return s
end

local DIRS = { { 0, 1 }, { 1, 0 }, { 1, 1 }, { 1, -1 } }

local function at(board, r, c)
    if r < 1 or r > N or c < 1 or c > N then return nil end
    return board[(r - 1) * N + c]
end

-- 假设 who 落在 (r,c)，该方向上连成的子数和两端是否敞开
local function line(board, r, c, who, dr, dc)
    local n, open = 1, 0
    for sign = -1, 1, 2 do
        local rr, cc = r + dr * sign, c + dc * sign
        while at(board, rr, cc) == who do
            n = n + 1
            rr, cc = rr + dr * sign, cc + dc * sign
        end
        if at(board, rr, cc) == EMPTY then open = open + 1 end
    end
    return n, open
end

function Core.wins(board, r, c, who)
    for _, d in ipairs(DIRS) do
        if (line(board, r, c, who, d[1], d[2])) >= 5 then return true end
    end
    return false
end

local function score(n, open)
    if n >= 5 then return 100000 end
    if open == 0 then return 0 end
    if n == 4 then return open == 2 and 10000 or 1000 end
    if n == 3 then return open == 2 and 1000 or 100 end
    if n == 2 then return open == 2 and 100 or 10 end
    return open == 2 and 10 or 1
end

local function cellScore(board, r, c, who)
    local total = 0
    for _, d in ipairs(DIRS) do total = total + score(line(board, r, c, who, d[1], d[2])) end
    return total
end

local function hasNeighbor(board, r, c)
    for dr = -2, 2 do for dc = -2, 2 do
        local v = at(board, r + dr, c + dc)
        if v and v ~= EMPTY then return true end
    end end
    return false
end

--- 选 AI 的落点：自己进攻分 + 堵对手分；开局走天元。返回 r, c。
function Core.aiMove(s, rng)
    if #s.moves == 0 then return 8, 8 end
    local lv = Core.LEVELS[s.level or 2] or Core.LEVELS[2]
    local best, br, bc = -1, nil, nil
    for r = 1, N do
        for c = 1, N do
            if at(s.board, r, c) == EMPTY and hasNeighbor(s.board, r, c) then
                local v = cellScore(s.board, r, c, AI) * 1.1 + cellScore(s.board, r, c, HUMAN)
                if lv.noise > 0 and rng then v = v + rng:float() * lv.noise end
                if v > best then best, br, bc = v, r, c end
            end
        end
    end
    return br, bc
end

function Core.candidates(s, limit)
    local list = {}
    for r = 1, N do
        for c = 1, N do
            if at(s.board, r, c) == EMPTY and (#s.moves == 0 or hasNeighbor(s.board, r, c)) then
                local v = cellScore(s.board, r, c, AI) * 1.1 + cellScore(s.board, r, c, HUMAN)
                list[#list + 1] = { r = r, c = c, v = v }
            end
        end
    end
    table.sort(list, function(a, b) return a.v > b.v end)
    while #list > (limit or 12) do list[#list] = nil end
    return list
end

function Core.place(s, r, c, who)
    local idx = (r - 1) * N + c
    if s.winner or s.board[idx] ~= EMPTY then return false end
    s.board[idx] = who
    s.moves[#s.moves + 1] = idx
    if Core.wins(s.board, r, c, who) then s.winner = who
    elseif #s.moves == N * N then s.winner = 0 end
    return true
end

function Core.undo(s)
    -- 悔一回合：对手和自己各一步；对手没来得及走（玩家刚赢）则只撤一步
    local n = (s.winner == HUMAN or #s.moves % 2 == 1) and 1 or 2
    for _ = 1, n do
        local idx = table.remove(s.moves)
        if idx then s.board[idx] = EMPTY end
    end
    s.winner = nil
end

local M = { id = "gomoku", title = T("五子棋"), icon = "radio_button_unchecked", art = "stone_black", tier = "A", desc = T("人机对弈"), help = T("你执黑先手，点按交叉点落子。横、竖、斜任意方向先连成五子者获胜。\n难度：简单 / 普通 / 困难 / 专家；专家档在月读已配置 AI 时会请云端在候选点里择一手。可悔棋。"), core = Core }

function M.new(ctx)
    local self = {}
    local s, thinking
    local AiOpp = require("kogames.aiopp")

    local function persist() ctx:save({ state = s }) end

    local function finishTap()
        thinking = false
        if s.winner == HUMAN then
            ctx:record("wins", (ctx:best("wins") or 0) + 1)
        end
        persist()
        self.render()
    end

    local function reply()
        local lv = Core.LEVELS[s.level or 2] or Core.LEVELS[2]
        local ar, ac = Core.aiMove(s, ctx.rng)
        if not (lv.moon and AiOpp.available(ctx.host)) then
            if ar then Core.place(s, ar, ac, AI) end
            return finishTap()
        end
        thinking = true
        self.render()
        local cands = Core.candidates(s, 12)
        local lines = {}
        for _, p in ipairs(cands) do lines[#lines + 1] = p.r .. "," .. p.c end
        AiOpp.pick(ctx, {
            system = "You are a gomoku engine on 15x15. Reply JSON only: {\"r\":8,\"c\":8} picking one candidate.",
            user = "Candidates (r,c): " .. table.concat(lines, " "),
            timeout = 8,
            fallback = { ar, ac },
            parse = function(result)
                local r, c = tonumber(result.r), tonumber(result.c)
                if not r or not c then return nil end
                for _, p in ipairs(cands) do if p.r == r and p.c == c then return { r, c } end end
            end,
            on_done = function(move)
                if s.winner then thinking = false return end
                local r, c = move[1], move[2]
                if r then Core.place(s, r, c, AI) end
                finishTap()
            end,
        })
    end

    local function tap(r, c)
        if s.winner or thinking then return end
        if not Core.place(s, r, c, HUMAN) then return end
        if s.winner then return finishTap() end
        reply()
    end

    function self.render()
        local last = s.moves[#s.moves]
        local status = thinking and T("对手思考中…") or T("你执黑")
        if s.winner == HUMAN then status = T("你赢了！")
        elseif s.winner == AI then status = T("对手获胜")
        elseif s.winner == 0 then status = T("平局") end
        status = status .. (T("    第 %d 手    累计获胜 %d 局")):format(#s.moves, ctx:best("wins") or 0)
        local levels = {}
        for i, lv in ipairs(Core.LEVELS) do
            levels[#levels + 1] = { text = lv.name, selected = (s.level or 2) == i, callback = function()
                thinking = false s = Core.fresh(i) persist() self.render()
            end }
        end
        ctx:render({
            title = T("五子棋"),
            status = status,
            grid = {
                rows = N, cols = N, on_tap = tap, style = "go",
                stars = { { 4, 4 }, { 4, 12 }, { 8, 8 }, { 12, 4 }, { 12, 12 } },
                cell = function(r, c)
                    local idx = (r - 1) * N + c
                    local v = s.board[idx]
                    local cell = {}
                    if v == HUMAN then cell.icon, cell.icon_scale = "stone_black", 0.88 elseif v == AI then cell.icon, cell.icon_scale = "stone_white", 0.88 end
                    if idx == last and v ~= 0 and v ~= nil then cell.mark = v == HUMAN and "white" or "black" end
                    return cell
                end,
            },
            settings = { groups = { { label = T("难度"), options = levels } }, reset = function() thinking = false s = Core.fresh(s.level) persist() self.render() end },
            buttons = {
                {
                    { text = T("悔棋"), enabled = #s.moves > 0 and not thinking, callback = function() Core.undo(s) persist() self.render() end },
                    { text = T("新局"), callback = function() thinking = false s = Core.fresh(s.level) persist() self.render() end },
                },
            },
        })
    end

    function self.start()
        local saved = ctx:load()
        s = saved and saved.state or Core.fresh()
        if not Core.LEVELS[s.level or 0] then s.level = 2 end
        self.render()
    end

    self.tap, self.state = tap, function() return s end
    return self
end

return M
