-- scenes/menu.lua
-- Title screen with best score and a tap-to-play prompt.

local composer = require("composer")
local save = require("lib.save")

local scene = composer.newScene()

local centerX = display.contentCenterX
local centerY = display.contentCenterY

local function onTapStart()
    composer.gotoScene("scenes.game", { effect = "fade", time = 300 })
    return true
end

function scene:create(event)
    local group = self.view

    local bg = display.newRect(group, centerX, centerY,
        display.actualContentWidth, display.actualContentHeight)
    bg:setFillColor(0.07, 0.08, 0.14)

    local title = display.newText({
        parent = group, text = "GEM",
        x = centerX, y = centerY - 240,
        font = native.systemFontBold, fontSize = 100,
    })
    title:setFillColor(0.55, 0.85, 1)

    local title2 = display.newText({
        parent = group, text = "CASCADE",
        x = centerX, y = centerY - 150,
        font = native.systemFontBold, fontSize = 76,
    })
    title2:setFillColor(0.95, 0.85, 0.35)

    self.bestText = display.newText({
        parent = group, text = "Best: 0",
        x = centerX, y = centerY + 10,
        font = native.systemFont, fontSize = 40,
    })
    self.bestText:setFillColor(0.7, 0.75, 0.9)

    local how = display.newText({
        parent = group,
        text = "Swap adjacent gems to line up 3 or more.\nChain cascades for combo multipliers.\nYou have 20 moves.",
        x = centerX, y = centerY + 120, width = 620, align = "center",
        font = native.systemFont, fontSize = 28,
    })
    how:setFillColor(0.6, 0.65, 0.8)

    self.prompt = display.newText({
        parent = group, text = "TAP TO PLAY",
        x = centerX, y = centerY + 280,
        font = native.systemFontBold, fontSize = 46,
    })
    self.prompt:setFillColor(1, 1, 1)
end

function scene:startPulse()
    local prompt = self.prompt
    local function down()
        transition.to(prompt, { alpha = 0.3, time = 700, onComplete = function()
            transition.to(prompt, { alpha = 1, time = 700, onComplete = down })
        end })
    end
    down()
end

function scene:show(event)
    if event.phase == "did" then
        self.bestText.text = "Best: " .. save.load().highScore
        self:startPulse()
        Runtime:addEventListener("tap", onTapStart)
    end
end

function scene:hide(event)
    if event.phase == "will" then
        transition.cancel(self.prompt)
        Runtime:removeEventListener("tap", onTapStart)
    end
end

function scene:destroy(event) end

scene:addEventListener("create", scene)
scene:addEventListener("show", scene)
scene:addEventListener("hide", scene)
scene:addEventListener("destroy", scene)

return scene
