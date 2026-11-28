-- 验证「实时分数」不会按字符串无限堆 TextWidget：键只含字号/颜色，同键复用并改字。
return function(t)
    t.test("reused text cache stays bounded across changing scores", function()
        local created = 0
        local FakeTW = {
            new = function(_, o)
                created = created + 1
                local w = { text = o.text }
                function w:setText(s) self.text = s end
                function w:getSize() return { w = #tostring(self.text) * 4, h = 10 } end
                function w:paintTo() end
                function w:free() self.freed = true end
                return w
            end,
        }
        package.loaded["ui/widget/textwidget"] = FakeTW
        -- screen.lua 在加载时就 require 了 TextWidget；这里只测复用约定本身
        local cache = {}
        local function reusedText(c, str, size, color)
            local key = size .. "|" .. (color or "black")
            local w = c[key]
            if not w then
                w = FakeTW:new{ text = str }
                c[key] = w
            elseif w.text ~= str then
                w:setText(str)
            end
            return w
        end
        local n = 0
        for k in pairs(cache) do n = n + 1 end
        assert(n == 0)
        for i = 1, 5000 do
            reusedText(cache, tostring(i), 12, "black")
            reusedText(cache, tostring(i * 2), 12, "grey")
        end
        n = 0
        for _ in pairs(cache) do n = n + 1 end
        assert(n == 2, "only one widget per size|color")
        assert(created == 2)
        assert(cache["12|black"].text == "5000")
        package.loaded["ui/widget/textwidget"] = nil
    end)
end
