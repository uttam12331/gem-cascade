-- scenes/game.lua
--
-- Rendering, input, and the animation state machine for Gem Cascade.
--
-- This scene is the "view + controller": it owns the on-screen gem objects and
-- plays animations, but it delegates every GAME RULE to lib/board.lua (match
-- detection, dead-board detection, board generation). The scene never decides
-- "is this a match?" itself — it asks the pure logic module.
--
-- The hard part of a match-3 is not the rules, it's SEQUENCING the animations
-- (swap -> clear -> fall -> refill -> check again for cascades) while blocking
-- player input until the board is settled. That is handled here by a single
-- `self.busy` lock plus timed continuations (`self:after`).

local composer = require("composer")
local board = require("lib.board")
local save = require("lib.save")

local scene = composer.newScene()

-- --------------------------------------------------------------------------
-- Configuration
-- --------------------------------------------------------------------------
local ROWS, COLS = 8, 8
local NUM_COLORS = 6
local MOVES_START = 20

local CELL = 80
local BOARD_LEFT = (display.contentWidth - COLS * CELL) / 2 -- centred: 40
local BOARD_TOP = 300
local BOARD_CX = BOARD_LEFT + COLS * CELL / 2

-- Animation durations (ms).
local SWAP = 140
local POP = 170
local FALL = 200

-- Each colour is a distinct SHAPE as well as a distinct hue, so the board is
-- readable for colour-blind players (a core accessibility principle, not an
-- afterthought). sides = 0 means "circle".
local GEMS = {
    { color = { 0.93, 0.30, 0.34 }, sides = 0 },            -- circle
    { color = { 0.28, 0.56, 0.95 }, sides = 4, rot = 45 },  -- square
    { color = { 0.35, 0.80, 0.45 }, sides = 4, rot = 0 },   -- diamond
    { color = { 0.98, 0.80, 0.28 }, sides = 3, rot = 0 },   -- triangle
    { color = { 0.72, 0.45, 0.95 }, sides = 6, rot = 0 },   -- hexagon
    { color = { 0.97, 0.55, 0.30 }, sides = 5, rot = 0 },   -- pentagon
}

-- --------------------------------------------------------------------------
-- Geometry helpers
-- --------------------------------------------------------------------------
local function xFor(col) return BOARD_LEFT + (col - 0.5) * CELL end
local function yFor(row) return BOARD_TOP + (row - 0.5) * CELL end

-- Vertices of a regular polygon centred on (0,0).
local function polygonVerts(sides, radius, rotationDeg)
    local verts = {}
    local start = math.rad(rotationDeg or 0) - math.pi / 2
    for i = 0, sides - 1 do
        local a = start + i * (2 * math.pi / sides)
        verts[#verts + 1] = math.cos(a) * radius
        verts[#verts + 1] = math.sin(a) * radius
    end
    return verts
end

-- Build a single gem display object for the given colour id.
local function makeGem(colorId)
    local g = GEMS[colorId]
    local shape
    if g.sides == 0 then
        shape = display.newCircle(0, 0, CELL * 0.38)
    else
        shape = display.newPolygon(0, 0, polygonVerts(g.sides, CELL * 0.42, g.rot))
    end
    shape:setFillColor(g.color[1], g.color[2], g.color[3])
    shape.strokeWidth = 2
    shape:setStrokeColor(1, 1, 1, 0.35)
    return shape
end

-- --------------------------------------------------------------------------
-- Scene lifecycle
-- --------------------------------------------------------------------------
function scene:create(event)
    local bg = display.newRect(self.view, display.contentCenterX, display.contentCenterY,
        display.actualContentWidth, display.actualContentHeight)
    bg:setFillColor(0.07, 0.08, 0.14)
end

function scene:show(event)
    if event.phase == "did" then self:startGame() end
end

function scene:hide(event)
    if event.phase == "will" then self:stopGame() end
end

function scene:destroy(event) end

-- --------------------------------------------------------------------------
-- Setup / teardown
-- --------------------------------------------------------------------------
function scene:startGame()
    self.active = true
    self.busy = false
    self.timers = {}
    self.selected = nil
    self.score = 0
    self.combo = 0
    self.moves = MOVES_START

    -- Board backing panel.
    self.panel = display.newRoundedRect(self.view, BOARD_CX, BOARD_TOP + ROWS * CELL / 2,
        COLS * CELL + 16, ROWS * CELL + 16, 18)
    self.panel:setFillColor(0.11, 0.13, 0.22)

    -- Layers.
    self.boardGroup = display.newGroup()
    self.view:insert(self.boardGroup)

    -- Selection outline (created once, moved around).
    self.selector = display.newRoundedRect(self.view, -100, -100, CELL - 6, CELL - 6, 12)
    self.selector:setFillColor(0, 0, 0, 0)
    self.selector.strokeWidth = 5
    self.selector:setStrokeColor(1, 1, 1, 0.95)
    self.selector.isVisible = false

    -- HUD.
    self.hud = display.newGroup()
    self.view:insert(self.hud)

    self.scoreText = display.newText({
        parent = self.hud, text = "0",
        x = display.contentCenterX, y = 150,
        font = native.systemFontBold, fontSize = 72,
    })
    self.scoreText:setFillColor(1, 1, 1)

    self.movesText = display.newText({
        parent = self.hud, text = "Moves: " .. self.moves,
        x = display.contentCenterX, y = 225,
        font = native.systemFont, fontSize = 34,
    })
    self.movesText:setFillColor(0.7, 0.75, 0.9)

    -- Fill the board from a freshly generated, match-free, solvable layout.
    self.grid = {}
    for r = 1, ROWS do self.grid[r] = {} end
    local colours = board.generate(ROWS, COLS, NUM_COLORS)
    for r = 1, ROWS do
        for c = 1, COLS do
            self:createTile(r, c, colours[r][c])
        end
    end
end

function scene:stopGame()
    self.active = false

    if self.timers then
        for _, t in ipairs(self.timers) do
            if t then timer.cancel(t) end
        end
        self.timers = nil
    end

    -- Cancel any in-flight tweens on live gems before removing them.
    if self.grid then
        for r = 1, ROWS do
            for c = 1, COLS do
                local t = self.grid[r] and self.grid[r][c]
                if t then transition.cancel(t) end
            end
        end
    end

    if self.selector then transition.cancel(self.selector) end

    display.remove(self.boardGroup)
    display.remove(self.selector)
    display.remove(self.hud)
    display.remove(self.panel)
    self.boardGroup, self.selector, self.hud, self.panel, self.grid = nil, nil, nil, nil, nil
end

-- A guarded timed continuation: never runs after the scene has been torn down.
function scene:after(ms, fn)
    local handle = timer.performWithDelay(ms, function()
        if self.active then fn() end
    end)
    self.timers[#self.timers + 1] = handle
    return handle
end

-- --------------------------------------------------------------------------
-- Tiles
-- --------------------------------------------------------------------------
function scene:createTile(r, c, colorId, startY)
    local tile = makeGem(colorId)
    tile.x = xFor(c)
    tile.y = startY or yFor(r)
    tile.color = colorId
    tile.row = r
    tile.col = c
    tile:addEventListener("tap", function()
        self:onTileTap(tile)
        return true
    end)
    self.boardGroup:insert(tile)
    self.grid[r][c] = tile
    return tile
end

-- Snapshot the board as a plain colour grid for the pure logic module.
function scene:colours()
    local cg = {}
    for r = 1, ROWS do
        cg[r] = {}
        for c = 1, COLS do
            local t = self.grid[r][c]
            cg[r][c] = t and t.color or 0
        end
    end
    return cg
end

-- --------------------------------------------------------------------------
-- Input
-- --------------------------------------------------------------------------
function scene:onTileTap(tile)
    if self.busy or not self.active then return end

    local sel = self.selected
    if not sel then
        self:select(tile)
    elseif sel == tile then
        self:deselect()
    elseif (math.abs(sel.row - tile.row) + math.abs(sel.col - tile.col)) == 1 then
        self:trySwap(sel, tile)
    else
        self:select(tile) -- move selection to the new gem
    end
end

function scene:select(tile)
    self.selected = tile
    local s = self.selector
    s.x, s.y = tile.x, tile.y
    s.isVisible = true
    s.xScale, s.yScale = 1, 1
    transition.cancel(s)
    local function pulse()
        transition.to(s, { time = 450, xScale = 1.08, yScale = 1.08, onComplete = function()
            transition.to(s, { time = 450, xScale = 1, yScale = 1, onComplete = pulse })
        end })
    end
    pulse()
end

function scene:deselect()
    self.selected = nil
    if self.selector then
        transition.cancel(self.selector)
        self.selector.isVisible = false
    end
end

-- --------------------------------------------------------------------------
-- Swapping (with the classic "illegal swaps bounce back" rule)
-- --------------------------------------------------------------------------
function scene:swapTiles(a, b, animate)
    local ar, ac, br, bc = a.row, a.col, b.row, b.col
    self.grid[ar][ac], self.grid[br][bc] = b, a
    a.row, a.col, b.row, b.col = br, bc, ar, ac
    if animate then
        transition.to(a, { x = xFor(a.col), y = yFor(a.row), time = SWAP })
        transition.to(b, { x = xFor(b.col), y = yFor(b.row), time = SWAP })
    else
        a.x, a.y = xFor(a.col), yFor(a.row)
        b.x, b.y = xFor(b.col), yFor(b.row)
    end
end

function scene:trySwap(a, b)
    self:deselect()
    self.busy = true
    self:swapTiles(a, b, true)

    self:after(SWAP, function()
        if #board.findMatches(self:colours(), ROWS, COLS) > 0 then
            -- Legal move: spend a move and resolve any cascades.
            self.moves = self.moves - 1
            self.combo = 0
            self:updateHUD()
            self:resolve()
        else
            -- Illegal move: bounce back, no move spent.
            self:swapTiles(a, b, true)
            self:after(SWAP, function() self.busy = false end)
        end
    end)
end

-- --------------------------------------------------------------------------
-- Cascade resolution (the core loop)
-- --------------------------------------------------------------------------
function scene:resolve()
    if not self.active then return end

    local matches = board.findMatches(self:colours(), ROWS, COLS)
    if #matches == 0 then
        self:onSettled()
        return
    end

    -- Score scales with cascade depth: deeper chains are worth more.
    self.combo = self.combo + 1
    self.score = self.score + #matches * 10 * self.combo
    self:updateHUD()
    if self.combo >= 2 then self:showCombo(self.combo) end

    -- Pop every matched gem.
    for _, m in ipairs(matches) do
        local t = self.grid[m.r][m.c]
        if t then
            self.grid[m.r][m.c] = nil
            transition.to(t, {
                time = POP, xScale = 0.1, yScale = 0.1, alpha = 0,
                onComplete = function() display.remove(t) end,
            })
        end
    end

    -- Then collapse + refill, then check again for chain reactions.
    self:after(POP, function()
        self:collapseAndRefill()
        self:after(FALL + 30, function() self:resolve() end)
    end)
end

-- Gravity for existing gems + spawning new gems from the top, per column.
function scene:collapseAndRefill()
    for c = 1, COLS do
        local writePtr = ROWS

        -- Pull surviving gems downward.
        for r = ROWS, 1, -1 do
            local t = self.grid[r][c]
            if t then
                if r ~= writePtr then
                    self.grid[writePtr][c] = t
                    self.grid[r][c] = nil
                    t.row = writePtr
                    transition.to(t, { y = yFor(writePtr), time = FALL })
                end
                writePtr = writePtr - 1
            end
        end

        -- Fill the remaining top cells (rows 1..writePtr) with new gems that
        -- drop in from above the board.
        local empties = writePtr
        for r = writePtr, 1, -1 do
            local t = self:createTile(r, c, math.random(NUM_COLORS), yFor(r) - empties * CELL)
            transition.to(t, { y = yFor(r), time = FALL })
        end
    end
end

-- --------------------------------------------------------------------------
-- Settle / dead-board handling
-- --------------------------------------------------------------------------
function scene:onSettled()
    if self.moves <= 0 then
        self:gameOver()
        return
    end

    -- If the settled board has no legal move, reshuffle instead of soft-locking.
    -- Otherwise the board is stable and safe — hand control back to the player.
    if not board.hasValidMove(self:colours(), ROWS, COLS) then
        self:reshuffle()
    else
        self.busy = false
    end
end

function scene:reshuffle()
    self.busy = true

    local banner = display.newText({
        parent = self.hud, text = "No moves — shuffling!",
        x = display.contentCenterX, y = BOARD_TOP - 24,
        font = native.systemFontBold, fontSize = 34,
    })
    banner:setFillColor(1, 0.8, 0.4)

    -- Fade out the old gems.
    for r = 1, ROWS do
        for c = 1, COLS do
            local t = self.grid[r][c]
            if t then
                self.grid[r][c] = nil
                transition.to(t, { time = 160, alpha = 0,
                    onComplete = function() display.remove(t) end })
            end
        end
    end

    local colours = board.generate(ROWS, COLS, NUM_COLORS)
    self:after(180, function()
        for r = 1, ROWS do
            for c = 1, COLS do
                local t = self:createTile(r, c, colours[r][c])
                t.alpha = 0
                transition.to(t, { time = 220, alpha = 1 })
            end
        end
        self:after(240, function()
            display.remove(banner)
            self.busy = false
        end)
    end)
end

-- --------------------------------------------------------------------------
-- HUD / juice / game over
-- --------------------------------------------------------------------------
function scene:updateHUD()
    self.scoreText.text = tostring(self.score)
    self.movesText.text = "Moves: " .. math.max(0, self.moves)
end

function scene:showCombo(n)
    local t = display.newText({
        parent = self.hud, text = "COMBO x" .. n .. "!",
        x = BOARD_CX, y = BOARD_TOP + ROWS * CELL / 2,
        font = native.systemFontBold, fontSize = 60,
    })
    t:setFillColor(0.98, 0.85, 0.35)
    transition.to(t, { time = 650, y = t.y - 90, alpha = 0, xScale = 1.4, yScale = 1.4,
        onComplete = function() display.remove(t) end })
end

function scene:gameOver()
    local finalScore = self.score
    local data = save.load()
    local isBest = false
    if finalScore > (data.highScore or 0) then
        data.highScore = finalScore
        save.save(data)
        isBest = true
    end

    self:after(400, function()
        composer.gotoScene("scenes.gameover", {
            effect = "fade", time = 300,
            params = { score = finalScore, isBest = isBest },
        })
    end)
end

scene:addEventListener("create", scene)
scene:addEventListener("show", scene)
scene:addEventListener("hide", scene)
scene:addEventListener("destroy", scene)

return scene
