--[[--
月读宿主：存档与 KOReader 宿主共用；提示用月读 Toast，缺失时回落到 InfoMessage。
--]]
local KO = require("kogames.host.koreader")

local Host = setmetatable({}, { __index = KO })
Host.__index = Host

function Host.new()
    return setmetatable({}, Host)
end

function Host:notify(text)
    local ok, Toast = pcall(require, "ui.themes.widgets.toast")
    if ok and type(Toast) == "table" and Toast.new then
        if pcall(function() Toast:new{ text = text, timeout = 2 }:show() end) then return end
    end
    KO.notify(self, text)
end

--- 可选 AI：月读已配置端点/密钥/模型时返回适配器，否则 nil。不引入新密钥。
function Host:ai()
    local ok, AI = pcall(require, "ai")
    if not ok or type(AI) ~= "table" or not AI.jsonExtract or not AI.isConfigured then return nil end
    local ok2, configured = pcall(AI.isConfigured)
    if not ok2 or not configured then return nil end
    return {
        json = function(messages, cb)
            return AI.jsonExtract(messages, { temperature = 0.2, localize = true }, cb)
        end,
    }
end

return Host
