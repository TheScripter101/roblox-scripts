--[[
    equ-priv loader

    Usage:
      Paste into an executor and run, or drop it in the executor's
      autoexec folder so the hub loads with the game.

    Override the URL without editing this file:
      getgenv().EQU_PRIV_URL = "https://pastebin.com/raw/XXXX"
]]

local RAW = getgenv().EQU_PRIV_URL
    or "https://raw.githubusercontent.com/TheScripter101/roblox-scripts/main/equ-priv/equ-priv.lua"

local ok, source = pcall(game.HttpGet, game, RAW)
if not ok or type(source) ~= "string" or source == "" then
    warn("[equ-priv] download failed: " .. tostring(source))
    return
end

local compile = loadstring or load
local chunk, err = compile(source)
if not chunk then
    warn("[equ-priv] compile failed: " .. tostring(err))
    return
end

local ran, result = pcall(chunk)
if not ran then
    warn("[equ-priv] runtime failed: " .. tostring(result))
    return
end

return result
