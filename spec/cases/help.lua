return function(t)
    t.test("every game has help; shown automatically only the first time", function()
        local H = t.H
        local Registry = require("kogames.registry")
        for _, def in ipairs(Registry.all()) do assert(def.help, def.id .. " has no help") end
        H.settings, H.saved = {}, {}
        -- 无设置的游戏（如推箱子）走 help_now；有设置的走 settings_now
        Registry.launch(H.host, require("kogames.games.sokoban.main"), nil)
        assert(H.view.help and H.view.help_now and not H.view.settings_now)
        assert(not H.settings["help_seen_sokoban"], "help_seen must wait for intro confirm")
        assert(H.view.on_intro_done)
        H.view.on_intro_done()
        assert(H.settings["help_seen_sokoban"] == true)
        Registry.launch(H.host, require("kogames.games.sokoban.main"), nil)
        assert(H.view.help and not H.view.help_now)
    end)

    t.test("games with settings open the settings dialog on first entry; intro start keeps save", function()
        local H = t.H
        H.settings, H.saved = {}, {}
        local C = require("kogames.games.g2048.main").core
        local mid = C.fresh(t.Rng.new(1), 4)
        mid.score = 42
        H.saved["2048"] = { state = mid }
        require("kogames.registry").launch(H.host, require("kogames.games.g2048.main"), nil)
        local v = H.view
        assert(v.settings and v.settings_now and not v.help_now and v.settings.reset)
        assert(#v.settings.groups[1].options >= 2)
        assert(H.saved["2048"].state.score == 42)
        -- 首次「开始」只确认引导，不强制 reset
        if v.on_intro_done then v.on_intro_done() end
        assert(H.settings["help_seen_2048"] == true)
        assert(H.saved["2048"].state.score == 42, "intro must not wipe restored save")
        -- 设置里的「新游戏」仍然可用
        local before = v
        v.settings.reset()
        assert(H.view ~= before and not H.view.settings_now)
    end)
end
