

-- @see https://learn.microsoft.com/en-us/windows/win32/api/winbase/ns-winbase-system_power_status
-- @see https://learn.microsoft.com/en-us/windows/win32/api/powerbase/nf-powerbase-callntpowerinformation


local ffi = require( 'ffi' )

ffi.cdef[[
	typedef unsigned char  BYTE;
	typedef unsigned long  DWORD;
	typedef int            BOOL;

	typedef struct {
		BYTE  ACLineStatus;
		BYTE  BatteryFlag;
		BYTE  BatteryLifePercent;
		BYTE  SystemStatusFlag;
		DWORD BatteryLifeTime;
		DWORD BatteryFullLifeTime;
	} SYSTEM_POWER_STATUS;

	typedef struct {
		BYTE  AcOnLine;
		BYTE  BatteryPresent;
		BYTE  Charging;
		BYTE  Discharging;
		BYTE  Spare1[3];
		BYTE  Tag;
		DWORD MaxCapacity;
		DWORD RemainingCapacity;
		long  Rate; // mW, positive while charging
		DWORD EstimatedTime;
		DWORD DefaultAlert1;
		DWORD DefaultAlert2;
	} SYSTEM_BATTERY_STATE;

	BOOL GetSystemPowerStatus( SYSTEM_POWER_STATUS *lpSystemPowerStatus );

	long CallNtPowerInformation(
		int   InformationLevel,
		void *InputBuffer,
		DWORD InputBufferLength,
		void *OutputBuffer,
		DWORD OutputBufferLength
	);
]]

local kernel32 = ffi.load( 'kernel32' )
local powrprof = ffi.load( 'powrprof' )
local status   = ffi.new( 'SYSTEM_POWER_STATUS' )
local state    = ffi.new( 'SYSTEM_BATTERY_STATE' )

local SYSTEM_BATTERY_STATE_LEVEL = 5
local UNKNOWN_TIME = 0xFFFFFFFF


-- Seconds until the battery is full, at the present charge rate
local function timeToFull()
	local result = powrprof.CallNtPowerInformation( SYSTEM_BATTERY_STATE_LEVEL, nil, 0, state, ffi.sizeof( state ))

	if result ~= 0 or state.Charging == 0 or state.Rate <= 0 then
		return UNKNOWN_TIME
	end

	local missing = math.max( 0, tonumber( state.MaxCapacity ) - tonumber( state.RemainingCapacity ))

	return math.floor( missing / tonumber( state.Rate ) * 3600 )
end


local M = {}


local function read()
	kernel32.GetSystemPowerStatus( status )
	M.TimeToFull = timeToFull()
end


read()



-- Fields of `SYSTEM_POWER_STATUS`, plus `TimeToFull` in seconds
return setmetatable( M, {
	__index = function( self, key )
		return status[ key ]
	end,


	__call = function( self )
		read()
		return self
	end
})
