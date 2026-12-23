-- https://github.com/luapower/winapi/blob/84c32de365a6eb8281f5e3192c83744a04af11ad/winapi/wcs.lua#L74
-- @author F4Jonatas
-- @license GPL v2.0 License



local ffi = require( 'ffi' )
local kernel = ffi.load( 'kernel32' )


ffi.cdef[[
	int MultiByteToWideChar(
		unsigned int CodePage,
		unsigned long dwFlags,
		const char* lpMultiByteStr,
		int cbMultiByte,
		wchar_t* lpWideCharStr,
		int cchWideChar
	);

	int WideCharToMultiByte(
		unsigned int CodePage,
		unsigned long dwFlags,
		const wchar_t* lpWideCharStr,
		int cchWideChar,
		char* lpMultiByteStr,
		int cbMultiByte,
		const char* lpDefaultChar,
		int* lpUsedDefaultChar
	);
]]



local utf8 = {}
utf8.__index = utf8



--- Converts a UTF-8 Lua string to a UTF-16 wide string.
-- This helper function wraps the Windows API `MultiByteToWideChar`
-- using the UTF-8 code page.
--
-- @param (string) str - UTF-8 encoded Lua string
-- @return (cdata|nil) wchar_t array or nil on failure
function string.wcs( str )
	local len = kernel.MultiByteToWideChar( 65001, 0, str, -1, nil, 0 )
	if len <= 0 then return nil end
	local buf = ffi.new( 'wchar_t[?]', len )
	kernel.MultiByteToWideChar( 65001, 0, str, -1, buf, len )
	return buf
end


--- Converts a UTF-16 wide string to a UTF-8 Lua string.
-- This helper function wraps the Windows API `WideCharToMultiByte`
-- using the UTF-8 code page.
--
-- @param (cdata) wstr - Null-terminated UTF-16 string
-- @return (string|nil) UTF-8 Lua string or nil on failure
function string.mbs( wstr )
	local len = kernel.WideCharToMultiByte( 65001, 0, wstr, -1, nil, 0, nil, nil )
	if len <= 0 then return nil end
	local buf = ffi.new( 'char[?]', len )
	kernel.WideCharToMultiByte( 65001, 0, wstr, -1, buf, len, nil, nil )
	return ffi.string( buf, len - 1 ) -- delete '\0'
end



---
--
string.utf8_remove_last = function( str )
	local len = #str
	if len == 0 then
		return str
	end

	local i = len

	-- while byte is a continuation byte (10xxxxxx)
	while i > 0 do
		local byte = str:byte(i)

		if byte >= 128 and byte < 192 then
			i = i - 1
		else
			break
		end
	end

	return str:sub(1, i - 1)
end





utf8.char = function(cp)
	if cp <= 0x7F then
		return string.char(cp)

	elseif cp <= 0x7FF then
		return string.char(
			0xC0 + math.floor(cp / 0x40),
			0x80 + (cp % 0x40)
		)

	elseif cp <= 0xFFFF then
		return string.char(
			0xE0 + math.floor(cp / 0x1000),
			0x80 + (math.floor(cp / 0x40) % 0x40),
			0x80 + (cp % 0x40)
		)

	else
		return string.char(
			0xF0 + math.floor(cp / 0x40000),
			0x80 + (math.floor(cp / 0x1000) % 0x40),
			0x80 + (math.floor(cp / 0x40) % 0x40),
			0x80 + (cp % 0x40)
		)
	end
end




--- Returns a substring based on UTF-8 characters instead of bytes.
-- Works like `string.sub`, including negative indices and out-of-range
-- values, but `i` and `j` refer to characters (code points), so
-- multi-byte characters such as "á" are never split.
--
-- Invalid UTF-8 is not validated: every byte that is not a continuation
-- byte (10xxxxxx) is counted as the start of a character.
--
-- @param (string) str - UTF-8 encoded Lua string
-- @param (number) [i=1] - Start position in characters. Negative values count from the end
-- @param (number) [j=-1] - End position in characters (inclusive). Negative values count from the end
-- @return (string) The substring, or an empty string if the range is empty
--
-- @usage
-- utf8.sub( 'Sáb', 1, 2 )   --> 'Sá'
-- utf8.sub( 'Sáb', -2 )     --> 'áb'
-- utf8.sub( 'Sáb', 2, 2 )   --> 'á'
-- utf8.sub( 'Sáb', 5, 10 )  --> ''
utf8.sub = function( str, i, j )
	i = i or 1
	j = j or -1

	-- count characters (skip continuation bytes 10xxxxxx)
	local total = 0
	for pos = 1, #str do
		local byte = str:byte( pos )
		if byte < 128 or byte >= 192 then
			total = total + 1
		end
	end

	-- normalize indices like string.sub
	if i < 0 then
		i = math.max( total + i + 1, 1 )
	elseif i == 0 then
		i = 1
	end

	if j < 0 then
		j = total + j + 1
	elseif j > total then
		j = total
	end

	if i > j then
		return ''
	end

	-- map character indices to byte positions
	local start_byte, end_byte
	local char = 0

	for pos = 1, #str do
		local byte = str:byte( pos )
		if byte < 128 or byte >= 192 then
			char = char + 1

			if char == i then
				start_byte = pos
			end

			if char == j + 1 then
				end_byte = pos - 1
				break
			end
		end
	end

	return str:sub( start_byte, end_byte or #str )
end




-- ASCII replacement of each non-ASCII character that `utf8.sanitize` keeps.
-- Keys are the UTF-8 bytes; every character not listed here is removed.
local ASCII_REPLACEMENTS = {
	-- Quotation marks
	['\226\128\152'] = "'",      -- ‘
	['\226\128\153'] = "'",      -- ’
	['\226\128\154'] = "'",      -- ‚
	['\226\128\155'] = "'",      -- ‛
	['\226\128\156'] = '"',      -- “
	['\226\128\157'] = '"',      -- ”
	['\226\128\158'] = '"',      -- „
	['\194\171'    ] = '"',      -- «
	['\194\187'    ] = '"',      -- »

	-- Dashes and hyphens
	['\226\128\144'] = '-',      -- hyphen (U+2010)
	['\226\128\145'] = '-',      -- non-breaking hyphen
	['\226\128\147'] = '-',      -- en dash
	['\226\128\148'] = ' - ',    -- em dash
	['\226\128\149'] = ' - ',    -- horizontal bar

	-- Spaces and invisible characters
	['\194\160'    ] = ' ',      -- non-breaking space
	['\226\128\139'] = '',       -- zero width space
	['\239\187\191'] = '',       -- byte order mark

	-- Symbols
	['\226\128\162'] = '-',      -- •
	['\226\128\166'] = '...',    -- …
	['\194\183'    ] = '-',      -- ·
	['\194\176'    ] = ' deg',   -- °
	['\194\169'    ] = '(c)',    -- ©
	['\194\174'    ] = '(R)',    -- ®
	['\226\132\162'] = 'TM',     -- ™
	['\226\130\172'] = 'EUR ',   -- €
	['\194\163'    ] = 'GBP ',   -- £
	['\194\165'    ] = 'JPY ',   -- ¥
	['\195\151'    ] = 'x',      -- ×
	['\226\134\146'] = '->',     -- →

	-- Accented uppercase letters
	['\195\128'] = 'A', ['\195\129'] = 'A', ['\195\130'] = 'A', -- À Á Â
	['\195\131'] = 'A', ['\195\132'] = 'A', ['\195\133'] = 'A', -- Ã Ä Å
	['\195\135'] = 'C',                                         -- Ç
	['\195\136'] = 'E', ['\195\137'] = 'E',                     -- È É
	['\195\138'] = 'E', ['\195\139'] = 'E',                     -- Ê Ë
	['\195\140'] = 'I', ['\195\141'] = 'I',                     -- Ì Í
	['\195\142'] = 'I', ['\195\143'] = 'I',                     -- Î Ï
	['\195\145'] = 'N',                                         -- Ñ
	['\195\146'] = 'O', ['\195\147'] = 'O', ['\195\148'] = 'O', -- Ò Ó Ô
	['\195\149'] = 'O', ['\195\150'] = 'O', ['\195\152'] = 'O', -- Õ Ö Ø
	['\195\153'] = 'U', ['\195\154'] = 'U',                     -- Ù Ú
	['\195\155'] = 'U', ['\195\156'] = 'U',                     -- Û Ü
	['\195\157'] = 'Y',                                         -- Ý

	-- Accented lowercase letters
	['\195\160'] = 'a', ['\195\161'] = 'a', ['\195\162'] = 'a', -- à á â
	['\195\163'] = 'a', ['\195\164'] = 'a', ['\195\165'] = 'a', -- ã ä å
	['\195\167'] = 'c',                                         -- ç
	['\195\168'] = 'e', ['\195\169'] = 'e',                     -- è é
	['\195\170'] = 'e', ['\195\171'] = 'e',                     -- ê ë
	['\195\172'] = 'i', ['\195\173'] = 'i',                     -- ì í
	['\195\174'] = 'i', ['\195\175'] = 'i',                     -- î ï
	['\195\177'] = 'n',                                         -- ñ
	['\195\178'] = 'o', ['\195\179'] = 'o', ['\195\180'] = 'o', -- ò ó ô
	['\195\181'] = 'o', ['\195\182'] = 'o', ['\195\184'] = 'o', -- õ ö ø
	['\195\185'] = 'u', ['\195\186'] = 'u',                     -- ù ú
	['\195\187'] = 'u', ['\195\188'] = 'u',                     -- û ü
	['\195\189'] = 'y', ['\195\191'] = 'y'                      -- ý ÿ
}



--- Converts a UTF-8 string to clean, plain ASCII text.
-- Useful where only ASCII is safe: file names, slugs, search keys, comparisons
-- that ignore accents, or programs that do not understand UTF-8.
--
-- Rules, applied to each character:
--
-- * ASCII characters are kept as they are.
-- * Accented letters lose the accent (`ã` -> `a`, `Ç` -> `C`).
-- * Typographic punctuation and some symbols are replaced by an ASCII
--   equivalent (`“` -> `"`, `…` -> `...`, `€` -> `EUR `).
-- * Every other character is **removed**: other alphabets (Cyrillic, CJK, ...),
--   emoji, and letters that are not in the table, such as `ß`, `æ` or `ł`.
--
-- Afterwards, sequences of spaces are collapsed into one and the leading and
-- trailing whitespace is trimmed. Tabs and line breaks inside the text are kept.
--
-- The input must be valid UTF-8, it is not validated: text in another encoding
-- (Latin-1, for example) loses the accented bytes and may lose their neighbours.
--
-- Do not use it just to show accented text on a meter: `rain:bang` already
-- handles UTF-8.
--
-- Origin: `lumina/util.lua` of the Lumina skin, which is derived in part from
-- LuminaDesk 1.2.2 (LuminaHub.lua) by Antigravity, MIT License.
--
-- @param (string|nil) str - UTF-8 encoded Lua string
-- @return (string) The ASCII text; an empty string for `nil` or `''`
--
-- @usage
-- local utf8 = require( 'string.utf8' )
--
-- -- Accents
-- utf8.sanitize( 'São Paulo' )           --> 'Sao Paulo'
-- utf8.sanitize( 'Preço: €10' )          --> 'Preco: EUR 10'
--
-- -- Typographic punctuation and symbols
-- utf8.sanitize( '“Olá” – mundo…' )      --> '"Ola" - mundo...'
-- utf8.sanitize( '25°C' )                --> '25 degC'
--
-- -- Removed characters and extra spaces
-- utf8.sanitize( '  ok  👍  ' )          --> 'ok'
-- utf8.sanitize( 'Привет' )              --> ''
--
-- -- Comparison that ignores accents and case
-- local same = utf8.sanitize( 'JOSÉ' ):lower() == utf8.sanitize( 'jose' ):lower()  --> true
utf8.sanitize = function( str )
	if not str or str == '' then
		return ''
	end

	local out = {}
	local pos = 1
	local len = #str

	while pos <= len do
		local byte = str:byte( pos )
		local size = 1

		-- size of the character, taken from its leading byte
		if byte >= 192 and byte < 224 then
			size = 2
		elseif byte >= 224 and byte < 240 then
			size = 3
		elseif byte >= 240 and byte < 248 then
			size = 4
		end

		if byte < 128 then
			out[ #out + 1 ] = string.char( byte )

		elseif pos + size - 1 > len then
			-- truncated character at the end of the string: skip this byte only
			size = 1

		else
			-- nil (character not listed) adds nothing to the output
			out[ #out + 1 ] = ASCII_REPLACEMENTS[ str:sub( pos, pos + size - 1 )]
		end

		pos = pos + size
	end

	local text = table.concat( out ):gsub( '  +', ' ' )
	return ( text:match( '^%s*(.-)%s*$' ))
end





return utf8
