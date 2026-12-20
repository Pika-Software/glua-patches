---@diagnostic disable: duplicate-set-field, lowercase-global
if glua_patches ~= nil then return end

---@class glua_patches
glua_patches = glua_patches or {}
glua_patches.Version = "1.21.0"

local table = table
local coroutine = coroutine

---@diagnostic disable: duplicate-set-field
local debug_getmetatable = debug.getmetatable or getmetatable
local FindMetaTable = FindMetaTable

local math = math
local math_floor = math.floor
local math_random = math.random
local math_min, math_max = math.min, math.max

local pairs = pairs
local CurTime = CurTime

MENU = MENU_DLL == true
CLIENT = CLIENT == true and not MENU
SERVER = SERVER == true and not MENU

---@param tbl table
function table.Empty( tbl )
    for key in pairs( tbl ) do
        tbl[ key ] = nil
    end
end

---@param value number
---@param min number
---@param max number
---@return number
function math.Clamp( value, min, max )
    return math_min( math_max( value, min ), max )
end

do

    local system = system

    do

        local is_linux = system.IsLinux()

        function system.IsLinux()
            return is_linux
        end

    end

    do

        local is_osx = system.IsOSX()

        function system.IsOSX()
            return is_osx
        end

    end

    do

        local is_windows = system.IsWindows()

        function system.IsWindows()
            return is_windows
        end

    end

    do

        local system_BatteryPower = system.BatteryPower
        local battery_power = system_BatteryPower()

        ---@return number
        function system.BatteryPower()
            ---@diagnostic disable-next-line: return-type-mismatch
            return battery_power
        end

        timer.Create( "glua.Patches - system.BatteryPower", 1, 0, function()
            battery_power = system_BatteryPower()
        end )

    end

    do

        local system_HasFocus = system.HasFocus
        local has_focus = system_HasFocus()

        ---@return boolean
        function system.HasFocus()
            return has_focus
        end

        timer.Create( "glua.Patches - system.HasFocus", 0.05, 0, function()
            has_focus = system_HasFocus()
        end )

    end

end

do

    ---@type table<number, number>
    local cache = {}

    setmetatable( cache, {
        __index = function( self, power )
            local value = 10 ^ power
            self[ power ] = value
            return value
        end
    } )

    ---@param value number
    ---@param decimals number
    ---@return number
    function math.Round( value, decimals )
        if decimals then
            local mult = cache[ decimals ]
            return math_floor( value * mult + 0.5 ) / mult
        end

        return math_floor( value + 0.5 )
    end

end

---@param tbl table
---@return table
function table.Shuffle( tbl )
    local length = #tbl
    for i = length, 2, -1 do
        local j = math_random( 1, i )
        tbl[ i ], tbl[ j ] = tbl[ j ], tbl[ i ]
    end

    return tbl
end

---@param tbl table
---@return any, any
function table.Random( tbl )
    local count = 0

    for _ in pairs( tbl ) do
        count = count + 1
    end

    if count == 0 then
        return nil, nil
    end

    local i = math_random( 1, count )

    for key, value in pairs( tbl ) do
        if i == 1 then
            return value, key
        else
            i = i - 1
        end
    end
end

do

    local coroutine_yield = coroutine.yield

    ---@param seconds number
    function coroutine.wait( seconds )
        local end_time = CurTime() + seconds
        while true do
            if end_time < CurTime() then return end

            coroutine_yield()
        end
    end

end

do

    local GetConVar_Internal = GetConVar_Internal

    ---@type table<string, ConVar>
    local cache = {}

    setmetatable( cache, {
        __index = function( self, name )
            local value = GetConVar_Internal( name )
            if value == nil then return nil end

            self[ name ] = value
            return value
        end
    } )

    ---@param name string
    ---@return ConVar | nil
    function GetConVar( name )
        return cache[ name ]
    end

end

do

    ---@param low number
    ---@param high number
    ---@return number
    local function math_Rand( low, high )
        return low + (high - low) * math_random()
    end

    math.Rand = math_Rand

    do

        ---@type fun( x: number, y: number, z: number ): Vector
        ---@diagnostic disable-next-line: assign-type-mismatch
        local Vector = Vector

        ---@param min number
        ---@param max number
        ---@return Vector
        function VectorRand( min, max )
            min, max = min or -1, max or 1
            return Vector( math_Rand( min, max ), math_Rand( min, max ), math_Rand( min, max ) )
        end

    end

    do

        ---@type fun( p: number, y: number, r: number ): Angle
        ---@diagnostic disable-next-line: assign-type-mismatch
        local Angle = Angle

        ---@param min number
        ---@param max number
        ---@return Angle
        function AngleRand( min, max )
            return Angle( math_Rand( min or -90, max or 90 ), math_Rand( min or -180, max or 180 ),
                math_Rand( min or -180, max or 180 ) )
        end

    end

end

do

    local tonumber = tonumber
    local string_byte = string.byte
    local string_match = string.match
    local string_format = string.format

    local size = 0
    local to64, from64 = {}, {}

    ---@param steamid string
    ---@param id64 string
    local function remember( steamid, id64 )
        if size == 1024 then
            to64, from64 = {}, {}
            size = 0
        end

        to64[ steamid ], from64[ id64 ] = id64, steamid
        size = size + 1
    end

    -- Public individual SteamIDs have a fixed high word. Split its contribution
    -- into decimal chunks before adding the low word to preserve every bit.
    local base = 0x01100001 * 4294967296
    local upper = math_floor( base / 1e9 )
    local remainder = base - (upper * 1e9)

    ---@param steamid string
    ---@return string
    function util.SteamIDTo64( steamid )
        local cached = to64[ steamid ]
        if cached then
            return cached
        end

        local universe, parity, digits, stop = string_match( steamid, "^STEAM_([0-5]):([01]):(%d+)()" )
        local account = tonumber( digits )

        if account and account <= 2147483647 then
            local sum = remainder + (account * 2) + tonumber( parity )

            local carry = math_floor( sum / 1e9 )
            local id64 = string_format( "%d%09d", upper + carry, sum - (carry * 1e9) )

            -- Aliases, leading zeroes and trailing text must never become reverse results.
            if universe == "0" and stop == (#steamid + 1) and (#digits == 1 or string_byte( digits, 1, 1 ) ~= 0x30 --[[ 0 ]]) then
                remember( steamid, id64 )
            end

            return id64
        end

        return "0"
    end

    ---@param id64 string
    ---@return string
    function util.SteamIDFrom64( id64 )
        local cached = from64[ id64 ]
        if cached then
            return cached
        end

        -- Only the last 12 decimal digits vary across the 32-bit account range.
        local suffix = string_match( id64, "^76561(%d+)" )
        if suffix and #suffix == 12 then
            local account = tonumber( suffix ) - 197960265728
            if account >= 0 and account <= 4294967295 then
                local steamid = string_format( "STEAM_0:%d:%d", account % 2, math_floor( account / 2 ) )
                if #id64 == 17 then remember( steamid, id64 ) end

                return steamid
            end
        end

        return "STEAM_0:0:0"
    end

end

do

    ---@class Angle
    local ANGLE = FindMetaTable( "Angle" )

    ---@param value any
    ---@return boolean
    function isangle( value )
        return debug_getmetatable( value ) == ANGLE
    end

end

do

    ---@class Vector
    local VECTOR = FindMetaTable( "Vector" )

    ---@param value any
    ---@return boolean
    function isvector( value )
        return debug_getmetatable( value ) == VECTOR
    end

end

do

    ---@class VMatrix
    local VMATRIX = FindMetaTable( "VMatrix" )

    ---@param value any
    ---@return boolean
    function ismatrix( value )
        return debug_getmetatable( value ) == VMATRIX
    end

end
