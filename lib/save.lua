-- lib/save.lua
-- Minimal, crash-safe JSON persistence for the high score.

local json = require("json")

local M = {}

local filePath = system.pathForFile("gemcascade_save.json", system.DocumentsDirectory)

function M.load()
    local defaults = { highScore = 0 }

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

    decoded.highScore = decoded.highScore or 0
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

return M
