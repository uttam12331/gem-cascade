-- lib/board.lua
--
-- Pure match-3 board LOGIC — no display objects, no Solar2D dependencies.
-- Everything here operates on a plain 2D array of colour ids ("colours"),
-- where colours[row][col] is an integer 1..N (or 0 for an empty cell).
--
-- Keeping the logic this clean has two payoffs:
--   1. It is unit-testable in plain Lua, with no simulator.
--   2. The rendering layer (scenes/game.lua) can't accidentally couple game
--      rules to animation state — the rules live in exactly one place.

local M = {}

-- Find every cell that belongs to a horizontal or vertical run of >= 3 of the
-- same colour. Returns a de-duplicated list of { r = , c = }.
--
-- Implementation is a single left-to-right / top-to-bottom run-length scan,
-- so it is O(rows * cols) — no repeated re-scanning of the whole grid.
function M.findMatches(colours, rows, cols)
    local marked = {}

    local function mark(r, c)
        marked[(r - 1) * cols + c] = { r = r, c = c }
    end

    -- Horizontal runs.
    for r = 1, rows do
        local runStart = 1
        for c = 2, cols + 1 do
            local continues = (c <= cols)
                and colours[r][c] ~= 0
                and colours[r][c] == colours[r][c - 1]
            if not continues then
                if (c - runStart) >= 3 then
                    for cc = runStart, c - 1 do mark(r, cc) end
                end
                runStart = c
            end
        end
    end

    -- Vertical runs.
    for c = 1, cols do
        local runStart = 1
        for r = 2, rows + 1 do
            local continues = (r <= rows)
                and colours[r][c] ~= 0
                and colours[r][c] == colours[r - 1][c]
            if not continues then
                if (r - runStart) >= 3 then
                    for rr = runStart, r - 1 do mark(rr, c) end
                end
                runStart = r
            end
        end
    end

    local list = {}
    for _, cell in pairs(marked) do
        list[#list + 1] = cell
    end
    return list
end

-- Is there at least one legal move — i.e. a swap of two adjacent cells that
-- would create a match? Used to detect a dead board and trigger a reshuffle.
--
-- We only ever need to test swaps to the RIGHT and DOWN of each cell; every
-- adjacent pair is covered exactly once that way.
function M.hasValidMove(colours, rows, cols)
    local function swap(r1, c1, r2, c2)
        colours[r1][c1], colours[r2][c2] = colours[r2][c2], colours[r1][c1]
    end

    for r = 1, rows do
        for c = 1, cols do
            if c < cols then
                swap(r, c, r, c + 1)
                local found = #M.findMatches(colours, rows, cols) > 0
                swap(r, c, r, c + 1) -- restore
                if found then return true end
            end
            if r < rows then
                swap(r, c, r + 1, c)
                local found = #M.findMatches(colours, rows, cols) > 0
                swap(r, c, r + 1, c) -- restore
                if found then return true end
            end
        end
    end

    return false
end

-- Build a fresh board that (a) contains NO pre-existing matches and (b) has at
-- least one legal move. Both guarantees matter: a board that starts with
-- matches feels broken, and a board with no moves is unplayable.
--
-- The no-match guarantee is built in cheaply: as we fill left-to-right /
-- top-to-bottom, we forbid any colour that would complete a run of three with
-- the two cells already placed to the left or above.
function M.generate(rows, cols, numColours)
    local colours

    repeat
        colours = {}
        for r = 1, rows do
            colours[r] = {}
            for c = 1, cols do
                local forbidden = {}
                if c >= 3 and colours[r][c - 1] == colours[r][c - 2] then
                    forbidden[colours[r][c - 1]] = true
                end
                if r >= 3 and colours[r - 1][c] == colours[r - 2][c] then
                    forbidden[colours[r - 1][c]] = true
                end

                local pick
                repeat
                    pick = math.random(numColours)
                until not forbidden[pick]
                colours[r][c] = pick
            end
        end
    until M.hasValidMove(colours, rows, cols)

    return colours
end

return M
