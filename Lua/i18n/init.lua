-- cSpell:ignoreRegExp cdef|Jonatas|Tchau|myproject|Metatable|uplrules|kikito


--- Lightweight internationalization helper.
--
-- This module detects the user's UI language on Windows and loads the matching
-- locale dictionary. It provides a callable interface to translate strings,
-- choose plural forms and replace named values.
--
-- The module expects locale files to follow this pattern:
--   locales.<locale>.lua
--
-- Example:
--   locales.fr-fr
--   locales.pt-br
--
-- Each locale file must return a table where keys are source strings and values
-- are translated strings, or plural forms keyed by the source `other` form.
--
-- Example dictionary file:
--   return {
--     ["Hello"] = "Olá",
--     ["%{count} days"] = { one = "%{count} dia", other = "%{count} dias" }
--   }
--
-- Windows gives the locale code of the user's UI language, such as `pt-BR`, and
-- the plural rules of each locale, through ICU.
--
-- The plural forms and the `%{name}` values are inspired by i18n.lua of
-- Enrique García Cota, https://github.com/kikito/i18n.lua
--
-- @module i18n
-- @author F4Jonatas
-- @license GPL v2.0 License
-- @release 1.3.7



local ffi = require( 'ffi' )



--- FFI bindings to required Win32 and ICU functions.
-- `GetUserDefaultUILanguage` retrieves the current user's UI language ID.
-- `GetLocaleInfoA` reads information about a language ID.
-- The `uplrules` functions of `icu.dll` give the plural category of a number.
ffi.cdef[[

	// Returns the user's default UI language identifier.
	unsigned short __stdcall GetUserDefaultUILanguage(void);

	// Writes the requested information of a locale into `data`.
	int __stdcall GetLocaleInfoA(unsigned long locale, unsigned long type, char *data, int size);

	// Plural rules of a locale.
	void *uplrules_open(const char *locale, int *status);
	int uplrules_select(const void *rules, double number, uint16_t *keyword, int capacity, int *status);
	void uplrules_close(void *rules);
]]

-- Locale name, such as `pt-BR`.
local LOCALE_SNAME = 0x5C

-- Maximum length of a locale name, terminator included.
local LOCALE_NAME_MAX_LENGTH = 85

-- Room for the longest plural category, terminator included.
local KEYWORD_MAX_LENGTH = 8



-- `icu.dll`, loaded on the first plural. `false` when Windows does not have it.
local icu

-- Plural rules already opened, by locale.
local rules = {}



--- Gets the plural category of a number.
-- Windows older than 10 version 1903 has no `icu.dll`: 1 is `one` and every
-- other number is `other`.
--
-- @param (number) count - Number to classify.
-- @param (string) locale - Locale code, such as `pt-br`.
-- @return (string) `zero`, `one`, `two`, `few`, `many` or `other`.
local function category( count, locale )
	if icu == nil then
		local ok, library = pcall( ffi.load, 'icu' )
		icu = ok and library or false
	end

	if icu then
		local status = ffi.new( 'int[1]' )

		if not rules[ locale ] then
			local opened = icu.uplrules_open( locale, status )

			if status[0] <= 0 then
				rules[ locale ] = ffi.gc( opened, icu.uplrules_close )
			end
		end

		if rules[ locale ] then
			local keyword = ffi.new( 'uint16_t[?]', KEYWORD_MAX_LENGTH )
			local length  = icu.uplrules_select( rules[ locale ], count, keyword, KEYWORD_MAX_LENGTH, status )

			if status[0] <= 0 then
				local chars = {}

				for index = 0, length - 1 do
					chars[ #chars + 1 ] = string.char( keyword[ index ] )
				end

				return table.concat( chars )
			end
		end
	end

	return count == 1 and 'one' or 'other'
end



--- Chooses a plural form.
-- A `zero` form is used for 0 in any locale. A missing category falls back to
-- `other`, as does a call without `count`.
--
-- @param (table) forms - Texts by plural category.
-- @param (table) [data] - Values of the call, with `count`.
-- @param (string) locale - Locale the forms are written in.
-- @return (string|nil) Chosen text.
local function pick( forms, data, locale )
	local count = type( data ) == 'table' and tonumber( data.count )

	if not count then
		return forms.other
	end

	if count == 0 and forms.zero then
		return forms.zero
	end

	return forms[ category( count, locale )] or forms.other
end



--- Replaces the `%{name}` marks with the values of `data`.
-- A mark without value is kept as written.
--
-- @param (string) text - Text with the marks.
-- @param (table) [data] - Values by name.
-- @return (string) Text with the values.
local function interpolate( text, data )
	if type( data ) ~= 'table' or type( text ) ~= 'string' then
		return text
	end

	return ( text:gsub( '%%{([%w_]+)}', function( name )
		if data[ name ] ~= nil then
			return tostring( data[ name ] )
		end
	end ))
end



--- Module table.
-- Acts as both a namespace and metatable for instances.
local M = {}

--- Metatable index.
-- Enables method lookup on the module instance.
M.__index = M

--- Metatable new index.
-- Writes made on the instance, such as `i18n.path`, are stored in `M`, where
-- `M.language` reads them.
M.__newindex = M

--- Current locale code.
-- Default fallback locale used when detection fails.
M.locale = 'en-us'

--- Locale the source strings are written in.
M.default = 'en-us'

--- Base path for locale modules.
--
-- Example:
--   i18n.path = "myproject."
--
-- Resulting require:
--   require("myproject.locales.pt-br")
M.path = ''



--- Callable interface for translation.
--
-- Allows the module to be used as a function:
--   local i18n = require("i18n")
--   print(i18n("Hello"))
--   print(i18n("Hello %{name}", { name = "Ana" }))
--   print(i18n({ one = "%{count} day", other = "%{count} days" }, { count = 3 }))
--
-- If the key is not present in the dictionary, the original text is returned.
-- The key of plural forms is their `other` text. Without a translation, the
-- forms of the call are used with the rules of the default locale.
--
-- @param (string|table) text - Source string, or plural forms with `other`.
-- @param (table) [data] - Values of the `%{name}` marks. `count` chooses the
--   plural form.
-- @return (string) translated string or original text
M.__call = function( self, text, data )
	local plural = type( text ) == 'table'

	if plural and not text.other then
		error( '[i18n] plural forms need `other`', 2 )
	end

	local key = text

	if plural then
		key = text.other
	end

	local entry  = self.dict and self.dict[ key ]
	local locale = self.locale

	if not entry then
		entry  = text
		locale = self.default
	end

	if type( entry ) == 'table' then
		entry = pick( entry, data, locale ) or key
	end

	return interpolate( entry, data )
end



--- Detects the system language and loads the corresponding dictionary.
--
-- The process:
--
-- 1. Query Windows UI language via `GetUserDefaultUILanguage`.
-- 2. Read its locale code with `GetLocaleInfoA`.
-- 3. Convert the locale code to lowercase.
-- 4. Stop there if it is the default locale: nothing is loaded.
-- 5. Attempt to require `locales.<locale>`.
--
-- A warning is logged when the locale file is missing or has an error.
--
-- The loaded dictionary is stored in `M.dict`.
--
-- @usage
--   local i18n = require("i18n")
--   i18n.language()                      -- same as { default = 'en-us' }
--   i18n.language({ default = 'pt-br' }) -- source strings written in pt-br
--   i18n.language({ locale = 'en-us' })  -- ignores the Windows language
--   print(i18n("Hello"))
--
-- @param (table) [options]
-- @param (string) [options.default='en-us'] - Locale the source strings are
--   written in, not case sensitive. It has no locale file.
-- @param (string) [options.locale] - Locale to load instead of the Windows
--   language, not case sensitive.
-- @return (nil)
M.language = function( options )
	local locale = options and options.locale

	M.default = ( options and options.default or 'en-us' ):lower()

	if not locale then
		local code = ffi.C.GetUserDefaultUILanguage()
		local name = ffi.new( 'char[?]', LOCALE_NAME_MAX_LENGTH )

		if ffi.C.GetLocaleInfoA( code, LOCALE_SNAME, name, LOCALE_NAME_MAX_LENGTH ) > 0 then
			locale = ffi.string( name )
		end
	end

	if locale then
		M.locale = locale:lower()
		M.dict   = nil

		if M.locale == M.default then
			return
		end

		local file = M.path ..'locales.'.. M.locale
		local ok, result = pcall( require, file )

		if not ok then
			local missing = tostring( result ):find( "module '".. file .."' not found", 1, true )

			print.warn( '[i18n] '.. ( missing and 'locale not found: '.. file or tostring( result )))

		elseif type( result ) == 'table' then
			M.dict = result
		end
	end
end



--- Module return
-- The module returns a table configured with `M` as its metatable,
-- enabling callable behavior and method access.
--
-- @usage
--   local i18n = require("i18n")
--   i18n.language()
--   print(i18n("Hello"))
--
-- @return (table) i18n module instance
return setmetatable( {}, M )
