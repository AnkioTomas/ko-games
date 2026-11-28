--[[--
KOReader 插件入口：顶部菜单的游戏标签页打开大厅。游戏逻辑在 kogames/ 下，宿主差异由 kogames.host.* 适配。
--]]
local WidgetContainer = require("ui/widget/container/widgetcontainer")

-- KOReader 只在加载插件那一刻把插件目录放进 package.path；之后（菜单回调、月读首页点按）要自己补上。
local PLUGIN_DIR = debug.getinfo(1, "S").source:match("^@(.*)/[^/]*$") or "."
if not package.path:find(PLUGIN_DIR .. "/?.lua", 1, true) then
    package.path = PLUGIN_DIR .. "/?.lua;" .. package.path
end

local Games = WidgetContainer:extend{
    name = "kogames",
    is_doc_only = false,
}

-- IconWidget 只在固定目录找图标；把插件自带的 SVG 直接登记进它的路径缓存。
local function registerIcon()
    local ok, IconWidget = pcall(require, "ui/widget/iconwidget")
    if not ok then return end
    local K = require("kogames.komenu")
    local i = 1
    while true do
        local name, value = debug.getupvalue(IconWidget.init, i)
        if not name then return end
        if name == "ICONS_PATH" then
            value[K.TAB_ICON] = PLUGIN_DIR .. "/assets/tab.svg"
            return
        end
        i = i + 1
    end
end

function Games:init()
    registerIcon()
    local K = require("kogames.komenu")
    K.install()
    -- 当前菜单若已建好 tab 表，立刻补一次（和阿页一样）
    pcall(K.inject, self.ui.menu)
end

return Games
