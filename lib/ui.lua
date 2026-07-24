-- lib/ui.lua
--
-- A tiny UI kit so every screen shares one visual language: a colour theme
-- plus reusable builders for panels, buttons, stat cards, and a progress bar.
-- Everything is drawn from vector shapes and native fonts — no image assets.

local UI = {}

UI.theme = {
    bg        = { 0.06, 0.07, 0.12 },
    panel     = { 0.13, 0.15, 0.24 },
    panelSoft = { 0.18, 0.21, 0.33 },
    accent    = { 0.35, 0.72, 1.00 }, -- blue
    gold      = { 0.98, 0.80, 0.30 },
    good      = { 0.36, 0.82, 0.52 },
    bad       = { 1.00, 0.45, 0.52 },
    text      = { 0.95, 0.96, 1.00 },
    textDim   = { 0.58, 0.63, 0.80 },
}

-- Full-screen background fill.
function UI.background(parent)
    local bg = display.newRect(parent, display.contentCenterX, display.contentCenterY,
        display.actualContentWidth, display.actualContentHeight)
    bg:setFillColor(UI.theme.bg[1], UI.theme.bg[2], UI.theme.bg[3])
    return bg
end

-- Rounded panel with a soft hairline border.
function UI.panel(parent, x, y, w, h, radius, color)
    local p = display.newRoundedRect(parent, x, y, w, h, radius or 16)
    color = color or UI.theme.panel
    p:setFillColor(color[1], color[2], color[3])
    p.strokeWidth = 1.5
    p:setStrokeColor(1, 1, 1, 0.07)
    return p
end

-- A rounded, tappable button with a press animation. Returns the group.
-- opts = { x, y, w, h, label, color, textColor, fontSize, onTap }
function UI.button(parent, opts)
    local g = display.newGroup()
    parent:insert(g)
    g.x, g.y = opts.x, opts.y

    local rect = display.newRoundedRect(g, 0, 0, opts.w, opts.h, opts.radius or 18)
    local col = opts.color or UI.theme.accent
    rect:setFillColor(col[1], col[2], col[3])

    local label = display.newText({
        parent = g, text = opts.label, x = 0, y = 0,
        font = native.systemFontBold, fontSize = opts.fontSize or 34,
    })
    local tc = opts.textColor or { 1, 1, 1 }
    label:setFillColor(tc[1], tc[2], tc[3])

    local function onTouch(event)
        if event.phase == "began" then
            display.getCurrentStage():setFocus(rect, event.id)
            transition.to(g, { time = 80, xScale = 0.95, yScale = 0.95 })
        elseif event.phase == "ended" or event.phase == "cancelled" then
            display.getCurrentStage():setFocus(rect, nil)
            transition.to(g, { time = 90, xScale = 1, yScale = 1 })
            if event.phase == "ended" then
                local b = g.contentBounds
                local inside = event.x >= b.xMin and event.x <= b.xMax
                    and event.y >= b.yMin and event.y <= b.yMax
                if inside and opts.onTap then opts.onTap() end
            end
        end
        return true
    end
    rect:addEventListener("touch", onTouch)

    return g
end

-- A labelled value card ("SCORE", "1250"). Returns { group, value, label }.
-- opts = { x, y, w, h, label, value, labelSize, valueSize, valueColor }
function UI.statCard(parent, opts)
    local g = display.newGroup()
    parent:insert(g)
    g.x, g.y = opts.x, opts.y

    UI.panel(g, 0, 0, opts.w, opts.h, 16)

    local label = display.newText({
        parent = g, text = opts.label, x = 0, y = -opts.h / 2 + (opts.labelSize or 20),
        font = native.systemFont, fontSize = opts.labelSize or 20,
    })
    label:setFillColor(UI.theme.textDim[1], UI.theme.textDim[2], UI.theme.textDim[3])

    local value = display.newText({
        parent = g, text = tostring(opts.value or "0"), x = 0, y = (opts.valueSize or 40) * 0.18,
        font = native.systemFontBold, fontSize = opts.valueSize or 40,
    })
    local vc = opts.valueColor or UI.theme.text
    value:setFillColor(vc[1], vc[2], vc[3])

    return { group = g, value = value, label = label }
end

-- A pill-shaped badge with centred text ("LEVEL 3"). Returns { group, text }.
function UI.pill(parent, opts)
    local g = display.newGroup()
    parent:insert(g)
    g.x, g.y = opts.x, opts.y

    local rect = display.newRoundedRect(g, 0, 0, opts.w, opts.h, opts.h / 2)
    local col = opts.color or UI.theme.accent
    rect:setFillColor(col[1], col[2], col[3])

    local text = display.newText({
        parent = g, text = opts.label, x = 0, y = 0,
        font = native.systemFontBold, fontSize = opts.fontSize or 28,
    })
    text:setFillColor(1, 1, 1)

    return { group = g, text = text, rect = rect }
end

-- A horizontal progress bar with a left-anchored fill. Returns an API with
-- set(0..1) and setColor(rgb).
function UI.progressBar(parent, opts)
    local w, h = opts.w, opts.h
    local g = display.newGroup()
    parent:insert(g)
    g.x, g.y = opts.x, opts.y

    local track = display.newRoundedRect(g, 0, 0, w, h, h / 2)
    track:setFillColor(UI.theme.panel[1], UI.theme.panel[2], UI.theme.panel[3])
    track.strokeWidth = 1
    track:setStrokeColor(1, 1, 1, 0.06)

    local fill = display.newRoundedRect(g, 0, 0, w, h, h / 2)
    local col = opts.color or UI.theme.gold
    fill:setFillColor(col[1], col[2], col[3])
    fill.anchorX = 0
    fill.x = -w / 2

    local api = { group = g }
    function api.set(p)
        p = math.max(0, math.min(1, p))
        fill.isVisible = p > 0
        fill.width = math.max(h, w * p)
    end
    function api.setColor(c)
        fill:setFillColor(c[1], c[2], c[3])
    end
    api.set(opts.progress or 0)

    return api
end

return UI
