return function(t)
    t.test("komenu inject adds and removes top-menu tab", function()
        local settings = {}
        local prev_host = package.loaded["kogames.host.koreader"]
        local prev_komenu = package.loaded["kogames.komenu"]
        package.loaded["kogames.host.koreader"] = {
            new = function()
                return {
                    getSetting = function(_, k, d)
                        if settings[k] == nil then return d end
                        return settings[k]
                    end,
                    setSetting = function(_, k, v) settings[k] = v end,
                }
            end,
        }
        package.loaded["kogames.komenu"] = nil
        local ok, err = pcall(function()
            local K = require("kogames.komenu")

            assert(K.enabled() == true)
            local menu = { tab_item_table = {
                { icon = "home", _book_quick_panel = true },
                { icon = "filemanager" },
            } }
            K.inject(menu)
            assert(#menu.tab_item_table == 3)
            assert(menu.tab_item_table[2][K.MARKER] and menu.tab_item_table[2].icon == K.TAB_ICON)
            K.inject(menu)
            assert(#menu.tab_item_table == 3, "must not duplicate tab")

            K.setEnabled(false)
            assert(K.enabled() == false)
            K.inject(menu)
            assert(#menu.tab_item_table == 2)
            for _, tab in ipairs(menu.tab_item_table) do
                assert(not tab[K.MARKER])
            end

            K.setEnabled(true)
            K.inject(menu)
            assert(menu.tab_item_table[2][K.MARKER])
        end)
        package.loaded["kogames.komenu"] = prev_komenu
        package.loaded["kogames.host.koreader"] = prev_host
        assert(ok, err)
    end)

    -- 类方法必须先调 original 再 inject：否则后挂的插件会被实例覆盖吃掉（issue #1）
    t.test("komenu patchMenu chains class setUpdateItemTable", function()
        local calls = {}
        local FakeMenu = {
            setUpdateItemTable = function(self)
                calls[#calls + 1] = "original"
                self.tab_item_table = self.tab_item_table or { { icon = "home" } }
            end,
        }
        package.loaded["apps/filemanager/filemanagermenu"] = FakeMenu
        package.loaded["apps/reader/modules/readermenu"] = { _kogames_patched = true }
        package.loaded["ui/widget/touchmenu"] = { updateItems = function() end, _kogames_patched = true }

        local settings = {}
        local prev_host = package.loaded["kogames.host.koreader"]
        local prev_komenu = package.loaded["kogames.komenu"]
        package.loaded["kogames.host.koreader"] = {
            new = function()
                return {
                    getSetting = function(_, k, d)
                        if settings[k] == nil then return d end
                        return settings[k]
                    end,
                    setSetting = function(_, k, v) settings[k] = v end,
                }
            end,
        }
        package.loaded["kogames.komenu"] = nil

        local ok, err = pcall(function()
            local K = require("kogames.komenu")
            K.install()
            local menu = setmetatable({}, { __index = FakeMenu })
            menu:setUpdateItemTable()
            assert(calls[1] == "original")
            assert(menu.tab_item_table[1][K.MARKER] or menu.tab_item_table[2] and menu.tab_item_table[2][K.MARKER]
                or menu.tab_item_table[1].icon == "home")
            local found
            for _, tab in ipairs(menu.tab_item_table) do
                if tab[K.MARKER] then found = true end
            end
            assert(found, "inject must run after original")
        end)

        package.loaded["kogames.komenu"] = prev_komenu
        package.loaded["kogames.host.koreader"] = prev_host
        package.loaded["apps/filemanager/filemanagermenu"] = nil
        package.loaded["apps/reader/modules/readermenu"] = nil
        package.loaded["ui/widget/touchmenu"] = nil
        assert(ok, err)
    end)
end
