--- Devices that report a battery level (LuaJIT FFI).
--
-- Bluetooth devices come from a device property that Windows fills in but does
-- not document, and game controllers from XInput. The battery of the computer
-- is in the `battery` module.
--
-- @module peripherals
-- @author F4Jonatas
-- @license GPL v2.0 License
-- @see https://learn.microsoft.com/en-us/windows/win32/api/setupapi/nf-setupapi-setupdigetdevicepropertyw


local ffi = require( 'ffi' )
require( 'string.utf8' )

ffi.cdef[[
	typedef struct {
		uint32_t Data1;
		uint16_t Data2, Data3;
		uint8_t  Data4[8];
	} PERIPHERAL_GUID;

	typedef struct {
		PERIPHERAL_GUID fmtid;
		uint32_t        pid;
	} PERIPHERAL_KEY;

	typedef struct {
		uint32_t        cbSize;
		PERIPHERAL_GUID ClassGuid;
		uint32_t        DevInst;
		uintptr_t       Reserved;
	} PERIPHERAL_DEVICE;

	typedef struct {
		uint8_t BatteryType, BatteryLevel;
	} XINPUT_BATTERY_INFORMATION;

	void *SetupDiGetClassDevsW( const void *guid, const wchar_t *enumerator, void *parent, uint32_t flags );
	int   SetupDiEnumDeviceInfo( void *set, uint32_t index, PERIPHERAL_DEVICE *data );
	int   SetupDiGetDevicePropertyW( void *set, PERIPHERAL_DEVICE *data, const PERIPHERAL_KEY *key, uint32_t *type, void *buffer, uint32_t size, uint32_t *required, uint32_t flags );
	int   SetupDiDestroyDeviceInfoList( void *set );

	unsigned long XInputGetBatteryInformation( unsigned long user, uint8_t deviceType, XINPUT_BATTERY_INFORMATION *info );
]]

local setupapi = ffi.load( 'setupapi' )
local hasXInput, xinput = pcall( ffi.load, 'xinput1_4' )


local DIGCF_PRESENT    = 0x02
local DIGCF_ALLCLASSES = 0x04

local INVALID_HANDLE = ffi.cast( 'void *', -1 )


local function key( data1, data2, data3, data4, pid )
	return ffi.new( 'PERIPHERAL_KEY', {{ data1, data2, data3, data4 }, pid })
end


local KEY_BATTERY   = key( 0x104EA319, 0x6EE2, 0x4701, { 0xBD, 0x47, 0x8D, 0xDB, 0xF4, 0x25, 0xBB, 0xE5 }, 2 )
local KEY_CONNECTED = key( 0x83DA6326, 0x97A6, 0x4088, { 0x94, 0x53, 0xA1, 0x92, 0x3F, 0x57, 0x3B, 0x29 }, 15 )
local KEY_CONTAINER = key( 0x8C7ED206, 0x3F8A, 0x4827, { 0xB3, 0xAB, 0xAE, 0x9E, 0x1F, 0xAE, 0xFC, 0x6C }, 2 )
local KEY_NAME      = key( 0xA45C254E, 0xDF1C, 0x4EFD, { 0x80, 0x20, 0x67, 0xD1, 0x46, 0xA8, 0x50, 0xE0 }, 14 )
local KEY_DESCRIPTION = key( 0xA45C254E, 0xDF1C, 0x4EFD, { 0x80, 0x20, 0x67, 0xD1, 0x46, 0xA8, 0x50, 0xE0 }, 2 )

-- profile names that Windows adds to the name of a Bluetooth device
local SUFFIXES = { ' Hands%-Free AG$', ' Hands%-Free$', ' Avrcp Transport$' }

-- icon of a device, guessed from its name
local KINDS = {
	{ 'mouse',     { 'mouse' }},
	{ 'keyboard',  { 'keyboard', 'teclado' }},
	{ 'headphone', { 'buds', 'airpods', 'head', 'fone', 'wh%-', 'wf%-', 'jbl' }},
	{ 'phone',     { 'phone', 'galaxy', 'redmi', 'xiaomi', 'pixel', 'moto' }}
}

-- XInput only reports four levels
local LEVELS = {
	[0] = { 5,   'Empty'  },
	[1] = { 33,  'Low'    },
	[2] = { 66,  'Medium' },
	[3] = { 100, 'Full'   }
}


local buffer = ffi.new( 'uint8_t[1024]' )
local typeOf = ffi.new( 'uint32_t[1]' )


-- Leaves the value in `buffer`
local function property( set, device, name )
	-- the type is not optional, and the last two bytes stay zero for the strings
	return setupapi.SetupDiGetDevicePropertyW( set, device, name, typeOf, buffer, 1022, nil, 0 ) ~= 0
end


local function kindOf( name )
	local lower = name:lower()

	for _, kind in ipairs( KINDS ) do
		for _, pattern in ipairs( kind[2] ) do
			if lower:find( pattern ) then
				return kind[1]
			end
		end
	end

	return 'bluetooth'
end


local function readName( set, device )
	ffi.fill( buffer, 1024 )

	if not property( set, device, KEY_NAME ) and not property( set, device, KEY_DESCRIPTION ) then
		return 'Bluetooth device'
	end

	local name = string.mbs( ffi.cast( 'wchar_t *', buffer ))

	for _, suffix in ipairs( SUFFIXES ) do
		name = name:gsub( suffix, '' )
	end

	return name
end


-- Every present device node with a battery level, and whether each device is
-- connected: `false` only when none of its nodes is
local function scan( set )
	local device = ffi.new( 'PERIPHERAL_DEVICE' )
	device.cbSize = ffi.sizeof( device )

	local found, connected = {}, {}
	local index = 0

	while setupapi.SetupDiEnumDeviceInfo( set, index, device ) ~= 0 do
		index = index + 1

		local container = property( set, device, KEY_CONTAINER ) and ffi.string( buffer, 16 ) or index

		if property( set, device, KEY_CONNECTED ) then
			connected[ container ] = connected[ container ] or buffer[0] ~= 0
		end

		if property( set, device, KEY_BATTERY ) and buffer[0] <= 100 then
			local level = buffer[0]
			local name  = readName( set, device )

			found[ #found + 1 ] = { name = name, level = level, kind = kindOf( name ), container = container }
		end
	end

	return found, connected
end


local function bluetooth( list )
	local set = setupapi.SetupDiGetClassDevsW( nil, nil, nil, DIGCF_PRESENT + DIGCF_ALLCLASSES )

	if set == INVALID_HANDLE then
		return false
	end

	local ok, found, connected = pcall( scan, set )

	setupapi.SetupDiDestroyDeviceInfoList( set )

	if not ok then
		print.warn( 'Battery: the devices were not read: '.. tostring( found ))
		return false
	end

	-- a device has one node for each profile
	local listed = {}

	for _, item in ipairs( found ) do
		if connected[ item.container ] ~= false and not listed[ item.container ] then
			listed[ item.container ] = true
			list[ #list + 1 ] = item
		end
	end

	return true
end


local function controllers( list )
	if not hasXInput then
		return
	end

	local info = ffi.new( 'XINPUT_BATTERY_INFORMATION' )

	for user = 0, 3 do
		-- 0 is the battery of the gamepad, types 2 and 3 are batteries
		if xinput.XInputGetBatteryInformation( user, 0, info ) == 0 and ( info.BatteryType == 2 or info.BatteryType == 3 ) then
			local level = LEVELS[ info.BatteryLevel ]

			if level then
				list[ #list + 1 ] = {
					name  = 'Controller '.. ( user + 1 ),
					level = level[1],
					text  = level[2],
					kind  = 'gamepad'
				}
			end
		end
	end
end



--- Devices connected now that report a battery level.
--
-- @return (table) List of `{ name, level, kind, text }`. `level` goes from 0 to
--   100, `text` replaces it when the device only reports steps.
-- @return (boolean) `false` when the Bluetooth devices could not be read.
--
-- @usage local list, ok = peripherals()
return function()
	local list = {}
	local ok = bluetooth( list )

	controllers( list )

	return list, ok
end
