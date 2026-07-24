-- scenes/menu.lua
-- Title screen with level/stars progress and a Play button.

local composer = require("composer")
local save = require("lib.save")
local UI = require("lib.ui")

local scene = composer.newScene()

local CX = display.contentCenterX
local CY = display.contentCenterY

function scene:create(event)
    local group = self.view
    UI.background(group)

    -- Title.
    local t1 = display.newText({
        parent = group, text = "GEM", x = CX, y = CY - 300,
        font = native.systemFontBold, fontSize = 104,
    })
    t1:setFillColor(UI.theme.accent[1], UI.theme.accent[2], UI.theme.accent[3])

    local t2 = display.newText({
        parent = group, text = "CASCADE", x = CX, y = CY - 205,
        font = native.systemFontBold, fontSize = 78,
    })
    t2:setFillColor(UI.theme.gold[1], UI.theme.gold[2], UI.theme.gold[3])

    -- Progress cards (values filled in on show).
    self.levelCard = UI.statCard(group, {
        x = CX - 155, y = CY - 60, w = 270, h = 120,
        label = "LEVEL", value = "1", valueSize = 56,
        valueColor = UI.theme.accent,
    })
    self.starCard = UI.statCard(group, {
        x = CX + 155, y = CY - 60, w = 270, h = 120,
        label = "STARS", value = "0", valueSize = 56,
        valueColor = UI.theme.gold,
    })

    -- How to play.
    local how = display.newText({
        parent = group, width = 620, align = "center",
        text = "Swipe a gem into a neighbour to match 3+.\n"
            .. "Match 4 for a Line Blast, 5 for a Color Bomb.\n"
            .. "Hit the target score before you run out of moves.",
        x = CX, y = CY + 110,
        font = native.systemFont, fontSize = 28,
    })
    how:setFillColor(UI.theme.textDim[1], UI.theme.textDim[2], UI.theme.textDim[3])

    -- Play button.
    UI.button(group, {
        x = CX, y = CY + 260, w = 380, h = 96, label = "PLAY", fontSize = 46,
        color = UI.theme.accent,
        onTap = function()
            composer.gotoScene("scenes.game", {
                effect = "fade", time = 300,
                params = { level = save.load().level },
            })
        end,
    })
end

function scene:show(event)
    if event.phase == "did" then
        local data = save.load()
        self.levelCard.value.text = tostring(data.level)
        self.starCard.value.text = tostring(save.totalStars(data))
    end
end

function scene:hide(event) end
function scene:destroy(event) end

scene:addEventListener("create", scene)
scene:addEventListener("show", scene)
scene:addEventListener("hide", scene)
scene:addEventListener("destroy", scene)

return scene
