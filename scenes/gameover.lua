-- scenes/gameover.lua
-- Level result screen — handles both "level complete" (with 1-3 stars) and
-- "level failed", driven by event.params.
--
-- params = { won, level, score, target, stars }

local composer = require("composer")
local save = require("lib.save")
local UI = require("lib.ui")

local scene = composer.newScene()

local CX = display.contentCenterX
local CY = display.contentCenterY

-- Vertices for a 5-point star centred on (0,0).
local function starVerts(outer, inner)
    local v = {}
    for i = 0, 9 do
        local rad = (i % 2 == 0) and outer or inner
        local a = (i / 10) * (2 * math.pi) - math.pi / 2
        v[#v + 1] = math.cos(a) * rad
        v[#v + 1] = math.sin(a) * rad
    end
    return v
end

local function drawStar(group, x, y, size, filled)
    local s = display.newPolygon(group, x, y, starVerts(size, size * 0.45))
    if filled then
        s:setFillColor(UI.theme.gold[1], UI.theme.gold[2], UI.theme.gold[3])
        s.strokeWidth = 2
        s:setStrokeColor(1, 1, 0.8)
    else
        s:setFillColor(0.22, 0.24, 0.34)
        s.strokeWidth = 2
        s:setStrokeColor(1, 1, 1, 0.12)
    end
    return s
end

function scene:create(event)
    UI.background(self.view)
end

function scene:show(event)
    if event.phase ~= "did" then return end

    local p = event.params or {}
    self.ui = display.newGroup()
    self.view:insert(self.ui)

    local won = p.won
    local level = p.level or 1

    -- Headline.
    local title = display.newText({
        parent = self.ui, text = won and ("LEVEL " .. level .. " CLEAR!") or "LEVEL FAILED",
        x = CX, y = CY - 300, font = native.systemFontBold, fontSize = 58,
    })
    if won then
        title:setFillColor(UI.theme.good[1], UI.theme.good[2], UI.theme.good[3])
    else
        title:setFillColor(UI.theme.bad[1], UI.theme.bad[2], UI.theme.bad[3])
    end

    -- Stars.
    local stars = p.stars or 0
    local positions = { CX - 130, CX, CX + 130 }
    for i = 1, 3 do
        local filled = i <= stars
        local yOff = (i == 2) and -30 or 0 -- lift the middle star
        local s = drawStar(self.ui, positions[i], CY - 180 + yOff, i == 2 and 64 or 54, filled)
        if filled then
            s.xScale, s.yScale = 0.1, 0.1
            transition.to(s, { time = 300, delay = i * 120, xScale = 1, yScale = 1,
                transition = easing.outBack })
        end
    end

    -- Score / target cards.
    UI.statCard(self.ui, {
        x = CX - 150, y = CY - 20, w = 280, h = 120,
        label = "SCORE", value = tostring(p.score or 0), valueSize = 52,
    })
    UI.statCard(self.ui, {
        x = CX + 150, y = CY - 20, w = 280, h = 120,
        label = "TARGET", value = tostring(p.target or 0), valueSize = 52,
        valueColor = UI.theme.textDim,
    })

    -- Buttons.
    if won then
        UI.button(self.ui, {
            x = CX, y = CY + 130, w = 380, h = 92, label = "NEXT LEVEL", fontSize = 40,
            color = UI.theme.good,
            onTap = function()
                composer.gotoScene("scenes.game", { effect = "fade", time = 300,
                    params = { level = level + 1 } })
            end,
        })
    else
        UI.button(self.ui, {
            x = CX, y = CY + 130, w = 380, h = 92, label = "RETRY", fontSize = 40,
            color = UI.theme.accent,
            onTap = function()
                composer.gotoScene("scenes.game", { effect = "fade", time = 300,
                    params = { level = level } })
            end,
        })
    end

    UI.button(self.ui, {
        x = CX, y = CY + 240, w = 380, h = 84, label = "MENU", fontSize = 36,
        color = UI.theme.panelSoft,
        onTap = function()
            composer.gotoScene("scenes.menu", { effect = "fade", time = 300 })
        end,
    })
end

function scene:hide(event)
    if event.phase == "will" then
        display.remove(self.ui)
        self.ui = nil
    end
end

function scene:destroy(event) end

scene:addEventListener("create", scene)
scene:addEventListener("show", scene)
scene:addEventListener("hide", scene)
scene:addEventListener("destroy", scene)

return scene
