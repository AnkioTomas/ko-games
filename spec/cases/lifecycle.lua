return function(t)
    t.test("closeScreen runs on_close so timer games stop", function()
        local stopped = false
        local widget = { on_close = function() stopped = true end, _alive = true }
        local Host = require("kogames.host.koreader")
        local h = setmetatable({ widget = widget }, Host)
        local closed
        package.loaded["ui/uimanager"] = { close = function(_, w) closed = w end }
        h:closeScreen()
        package.loaded["ui/uimanager"] = nil
        assert(stopped, "on_close must run")
        assert(closed == widget)
        assert(h.widget == nil and widget.on_close == nil and widget._alive == false)
    end)

    t.test("chess and xiangqi expose hard/expert levels", function()
        local chess = require("kogames.games.chess.main").core
        local xq = require("kogames.games.xiangqi.main").core
        assert(#chess.LEVELS == 4 and chess.LEVELS[4].moon)
        assert(#xq.LEVELS == 4 and xq.LEVELS[4].moon)
        assert(chess.aiMove(chess.fresh(), 3, t.Rng.new(1)))
    end)

    t.test("aiopp falls back when host has no ai", function()
        local done
        require("kogames.aiopp").pick({
            host = t.H.host,
        }, {
            fallback = "local",
            parse = function() return "cloud" end,
            on_done = function(m) done = m end,
        })
        assert(done == "local")
    end)
end
