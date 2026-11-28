--[[--
把「游戏」做成 KOReader 原生顶部菜单（TouchMenu）里的一个 Tab。
做法照抄阿页 / 月读快捷面板：
  · 一次性 patch FileManagerMenu / ReaderMenu 的 setUpdateItemTable 和 onShowMenu（类方法链式调用），
    往 tab_item_table 插带标记的 Tab；关掉设置时删掉。
  · 一次性 patch TouchMenu.updateItems：命中本 Tab 时自绘并 early-return，其它 Tab 原样走 original。
绝不能改实例方法——会盖住后来插件对类方法的 hook，把 simple UI / quicksettings 的页签吃掉。
--]]
local _ = require("kogames.l10n")

local M = {}
local MARKER = "_kogames"
local TAB_ICON = "kogames"
local COLS, ROWS, ROW_H, GAP = 4, 2, 130, 10

local PLUGIN_DIR = debug.getinfo(1, "S").source:match("^@(.*)/kogames/[^/]*$") or "."

--- 设置「在顶部菜单显示」，默认开
function M.enabled()
    return require("kogames.host.koreader").new():getSetting("komenu", true) ~= false
end

function M.setEnabled(on)
    require("kogames.host.koreader").new():setSetting("komenu", on and true or false)
end

local function newTab()
    return { icon = TAB_ICON, remember = false, [MARKER] = true, { text = " " } }
end

--- 往 menu.tab_item_table 插/删带 MARKER 的 Tab；已有就不重复插。
--- 插入位置：月读面板 Tab 之后，否则第一个。
function M.inject(menu)
    local tabs = menu and menu.tab_item_table
    if type(tabs) ~= "table" then return end
    if not M.enabled() then
        for i = #tabs, 1, -1 do
            if tabs[i][MARKER] then table.remove(tabs, i) end
        end
        return
    end
    for _, t in ipairs(tabs) do
        if t[MARKER] then return end
    end
    local at = 1
    for i, t in ipairs(tabs) do
        if t._book_quick_panel or t._book_reader_panel then at = i + 1 end
    end
    table.insert(tabs, at, newTab())
end

local function buildShelf(menu)
    local L = require("kogames.launcher")
    local Screen = require("device").screen
    local function go(fn)
        return function()
            if menu.close_callback then menu.close_callback() end
            local ok, err = pcall(fn)
            if not ok then
                require("ui/uimanager"):show(require("ui/widget/infomessage"):new{
                    text = tostring(err), timeout = 4,
                })
            end
        end
    end
    local items = {}
    for _, def in ipairs(L.picks("koreader", COLS * ROWS - 1)) do
        items[#items + 1] = { title = def.title, icon = def.art, callback = go(function() L.play("koreader", def.id) end) }
    end
    items[#items + 1] = { title = _("更多"), icon = PLUGIN_DIR .. "/assets/more.svg", callback = go(function() L.open("koreader") end) }
    local pad = Screen:scaleBySize(GAP)
    local h = Screen:scaleBySize(ROW_H) * ROWS + pad * (ROWS - 1)
    return require("kogames.ui.screen").shelf(items, menu.item_width - pad * 2, h, COLS), pad
end

--- 同阿页：清条目组，放 Tab 栏 + 自绘货架 + footer，不经过原生 item 渲染。
local function syncBar(menu)
    local k = menu.cur_tab
    local ib = menu.bar and menu.bar.icon_widgets and k and menu.bar.icon_widgets[k]
    if not ib or not ib.callback then return end
    local sw = menu.switchMenuTab
    menu.switchMenuTab = function() end
    pcall(ib.callback)
    menu.switchMenuTab = sw
end

local function render(menu)
    local UIManager = require("ui/uimanager")
    local VerticalGroup = require("ui/widget/verticalgroup")
    local VerticalSpan = require("ui/widget/verticalspan")
    syncBar(menu)
    local ok, shelf, pad = pcall(buildShelf, menu)
    if not ok then
        local TextWidget = require("ui/widget/textwidget")
        local Font = require("ui/font")
        shelf = TextWidget:new{ text = tostring(shelf), face = Font:getFace("cfont", 16) }
        pad = require("device").screen:scaleBySize(GAP)
    end
    local body = VerticalGroup:new{ align = "left",
        VerticalSpan:new{ width = pad }, shelf, VerticalSpan:new{ width = pad } }
    menu.page, menu.page_num = 1, 1
    menu.item_group:clear()
    menu.layout = {}
    table.insert(menu.item_group, menu.bar)
    table.insert(menu.layout, menu.bar.icon_widgets)
    table.insert(menu.item_group, VerticalSpan:new{ width = 8 })
    table.insert(menu.item_group, body)
    table.insert(menu.item_group, menu.footer_top_margin)
    table.insert(menu.item_group, menu.footer)
    menu.page_info_text:setText("")
    menu.page_info_left_chev:showHide(false)
    menu.page_info_right_chev:showHide(false)
    local old = menu.dimen:copy()
    menu.dimen.w = menu.width
    menu.dimen.h = menu.item_group:getSize().h + menu.bordersize * 2 + menu.padding
    UIManager:setDirty((menu.is_fresh or menu.dimen.h >= old.h) and menu.show_parent or "all", function()
        local refresh = menu.is_fresh and "flashui" or "ui"
        menu.is_fresh = false
        return refresh, old:combine(menu.dimen)
    end)
end

local function patchTouchMenu()
    local TouchMenu = require("ui/widget/touchmenu")
    if TouchMenu._kogames_patched then return end
    TouchMenu._kogames_patched = true
    local original = TouchMenu.updateItems
    TouchMenu.updateItems = function(self, ...)
        if self.item_table and self.item_table[MARKER] and require("device"):isTouchDevice() then
            local ok, err = pcall(render, self)
            if ok then return end
            pcall(function() require("logger").warn("kogames komenu:", err) end)
        end
        return original(self, ...)
    end
end

--- 只 patch 类方法，并先调 original：后来的插件还能继续链式挂上。
local function patchMenu(path)
    local ok, Menu = pcall(require, path)
    if not ok or type(Menu) ~= "table" or Menu._kogames_patched then return end
    Menu._kogames_patched = true
    if type(Menu.setUpdateItemTable) == "function" then
        local o = Menu.setUpdateItemTable
        Menu.setUpdateItemTable = function(self, ...)
            local r = o(self, ...)
            pcall(M.inject, self)
            return r
        end
    end
    if type(Menu.onShowMenu) == "function" then
        local o = Menu.onShowMenu
        Menu.onShowMenu = function(self, ...)
            pcall(M.inject, self)
            return o(self, ...)
        end
    end
end

function M.install()
    pcall(patchTouchMenu)
    pcall(patchMenu, "apps/filemanager/filemanagermenu")
    pcall(patchMenu, "apps/reader/modules/readermenu")
end

M.MARKER = MARKER
M.TAB_ICON = TAB_ICON
return M
