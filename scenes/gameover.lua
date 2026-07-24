-- scenes/gameover.lua
-- Results screen: final score, best, new-best celebration, retry / menu.

local composer = require("composer")
local save = require("lib.save")

local scene = composer.newScene()

local centerX = display.contentCenterX
local centerY = display.contentCenterY

local function makeButton(group, label, y, onTap)
    local btn = display.newText({
        parent = group, text = label,
        x = centerX, y = y,
        font = native.systemFontBold, fontSize = 46,
    })
    btn:setFillColor(0.85, 0.9, 1)
    btn:addEventListener("tap", function()
        onTap()
        return true
    end)
    return btn
end

function scene:create(event)
    local bg = display.newRect(self.view, centerX, centerY,
        display.actualContentWidth, display.actualContentHeight)
    bg:setFillColor(0.07, 0.08, 0.14)
end

function scene:show(event)
    if event.phase ~= "did" then return end

    local params = event.params or {}
    self.ui = display.newGroup()
    self.view:insert(self.ui)

    local title = display.newText({
        parent = self.ui, text = "OUT OF MOVES",
        x = centerX, y = centerY - 240,
        font = native.systemFontBold, fontSize = 62,
    })
    title:setFillColor(1, 0.5, 0.5)

    local scoreText = display.newText({
        parent = self.ui, text = "Score   " .. (params.score or 0),
        x = centerX, y = centerY - 110,
        font = native.systemFont, fontSize = 52,
    })
    scoreText:setFillColor(1, 1, 1)

    local bestText = display.newText({
        parent = self.ui, text = "Best    " .. save.load().highScore,
        x = centerX, y = centerY - 45,
        font = native.systemFont, fontSize = 38,
    })
    bestText:setFillColor(0.7, 0.75, 0.9)

    if params.isBest then
        local nb = display.newText({
            parent = self.ui, text = "NEW BEST!",
            x = centerX, y = centerY + 30,
            font = native.systemFontBold, fontSize = 44,
        })
        nb:setFillColor(0.95, 0.85, 0.35)
        local function pulse()
            transition.to(nb, { time = 500, alpha = 0.3, onComplete = function()
                transition.to(nb, { time = 500, alpha = 1, onComplete = pulse })
            end })
        end
        pulse()
        self.pulseTarget = nb
    end

    makeButton(self.ui, "RETRY", centerY + 170, function()
        composer.gotoScene("scenes.game", { effect = "fade", time = 300 })
    end)
    makeButton(self.ui, "MENU", centerY + 250, function()
        composer.gotoScene("scenes.menu", { effect = "fade", time = 300 })
    end)
end

function scene:hide(event)
    if event.phase == "will" then
        if self.pulseTarget then
            transition.cancel(self.pulseTarget)
            self.pulseTarget = nil
        end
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
