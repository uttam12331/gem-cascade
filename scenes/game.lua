-- scenes/game.lua
--
-- Rendering, swipe input, level flow, and the animation state machine.
--
-- The scene owns the on-screen gems and the animations; every RULE decision
-- (matches, runs, dead-board, generation) is delegated to lib/board.lua.
--
-- Feature set:
--   * Swipe controls — drag a gem into a neighbour to swap.
--   * Level progression — target score, move limit, and gem-colour count all
--     scale with the level number (see levelConfig).
--   * Special gems — a match of 4 leaves a Line Blast, a match of 5+ leaves a
--     Color Bomb; both trigger chain reactions when cleared.
--   * A busy-lock so input can't create impossible mid-animation states.

local composer = require("composer")
local board = require("lib.board")
local save = require("lib.save")
local UI = require("lib.ui")

local scene = composer.newScene()

-- --------------------------------------------------------------------------
-- Board geometry
-- --------------------------------------------------------------------------
local ROWS, COLS = 8, 8
local CELL = 76
local BOARD_LEFT = (display.contentWidth - COLS * CELL) / 2
local BOARD_TOP = 340
local BOARD_CX = BOARD_LEFT + COLS * CELL / 2
local BOARD_CY = BOARD_TOP + ROWS * CELL / 2

-- Animation durations (ms).
local SWAP, POP, FALL = 140, 170, 200

-- Each colour is a distinct SHAPE too, for colour-blind readability.
local GEMS = {
    { color = { 0.93, 0.30, 0.34 }, sides = 0 },            -- circle
    { color = { 0.28, 0.56, 0.95 }, sides = 4, rot = 45 },  -- square
    { color = { 0.35, 0.80, 0.45 }, sides = 4, rot = 0 },   -- diamond
    { color = { 0.98, 0.80, 0.28 }, sides = 3, rot = 0 },   -- triangle
    { color = { 0.72, 0.45, 0.95 }, sides = 6, rot = 0 },   -- hexagon
    { color = { 0.97, 0.55, 0.30 }, sides = 5, rot = 0 },   -- pentagon
}

-- --------------------------------------------------------------------------
-- Level design: difficulty scales with the level number.
-- --------------------------------------------------------------------------
local function levelConfig(L)
    local cfg = {
        level = L,
        numColors = math.min(6, 4 + math.floor((L - 1) / 3)), -- 4 -> 5 -> 6
        moves = math.max(14, 24 - math.floor((L - 1) / 2)),   -- 24 down to 14
        target = 900 + (L - 1) * 650,
    }
    return cfg
end

-- --------------------------------------------------------------------------
-- Small helpers
-- --------------------------------------------------------------------------
local function xFor(col) return BOARD_LEFT + (col - 0.5) * CELL end
local function yFor(row) return BOARD_TOP + (row - 0.5) * CELL end
local function key(r, c) return r * 100 + c end

local function addCell(clear, r, c)
    if r >= 1 and r <= ROWS and c >= 1 and c <= COLS then
        clear[key(r, c)] = { r = r, c = c }
    end
end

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

-- Vertices for a small 5-point star (used as the Color Bomb icon).
local function smallStarVerts(radius)
    local v = {}
    for i = 0, 9 do
        local rad = (i % 2 == 0) and radius or radius * 0.45
        local a = (i / 10) * (2 * math.pi) - math.pi / 2
        v[#v + 1] = math.cos(a) * rad
        v[#v + 1] = math.sin(a) * rad
    end
    return v
end

-- A gem is a GROUP (shape + optional special icon) so a special can carry an
-- icon that travels with it as it falls. group.shape is the coloured shape.
local function makeGem(colorId)
    local def = GEMS[colorId]
    local group = display.newGroup()
    local shape
    if def.sides == 0 then
        shape = display.newCircle(0, 0, CELL * 0.36)
    else
        shape = display.newPolygon(0, 0, polygonVerts(def.sides, CELL * 0.40, def.rot))
    end
    shape:setFillColor(def.color[1], def.color[2], def.color[3])
    shape.strokeWidth = 2
    shape:setStrokeColor(1, 1, 1, 0.30)
    group:insert(shape)
    group.shape = shape
    return group
end

-- --------------------------------------------------------------------------
-- Scene lifecycle
-- --------------------------------------------------------------------------
function scene:create(event)
    UI.background(self.view)
end

function scene:show(event)
    if event.phase == "did" then
        local p = event.params or {}
        self.level = p.level or save.load().level or 1
        self:startGame()
    end
end

function scene:hide(event)
    if event.phase == "will" then self:stopGame() end
end

function scene:destroy(event) end

-- --------------------------------------------------------------------------
-- Setup / teardown
-- --------------------------------------------------------------------------
function scene:startGame()
    self.cfg = levelConfig(self.level)
    self.active = true
    self.busy = false
    self.timers = {}
    self.selected = nil
    self.score = 0
    self.combo = 0
    self.moves = self.cfg.moves
    self.target = self.cfg.target
    self.numColors = self.cfg.numColors
    self.finished = false

    -- ---- HUD ----
    self.hud = display.newGroup()
    self.view:insert(self.hud)

    self.levelPill = UI.pill(self.hud, {
        x = display.contentCenterX, y = 60, w = 210, h = 56,
        label = "LEVEL " .. self.level, color = UI.theme.accent,
    })

    self.scoreCard = UI.statCard(self.hud, {
        x = display.contentCenterX, y = 150, w = 600, h = 96,
        label = "SCORE", value = "0", valueSize = 56,
    })

    self.bar = UI.progressBar(self.hud, {
        x = display.contentCenterX, y = 222, w = 600, h = 18, progress = 0,
    })

    self.movesCard = UI.statCard(self.hud, {
        x = display.contentCenterX - 155, y = 288, w = 280, h = 76,
        label = "MOVES", value = tostring(self.moves), valueSize = 40,
    })
    self.targetCard = UI.statCard(self.hud, {
        x = display.contentCenterX + 155, y = 288, w = 280, h = 76,
        label = "TARGET", value = tostring(self.target), valueSize = 40,
        valueColor = UI.theme.textDim,
    })

    -- ---- Board ----
    self.panel = UI.panel(self.view, BOARD_CX, BOARD_CY,
        COLS * CELL + 18, ROWS * CELL + 18, 20, UI.theme.panel)

    self.boardGroup = display.newGroup()
    self.view:insert(self.boardGroup)

    self.selector = display.newRoundedRect(self.view, -200, -200, CELL - 8, CELL - 8, 14)
    self.selector:setFillColor(0, 0, 0, 0)
    self.selector.strokeWidth = 5
    self.selector:setStrokeColor(1, 1, 1, 0.9)
    self.selector.isVisible = false

    -- Effects layer on top of everything (combo popups, banners).
    self.fxGroup = display.newGroup()
    self.view:insert(self.fxGroup)

    self.grid = {}
    for r = 1, ROWS do self.grid[r] = {} end
    local colours = board.generate(ROWS, COLS, self.numColors)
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

    -- Cancel every in-flight tween before removing objects, so no transition
    -- fires a callback on a freed display object. This must cover gems still
    -- popping/falling (which are boardGroup children even after leaving the
    -- grid) and every effect object (float labels, flashes, combo text).
    local function cancelChildren(group)
        if not group then return end
        for i = group.numChildren, 1, -1 do
            transition.cancel(group[i])
        end
    end
    cancelChildren(self.boardGroup)
    cancelChildren(self.fxGroup)
    if self.selector then transition.cancel(self.selector) end

    display.remove(self.fxGroup)
    display.remove(self.boardGroup)
    display.remove(self.selector)
    display.remove(self.panel)
    display.remove(self.hud)
    self.fxGroup, self.boardGroup, self.selector, self.panel, self.hud, self.grid =
        nil, nil, nil, nil, nil, nil
end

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
    tile.special = nil
    tile:addEventListener("touch", function(e) return self:onTileTouch(e, tile) end)
    self.boardGroup:insert(tile)
    self.grid[r][c] = tile
    return tile
end

-- Restyle a tile into a special gem (kept on the board where a big match was),
-- add an icon that shows what it does, and announce it.
function scene:makeSpecial(tile, stype)
    tile.special = stype
    if tile.icon then -- a re-specialised gem must not stack a second icon
        display.remove(tile.icon)
        tile.icon = nil
    end
    local shape = tile.shape
    shape.strokeWidth = 5
    if stype == "color" then
        shape:setStrokeColor(UI.theme.gold[1], UI.theme.gold[2], UI.theme.gold[3])
    else
        shape:setStrokeColor(1, 1, 1)
    end

    -- Icon: a bar along the clear direction for a Line Blast, a star for a Bomb.
    local icon
    if stype == "lineH" then
        icon = display.newRect(0, 0, CELL * 0.72, 8)
    elseif stype == "lineV" then
        icon = display.newRect(0, 0, 8, CELL * 0.72)
    else
        icon = display.newPolygon(0, 0, smallStarVerts(CELL * 0.22))
    end
    icon:setFillColor(1, 1, 1, 0.95)
    tile:insert(icon)
    tile.icon = icon

    self:floatLabel(stype == "color" and "COLOR BOMB!" or "LINE BLAST!",
        tile.x, tile.y, stype == "color" and UI.theme.gold or { 1, 1, 1 })

    tile.xScale, tile.yScale = 0.5, 0.5
    transition.to(tile, { time = 200, xScale = 1.08, yScale = 1.08, transition = easing.outBack })
end

-- A short text that floats up and fades (used to announce specials).
function scene:floatLabel(text, x, y, color)
    local t = display.newText({
        parent = self.fxGroup, text = text, x = x, y = y - 8,
        font = native.systemFontBold, fontSize = 32,
    })
    color = color or { 1, 1, 1 }
    t:setFillColor(color[1], color[2], color[3])
    transition.to(t, { time = 850, y = y - 80, alpha = 0,
        onComplete = function() display.remove(t) end })
end

-- Bright sweep when a Line Blast detonates (across its row or down its column).
function scene:lineEffect(orient, r, c)
    local fx
    if orient == "h" then
        fx = display.newRect(self.fxGroup, BOARD_CX, yFor(r), COLS * CELL, CELL * 0.6)
    else
        fx = display.newRect(self.fxGroup, xFor(c), BOARD_CY, CELL * 0.6, ROWS * CELL)
    end
    fx:setFillColor(1, 1, 1, 0.85)
    fx.blendMode = "add"
    transition.to(fx, { time = 320, alpha = 0, onComplete = function() display.remove(fx) end })
end

-- Full-board flash when a Color Bomb detonates.
function scene:colorFlash()
    local fx = display.newRect(self.fxGroup, BOARD_CX, BOARD_CY, COLS * CELL, ROWS * CELL)
    fx:setFillColor(UI.theme.gold[1], UI.theme.gold[2], UI.theme.gold[3])
    fx.alpha = 0.5
    fx.blendMode = "add"
    transition.to(fx, { time = 380, alpha = 0, onComplete = function() display.remove(fx) end })
end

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

function scene:mostCommonColor()
    local tally = {}
    for r = 1, ROWS do
        for c = 1, COLS do
            local t = self.grid[r][c]
            if t then tally[t.color] = (tally[t.color] or 0) + 1 end
        end
    end
    local best, bestN = 1, -1
    for colr, n in pairs(tally) do
        if n > bestN then best, bestN = colr, n end
    end
    return best
end

-- --------------------------------------------------------------------------
-- Swipe input
-- --------------------------------------------------------------------------
function scene:onTileTouch(event, tile)
    if not self.active or self.busy then return true end

    if event.phase == "began" then
        display.getCurrentStage():setFocus(tile, event.id)
        tile._sx, tile._sy, tile._swiping = event.x, event.y, true
        self:select(tile)
    elseif event.phase == "moved" and tile._swiping then
        local dx, dy = event.x - tile._sx, event.y - tile._sy
        if (dx * dx + dy * dy) >= (CELL * 0.33) ^ 2 then
            tile._swiping = false
            display.getCurrentStage():setFocus(tile, nil)
            self:deselect()

            local nr, nc = tile.row, tile.col
            if math.abs(dx) > math.abs(dy) then
                nc = nc + (dx > 0 and 1 or -1)
            else
                nr = nr + (dy > 0 and 1 or -1)
            end
            local other = (nr >= 1 and nr <= ROWS and nc >= 1 and nc <= COLS) and self.grid[nr][nc]
            if other then self:trySwap(tile, other) end
        end
    elseif event.phase == "ended" or event.phase == "cancelled" then
        tile._swiping = false
        display.getCurrentStage():setFocus(tile, nil)
        self:deselect()
    end
    return true
end

function scene:select(tile)
    self.selected = tile
    local s = self.selector
    s.x, s.y = tile.x, tile.y
    s.isVisible = true
    s.xScale, s.yScale = 1, 1
    transition.cancel(s)
    local function pulse()
        transition.to(s, { time = 420, xScale = 1.08, yScale = 1.08, onComplete = function()
            transition.to(s, { time = 420, xScale = 1, yScale = 1, onComplete = pulse })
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
-- Swapping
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
    self.busy = true
    self:swapTiles(a, b, true)
    self.lastSwap = { { r = a.row, c = a.col }, { r = b.row, c = b.col } }

    self:after(SWAP, function()
        local runs = board.findRuns(self:colours(), ROWS, COLS)
        if #runs > 0 then
            self.moves = self.moves - 1
            self.combo = 1
            self:updateHUD()
            self:resolveRuns(runs)
        elseif a.special or b.special then
            -- Swapping a special with no line-up still detonates it.
            self.moves = self.moves - 1
            self.combo = 1
            self:updateHUD()
            local clear = {}
            if a.special then addCell(clear, a.row, a.col) end
            if b.special then addCell(clear, b.row, b.col) end
            self:applyClear(clear, {})
        else
            self:swapTiles(a, b, true) -- illegal: bounce back
            self:after(SWAP, function() self.busy = false end)
        end
    end)
end

-- --------------------------------------------------------------------------
-- Cascade resolution
-- --------------------------------------------------------------------------
function scene:preferredCell(run)
    if self.lastSwap then
        for _, cell in ipairs(run.cells) do
            for _, sw in ipairs(self.lastSwap) do
                if cell.r == sw.r and cell.c == sw.c then return cell end
            end
        end
    end
    return run.cells[math.ceil(#run.cells / 2)]
end

function scene:resolve()
    if not self.active then return end
    local runs = board.findRuns(self:colours(), ROWS, COLS)
    if #runs == 0 then
        self:onSettled()
        return
    end
    self.combo = self.combo + 1
    self:resolveRuns(runs)
end

function scene:resolveRuns(runs)
    local clear, keep = {}, {}
    for _, run in ipairs(runs) do
        for _, cell in ipairs(run.cells) do addCell(clear, cell.r, cell.c) end
        if run.len >= 4 then
            local kc = self:preferredCell(run)
            local stype = (run.len >= 5) and "color" or (run.orient == "h" and "lineH" or "lineV")
            keep[key(kc.r, kc.c)] = { r = kc.r, c = kc.c, type = stype }
        end
    end
    if self.combo >= 2 then self:showCombo(self.combo) end
    self:applyClear(clear, keep)
end

-- Detonate any special gems caught in the clear set, chaining as we go.
function scene:expandSpecials(clear)
    local processed = {}
    local function nextSpecial()
        for k, cell in pairs(clear) do
            if not processed[k] then
                local t = self.grid[cell.r][cell.c]
                if t and t.special then return cell, k end
            end
        end
    end

    local cell, k = nextSpecial()
    while cell do
        processed[k] = true
        local t = self.grid[cell.r][cell.c]
        local sp = t and t.special
        if sp == "lineH" then
            self:lineEffect("h", cell.r, cell.c)
            for c = 1, COLS do addCell(clear, cell.r, c) end
        elseif sp == "lineV" then
            self:lineEffect("v", cell.r, cell.c)
            for r = 1, ROWS do addCell(clear, r, cell.c) end
        elseif sp == "color" then
            self:colorFlash()
            local targetColor = self:mostCommonColor()
            for r = 1, ROWS do
                for c = 1, COLS do
                    local tt = self.grid[r][c]
                    if tt and tt.color == targetColor then addCell(clear, r, c) end
                end
            end
        end
        cell, k = nextSpecial()
    end
end

function scene:applyClear(clear, keep)
    self:expandSpecials(clear)
    for k in pairs(keep) do clear[k] = nil end -- kept cells become specials

    local n = 0
    for _ in pairs(clear) do n = n + 1 end
    if n == 0 and next(keep) == nil then
        self.busy = false
        return
    end

    self.score = self.score + n * 10 * math.max(1, self.combo)
    self:updateHUD()

    for _, cell in pairs(clear) do
        local t = self.grid[cell.r][cell.c]
        if t then
            self.grid[cell.r][cell.c] = nil
            transition.to(t, { time = POP, xScale = 0.1, yScale = 0.1, alpha = 0,
                onComplete = function() display.remove(t) end })
        end
    end
    for _, sp in pairs(keep) do
        local t = self.grid[sp.r][sp.c]
        if t then self:makeSpecial(t, sp.type) end
    end

    self:after(POP, function()
        self:collapseAndRefill()
        self:after(FALL + 30, function() self:resolve() end)
    end)
end

function scene:collapseAndRefill()
    for c = 1, COLS do
        local writePtr = ROWS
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
        local empties = writePtr
        for r = writePtr, 1, -1 do
            local t = self:createTile(r, c, math.random(self.numColors), yFor(r) - empties * CELL)
            transition.to(t, { y = yFor(r), time = FALL })
        end
    end
end

-- --------------------------------------------------------------------------
-- Settle / level flow
-- --------------------------------------------------------------------------
function scene:onSettled()
    -- Reaching the target ends the level immediately — advance to the next one.
    if self.score >= self.target then
        self:levelComplete()
        return
    end
    -- Otherwise, out of moves means the level is failed.
    if self.moves <= 0 then
        self:levelFailed()
        return
    end
    -- Still playing: reshuffle a dead board, else hand control back.
    if not board.hasValidMove(self:colours(), ROWS, COLS) then
        self:reshuffle()
    else
        self.busy = false
    end
end

function scene:reshuffle()
    self.busy = true
    local banner = display.newText({
        parent = self.fxGroup, text = "No moves — shuffling!",
        x = display.contentCenterX, y = BOARD_CY,
        font = native.systemFontBold, fontSize = 34,
    })
    banner:setFillColor(UI.theme.gold[1], UI.theme.gold[2], UI.theme.gold[3])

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

    local colours = board.generate(ROWS, COLS, self.numColors)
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

function scene:levelComplete()
    if self.finished then return end
    self.finished = true

    -- Stars reward efficiency: the more moves left when you hit the target,
    -- the more stars you earn.
    local frac = math.max(0, self.moves) / self.cfg.moves
    local stars = (frac >= 0.5) and 3 or ((frac >= 0.2) and 2 or 1)

    local data = save.load()
    data.stars = data.stars or {}
    local prev = data.stars[tostring(self.level)] or 0
    if stars > prev then data.stars[tostring(self.level)] = stars end
    if self.level >= (data.level or 1) then data.level = self.level + 1 end
    save.save(data)

    self:after(500, function()
        composer.gotoScene("scenes.gameover", { effect = "fade", time = 300,
            params = { won = true, level = self.level, score = self.score,
                target = self.target, stars = stars } })
    end)
end

function scene:levelFailed()
    if self.finished then return end
    self.finished = true

    self:after(500, function()
        composer.gotoScene("scenes.gameover", { effect = "fade", time = 300,
            params = { won = false, level = self.level, score = self.score,
                target = self.target, stars = 0 } })
    end)
end

-- --------------------------------------------------------------------------
-- HUD / juice
-- --------------------------------------------------------------------------
function scene:updateHUD()
    self.scoreCard.value.text = tostring(self.score)
    self.movesCard.value.text = tostring(math.max(0, self.moves))
    self.bar.set(self.score / self.target)
    if self.score >= self.target then
        self.bar.setColor(UI.theme.good)
    end
end

function scene:showCombo(n)
    local t = display.newText({
        parent = self.fxGroup, text = "COMBO x" .. n .. "!",
        x = BOARD_CX, y = BOARD_CY,
        font = native.systemFontBold, fontSize = 62,
    })
    t:setFillColor(UI.theme.gold[1], UI.theme.gold[2], UI.theme.gold[3])
    transition.to(t, { time = 650, y = t.y - 90, alpha = 0, xScale = 1.4, yScale = 1.4,
        onComplete = function() display.remove(t) end })
end

scene:addEventListener("create", scene)
scene:addEventListener("show", scene)
scene:addEventListener("hide", scene)
scene:addEventListener("destroy", scene)

return scene
