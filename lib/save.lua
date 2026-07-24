-- lib/save.lua
-- Crash-safe JSON persistence for level progress and per-level star ratings.

local json = require("json")

local M = {}

local filePath = system.pathForFile("gemcascade_save.json", system.DocumentsDirectory)

function M.load()
    local defaults = { level = 1, stars = {} }

    local file = io.open(filePath, "r")
    if not file then
        return defaults
    end

    local contents = file:read("*a")
    io.close(file)

    local ok, decoded = pcall(json.decode, contents)
    if not ok or type(decoded) ~= "table" then
        return defaults
    end

    decoded.level = decoded.level or 1
    decoded.stars = decoded.stars or {}
    return decoded
end

function M.save(data)
    local file = io.open(filePath, "w")
    if not file then
        return false
    end

    file:write(json.encode(data))
    io.close(file)
    return true
end

-- Total stars collected across all levels.
function M.totalStars(data)
    local total = 0
    for _, s in pairs(data.stars or {}) do
        total = total + s
    end
    return total
end

return M
