-- ============================================================================
-- tests/run_tests.lua — Pure-LuaJIT Unit, Integration & Hygiene Test Suite
-- for DEbot (Garry's Mod Zombie Survival Bot Addon / Embedded Module)
--
-- Usage:
--   1. Against merged repo:
--      luajit tests/run_tests.lua
--   2. Against 3 unmerged worker worktrees (overlay mode):
--      luajit tests/run_tests.lua <base_dir> <nav_dir> <ai_dir> <ui_dir>
-- ============================================================================

local baseDir = arg[1] or "."
local navDir  = arg[2] or baseDir
local aiDir   = arg[3] or baseDir
local uiDir   = arg[4] or baseDir

local passed = 0
local failed = 0
local errors = {}

local function assertTrue(cond, msg)
	if cond then
		passed = passed + 1
	else
		failed = failed + 1
		local info = debug.getinfo(2, "Sl")
		local loc = info and (tostring(info.short_src) .. ":" .. tostring(info.currentline)) or "unknown"
		local err = string.format("[FAIL] %s (%s)", msg or "assertion failed", loc)
		print(err)
		table.insert(errors, err)
	end
end

local function assertEq(a, b, msg)
	if a == b then
		passed = passed + 1
	else
		failed = failed + 1
		local info = debug.getinfo(2, "Sl")
		local loc = info and (tostring(info.short_src) .. ":" .. tostring(info.currentline)) or "unknown"
		local err = string.format("[FAIL] %s: expected %s, got %s (%s)", msg or "assertEq", tostring(b), tostring(a), loc)
		print(err)
		table.insert(errors, err)
	end
end

local function assertNear(a, b, eps, msg)
	eps = eps or 1e-4
	if type(a) == "number" and type(b) == "number" and math.abs(a - b) <= eps then
		passed = passed + 1
	else
		failed = failed + 1
		local info = debug.getinfo(2, "Sl")
		local loc = info and (tostring(info.short_src) .. ":" .. tostring(info.currentline)) or "unknown"
		local err = string.format("[FAIL] %s: expected ~%s, got %s (%s)", msg or "assertNear", tostring(b), tostring(a), loc)
		print(err)
		table.insert(errors, err)
	end
end

-- ============================================================================
-- 1. Garry's Mod / GLua Runtime Mock Environment for Pure-LuaJIT Execution
-- ============================================================================

SERVER = true
CLIENT = false
TEAM_UNDEAD = 3
TEAM_SURVIVOR = 4
TEAM_HUMAN = 4
TEAM_REDEEMER = 5
OBS_MODE_NONE = 0
OBS_MODE_CHASE = 4
OBS_MODE_ROAMING = 6
FL_NOTARGET = 65536
MASK_SOLID = 33570827
MASK_SOLID_BRUSHONLY = 16395
MASK_PLAYERSOLID = 33636363
MASK_SHOT = 1174421507
MASK_SHOT_HULL = 100679691
CONTENTS_SOLID = 1
CONTENTS_GRATE = 8
CONTENTS_MOVEABLE = 16384
CONTENTS_PLAYERCLIP = 65536
COLLISION_GROUP_DEBRIS_TRIGGER = 2
MOVETYPE_WALK = 2
MOVETYPE_LADDER = 9
IN_ATTACK = 1
IN_JUMP = 2
IN_DUCK = 4
IN_FORWARD = 8
IN_BACK = 16
IN_USE = 32
IN_MOVELEFT = 512
IN_MOVERIGHT = 1024
IN_ATTACK2 = 2048
IN_RELOAD = 8192
IN_ZOOM = 524288
HUD_PRINTCENTER = 4
HUD_PRINTTALK = 3
NAV_MESH_CROUCH = 1
NAV_MESH_JUMP = 2
NAV_MESH_NO_JUMP = 8
NAV_MESH_RUN = 32
NAV_MESH_WALK = 64
NAV_MESH_AVOID = 128
NAV_MESH_TRANSIENT = 256
NAV_MESH_DONT_HIDE = 512
NAV_MESH_STAND = 1024
NAV_MESH_STAIRS = 4096
NAV_MESH_OBSTACLE_TOP = 16384
NAV_MESH_CLIFF = 32768
NAV_MESH_FUNC_COST = 536870912
NAV_MESH_NAV_BLOCKER = 2147483648
DEFAULT_JUMP_POWER = 200
FCVAR_ARCHIVE = 128
FCVAR_NOTIFY = 256
FCVAR_REPLICATED = 8192

local mockCurTime = 100.0
local mockSysTime = 100.0
function CurTime() return mockCurTime end
function SysTime() return mockSysTime end
function RealTime() return mockSysTime end
function FrameTime() return 0.015 end

function isfunction(v) return type(v) == "function" end
function isnumber(v) return type(v) == "number" end
function isstring(v) return type(v) == "string" end
function istable(v) return type(v) == "table" end
function isbool(v) return type(v) == "boolean" end
function tobool(v)
	if v == nil or v == false or v == 0 or v == "0" or v == "false" or v == "" then return false end
	return true
end
function IsValid(v)
	if v == nil or v == false then return false end
	if type(v) == "table" then
		if v._invalid then return false end
		if v.IsValid then return v:IsValid() end
		return true
	end
	return false
end

function Color(r, g, b, a)
	return { r = r or 255, g = g or 255, b = b or 255, a = a or 255 }
end
function ColorAlpha(c, a)
	return Color(c.r, c.g, c.b, a)
end
function MsgC(...) end
function MsgN(...) end
function ErrorNoHalt(...) end
function PrintMessage(...) end
function AddCSLuaFile(...) end
function CreateConVar(name, default, flags, help)
	local val = tostring(default or "")
	return {
		GetBool = function() return tonumber(val) ~= 0 and val ~= "false" and val ~= "" end,
		GetInt = function() return math.floor(tonumber(val) or 0) end,
		GetFloat = function() return tonumber(val) or 0 end,
		GetString = function() return val end,
		SetString = function(_, v) val = tostring(v) end,
	}
end
function CreateClientConVar(name, default) return CreateConVar(name, default) end
function GetConVar(name) return CreateConVar(name, "1") end
cvars = { AddChangeCallback = function() end }

-- String extensions
function string.Split(str, sep)
	if sep == "" then
		local r = {}
		for i = 1, #str do r[i] = str:sub(i, i) end
		return r
	end
	local r = {}
	local start = 1
	while true do
		local pos, endPos = str:find(sep, start, true)
		if not pos then
			table.insert(r, str:sub(start))
			break
		end
		table.insert(r, str:sub(start, pos - 1))
		start = endPos + 1
	end
	return r
end
function string.Explode(sep, str, withpattern)
	if not withpattern then return string.Split(str, sep) end
	local r = {}
	local start = 1
	while true do
		local pos, endPos = str:find(sep, start)
		if not pos then
			table.insert(r, str:sub(start))
			break
		end
		table.insert(r, str:sub(start, pos - 1))
		start = endPos + 1
	end
	return r
end
function string.Implode(sep, tbl) return table.concat(tbl, sep) end
function string.Trim(s) return (s:gsub("^%s*(.-)%s*$", "%1")) end
function string.StripExtension(p) return (p:gsub("%.[^%.%/\\]+$", "")) end
function string.EndsWith(s, suffix) return suffix == "" or s:sub(-#suffix) == suffix end
function string.StartWith(s, prefix) return s:sub(1, #prefix) == prefix end
function string.GetFileFromFilename(p) return p:match("([^/\\]*)$") or p end
function string.GetPathFromFilename(p) return p:match("^(.*[/\\])") or "" end

-- Table extensions
function table.Copy(t, lookup)
	if t == nil then return nil end
	local copy = {}
	setmetatable(copy, debug.getmetatable(t))
	for i, v in pairs(t) do
		if not istable(v) then
			copy[i] = v
		else
			lookup = lookup or {}
			lookup[t] = copy
			if lookup[v] then
				copy[i] = lookup[v]
			else
				copy[i] = table.Copy(v, lookup)
			end
		end
	end
	return copy
end
function table.RemoveByValue(tbl, val)
	for i, v in ipairs(tbl) do
		if v == val then
			table.remove(tbl, i)
			return i
		end
	end
	return false
end
function table.HasValue(tbl, val)
	for _, v in pairs(tbl) do
		if v == val then return true end
	end
	return false
end
function table.Count(tbl)
	local n = 0
	for _ in pairs(tbl) do n = n + 1 end
	return n
end
function table.Random(tbl)
	local keys = {}
	for k in pairs(tbl) do table.insert(keys, k) end
	if #keys == 0 then return nil, nil end
	local k = keys[math.random(1, #keys)]
	return tbl[k], k
end
function table.Add(dest, src)
	dest = dest or {}
	if not src then return dest end
	for _, v in ipairs(src) do table.insert(dest, v) end
	return dest
end
function table.Empty(tbl)
	for k in pairs(tbl) do tbl[k] = nil end
end

-- Math extensions
function math.Clamp(v, lo, hi)
	if v < lo then return lo end
	if v > hi then return hi end
	return v
end
function math.Round(n, idp)
	local mult = 10 ^ (idp or 0)
	return math.floor(n * mult + 0.5) / mult
end
function math.NormalizeAngle(a)
	return (a + 180) % 360 - 180
end
function math.AngleDifference(a, b)
	return math.NormalizeAngle(a - b)
end
function math.Rand(lo, hi)
	return lo + math.random() * (hi - lo)
end
function Lerp(t, a, b) return a + (b - a) * t end

-- Vector & Angle mocks
local VectorMeta = {}
VectorMeta.__index = function(self, k)
	if k == "X" then return self.x end
	if k == "Y" then return self.y end
	if k == "Z" then return self.z end
	return VectorMeta[k]
end
VectorMeta.__newindex = function(self, k, v)
	if k == "X" then rawset(self, "x", v); return end
	if k == "Y" then rawset(self, "y", v); return end
	if k == "Z" then rawset(self, "z", v); return end
	rawset(self, k, v)
end
function Vector(x, y, z)
	if type(x) == "table" then
		return setmetatable({ x = x.x or 0, y = x.y or 0, z = x.z or 0 }, VectorMeta)
	end
	return setmetatable({ x = tonumber(x) or 0, y = tonumber(y) or 0, z = tonumber(z) or 0 }, VectorMeta)
end
function VectorMeta:Unpack() return self.x, self.y, self.z end
function VectorMeta:DistToSqr(other)
	local dx, dy, dz = self.x - other.x, self.y - other.y, self.z - other.z
	return dx * dx + dy * dy + dz * dz
end
function VectorMeta:Distance(other)
	return math.sqrt(self:DistToSqr(other))
end
function VectorMeta:Length()
	return math.sqrt(self.x * self.x + self.y * self.y + self.z * self.z)
end
function VectorMeta:LengthSqr()
	return self.x * self.x + self.y * self.y + self.z * self.z
end
function VectorMeta:Length2D()
	return math.sqrt(self.x * self.x + self.y * self.y)
end
function VectorMeta:Length2DSqr()
	return self.x * self.x + self.y * self.y
end
function VectorMeta:GetNormalized()
	local l = self:Length()
	if l < 1e-8 then return Vector(0, 0, 0) end
	return Vector(self.x / l, self.y / l, self.z / l)
end
function VectorMeta:Normalize()
	local l = self:Length()
	if l >= 1e-8 then
		self.x, self.y, self.z = self.x / l, self.y / l, self.z / l
	end
end
function VectorMeta:Mul(s)
	self.x = self.x * s
	self.y = self.y * s
	self.z = self.z * s
end
function VectorMeta:Add(other)
	self.x = self.x + other.x
	self.y = self.y + other.y
	self.z = self.z + other.z
end
function VectorMeta:Rotate(ang)
	local rad = math.rad(ang.y or ang.yaw or 0)
	local c, s = math.cos(rad), math.sin(rad)
	local nx = self.x * c - self.y * s
	local ny = self.x * s + self.y * c
	self.x, self.y = nx, ny
end
function VectorMeta:Dot(other)
	return self.x * other.x + self.y * other.y + self.z * other.z
end
function VectorMeta:Cross(other)
	return Vector(
		self.y * other.z - self.z * other.y,
		self.z * other.x - self.x * other.z,
		self.x * other.y - self.y * other.x
	)
end
function VectorMeta:Angle()
	local yaw = math.deg(math.atan2(self.y, self.x))
	local pitch = math.deg(math.atan2(-self.z, self:Length2D()))
	return Angle(pitch, yaw, 0)
end
VectorMeta.__add = function(a, b) return Vector(a.x + b.x, a.y + b.y, a.z + b.z) end
VectorMeta.__sub = function(a, b) return Vector(a.x - b.x, a.y - b.y, a.z - b.z) end
VectorMeta.__mul = function(a, b)
	if type(a) == "number" then return Vector(a * b.x, a * b.y, a * b.z) end
	if type(b) == "number" then return Vector(a.x * b, a.y * b, a.z * b) end
	return Vector(a.x * b.x, a.y * b.y, a.z * b.z)
end
VectorMeta.__div = function(a, b) return Vector(a.x / b, a.y / b, a.z / b) end
VectorMeta.__unm = function(a) return Vector(-a.x, -a.y, -a.z) end
VectorMeta.__eq = function(a, b) return a.x == b.x and a.y == b.y and a.z == b.z end
VectorMeta.__tostring = function(a) return string.format("Vector(%.2f, %.2f, %.2f)", a.x, a.y, a.z) end

function LerpVector(t, a, b)
	return Vector(a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t, a.z + (b.z - a.z) * t)
end
function VectorRand(min, max)
	min = min or -1
	max = max or 1
	return Vector(
		min + math.random() * (max - min),
		min + math.random() * (max - min),
		min + math.random() * (max - min)
	)
end
vector_origin = Vector(0, 0, 0)

local AngleMeta = {}
AngleMeta.__index = function(self, k)
	if k == "pitch" then return self.p end
	if k == "yaw" then return self.y end
	if k == "roll" then return self.r end
	return AngleMeta[k]
end
function Angle(p, y, r)
	return setmetatable({ p = tonumber(p) or 0, y = tonumber(y) or 0, r = tonumber(r) or 0 }, AngleMeta)
end
function AngleMeta:Forward()
	local pr = math.rad(self.p)
	local yr = math.rad(self.y)
	local cp = math.cos(pr)
	return Vector(cp * math.cos(yr), cp * math.sin(yr), -math.sin(pr))
end
function AngleMeta:Right()
	local yr = math.rad(self.y)
	return Vector(math.sin(yr), -math.cos(yr), 0)
end
function AngleMeta:Up()
	return Vector(0, 0, 1)
end
AngleMeta.__add = function(a, b) return Angle(a.p + b.p, a.y + b.y, a.r + b.r) end
AngleMeta.__sub = function(a, b) return Angle(a.p - b.p, a.y - b.y, a.r - b.r) end
AngleMeta.__mul = function(a, b)
	if type(b) == "number" then return Angle(a.p * b, a.y * b, a.r * b) end
	return Angle(a.p, a.y, a.r)
end
function LerpAngle(t, a, b)
	return Angle(
		a.p + math.AngleDifference(b.p, a.p) * t,
		a.y + math.AngleDifference(b.y, a.y) * t,
		a.r + math.AngleDifference(b.r, a.r) * t
	)
end
angle_zero = Angle(0, 0, 0)

local metaTables = {
	Vector = VectorMeta,
	Angle = AngleMeta,
	Player = {},
	Entity = {},
	CNavArea = {},
	CNavLadder = {},
	CTakeDamageInfo = {},
	CUserCmd = {},
}
function FindMetaTable(name)
	metaTables[name] = metaTables[name] or {}
	return metaTables[name]
end

-- Hook, Timer, Net, File, Util, Engine, Ents, Player, Team, Navmesh mocks
local registeredHooks = {}
hook = {
	Add = function(event, id, fn)
		registeredHooks[event] = registeredHooks[event] or {}
		registeredHooks[event][id] = fn
	end,
	Remove = function(event, id)
		if registeredHooks[event] then
			registeredHooks[event][id] = nil
		end
	end,
	GetTable = function() return registeredHooks end,
	Run = function(event, ...)
		if not registeredHooks[event] then return end
		for _, fn in pairs(registeredHooks[event]) do
			local a, b, c = fn(...)
			if a ~= nil then return a, b, c end
		end
	end,
}

local activeTimers = {}
timer = {
	Simple = function(delay, fn)
		table.insert(activeTimers, { delay = delay, fn = fn })
	end,
	Create = function(id, delay, reps, fn)
		activeTimers[id] = { delay = delay, reps = reps, fn = fn }
	end,
	Remove = function(id)
		activeTimers[id] = nil
	end,
	Exists = function(id)
		return activeTimers[id] ~= nil
	end,
}

local netStrings = {}
local netReceivers = {}
net = {
	AddNetworkString = function(s) netStrings[s] = true end,
	Receive = function(s, fn) netReceivers[s] = fn end,
	Start = function() end,
	WriteUInt = function() end,
	WriteInt = function() end,
	WriteString = function() end,
	WriteBool = function() end,
	WriteData = function() end,
	WriteFloat = function() end,
	WriteTable = function() end,
	Send = function() end,
	Broadcast = function() end,
	SendToServer = function() end,
}

concommand = {
	Add = function() end,
}

util = {
	AddNetworkString = net.AddNetworkString,
	NetworkStringToID = function(s) return netStrings[s] and 1 or 0 end,
	Compress = function(s)
		if s == "" then return nil end
		return "CMP:" .. s
	end,
	Decompress = function(s)
		if not s then return nil end
		if s:sub(1, 4) == "CMP:" then return s:sub(5) end
		return s
	end,
	TableToJSON = function(t) return "{}" end,
	JSONToTable = function(s) return {} end,
	PointContents = function(pos) return 0 end,
	TraceLine = function(td)
		return {
			Hit = false,
			HitWorld = true,
			HitSky = false,
			HitNormal = Vector(0, 0, 1),
			Fraction = 1.0,
			HitPos = td.endpos or Vector(),
			StartPos = td.start or Vector(),
		}
	end,
	TraceHull = function(td)
		return {
			Hit = false,
			HitWorld = false,
			HitSky = false,
			HitNormal = Vector(0, 0, 1),
			Fraction = 1.0,
			HitPos = td.endpos or Vector(),
			StartPos = td.start or Vector(),
		}
	end,
	TraceEntity = function(td)
		return { Hit = false, Fraction = 1.0, HitPos = td.endpos or Vector() }
	end,
	SkewedDistance = function(a, b, skew)
		skew = skew or 1
		local dx = a.x - b.x
		local dy = a.y - b.y
		local dz = (a.z - b.z) * skew
		return math.sqrt(dx * dx + dy * dy + dz * dz)
	end,
	IsValidModel = function(m) return type(m) == "string" and m:sub(-4) == ".mdl" end,
}

physenv = {
	GetGravity = function() return Vector(0, 0, -600) end,
}

engine = {
	ActiveGamemode = function() return "zombiesurvival" end,
	TickInterval = function() return 0.015 end,
}

game = {
	GetMap = function() return "zs_test_map" end,
	MaxPlayers = function() return 32 end,
	GetWorld = function() return { IsWorld = function() return true end } end,
}

local mockEntities = {}
ents = {
	FindByClass = function(cls)
		local res = {}
		local pattern = cls:gsub("%*", ".*")
		for _, e in ipairs(mockEntities) do
			if IsValid(e) then
				local ec = e:GetClass()
				if ec == cls or (cls:find("%*") and ec:match("^" .. pattern .. "$")) then
					table.insert(res, e)
				end
			end
		end
		return res
	end,
	FindInBox = function(mins, maxs) return {} end,
	FindInSphere = function(center, radius) return {} end,
	GetAll = function() return mockEntities end,
}

local mockPlayers = {}
player = {
	GetAll = function() return mockPlayers end,
	GetBots = function()
		local r = {}
		for _, p in ipairs(mockPlayers) do if p:IsBot() then table.insert(r, p) end end
		return r
	end,
	GetHumans = function()
		local r = {}
		for _, p in ipairs(mockPlayers) do if not p:IsBot() then table.insert(r, p) end end
		return r
	end,
	GetCount = function() return #mockPlayers end,
	CreateNextBot = function(name) return nil end,
}

team = {
	GetPlayers = function(t)
		local r = {}
		for _, p in ipairs(mockPlayers) do
			if IsValid(p) and p:Team() == t then table.insert(r, p) end
		end
		return r
	end,
}

local mockSourceNavAreas = {}
navmesh = {
	IsLoaded = function() return #mockSourceNavAreas > 0 end,
	IsGenerating = function() return false end,
	GetAllNavAreas = function() return mockSourceNavAreas end,
	GetNearestNavArea = function(pos)
		local best, bestD2 = nil, math.huge
		for _, a in ipairs(mockSourceNavAreas) do
			local d2 = a:GetCenter():DistToSqr(pos)
			if d2 < bestD2 then bestD2 = d2; best = a end
		end
		return best
	end,
	GetNavArea = function(pos) return nil end,
	GetNavAreaByID = function(id)
		for _, a in ipairs(mockSourceNavAreas) do
			if a:GetID() == id then return a end
		end
		return nil
	end,
}

weapons = {
	GetStored = function() return nil end,
}

GAMEMODE = {
	ZombieClasses = {},
	DefaultZombieClass = 1,
	MaxLegDamage = 30,
	CreeperNestDistBuild = 350,
	CreeperNestDistBuildZSpawn = 200,
	CreeperNestDistBuildNest = 192,
	PreviouslyDied = {},
	GetWave = function() return 1 end,
	GetWaveActive = function() return true end,
	GetWaveEnd = function() return mockCurTime + 60 end,
	GetNumberOfWaves = function() return 6 end,
	IsClassicMode = function() return false end,
	IsBabyMode = function() return false end,
}

-- Virtual File System & `include` resolver supporting 3-branch overlay
local navOwned = {
	["lua/autorun/d3bot.lua"] = true,
	["lua/d3bot/sh_boot.lua"] = true,
	["lua/d3bot/azlib.lua"] = true,
	["lua/d3bot/1_navmesh.lua"] = true,
	["lua/d3bot/1_navmesh_sv.lua"] = true,
	["lua/d3bot/1_navmesh_cl.lua"] = true,
	["lua/d3bot/sv_navgraph.lua"] = true,
	["lua/d3bot/sv_navmeta.lua"] = true,
	["lua/d3bot/sv_path.lua"] = true,
	["lua/d3bot/sv_flowfield.lua"] = true,
	["lua/d3bot/sv_navmesh_generate.lua"] = true,
	["lua/d3bot/sh_utilities.lua"] = true,
	["lua/d3bot/sv_utilities.lua"] = true,
}

local aiOwned = {
	["lua/d3bot/sh_async.lua"] = true,
	["lua/d3bot/sv_config.lua"] = true,
	["lua/d3bot/sv_zs_worldcache.lua"] = true,
	["lua/d3bot/sv_zs_classtraits.lua"] = true,
	["lua/d3bot/sv_zs_director.lua"] = true,
	["lua/d3bot/sv_zs_utilities.lua"] = true,
	["lua/d3bot/sv_extend_player.lua"] = true,
	["lua/d3bot/sv_zs_bot_handler/node_metadata.lua"] = true,
	["lua/d3bot/sv_zs_bot_handler/supervisor.lua"] = true,
	["lua/d3bot/sv_zs_bot_handler/handle.lua"] = true,
	["lua/d3bot/sv_zs_bot_handler/basics.lua"] = true,
	["lua/d3bot/sv_zs_bot_handler/handlers/undead_fallback.lua"] = true,
	["lua/d3bot/sv_zs_bot_handler/handlers/undead_fleshcreeper.lua"] = true,
	["lua/d3bot/sv_zs_bot_handler/handlers/survivor_fallback.lua"] = true,
	["lua/d3bot/sv_zs_bot_handler/handlers/undead_headcrab.lua"] = true,
	["lua/d3bot/sv_zs_bot_handler/handlers/undead_crow.lua"] = true,
	["lua/d3bot/sv_zs_bot_handler/handlers/redeemer.lua"] = true,
}

local uiOwned = {
	["lua/d3bot/1_extraprop_sv.lua"] = true,
	["lua/d3bot/2_mapnavmeshui_sv.lua"] = true,
	["lua/d3bot/2_mapnavmeshui_cl.lua"] = true,
	["lua/d3bot/cl_convars.lua"] = true,
	["lua/d3bot/cl_ui.lua"] = true,
	["lua/d3bot/vgui/meshing_main.lua"] = true,
	["lua/d3bot/sv_debug.lua"] = true,
	["lua/d3bot/sv_names.lua"] = true,
	["lua/ulx/modules/sh/ulx_d3bot_module.lua"] = true,
	["lua/d3bot/sv_scenario_bench.lua"] = true,
}

local function resolveRepoPath(relLuaPath)
	local norm = relLuaPath:gsub("^/+", "")
	if not norm:match("^lua/") then
		if norm:match("^d3bot/") or norm:match("^autorun/") or norm:match("^ulx/") or norm:match("^zombiesurvival/") then
			norm = "lua/" .. norm
		else
			norm = "lua/d3bot/" .. norm
		end
	end
	if navOwned[norm] then return navDir .. "/" .. norm end
	if aiOwned[norm] then return aiDir .. "/" .. norm end
	if uiOwned[norm] then return uiDir .. "/" .. norm end
	return baseDir .. "/" .. norm
end

local includeDirStack = { "lua/d3bot/" }

function include(relPath)
	local clean = relPath:gsub("\\", "/")
	local candidate
	if clean:match("^d3bot/") or clean:match("^autorun/") or clean:match("^ulx/") then
		candidate = "lua/" .. clean
	else
		local curDir = includeDirStack[#includeDirStack] or "lua/d3bot/"
		candidate = curDir .. clean
	end
	while candidate:find("/[^/]+/%.%./") do
		candidate = candidate:gsub("/[^/]+/%.%./", "/")
	end
	local fullPath = resolveRepoPath(candidate)
	local f = io.open(fullPath, "rb")
	if not f and clean:find("^lua/") then
		fullPath = resolveRepoPath(clean)
		f = io.open(fullPath, "rb")
	end
	if not f then
		error("include failed: could not open " .. tostring(relPath) .. " (resolved: " .. tostring(fullPath) .. ")", 2)
	end
	f:close()

	local newDir = candidate:match("^(.*[/])") or "lua/d3bot/"
	table.insert(includeDirStack, newDir)
	local chunk, err = loadfile(fullPath)
	if not chunk then
		table.remove(includeDirStack)
		error("compile error in " .. fullPath .. ": " .. tostring(err), 2)
	end
	local ok, res = pcall(chunk)
	table.remove(includeDirStack)
	if not ok then
		error("runtime error in " .. fullPath .. ": " .. tostring(res), 2)
	end
	return res
end

local virtualDataFiles = {}
file = {
	Exists = function(p, gamePath)
		if gamePath == "DATA" then
			return virtualDataFiles[p] ~= nil
		end
		local full = resolveRepoPath("lua/" .. p)
		local f = io.open(full, "rb")
		if f then f:close(); return true end
		return false
	end,
	Read = function(p, gamePath)
		if gamePath == "DATA" then
			return virtualDataFiles[p]
		end
		local full = resolveRepoPath("lua/" .. p)
		local f = io.open(full, "rb")
		if not f then return nil end
		local c = f:read("*a")
		f:close()
		return c
	end,
	Write = function(p, content)
		virtualDataFiles[p] = content
	end,
	CreateDir = function() end,
	Find = function(pattern, gamePath)
		if pattern:find("handlers/%*%.lua") then
			return {
				"redeemer.lua",
				"survivor_fallback.lua",
				"undead_crow.lua",
				"undead_fallback.lua",
				"undead_fleshcreeper.lua",
				"undead_headcrab.lua",
			}, {}
		end
		return {}, {}
	end,
}

-- ============================================================================
-- 2. Boot DEbot via sh_boot.lua
-- ============================================================================

print("=== Booting DEbot in Pure-LuaJIT Test Harness ===")
local bootFn = include("d3bot/sh_boot.lua")
assertTrue(type(bootFn) == "function", "sh_boot.lua returns boot function")
bootFn("standalone", "d3bot/", nil)
assertTrue(type(D3bot) == "table", "D3bot global table initialized")
assertTrue(D3bot._Booted == true, "D3bot._Booted flag set")
assertTrue(type(D3bot.NetMsg) == "table", "D3bot.NetMsg table exported")
assertEq(D3bot.NetMsg.NAVMESH, "D3bot Map NavMesh", "D3bot.NetMsg.NAVMESH default")
assertTrue(D3bot.NetMsg.NAVMESH_DELTA ~= nil, "D3bot.NetMsg.NAVMESH_DELTA defined")
assertTrue(D3bot.NetMsg.DEBUG_PATH ~= nil, "D3bot.NetMsg.DEBUG_PATH defined")

-- Test hot-reload safety & embedded double-boot guard
local okReload, errReload = pcall(function()
	bootFn("standalone", "d3bot/", nil)
end)
assertTrue(okReload, "sh_boot.lua / azlib.lua is hot-reload safe: " .. tostring(errReload))

-- ============================================================================
-- 3. Test Indexed Binary Min-Heap (azlib.lua SortedQueue)
-- ============================================================================

print("=== Test 1: Indexed Binary Min-Heap (SortedQueue) ===")
do
	local cost = {}
	local q = D3bot.NewSortedQueue(function(a, b)
		return (cost[a] or math.huge) > (cost[b] or math.huge)
	end)

	cost["A"] = 50
	cost["B"] = 20
	cost["C"] = 40
	cost["D"] = 10
	cost["E"] = 30

	q:Enqueue("A")
	q:Enqueue("B")
	q:Enqueue("C")
	q:Enqueue("D")
	q:Enqueue("E")

	assertTrue(q:Contains("A"), "Queue contains A")
	assertTrue(not q:Contains("Z"), "Queue does not contain Z")

	-- Decrease cost of "A" from 50 -> 5 while already in the heap
	cost["A"] = 5
	q:DecreaseKey("A")

	-- Re-Enqueue "C" after decreasing its cost from 40 -> 15
	cost["C"] = 15
	q:Enqueue("C")

	assertEq(q:Dequeue(), "A", "Dequeue 1st after DecreaseKey (A=5)")
	assertEq(q:Dequeue(), "D", "Dequeue 2nd (D=10)")
	assertEq(q:Dequeue(), "C", "Dequeue 3rd after re-Enqueue (C=15)")
	assertEq(q:Dequeue(), "B", "Dequeue 4th (B=20)")
	assertEq(q:Dequeue(), "E", "Dequeue 5th (E=30)")
	assertEq(q:Dequeue(), nil, "Queue empty after 5 dequeues (no duplicates)")

	assertEq(D3bot.Color.Red.SixteenthAlpha.a, 16, "SixteenthAlpha has alpha 16")

	local rev = D3bot.From({ 10, 20, 30, 40, 50 }):Reverse().R
	assertEq(rev[1], 50, "Reverse()[1] == 50")
	assertEq(rev[2], 40, "Reverse()[2] == 40")
	assertEq(rev[5], 10, "Reverse()[5] == 10")
end

-- ============================================================================
-- 4. Test NavMesh (Monotonic IDs, SpatialHash vs Brute-Force, Clone, Merge, Deserialize)
-- ============================================================================

print("=== Test 2: NavMesh Data Structure & Spatial Hash ===")
do
	local nm = D3bot.NewNavMesh()
	local n1 = nm:NewNode()
	local n2 = nm:NewNode()
	local n3 = nm:NewNode()
	assertEq(n1.Id, 1, "First node ID is 1")
	assertEq(n2.Id, 2, "Second node ID is 2")
	assertEq(n3.Id, 3, "Third node ID is 3")

	n2:Remove()
	local n4 = nm:NewNode()
	assertTrue(n4 ~= n3, "NewNode after deletion does not return existing node n3")
	assertEq(n4.Id, 4, "Monotonic NextNodeId assigns ID 4 after deletion")

	-- Test GetClosestPointOnArea Z coordinate fix
	n1:SetParam("X", 100)
	n1:SetParam("Y", 100)
	n1:SetParam("Z", 50)
	n1:SetParam("AreaXMin", 50)
	n1:SetParam("AreaXMax", 150)
	n1:SetParam("AreaYMin", 50)
	n1:SetParam("AreaYMax", 150)
	local closestPt = n1:GetClosestPointOnArea(Vector(80, 120, 999))
	assertEq(closestPt.x, 80, "GetClosestPointOnArea X clamped")
	assertEq(closestPt.y, 120, "GetClosestPointOnArea Y clamped")
	assertEq(closestPt.z, 50, "GetClosestPointOnArea returns node's Z (50), not caller's Z (999)")

	-- Test Self-Merge guard
	local okSelfMerge = pcall(function()
		n1:MergeWithNode(n1)
	end)
	assertTrue(okSelfMerge and nm.NodeById[n1.Id] == n1, "Self-merge node:MergeWithNode(node) is a safe no-op")

	-- Test MergeWithNode link parameter preservation
	n3:SetParam("X", 200)
	n3:SetParam("Y", 100)
	n3:SetParam("Z", 50)
	n4:SetParam("X", 300)
	n4:SetParam("Y", 100)
	n4:SetParam("Z", 50)
	local link34 = nm:ForceGetLink(n3, n4)
	link34:SetParam("Cost", 75)
	link34:SetParam("Jumping", "Needed")
	n1:MergeWithNode(n3)
	local link14 = n1.LinkByLinkedNode[n4]
	assertTrue(link14 ~= nil, "Link transferred to n1 after merging n3 into n1")
	if link14 then
		assertEq(link14.Params.Cost, 75, "MergeWithNode preserved link Cost parameter")
		assertEq(link14.Params.Jumping, "Needed", "MergeWithNode preserved link Jumping parameter")
	end

	-- Test Spatial Hash vs Brute Force across 200 random nodes & 100 random queries
	local nmHash = D3bot.NewNavMesh()
	math.randomseed(12345)
	local allNodes = {}
	for i = 1, 200 do
		local nd = nmHash:NewNode()
		local x = math.random(-4000, 4000)
		local y = math.random(-4000, 4000)
		local z = math.random(-500, 500)
		nd:SetParam("X", x)
		nd:SetParam("Y", y)
		nd:SetParam("Z", z)
		if i % 2 == 0 then
			nd:SetParam("AreaXMin", x - math.random(20, 120))
			nd:SetParam("AreaXMax", x + math.random(20, 120))
			nd:SetParam("AreaYMin", y - math.random(20, 120))
			nd:SetParam("AreaYMax", y + math.random(20, 120))
		end
		table.insert(allNodes, nd)
	end

	local function bruteForceNearest(mesh, pos)
		local bestNode = nil
		local bestDistSqr = math.huge
		local px, py, pz = pos.x, pos.y, pos.z
		for _, node in pairs(mesh.NodeById) do
			local nx, ny, nz = node.Pos.x, node.Pos.y, node.Pos.z
			if node.HasArea then
				local p = node.Params
				nx = (px > p.AreaXMax and p.AreaXMax) or (px < p.AreaXMin and p.AreaXMin) or px
				ny = (py > p.AreaYMax and p.AreaYMax) or (py < p.AreaYMin and p.AreaYMin) or py
			end
			local dx, dy, dz = px - nx, py - ny, pz - nz
			local d2 = dx * dx + dy * dy + dz * dz
			if d2 < bestDistSqr then
				bestDistSqr = d2
				bestNode = node
			end
		end
		return bestNode, bestDistSqr
	end

	local mismatches = 0
	for q = 1, 100 do
		local qpos = Vector(math.random(-4500, 4500), math.random(-4500, 4500), math.random(-600, 600))
		local got = nmHash:GetNearestNodeOrNil(qpos)
		local expected, expectedD2 = bruteForceNearest(nmHash, qpos)
		if got ~= expected then
			local _, gotD2 = bruteForceNearest({ NodeById = { [1] = got } }, qpos)
			if math.abs(gotD2 - expectedD2) > 1e-4 then
				mismatches = mismatches + 1
			end
		end
	end
	assertEq(mismatches, 0, "SpatialHash GetNearestNodeOrNil matches brute-force 100/100 times")

	-- Move and delete some nodes, re-verify SpatialHash
	for i = 1, 30 do
		allNodes[i]:SetParam("X", math.random(-4000, 4000))
		allNodes[i]:SetParam("Y", math.random(-4000, 4000))
	end
	for i = 31, 50 do
		allNodes[i]:Remove()
	end
	local mismatchesAfterUpdate = 0
	for q = 1, 50 do
		local qpos = Vector(math.random(-4500, 4500), math.random(-4500, 4500), math.random(-600, 600))
		local got = nmHash:GetNearestNodeOrNil(qpos)
		local expected, expectedD2 = bruteForceNearest(nmHash, qpos)
		if got ~= expected then
			local _, gotD2 = bruteForceNearest({ NodeById = { [1] = got } }, qpos)
			if math.abs(gotD2 - expectedD2) > 1e-4 then
				mismatchesAfterUpdate = mismatchesAfterUpdate + 1
			end
		end
	end
	assertEq(mismatchesAfterUpdate, 0, "SpatialHash matches brute-force after moving & removing nodes")

	-- Test Clone() & Live vs Draft separation
	assertTrue(type(nm.Clone) == "function", "NavMesh:Clone() exists")
	nm:SetParam("ZPP", 5)
	local cloned = nm:Clone()
	assertTrue(cloned ~= nm, "Clone returns distinct navmesh table")
	assertEq(cloned.Params.ZPP, 5, "Clone copies map Params")
	assertTrue(cloned.NodeById[n1.Id] ~= nil and cloned.NodeById[n1.Id] ~= n1, "Clone deep-copies nodes")
	cloned:SetParam("ZPP", 99)
	assertEq(nm.Params.ZPP, 5, "Mutating clone Params does not mutate original")

	-- Test DeserializeNavMesh with blank lines and trailing newlines
	local rawSerialized = "\n\n1:X=10,Y=20,Z=30\r\n\r\n10:X=100,Y=200,Z=30\n1-10:Cost=15\n   \n"
	local okDeser, deserMesh = pcall(D3bot.DeserializeNavMesh, rawSerialized)
	assertTrue(okDeser and deserMesh ~= nil, "DeserializeNavMesh handles blank lines & trailing newlines without crashing")
	if okDeser and deserMesh then
		assertTrue(deserMesh.NodeById[1] ~= nil and deserMesh.NodeById[10] ~= nil, "Deserialized nodes 1 and 10")
		local nextNd = deserMesh:NewNode()
		assertTrue(nextNd.Id > 10, "NewNode() after DeserializeNavMesh assigns ID > max deserialized ID (10)")
	end

	-- Test LiveMapNavMesh vs DraftMapNavMesh separation
	assertTrue(D3bot.GetLiveMapNavMesh() ~= D3bot.GetDraftMapNavMesh(), "LiveMapNavMesh and DraftMapNavMesh are distinct objects")
end

-- ============================================================================
-- 5. Test Unified NavGraph, A* Pathfinding, and Reverse Dijkstra FlowField
-- ============================================================================

print("=== Test 3: NavGraph, A* Pathfinding & Reverse Dijkstra FlowField ===")
do
	assertTrue(type(D3bot.NavGraph) == "table", "D3bot.NavGraph exported")
	assertTrue(type(D3bot.FlowField) == "table", "D3bot.FlowField exported")

	local mesh = D3bot.NewNavMesh()
	local n1 = mesh:ForceGetNode(1); n1:SetParam("X", 0);   n1:SetParam("Y", 0);   n1:SetParam("Z", 0)
	local n2 = mesh:ForceGetNode(2); n2:SetParam("X", 10);  n2:SetParam("Y", 0);   n2:SetParam("Z", 0)
	local n3 = mesh:ForceGetNode(3); n3:SetParam("X", 100); n3:SetParam("Y", 0);   n3:SetParam("Z", 0)
	local n4 = mesh:ForceGetNode(4); n4:SetParam("X", 200); n4:SetParam("Y", 0);   n4:SetParam("Z", 0)
	local n5 = mesh:ForceGetNode(5); n5:SetParam("X", 300); n5:SetParam("Y", 0);   n5:SetParam("Z", 0)

	mesh:ForceGetLink(n1, n2)
	local l24 = mesh:ForceGetLink(n2, n4); l24:SetParam("Cost", 500)
	mesh:ForceGetLink(n1, n3)
	mesh:ForceGetLink(n3, n4)
	mesh:ForceGetLink(n4, n5)

	D3bot.LiveMapNavMesh = mesh
	D3bot.UsingSourceNav = false

	-- Test A* with nil/minimal abilities
	local path = D3bot.GetBestMeshPathOrNil(n1, n5, nil, nil, { Walk = true })
	assertTrue(path ~= nil and #path == 4, "A* finds optimal 4-node path with minimal abilities table")
	if path then
		assertEq(path[1], n1, "Path[1] == n1")
		assertEq(path[2], n3, "Path[2] == n3 (relaxed n4 via n3 instead of expensive n2)")
		assertEq(path[3], n4, "Path[3] == n4")
		assertEq(path[4], n5, "Path[4] == n5")
	end

	-- Test NavGraph unified interface on D3botNav
	assertEq(D3bot.NavGraph.IsSourceNav(), false, "NavGraph.IsSourceNav() is false for D3botNav")
	assertEq(D3bot.NavGraph.GetNodePos(n3), n3.Pos, "NavGraph.GetNodePos(n3)")
	assertEq(D3bot.NavGraph.GetNearestNode(Vector(295, 2, 0)), n5, "NavGraph.GetNearestNode finds n5")
	local ngPath = D3bot.NavGraph.FindPath(n1, n5, nil, nil, { Walk = true })
	assertTrue(ngPath ~= nil and #ngPath == 4 and ngPath[2] == n3, "NavGraph.FindPath works on D3botNav")

	-- Test Reverse Dijkstra FlowField with a mocked human at n5 and sigil at n1
	mockPlayers = {
		{
			IsValid = function() return true end,
			IsPlayer = function() return true end,
			Alive = function() return true end,
			Team = function() return TEAM_HUMAN end,
			IsBot = function() return false end,
			GetObserverMode = function() return OBS_MODE_NONE end,
			IsFlagSet = function() return false end,
			GetPos = function() return Vector(300, 0, 0) end,
		}
	}
	mockEntities = {
		{
			IsValid = function() return true end,
			GetClass = function() return "prop_obj_sigil" end,
			GetSigilCorrupted = function() return false end,
			GetPos = function() return Vector(0, 0, 0) end,
		}
	}
	D3bot.WorldCache.Invalidate()
	D3bot.FlowField.RebuildNow()

	assertNear(D3bot.FlowField.GetDistToHuman(n5), 0, 1e-2, "FlowField dist to human at n5 is 0")
	assertNear(D3bot.FlowField.GetDistToHuman(n4), 100, 1e-2, "FlowField dist to human at n4 is 100")
	assertNear(D3bot.FlowField.GetDistToHuman(n3), 200, 1e-2, "FlowField dist to human at n3 is 200")
	assertNear(D3bot.FlowField.GetDistToHuman(n1), 300, 1e-2, "FlowField dist to human at n1 is 300")
	assertEq(D3bot.FlowField.GetNearestHumanNode(n1), n5, "FlowField nearest human node from n1 is n5")

	assertNear(D3bot.FlowField.GetDistToSigil(n1), 0, 1e-2, "FlowField dist to sigil at n1 is 0")
	assertNear(D3bot.FlowField.GetDistToSigil(n5), 300, 1e-2, "FlowField dist to sigil at n5 is 300")

	-- Test Director.SelectSmartSpawn using FlowField
	table.insert(mockEntities, {
		IsValid = function() return true end,
		GetClass = function() return "info_player_undead" end,
		GetPos = function() return Vector(0, 0, 0) end, -- at n1 (dist 300)
	})
	table.insert(mockEntities, {
		IsValid = function() return true end,
		GetClass = function() return "info_player_undead" end,
		GetPos = function() return Vector(200, 0, 0) end, -- at n4 (dist 100)
	})
	D3bot.WorldCache.Invalidate()
	local origRandom = math.random
	math.random = function() return 0 end -- Top-3 weighted pick: deterministic roll selects the closest candidate
	local spEnt, spPos, spType, spDist = D3bot.Director.SelectSmartSpawn("Zombie", false, "attack_humans")
	math.random = origRandom
	assertTrue(spEnt ~= nil and spPos == Vector(200, 0, 0), "Director.SelectSmartSpawn picks closer spawn via O(1) FlowField")
	assertNear(spDist, 100, 1e-2, "Director.SelectSmartSpawn returns exact FlowField distance (100)")
end

-- ============================================================================
-- 6. Test Cooperative Budget-Capped Scheduler (sh_async.lua)
-- ============================================================================

print("=== Test 4: D3bot.Scheduler Time-Slicing & Async Compat ===")
do
	assertTrue(type(D3bot.Scheduler) == "table", "D3bot.Scheduler exported")
	assertTrue(type(D3bot.Async) == "table" and type(D3bot.Async.Run) == "function", "D3bot.Async.Run compat preserved")

	local steps = 0
	local finished = false
	D3bot.Scheduler.Run("test_job", function()
		for i = 1, 5 do
			steps = steps + 1
			mockSysTime = mockSysTime + 0.002
			D3bot.Scheduler.YieldIfOverBudget()
		end
		finished = true
	end)

	assertTrue(D3bot.Scheduler.IsRunning("test_job"), "test_job is running after registration")

	local ticks = 0
	while D3bot.Scheduler.IsRunning("test_job") and ticks < 20 do
		ticks = ticks + 1
		D3bot.Scheduler.Step()
	end
	assertTrue(finished, "Scheduled coroutine completed across multiple time-sliced ticks")
	assertEq(steps, 5, "Scheduled coroutine executed all 5 steps")
	assertTrue(ticks >= 2, "YieldIfOverBudget sliced work across multiple ticks (ticks=" .. tostring(ticks) .. ")")
end

-- ============================================================================
-- 7. Test 81-Class Trait Registry & Wave Unlock Without Double-Multiply
-- ============================================================================

print("=== Test 5: D3bot.ClassTraits 81-Class Wave Unlock & Deduplication ===")
do
	assertTrue(type(D3bot.ClassTraits) == "table", "D3bot.ClassTraits exported")

	local classNames81 = {
		"Zombie", "Ghoul", "Poison Zombie", "Wild Poison Zombie", "Fast Zombie",
		"Fast Zombie Slingshot", "Slingshot Zombie", "Wraith", "Tormented Wraith", "Bloated Zombie",
		"Gore Blaster Zombie", "Vile Monster", "Skeletal Walker", "Skeletal Crawler", "Shadow Lurker",
		"Flesh Creeper", "Flesh Beast", "Fast Headcrab", "Headcrab", "Poison Headcrab",
		"Bloodsucker", "Red Marrow", "Chem Zombie", "Chem Burster", "Shade",
		"Frost Shade", "Butcher", "Nightmare", "Ancient Nightmare", "Devourer",
		"Pukepus", "Bonemesh", "Giga Gore Child", "Giga Shadow Child", "Gore Child",
		"Shadow Child", "Crow", "Initial Dead", "Zombie Torso", "Fast Zombie Torso",
		"Skeletal Shambler", "Charger", "Lacerator", "Lacerator Charging", "Brute",
		"Revenant", "Frigid Revenant", "Frigid Ghoul", "Elder Ghoul", "Noxious Ghoul",
		"Cursed Ghoul", "Mummy", "Frost Mummy", "Chilled Ghoul", "Cryo Gas Zombie",
		"Tank", "Undertaker", "disguisezombie", "Painful Skeletons", "Zombine",
		"The Grave Digger", "Death", "Cool Wisp", "Titan3", "Iron Armor",
		"噩梦屠夫", "humantraitor", "Zombie Boss 1", "Zombie Boss 2", "Zombie Boss 3",
		"Super Zombie", "Mega Masher", "Bone Lord", "Wisp", "Dark Wisp",
		"Corrupted Hulk", "Acid Fiend", "Rotten Corpse", "Plague Bearer", "Howler",
		"Abomination"
	}
	assertEq(#classNames81, 81, "Test dataset has 81 zombie classes")

	GAMEMODE.ZombieClasses = {}
	for idx, name in ipairs(classNames81) do
		local isBoss = (name == "Shade" or name == "Frost Shade" or name == "Butcher" or name == "Nightmare"
			or name == "Ancient Nightmare" or name == "Pukepus" or name == "Bonemesh"
			or name == "Giga Gore Child" or name == "Giga Shadow Child" or name == "The Grave Digger"
			or name == "Death" or name == "Titan3" or name == "噩梦屠夫" or name:find("Boss") ~= nil)
		local waveReq = ((idx - 1) % 6) + 1
		if name == "Zombie" or name == "Ghoul" or name == "Flesh Creeper" or name == "Tank" or name == "Undertaker" or name == "disguisezombie" or name == "Zombine" then
			waveReq = 1
		elseif name == "Charger" or name == "Gore Blaster Zombie" or name == "Slingshot Zombie" or name == "Skeletal Crawler" then
			waveReq = 2
		end
		local tbl = {
			Index = idx,
			Name = name,
			Wave = waveReq,
			Boss = isBoss or nil,
			SWEP = "weapon_zs_" .. name:lower():gsub("%s+", ""),
			Hull = { Vector(-16, -16, 0), Vector(16, 16, 72) },
			HullDuck = { Vector(-16, -16, 0), Vector(16, 16, 36) },
		}
		GAMEMODE.ZombieClasses[idx] = tbl
		GAMEMODE.ZombieClasses[name] = tbl
	end

	GAMEMODE.GetWave = function() return 2 end
	GAMEMODE.GetNumberOfWaves = function() return 6 end
	D3bot.ClassTraits.Refresh()

	local unlocked = D3bot.ClassTraits.GetUnlockedRegularClasses()
	assertTrue(type(unlocked) == "table" and #unlocked > 0, "GetUnlockedRegularClasses returns non-empty list")

	local seenNames = {}
	local foundWave2Class = false
	for _, ct in ipairs(unlocked) do
		local cname = ct.Name
		assertTrue(not seenNames[cname], "No duplicate class in GetUnlockedRegularClasses: " .. tostring(cname))
		seenNames[cname] = true
		local w = ct.Wave or 0
		assertTrue(w <= 2, "Unlocked class at wave 2 has Wave <= 2: " .. tostring(cname))
		assertTrue(cname ~= "Crow" and cname ~= "Initial Dead", "Excluded Crow / Initial Dead")
		assertTrue(not ct.Boss, "Excluded Boss class: " .. tostring(cname))
		if w == 2 then
			foundWave2Class = true
		end
	end
	assertTrue(foundWave2Class, "Wave 2 classes ARE unlocked at Wave 2 (no double-multiply bug!)")

	-- Verify modular traits on special classes
	assertTrue(D3bot.ClassTraits.HasTrait("Frigid Ghoul", "ghoul_poison"), "Frigid Ghoul has ghoul_poison trait")
	assertTrue(D3bot.ClassTraits.HasTrait("Frost Shade", "shade_throw"), "Frost Shade has shade_throw trait")
	assertTrue(not D3bot.ClassTraits.HasTrait("Death", "shade_throw"), "Death does not have shade_throw trait")
	assertTrue(D3bot.ClassTraits.HasTrait("Death", "boss_special"), "Death has boss_special trait")
	assertTrue(D3bot.ClassTraits.HasTrait("Devourer", "devourer_grapple"), "Devourer has devourer_grapple trait")
	assertTrue(D3bot.ClassTraits.HasTrait("Giga Gore Child", "giga_baby_throw"), "Giga Gore Child has giga_baby_throw trait")
	assertTrue(D3bot.ClassTraits.HasTrait("Tank", "tank_rock"), "Tank has tank_rock trait")
	assertTrue(D3bot.ClassTraits.HasTrait("Undertaker", "undertaker_dart"), "Undertaker has undertaker_dart trait")
	assertTrue(D3bot.ClassTraits.HasTrait("Zombine", "zombine_grenade"), "Zombine has zombine_grenade trait")
	assertTrue(D3bot.ClassTraits.HasTrait("disguisezombie", "disguise"), "disguisezombie has disguise trait")
end

-- ============================================================================
-- 8. Test NeighbourNodeFalloff FIFO BFS & Nil Guard (sh_utilities.lua)
-- ============================================================================

print("=== Test 6: NeighbourNodeFalloff FIFO BFS ===")
do
	local existing = { dummy = 42 }
	local resNil = D3bot.NeighbourNodeFalloff(nil, 5, 100, 0.5, existing)
	assertEq(resNil.dummy, 42, "NeighbourNodeFalloff(nil, ..., existing) preserves passed-in nodes table")

	local nm = D3bot.NewNavMesh()
	local a = nm:ForceGetNode(1)
	local b = nm:ForceGetNode(2)
	local c = nm:ForceGetNode(3)
	nm:ForceGetLink(a, b)
	nm:ForceGetLink(b, c)
	nm:ForceGetLink(c, a)

	local falloffMap = D3bot.NeighbourNodeFalloff(a, 10, 100, 0.5, {})
	assertTrue((falloffMap[a] or 0) >= 100, "Start node 'a' keeps its initial value >= 100")
	assertNear(falloffMap[b], 50, 1e-2, "Neighbor 'b' gets 100 * 0.5 = 50")
	assertNear(falloffMap[c], 50, 1e-2, "Neighbor 'c' (1 hop from 'a' in FIFO BFS!) gets 100 * 0.5 = 50")
end

-- ============================================================================
-- 9. Test FleshCreeper Owner Matching & Backoff Behavior
-- ============================================================================

print("=== Test 7: FleshCreeper Nest Ownership & Backoff ===")
do
	local mockBot = {
		IsValid = function() return true end,
		IsPlayer = function() return true end,
		IsBot = function() return true end,
		Alive = function() return true end,
		Team = function() return TEAM_UNDEAD end,
		EntIndex = function() return 7 end,
		SteamID64 = function() return "90071996842377216" end,
		UniqueID = function() return "123456789" end,
		GetPos = function() return Vector(0, 0, 0) end,
		EyePos = function() return Vector(0, 0, 64) end,
		GetZombieClass = function() return 16 end,
		GetZombieClassTable = function() return GAMEMODE.ZombieClasses["Flesh Creeper"] end,
		GetActiveWeapon = function() return { Valid = true } end,
	}
	setmetatable(mockBot, { __index = FindMetaTable("Player") })
	mockBot:D3bot_InitializeOrReset()

	mockEntities = {
		{
			IsValid = function() return true end,
			GetClass = function() return "prop_creepernest" end,
			GetNestBuilt = function() return true end,
			GetNestOwner = function() return mockBot end,
			GetPos = function() return Vector(100, 0, 0) end,
		},
		{
			IsValid = function() return true end,
			GetClass = function() return "prop_creepernest" end,
			GetNestBuilt = function() return true end,
			OwnerUID = "90071996842377216",
			GetPos = function() return Vector(300, 0, 0) end,
		},
		{
			IsValid = function() return true end,
			GetClass = function() return "prop_creepernest" end,
			GetNestBuilt = function() return true end,
			OwnerUID = "123456789",
			GetPos = function() return Vector(500, 0, 0) end,
		},
	}
	D3bot.WorldCache.Invalidate()

	assertEq(D3bot.ZS.CountOwnBuiltNests(mockBot), 3, "CountOwnBuiltNests matches GetNestOwner(), SteamID64(), and UniqueID()")
	assertTrue(D3bot.ZS.HasAnyNests(mockBot), "HasAnyNests returns true for bot's nests")

	local fcHandler = D3bot.Handlers.Undead_Fleshcreeper
	assertTrue(fcHandler ~= nil, "Flesh Creeper handler registered in D3bot.Handlers")
	local attacker = {
		IsValid = function() return true end,
		IsPlayer = function() return true end,
		Team = function() return TEAM_HUMAN end,
		GetPos = function() return Vector(200, 0, 0) end,
	}
	local dmg = {
		GetAttacker = function() return attacker end,
		GetDamage = function() return 25 end,
	}
	fcHandler.OnTakeDamageFunction(mockBot, dmg)
	assertTrue(mockBot.D3bot_Mem.Volatile.BackoffPos ~= nil, "Flesh Creeper computes retreat BackoffPos when damaged")
	assertTrue((mockBot.D3bot_Mem.Volatile.BackoffUntil or 0) > CurTime(), "Flesh Creeper sets BackoffUntil timestamp")
end

-- ============================================================================
-- Test 8: Built-in Headless Mini Profiler (Self/Inclusive, Tail-Call & pcall)
-- ============================================================================
print("=== Test 8: Built-in Headless Mini Profiler ===")
do
	local prof = D3bot.MiniProfiler
	assertTrue(prof ~= nil, "D3bot.MiniProfiler module loaded")
	assertTrue(not prof.IsRunning(), "MiniProfiler starts idle")

	local function busyLeaf(n)
		mockSysTime = mockSysTime + 0.005 -- 5ms simulated work
		return n * 2
	end
	local function tailWrapper(n)
		mockSysTime = mockSysTime + 0.001 -- 1ms self work
		return busyLeaf(n)
	end
	local function parentCaller()
		mockSysTime = mockSysTime + 0.002 -- 2ms self work
		local a = busyLeaf(3)
		local b = tailWrapper(4)
		return a + b
	end
	local function throwingLeaf()
		mockSysTime = mockSysTime + 0.003
		error("boom")
	end
	local function protectedCaller()
		mockSysTime = mockSysTime + 0.001
		pcall(throwingLeaf)
	end

	local ok, err = prof.Start("unit_test")
	assertTrue(ok, "MiniProfiler.Start succeeds: " .. tostring(err))
	assertTrue(prof.IsRunning(), "MiniProfiler reports running")

	local ok2 = prof.Start("dup")
	assertTrue(not ok2, "MiniProfiler rejects overlapping Start")

	parentCaller()
	parentCaller()
	protectedCaller()

	local rep = prof.Stop()
	assertTrue(not prof.IsRunning(), "MiniProfiler idle after Stop")
	assertTrue(rep ~= nil, "MiniProfiler.Stop returns report table")
	assertEq(rep.tag, "unit_test", "Report preserves session tag")
	assertTrue(rep.uniqueFunctions >= 4, "Report captured profiled functions")
	assertTrue(rep.totalCalls >= 6, "Report captured call counts")
	assertTrue(#rep.topSelf >= 3, "topSelf populated")
	assertTrue(#rep.topInclusive >= 3, "topInclusive populated")
	assertTrue(#rep.topSpikes >= 3, "topSpikes populated")
	assertTrue(#rep.subsystems >= 1, "subsystems attribution populated")

	local byName = {}
	for _, r in ipairs(rep.topSelf) do
		byName[r.name] = r
	end
	assertTrue(byName["busyLeaf"] ~= nil, "busyLeaf present in report")
	assertTrue(byName["parentCaller"] ~= nil, "parentCaller present in report")
	assertEq(byName["busyLeaf"].calls, 4, "busyLeaf called 4 times (2 direct + 2 tail)")
	assertEq(byName["parentCaller"].calls, 2, "parentCaller called 2 times")
	assertTrue(byName["parentCaller"].inclusiveMs > byName["parentCaller"].selfMs,
		"parentCaller inclusiveMs exceeds selfMs (child time deducted cleanly)")
	assertTrue(byName["busyLeaf"].selfMs >= 19.0, "busyLeaf selfMs reflects 4 * 5ms = ~20ms")

	local md = prof.FormatMarkdown(rep, "##")
	assertTrue(md:find("Subsystem CPU Attribution", 1, true) ~= nil, "Markdown includes Subsystem table")
	assertTrue(md:find("Top Bottlenecks by Self Time", 1, true) ~= nil, "Markdown includes Self Time table")
	assertTrue(md:find("Top Single-Call Spikes", 1, true) ~= nil, "Markdown includes Single-Call Spikes table")

	-- Regression: 600 repeated root tail calls (like ulib hook.Call -> return GamemodeFunction)
	-- must NOT saturate MAX_STACK_DEPTH (512) or leak inter-tick sleep time into hook.Call!
	local function simGamemodeFn()
		mockSysTime = mockSysTime + 0.001 -- 1ms real work
		return 1
	end
	local function simHookCall()
		mockSysTime = mockSysTime + 0.0001 -- 0.1ms dispatch overhead
		return simGamemodeFn() -- tail call!
	end

	assertTrue(prof.Start("tail_stress"), "MiniProfiler starts for 600-iter tail-call stress test")
	for i = 1, 600 do
		simHookCall()
		mockSysTime = mockSysTime + 0.014 -- 14ms simulated idle gap between ticks
	end
	local rep2 = prof.Stop()
	local gmLine = debug.getinfo(simGamemodeFn, "S").linedefined
	local hookLine = debug.getinfo(simHookCall, "S").linedefined
	local byLine2 = {}
	for _, r in ipairs(rep2.topSelf) do
		byLine2[r.line] = r
	end
	local hookRec = byLine2[hookLine]
	local gmRec = byLine2[gmLine]
	assertTrue(hookRec ~= nil, "simHookCall tracked across 600 tail-call ticks")
	assertTrue(gmRec ~= nil, "simGamemodeFn tracked across 600 tail-call ticks")
	assertEq(hookRec.calls, 600, "simHookCall called 600 times")
	assertEq(gmRec.calls, 600, "simGamemodeFn called 600 times")
	-- 600 * 0.1ms = 60ms self time (must NOT absorb 600 * 14ms = 8400ms of idle sleep!)
	assertNear(hookRec.selfMs, 60.0, 2.0, "simHookCall selfMs is ~60ms (zero inter-tick sleep leak)")
	assertNear(gmRec.selfMs, 600.0, 2.0, "simGamemodeFn selfMs is ~600ms (zero stack saturation)")
	assertNear(hookRec.maxSingleMs, 0.1, 0.05, "simHookCall records exact ~0.1ms maxSingleMs")
	assertNear(gmRec.maxSingleMs, 1.0, 0.05, "simGamemodeFn records exact ~1.0ms maxSingleMs")
end

-- ============================================================================
-- Summary
-- ============================================================================

print(string.format("\n=== Test Summary: %d passed, %d failed ===", passed, failed))
if failed > 0 then
	os.exit(1)
end
