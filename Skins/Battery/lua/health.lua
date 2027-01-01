--- Details of the first battery, read from its driver (LuaJIT FFI).
--
-- The values come from the `IOCTL_BATTERY_*` requests, without administrator
-- rights and without running `powercfg`.
--
-- @module health
-- @author F4Jonatas
-- @license GPL v2.0 License
-- @see https://learn.microsoft.com/en-us/windows/win32/power/battery-information


local ffi = require( 'ffi' )
local bit = require( 'bit' )

ffi.cdef[[
	typedef struct {
		uint32_t Data1;
		uint16_t Data2, Data3;
		uint8_t  Data4[8];
	} BATTERY_GUID;

	typedef struct {
		uint32_t     cbSize;
		BATTERY_GUID InterfaceClassGuid;
		uint32_t     Flags;
		uintptr_t    Reserved;
	} BATTERY_INTERFACE;

	typedef struct {
		uint32_t BatteryTag;
		int32_t  InformationLevel;
		int32_t  AtRate;
	} BATTERY_QUERY;

	typedef struct {
		uint32_t Capabilities;
		uint8_t  Technology;
		uint8_t  Reserved[3];
		char     Chemistry[4];
		uint32_t DesignedCapacity;
		uint32_t FullChargedCapacity;
		uint32_t DefaultAlert1;
		uint32_t DefaultAlert2;
		uint32_t CriticalBias;
		uint32_t CycleCount;
	} BATTERY_INFO;

	typedef struct {
		uint32_t BatteryTag, Timeout, PowerState, LowCapacity, HighCapacity;
	} BATTERY_WAIT;

	typedef struct {
		uint32_t PowerState, Capacity, Voltage;
		int32_t  Rate;
	} BATTERY_STATE;

	void *SetupDiGetClassDevsW( const BATTERY_GUID *guid, const wchar_t *enumerator, void *parent, uint32_t flags );
	int   SetupDiEnumDeviceInterfaces( void *set, void *device, const BATTERY_GUID *guid, uint32_t index, BATTERY_INTERFACE *data );
	int   SetupDiGetDeviceInterfaceDetailW( void *set, BATTERY_INTERFACE *data, void *detail, uint32_t size, uint32_t *required, void *device );
	int   SetupDiDestroyDeviceInfoList( void *set );

	void *CreateFileW( const wchar_t *path, uint32_t access, uint32_t share, void *security, uint32_t creation, uint32_t flags, void *model );
	int   DeviceIoControl( void *file, uint32_t code, void *input, uint32_t inputSize, void *output, uint32_t outputSize, uint32_t *returned, void *overlapped );
	int   CloseHandle( void *handle );

	int WideCharToMultiByte( unsigned int codePage, unsigned long flags, const wchar_t *wide, int wideSize, char *text, int textSize, const char *fallback, int *used );
]]

local setupapi = ffi.load( 'setupapi' )
local kernel32 = ffi.load( 'kernel32' )


-- GUID_DEVICE_BATTERY
local BATTERY_CLASS = ffi.new( 'BATTERY_GUID', {
	0x72631E54, 0x78A4, 0x11D0, { 0xBC, 0xF7, 0x00, 0xAA, 0x00, 0xB7, 0xB3, 0x2A }
})

local DIGCF_PRESENT         = 0x02
local DIGCF_DEVICEINTERFACE = 0x10

local QUERY_TAG         = 0x294040
local QUERY_INFORMATION = 0x294044
local QUERY_STATUS      = 0x29404C

local LEVEL_INFORMATION  = 0
local LEVEL_TEMPERATURE  = 2
local LEVEL_DEVICE_NAME  = 4
local LEVEL_MANUFACTURER = 6

local RELATIVE_CAPACITY = 0x40000000
local UNKNOWN           = 0xFFFFFFFF
local UNKNOWN_RATE      = -2147483648

local INVALID_HANDLE = ffi.cast( 'void *', -1 )


local function request( file, code, input, output, size )
	local returned = ffi.new( 'uint32_t[1]' )

	local ok = kernel32.DeviceIoControl( file, code, input, ffi.sizeof( input ), output, size or ffi.sizeof( output ), returned, nil )

	return ok ~= 0
end


local function query( file, tag, level, output, size )
	local input = ffi.new( 'BATTERY_QUERY', { tag, level, 0 })

	return request( file, QUERY_INFORMATION, input, output, size )
end


local function text( file, tag, level )
	local wide = ffi.new( 'wchar_t[128]' )

	-- the last character stays zero
	if not query( file, tag, level, wide, ffi.sizeof( wide ) - 2 ) then
		return nil
	end

	local utf8 = ffi.new( 'char[512]' )

	if kernel32.WideCharToMultiByte( 65001, 0, wide, -1, utf8, 512, nil, nil ) == 0 then
		return nil
	end

	local value = ffi.string( utf8 ):match( '^%s*(.-)%s*$' )

	return value ~= '' and value or nil
end


-- Path of the first battery, inside the buffer that is returned with it
local function devicePath()
	local set = setupapi.SetupDiGetClassDevsW( BATTERY_CLASS, nil, nil, DIGCF_PRESENT + DIGCF_DEVICEINTERFACE )

	if set == INVALID_HANDLE then
		return nil
	end

	local data = ffi.new( 'BATTERY_INTERFACE' )
	data.cbSize = ffi.sizeof( data )

	local path, buffer

	if setupapi.SetupDiEnumDeviceInterfaces( set, nil, BATTERY_CLASS, 0, data ) ~= 0 then
		buffer = ffi.new( 'uint8_t[2048]' )

		-- cbSize of SP_DEVICE_INTERFACE_DETAIL_DATA_W
		ffi.cast( 'uint32_t *', buffer )[0] = ffi.abi( '64bit' ) and 8 or 6

		if setupapi.SetupDiGetDeviceInterfaceDetailW( set, data, buffer, 2048, nil, nil ) ~= 0 then
			path = ffi.cast( 'wchar_t *', buffer + 4 )
		end
	end

	setupapi.SetupDiDestroyDeviceInfoList( set )

	return path, buffer
end


local function read( file )
	local wait = ffi.new( 'uint32_t[1]', 0 )
	local tag  = ffi.new( 'uint32_t[1]' )

	if not request( file, QUERY_TAG, wait, tag ) or tag[0] == 0 then
		return nil
	end

	local result = {}
	local info   = ffi.new( 'BATTERY_INFO' )

	if query( file, tag[0], LEVEL_INFORMATION, info ) then
		result.chemistry = ffi.string( info.Chemistry, 4 ):match( '^%Z*' )
		result.cycles    = info.CycleCount > 0 and info.CycleCount or nil

		-- relative capacities are not in mWh
		if bit.band( info.Capabilities, RELATIVE_CAPACITY ) == 0 and info.DesignedCapacity > 0 then
			result.design = info.DesignedCapacity
			result.full   = info.FullChargedCapacity
		end
	end

	local state  = ffi.new( 'BATTERY_STATE' )
	local status = ffi.new( 'BATTERY_WAIT', { tag[0], 0, 0, 0, 0 })

	if request( file, QUERY_STATUS, status, state ) then
		result.voltage = state.Voltage ~= UNKNOWN and state.Voltage or nil
		result.rate    = state.Rate ~= UNKNOWN_RATE and state.Rate or nil
	end

	-- tenths of kelvin, most laptops do not report it
	local temperature = ffi.new( 'uint32_t[1]' )

	if query( file, tag[0], LEVEL_TEMPERATURE, temperature ) and temperature[0] > 0 then
		result.temperature = temperature[0] / 10 - 273.15
	end

	result.name         = text( file, tag[0], LEVEL_DEVICE_NAME )
	result.manufacturer = text( file, tag[0], LEVEL_MANUFACTURER )

	return result
end



--- Read the details of the battery.
--
-- @return (table|nil) `design` and `full` in mWh, `cycles`, `voltage` in mV,
--   `rate` in mW (positive while charging), `temperature` in Celsius,
--   `chemistry`, `name` and `manufacturer`. A value the battery does not report
--   is `nil`, and so is the whole result without a battery.
--
-- @usage local info = health()
return function()
	local path, buffer = devicePath()

	if not path then
		return nil
	end

	-- read and write access, shared, existing device
	local file = kernel32.CreateFileW( path, 0xC0000000, 3, nil, 3, 0x80, nil )

	if file == INVALID_HANDLE then
		return nil
	end

	local ok, result = pcall( read, file )

	kernel32.CloseHandle( file )

	return ok and result or nil
end
