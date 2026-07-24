-- main.lua
-- Entry point. Boots the menu scene; all logic lives in the modules below.

local composer = require("composer")

display.setStatusBar(display.HiddenStatusBar)
math.randomseed(os.time())

composer.gotoScene("scenes.menu")
