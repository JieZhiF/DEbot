-- ============================================================================
-- lua/autorun/d3bot.lua — DEbot v2 Standalone Addon Entrypoint
-- Pure Lua 5.1 / LuaJIT compliant.
-- ============================================================================

AddCSLuaFile()

if SERVER then
	AddCSLuaFile("d3bot/sh_boot.lua")
end

local boot = include("d3bot/sh_boot.lua")
if isfunction(boot) then
	boot()
end
