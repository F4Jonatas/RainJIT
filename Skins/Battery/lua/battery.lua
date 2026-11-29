

-- @see https://learn.microsoft.com/en-us/windows/win32/api/winbase/ns-winbase-system_power_status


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

	BOOL GetSystemPowerStatus( SYSTEM_POWER_STATUS *lpSystemPowerStatus );
]]

local kernel32 = ffi.load( 'kernel32' )
local status = ffi.new( 'SYSTEM_POWER_STATUS' )

kernel32.GetSystemPowerStatus( status )



return setmetatable({}, {
	__index = function( self, key )
		return status[ key ]
	end,


	__call = function( self )
		kernel32.GetSystemPowerStatus( status )
		return self
	end
})
