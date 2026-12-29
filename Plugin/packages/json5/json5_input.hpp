/*
 * Modification notice
 * -------------------
 * This file is derived from json5 by P-i-N (https://github.com/P-i-N/json5,
 * upstream commit 11084bf, Copyright (c) 2020 P-i-N, MIT License - see the
 * LICENSE file next to this header).
 *
 * Changes made for the RainJIT json module (everything else is unchanged):
 *  1. parser::parse_value: JSON null is now stored as value( nullptr ).
 *     Upstream used value(), which is value-initialized to the number 0.
 *  2. parser::parse_object: quoted keys are read with parse_string(), so keys
 *     such as "content-type", "1" or non-ASCII names are accepted. Upstream
 *     only accepted quoted keys made of [A-Za-z0-9_].
 *  3. parser::parse_value: nesting of objects and arrays is limited to
 *     JSON5_MAX_DEPTH (error::nesting_too_deep, added in json5_base.hpp).
 *     Upstream recursed without a limit.
 *  4. parser::parse_number: the whole token must be a finite number, and '/'
 *     ends the token. Upstream parsed only its prefix (0x10 gave 0) and stored
 *     -inf / -nan, which read back as null.
 *  5. parser::parse_string: the escapes \f and \v are kept (upstream dropped
 *     them) and a backslash before CR or CRLF continues the line.
 *  6. parser::peek_next_token: block comments ending in more than one '*'
 *     now close.
 */

#pragma once

#include "json5_builder.hpp"

#if __has_include(<charconv>)
	#include <charconv>
	#if !defined(_JSON5_HAS_CHARCONV)
		#define _JSON5_HAS_CHARCONV
	#endif
#endif

#include <cmath>
#include <fstream>
#include <sstream>

#if !defined(JSON5_MAX_DEPTH)
	#define JSON5_MAX_DEPTH 200
#endif

namespace json5 {

// Parse json5::document from stream
error from_stream( std::istream &is, document &doc );

// Parse json5::document from string
error from_string( std::string_view str, document &doc );

// Parse json5::document from file
error from_file( std::string_view fileName, document &doc );

///////////////////////////////////////////////////////////////////////////////////////////////////////////////////////

class parser final : builder
{
public:
	parser( document &doc, detail::char_source &chars ) : builder( doc ), _chars( chars ) { }

	error parse();

private:
	int next() { return _chars.next(); }
	int peek() { return _chars.peek(); }
	bool eof() const { return _chars.eof(); }
	error make_error( int type ) const noexcept { return _chars.make_error( type ); }

	enum class token_type
	{
		unknown, identifier, string, number, colon, comma,
		object_begin, object_end, array_begin, array_end,
		literal_true, literal_false, literal_null
	};

	error parse_value( value &result );
	error parse_object();
	error parse_array();
	error peek_next_token( token_type &result );
	error parse_number( double &result );
	error parse_string( detail::string_offset &result );
	error parse_identifier( detail::string_offset &result );
	error parse_literal( token_type &result );

	detail::char_source &_chars;
	int _depth = 0;
};

///////////////////////////////////////////////////////////////////////////////////////////////////////////////////////

namespace detail {

//---------------------------------------------------------------------------------------------------------------------
class stl_istream : public char_source
{
public:
	stl_istream( std::istream &is ) : _is( is ) { }

	int next() override
	{
		if ( _is.peek() == '\n' )
		{
			_column = 0;
			++_line;
		}

		++_column;
		return _is.get();
	}

	int peek() override { return _is.peek(); }

	bool eof() const override { return _is.eof() || _is.fail(); }

protected:
	std::istream &_is;
};

//---------------------------------------------------------------------------------------------------------------------
class memory_block : public char_source
{
public:
	memory_block( const void* ptr, size_t size )
		: _cursor( reinterpret_cast<const char*>( ptr ) )
		, _size( ptr ? size : 0 )
	{
	
	}

	int next() override
	{
		if ( _size == 0 )
			return -1;

		int ch = uint8_t( *_cursor++ );

		if ( ch == '\n' )
		{
			_column = 0;
			++_line;
		}

		++_column;
		--_size;
		return ch;
	}

	int peek() override
	{
		if ( _size == 0 )
			return -1;

		return uint8_t( *_cursor );
	}

	bool eof() const override { return _size == 0; }

protected:
	const char* _cursor = nullptr;
	size_t _size = 0;
};

} // namespace detail

///////////////////////////////////////////////////////////////////////////////////////////////////////////////////////

//---------------------------------------------------------------------------------------------------------------------
inline error parser::parse()
{
	reset();

	if ( auto err = parse_value( _doc ) )
		return err;

	if ( !_doc.is_array() && !_doc.is_object() )
		return make_error( error::invalid_root );

	return { error::none };
}

//---------------------------------------------------------------------------------------------------------------------
inline error parser::parse_value( value &result )
{
	token_type tt = token_type::unknown;
	if ( auto err = peek_next_token( tt ) )
		return err;

	switch ( tt )
	{
		case token_type::number:
		{
			if ( double number = 0.0; auto err = parse_number( number ) )
				return err;
			else
				result = value( number );
		}
		break;

		case token_type::string:
		{
			if ( detail::string_offset offset = 0; auto err = parse_string( offset ) )
				return err;
			else
				result = new_string( offset );
		}
		break;

		case token_type::identifier:
		{
			if ( token_type lit = token_type::unknown; auto err = parse_literal( lit ) )
				return err;
			else
			{
				if ( lit == token_type::literal_true )
					result = value( true );
				else if ( lit == token_type::literal_false )
					result = value( false );
				else if ( lit == token_type::literal_null )
					result = value( nullptr ); // RainJIT: was value(), which is the number 0
				else
					return make_error( error::invalid_literal );
			}
		}
		break;

		case token_type::object_begin:
		{
			if ( ++_depth > JSON5_MAX_DEPTH )
				return make_error( error::nesting_too_deep );

			push_object();
			{
				if ( auto err = parse_object() )
					return err;
			}
			result = pop();
			--_depth;
		}
		break;

		case token_type::array_begin:
		{
			if ( ++_depth > JSON5_MAX_DEPTH )
				return make_error( error::nesting_too_deep );

			push_array();
			{
				if ( auto err = parse_array() )
					return err;
			}
			result = pop();
			--_depth;
		}
		break;

		default:
			return make_error( error::syntax_error );
	}

	return { error::none };
}

//---------------------------------------------------------------------------------------------------------------------
inline error parser::parse_object()
{
	next(); // Consume '{'

	bool expectComma = false;
	while ( !eof() )
	{
		token_type tt = token_type::unknown;
		if ( auto err = peek_next_token( tt ) )
			return err;

		detail::string_offset keyOffset;

		switch ( tt )
		{
			case token_type::identifier:
			case token_type::string:
			{
				if ( expectComma )
					return make_error( error::comma_expected );

				// RainJIT: quoted keys go through parse_string() (any characters allowed)
				if ( auto err = ( tt == token_type::string ) ? parse_string( keyOffset ) : parse_identifier( keyOffset ) )
					return err;
			}
			break;

			case token_type::object_end:
				next(); // Consume '}'
				return { error::none };

			case token_type::comma:
				if ( !expectComma )
					return make_error( error::syntax_error );

				next(); // Consume ','
				expectComma = false;
				continue;

			default:
				return expectComma ? make_error( error::comma_expected ) : make_error( error::syntax_error );
		}

		if ( auto err = peek_next_token( tt ) )
			return err;

		if ( tt != token_type::colon )
			return make_error( error::colon_expected );

		next(); // Consume ':'

		value newValue;
		if ( auto err = parse_value( newValue ) )
			return err;

		( *this )[keyOffset] = newValue;
		expectComma = true;
	}

	return make_error( error::unexpected_end );
}

//---------------------------------------------------------------------------------------------------------------------
inline error parser::parse_array()
{
	next(); // Consume '['

	bool expectComma = false;
	while ( !eof() )
	{
		token_type tt = token_type::unknown;
		if ( auto err = peek_next_token( tt ) )
			return err;

		if ( tt == token_type::array_end && next() ) // Consume ']'
			return { error::none };
		else if ( expectComma )
		{
			expectComma = false;

			if ( tt != token_type::comma )
				return make_error( error::comma_expected );

			next(); // Consume ','
			continue;
		}

		value newValue;
		if ( auto err = parse_value( newValue ) )
			return err;

		( *this ) += newValue;
		expectComma = true;
	}

	return make_error( error::unexpected_end );
}

//---------------------------------------------------------------------------------------------------------------------
inline error parser::peek_next_token( token_type &result )
{
	enum class comment_type { none, line, block } parsingComment = comment_type::none;

	while ( !eof() )
	{
		int ch = peek();
		if ( ch == '\n' )
		{
			if ( parsingComment == comment_type::line )
				parsingComment = comment_type::none;
		}
		else if ( parsingComment != comment_type::none || ( ch > 0 && ch <= 32 ) )
		{
			if ( parsingComment == comment_type::block && ch == '*' && next() ) // Consume '*'
			{
				if ( peek() != '/' )
					continue; // RainJIT: the next character may be another '*'

				parsingComment = comment_type::none;
			}
		}
		else if ( ch == '/' && next() ) // Consume '/'
		{
			if ( peek() == '/' )
				parsingComment = comment_type::line;
			else if ( peek() == '*' )
				parsingComment = comment_type::block;
			else
				return make_error( error::syntax_error );
		}
		else if ( strchr( "{}[]:,", ch ) )
		{
			if ( ch == '{' )
				result = token_type::object_begin;
			else if ( ch == '}' )
				result = token_type::object_end;
			else if ( ch == '[' )
				result = token_type::array_begin;
			else if ( ch == ']' )
				result = token_type::array_end;
			else if ( ch == ':' )
				result = token_type::colon;
			else if ( ch == ',' )
				result = token_type::comma;

			return { error::none };
		}
		else if ( isalpha( ch ) || ch == '_' )
		{
			result = token_type::identifier;
			return { error::none };
		}
		else if ( isdigit( ch ) || ch == '.' || ch == '+' || ch == '-' )
		{
			if ( ch == '+' ) next(); // Consume leading '+'

			result = token_type::number;
			return { error::none };
		}
		else if ( ch == '"' || ch == '\'' )
		{
			result = token_type::string;
			return { error::none };
		}
		else
			return make_error( error::syntax_error );

		next();
	}

	return make_error( error::unexpected_end );
}

//---------------------------------------------------------------------------------------------------------------------
inline error parser::parse_number( double &result )
{
	char buff[256] = { };
	size_t length = 0;

	while ( !eof() && length < sizeof( buff ) )
	{
		buff[length++] = next();

		int ch = peek();
		if ( ( ch > 0 && ch <= 32 ) || ch == ',' || ch == '}' || ch == ']' || ch == '/' )
			break;
	}

#if defined(_JSON5_HAS_CHARCONV)
	auto convResult = std::from_chars( buff, buff + length, result );

	// RainJIT: the whole token must be consumed (0x10, 1abc)
	if ( convResult.ec != std::errc() || convResult.ptr != buff + length )
		return make_error( error::syntax_error );
#else
	char *buffEnd = nullptr;
	result = strtod( buff, &buffEnd );

	if ( result == 0.0 && buffEnd == buff )
		return make_error( error::syntax_error );
#endif

	// RainJIT: value is NaN-boxed, so -inf and -nan would be read as null
	if ( !std::isfinite( result ) )
		return make_error( error::invalid_literal );

	return { error::none };
}

//---------------------------------------------------------------------------------------------------------------------
inline error parser::parse_string( detail::string_offset &result )
{
	static const constexpr char *hexChars = "0123456789abcdefABCDEF";

	bool singleQuoted = peek() == '\'';
	next(); // Consume '\'' or '"'

	result = string_buffer_offset();

	while ( !eof() )
	{
		int ch = peek();
		if ( ( ( singleQuoted && ch == '\'' ) || ( !singleQuoted && ch == '"' ) ) && next() ) // Consume '\'' or '"'
			break;
		else if ( ch == '\\' && next() ) // Consume '\\'
		{
			ch = peek();
			if ( ch == '\n' )
				next();
			else if ( ch == '\r' && next() ) // RainJIT: CR or CRLF line continuation
			{
				if ( peek() == '\n' )
					next();
			}
			else if ( ch == 'f' && next() )
				string_buffer_add( '\f' );
			else if ( ch == 'v' && next() )
				string_buffer_add( '\v' );
			else if ( ch == 't' && next() )
				string_buffer_add( '\t' );
			else if ( ch == 'n' && next() )
				string_buffer_add( '\n' );
			else if ( ch == 'r' && next() )
				string_buffer_add( '\r' );
			else if ( ch == 'b' && next() )
				string_buffer_add( '\b' );
			else if ( ch == '\\' && next() )
				string_buffer_add( '\\' );
			else if ( ch == '\'' && next() )
				string_buffer_add( '\'' );
			else if ( ch == '"' && next() )
				string_buffer_add( '"' );
			else if ( ch == '\\' && next() )
				string_buffer_add( '\\' );
			else if ( ch == '/' && next() )
				string_buffer_add( '/' );
			else if ( ch == '0' && next() )
				string_buffer_add( 0 );
			else if ( ( ch == 'x' || ch == 'u' ) && next() )
			{
				char code[5] = { };

				for ( size_t i = 0, S = ( ch == 'x' ) ? 2 : 4; i < S; ++i )
					if ( !strchr( hexChars, code[i] = char( next() ) ) )
						return make_error( error::invalid_escape_seq );

				uint64_t unicodeChar = 0;

#if defined(_JSON5_HAS_CHARCONV)
				std::from_chars( code, code + 5, unicodeChar, 16 );
#else
				char *codeEnd = nullptr;
				unicodeChar = strtoull( code, &codeEnd, 16 );

				if ( !unicodeChar && codeEnd == code )
					return make_error( error::invalid_escape_seq );
#endif

				string_buffer_add_utf8( uint32_t( unicodeChar ) );
			}
			else
				return make_error( error::invalid_escape_seq );
		}
		else
			string_buffer_add( next() );
	}

	if ( eof() )
		return make_error( error::unexpected_end );

	string_buffer_add( 0 );
	return { error::none };
}

//---------------------------------------------------------------------------------------------------------------------
inline error parser::parse_identifier( detail::string_offset &result )
{
	result = string_buffer_offset();

	int firstCh = peek();
	bool isString = ( firstCh == '\'' ) || ( firstCh == '"' );

	if ( isString && next() ) // Consume '\'' or '"'
	{
		int ch = peek();
		if ( !isalpha( ch ) && ch != '_' )
			return make_error( error::syntax_error );
	}

	while ( !eof() )
	{
		string_buffer_add( next() );

		int ch = peek();
		if ( !isalpha( ch ) && !isdigit( ch ) && ch != '_' )
			break;
	}

	if ( isString && firstCh != next() ) // Consume '\'' or '"'
		return make_error( error::syntax_error );

	string_buffer_add( 0 );
	return { error::none };
}

//---------------------------------------------------------------------------------------------------------------------
inline error parser::parse_literal( token_type &result )
{
	int ch = peek();

	// "true"
	if ( ch == 't' )
	{
		if ( next() && next() == 'r' && next() == 'u' && next() == 'e' )
		{
			result = token_type::literal_true;
			return { error::none };
		}
	}
	// "false"
	else if ( ch == 'f' )
	{
		if ( next() && next() == 'a' && next() == 'l' && next() == 's' && next() == 'e' )
		{
			result = token_type::literal_false;
			return { error::none };
		}
	}
	// "null"
	else if ( ch == 'n' )
	{
		if ( next() && next() == 'u' && next() == 'l' && next() == 'l' )
		{
			result = token_type::literal_null;
			return { error::none };
		}
	}

	return make_error( error::invalid_literal );
}

///////////////////////////////////////////////////////////////////////////////////////////////////////////////////////

//---------------------------------------------------------------------------------------------------------------------
inline error from_stream( std::istream &is, document &doc )
{
	detail::stl_istream src( is );
	parser r( doc, src );
	return r.parse();
}

//---------------------------------------------------------------------------------------------------------------------
inline error from_string( std::string_view str, document &doc )
{
	detail::memory_block src( str.data(), str.size() );
	parser r( doc, src );
	return r.parse();
}

//---------------------------------------------------------------------------------------------------------------------
inline error from_file( std::string_view fileName, document &doc )
{
	std::ifstream ifs( std::string( fileName ).c_str() );
	if ( !ifs.is_open() )
		return { error::could_not_open };

	auto str = std::string( std::istreambuf_iterator<char>( ifs ), std::istreambuf_iterator<char>() );
	return from_string( std::string_view( str ), doc );
}

} // namespace json5
