return function(t)
    local function unloadGames()
        for name in pairs(package.loaded) do
            if type(name) == "string" and name:find("^kogames%.games%.", 1) then
                package.loaded[name] = nil
            end
        end
        package.loaded["kogames.registry"] = nil
        package.loaded["kogames.launcher"] = nil
    end

    t.test("picks only loads enough games to fill the shelf", function()
        unloadGames()
        -- launcher.pinned 会 new koreader host；离线测里用假 host，避免碰 datastorage
        local prev_host = package.loaded["kogames.host.koreader"]
        package.loaded["kogames.host.koreader"] = {
            new = function()
                return {
                    closeScreen = function() end,
                    getSetting = function(_, _, d) return d or {} end,
                    setSetting = function() end,
                }
            end,
        }

        local ok, err = pcall(function()
            local Registry = require("kogames.registry")
            local Launcher = require("kogames.launcher")
            assert(Registry.loadedCount() == 0)

            local picks = Launcher.picks("koreader", 7)
            assert(#picks == 7)
            assert(Registry.loadedCount() == 7, "must not require the whole catalog for a 7-card shelf")
            assert(Registry.loadedCount() < #Registry.LIST)
        end)
        package.loaded["kogames.host.koreader"] = prev_host
        assert(ok, err)
    end)

    t.test("Registry.get loads one game without requiring the rest first", function()
        unloadGames()
        local Registry = require("kogames.registry")
        local def = Registry.get("2048")
        assert(def and def.id == "2048")
        -- 2048 在 LIST 第一位，get 只会碰到它
        assert(Registry.loadedCount() == 1)
    end)
end
