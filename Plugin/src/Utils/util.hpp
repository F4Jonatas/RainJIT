/**
 * @file util.hpp
 * @brief General utilities for RainJIT plugin.
 * @license GPL v2.0 License
 *
 * @namespace util
 * @brief Helper functions for Lua, files, and common operations.
 *
 * This namespace contains utility functions used throughout the RainJIT plugin
 * for common tasks like Lua script execution, file operations, logging,
 * and Rainmeter API interactions.
 */

#pragma once

#include <Windows.h>
#include <algorithm>
#include <array>
#include <string>
#include <string_view>
#include <regex>


#include "strings.hpp"
#include <RainmeterAPI.hpp>




namespace util {

	/**
	 * @brief Static list of Rainmeter bang names recognized by the plugin.
	 *
	 * Stored as a fixed-size array of `std::wstring_view`, so each entry is
	 * just a pointer + length (no heap allocation, no copy). Intended to be
	 * used for membership checks against a caller-provided name.
	 *
	 * Holds the standard bangs documented at
	 * https://docs.rainmeter.net/manual/bangs/, in lowercase and without the
	 * leading `!`, grouped as in that page. Namespaced forms (`Skin:`,
	 * `WebParser:`, etc.) are not listed. `Play`, `PlayLoop` and `PlayStop`
	 * are not bangs and must not receive the `!` prefix.
	 */
	inline constexpr std::array<std::wstring_view, 110> BANGS = {
		// Operating system
		L"setclip",
		L"setwallpaper",
		L"sendkey",

		// Application
		L"about",
		L"debug",
		L"manage",
		L"traymenu",
		L"log",
		L"resetstats",
		L"loadlayout",
		L"refreshapp",
		L"restart",
		L"quit",

		// Options and variables
		L"setoption",
		L"setvariable",
		L"writekeyvalue",
		L"setoptiongroup",
		L"setvariablegroup",

		// Skin
		L"show",
		L"hide",
		L"toggle",
		L"showfade",
		L"hidefade",
		L"togglefade",
		L"fadeduration",
		L"move",
		L"setwindowposition",
		L"setanchor",
		L"setzoomfactor",
		L"activateconfig",
		L"deactivateconfig",
		L"toggleconfig",
		L"update",
		L"setupdate",
		L"forceenablevisiblemode",
		L"redraw",
		L"refresh",
		L"delay",
		L"skinmenu",
		L"skincustommenu",
		L"settransparency",
		L"zpos",
		L"draggable",
		L"keeponscreen",
		L"clickthrough",
		L"snapedges",
		L"autoselectscreen",
		L"editskin",

		// Skin group
		L"showgroup",
		L"hidegroup",
		L"togglegroup",
		L"showfadegroup",
		L"hidefadegroup",
		L"togglefadegroup",
		L"fadedurationgroup",
		L"deactivateconfiggroup",
		L"updategroup",
		L"redrawgroup",
		L"refreshgroup",
		L"settransparencygroup",
		L"draggablegroup",
		L"zposgroup",
		L"keeponscreengroup",
		L"clickthroughgroup",
		L"snapedgesgroup",
		L"autoselectscreengroup",

		// Meter and meter group
		L"showmeter",
		L"hidemeter",
		L"togglemeter",
		L"updatemeter",
		L"movemeter",
		L"showmetergroup",
		L"hidemetergroup",
		L"togglemetergroup",
		L"updatemetergroup",

		// Measure
		L"enablemeasure",
		L"disablemeasure",
		L"togglemeasure",
		L"pausemeasure",
		L"unpausemeasure",
		L"togglepausemeasure",
		L"updatemeasure",
		L"commandmeasure",

		// Measure group
		L"enablemeasuregroup",
		L"disablemeasuregroup",
		L"togglemeasuregroup",
		L"pausemeasuregroup",
		L"unpausemeasuregroup",
		L"togglepausemeasuregroup",
		L"updatemeasuregroup",
		L"commandmeasuregroup",

		// Mouse action state
		L"disablemouseaction",
		L"clearmouseaction",
		L"enablemouseaction",
		L"togglemouseaction",
		L"disablemouseactiongroup",
		L"clearmouseactiongroup",
		L"enablemouseactiongroup",
		L"togglemouseactiongroup",
		L"disablemouseactionskingroup",
		L"clearmouseactionskingroup",
		L"enablemouseactionskingroup",
		L"togglemouseactionskingroup",

		// Legacy Aero blur
		L"showblur",
		L"hideblur",
		L"toggleblur",
		L"addblur",
		L"removeblur",

		// Deprecated
		L"execute",
		L"pluginbang"
	};



	/**
	 * @brief Detects whether a string likely represents a Rainmeter formula.
	 *
	 * This function performs a lightweight heuristic check to determine if
	 * a given string should be interpreted as a Rainmeter mathematical formula.
	 * It is primarily used before invoking the Rainmeter formula parser
	 * (e.g., via a temporary option and `RmReadFormulaFromSection`).
	 *
	 * @details
	 * The detection algorithm:
	 *
	 * 1. Trims leading and trailing whitespace characters.
	 *
	 * 2. **Hard reject — any occurrence of `:`**:
	 *    Rainmeter's formula grammar never uses `:`. This single check
	 *    rules out the most common false positives:
	 *    - URLs          (e.g. `https://9to5mac.com/feed/`)
	 *    - Full timestamps (e.g. `2024-01-15:12:30:45.123`)
	 *    - Windows paths  (e.g. `C:\Users\...`)
	 *
	 * 3. **Date pattern reject — `Y-M-D`**:
	 *    If, after optionally stripping one layer of surrounding
	 *    parentheses, the content matches `YYYY-M-D` (year 4 digits,
	 *    month/day 1–2 digits), it is treated as a literal date and
	 *    **not** as a formula. This covers `2024-1-5`, `2024-01-15`,
	 *    and `(2024-01-15)` alike. Dates that include a time component
	 *    (`Y-M-D:H:M:S.Ms`) are already handled by step 2.
	 *
	 * 4. Returns **true** if the trimmed string is enclosed in parentheses:
	 *    `( ... )` (Rainmeter golden rule).
	 *
	 * 5. Otherwise builds a whitespace-free copy of the trimmed string and
	 *    checks it for Rainmeter math operators: `+ - * / % ^`. A `/`
	 *    adjacent to another `/` is ignored, since `//` is not a valid
	 *    division in a Rainmeter formula. **Both** sides of an operator
	 *    must be plausible operands: the left side must end with a digit,
	 *    `)`, `#`, or `]`; the right side must start with a digit, `(`,
	 *    `#`, `[`, or a unary sign followed by a digit. This bidirectional
	 *    check is what rejects identifiers such as `Jade +18%`, where the
	 *    old one-sided check accepted the `+` (digit on the right) and the
	 *    `%` (digit on the left). `%` is only treated as a modulo operator
	 *    when both sides are present; a trailing `%` (e.g. `18%`) is a
	 *    percent suffix, not a formula operator.
	 *
	 * 6. The whitespace-free copy is internal only. The original string is
	 *    never modified, so the caller can still evaluate it as-is when
	 *    the function returns `true`. Whitespace inside `[Section Name]`
	 *    references or quoted strings is preserved in the original and
	 *    only removed in the temporary copy used for validation.
	 *
	 * This heuristic covers the majority of Rainmeter formula patterns such as:
	 *
	 * - `(2+3)`
	 * - `(#Var# * 5)`
	 * - `10 + 20`
	 *
	 * while rejecting common literal patterns such as:
	 *
	 * - `https://9to5mac.com/feed/`     (contains `:`)
	 * - `2024-01-15:12:30:45.123`       (contains `:`)
	 * - `2024-01-15` / `(2024-01-15)`   (date pattern)
	 * - `Jade +18%`                     (identifier, not an operand)
	 * - `100%`                          (`%` without a right operand)
	 *
	 * The function does **not guarantee** that the expression is a valid
	 * Rainmeter formula; it only detects patterns commonly used for formulas.
	 *
	 * @param[in] v Input string to test.
	 *
	 * @retval true  The string likely represents a Rainmeter formula.
	 * @retval false The string likely represents a literal value.
	 *
	 * @note
	 * Rainmeter variables are stored as strings and may contain literal
	 * values, expressions, or references to other variables. This function
	 * helps decide whether the expression should be evaluated by the
	 * Rainmeter formula engine.
	 *
	 * @note
	 * This implementation requires `#include <regex>` for the date-pattern
	 * check.
	 *
	 * @note
	 * The operator check is performed on a whitespace-free copy of the
	 * trimmed input. The original string is never modified, so callers
	 * that evaluate formulas can pass `v` unchanged. Note that quoted
	 * strings (e.g. `"a b"` in IfCondition) and section names containing
	 * spaces (`[My Measure]`) are only preserved in the original; the
	 * validation copy strips their spaces, which is acceptable for
	 * detection but means such literals should not be treated as formulas
	 * solely on the strength of this function's return value.
	 *
	 * @warning
	 * This function uses heuristics and may still produce false positives
	 * in rare cases where a literal string resembles a formula, or false
	 * negatives when a legitimate formula happens to look like a date
	 * (e.g. `2024-1-1` is treated as a literal, not as `2024 - 1 - 1`).
	 * It is strongly recommended to treat a failure in the formula engine
	 * as "not a formula" and keep the original string as a fallback.
	 *
	 * @example
	 * @code{.cpp}
	 * std::wstring value = L"(#Radius# * 2)";
	 *
	 * if (util::isRainmeterFormula(value))
	 * {
	 *     // Evaluate using Rainmeter formula engine
	 * }
	 * @endcode
	 */
	inline bool isRainmeterFormula( const std::wstring &v ) {
		const wchar_t *ws = L" \t\n\r\f\v";

		size_t start = v.find_first_not_of( ws );
		if ( start == std::wstring::npos )
			return false;

		size_t end = v.find_last_not_of( ws );

		// Case 0: Hard reject — strings containing ':' are never Rainmeter
		// formulas. This single check rules out URLs ("https://..."),
		// full timestamps ("Y-M-D:H:M:S.Ms"), and Windows paths ("C:\...").
		if ( v.find( L':', start ) != std::wstring::npos )
			return false;

		// Case 1: Date pattern reject — "Y-M-D" (year 4 digits, month/day
		// 1–2 digits). Surrounding parentheses, if any, are stripped first
		// so that "(2024-01-15)" is also preserved as a literal.
		{
			std::wstring core = v.substr( start, end - start + 1 );

			if ( core.size() >= 3 && core.front() == L'(' && core.back() == L')' ) {
				core = core.substr( 1, core.size() - 2 );

				size_t cs = core.find_first_not_of( ws );
				size_t ce = core.find_last_not_of( ws );
				core =
					( cs == std::wstring::npos )
					? std::wstring()
					: core.substr( cs, ce - cs + 1 );
			}

			static const std::wregex datePattern( L"\\d{4}-\\d{1,2}-\\d{1,2}" );
			if ( std::regex_match( core, datePattern ) )
				return false;
		}

		// Case 2: String is enclosed in parentheses (Rainmeter golden rule).
		if ( end - start + 1 >= 3 && v[start] == L'(' && v[end] == L')' )
			return true;

		// Case 3: String is not enclosed in parentheses. Validation is
		// performed on a whitespace-free copy so that spaces cannot act
		// as false "operand" evidence around operators. The original `v`
		// is left untouched for the caller.
		std::wstring normalized;
		normalized.reserve( end - start + 1 );
		for ( size_t i = start; i <= end; ++i ) {
			const wchar_t c = v[i];
			if ( c != L' ' && c != L'\t' && c != L'\n' &&
			     c != L'\r' && c != L'\f' && c != L'\v' ) {
				normalized.push_back( c );
			}
		}

		auto isDigit = []( wchar_t c ) { return c >= L'0' && c <= L'9'; };

		// Valid end of a token to the left of an operator: digit, ')',
		// '#', or ']'. Letters are deliberately excluded: they cannot be
		// told apart from plain identifiers like "Jade" without a full
		// tokenizer.
		auto isValidLeftOperandEnd = [&]( wchar_t c ) {
			return isDigit( c ) || c == L')' || c == L'#' || c == L']';
		};

		// Valid start of a token to the right of an operator: digit,
		// '(', '#', '[', or a unary sign followed by a digit.
		auto isValidRightOperandStart = [&]( size_t pos ) {
			if ( pos >= normalized.size() )
				return false;
			const wchar_t c = normalized[pos];
			if ( isDigit( c ) || c == L'(' || c == L'#' || c == L'[' )
				return true;
			if ( ( c == L'-' || c == L'+' ) && pos + 1 < normalized.size() &&
			     isDigit( normalized[pos + 1] ) ) {
				return true;
			}
			return false;
		};

		size_t opPos = normalized.find_first_of( L"+-*/%^" );
		while ( opPos != std::wstring::npos ) {
			const wchar_t prevChar = ( opPos > 0 ) ? normalized[opPos - 1] : L'\0';
			const wchar_t nextChar = ( opPos + 1 < normalized.size() )
			                         ? normalized[opPos + 1] : L'\0';

			// "//" is not a valid division in a Rainmeter formula.
			const bool doubleSlash = ( prevChar == L'/' ) || ( nextChar == L'/' );

			if ( !doubleSlash ) {
				const bool leftOk = isValidLeftOperandEnd( prevChar );
				const bool rightOk = isValidRightOperandStart( opPos + 1 );

				// Both sides must be plausible operands. The old OR
				// logic accepted "Jade +18%" because the digit on the
				// right satisfied the check even though the left side
				// was a plain identifier.
				//
				// For '%', both sides are also required: a trailing '%'
				// such as "18%" is a percent suffix, not a modulo
				// operator.
				if ( leftOk && rightOk )
					return true;
			}

			opPos = normalized.find_first_of( L"+-*/%^", opPos + 1 );
		}

		return false;
	}



	/**
	 * @brief Get Rainmeter variable as integer.
	 *
	 * Retrieves Rainmeter variable and converts to Lua integer.
	 * Uses RmReplaceVariables internally.
	 *
	 * @param measure Measure instance.
	 * @param var Variable name (UTF-16).
	 * @param[out] out Result integer.
	 * @return true if variable exists and is numeric.
	 * @return false otherwise.
	 *
	 * @example
	 * @code{.cpp}
	 * lua_Integer value;
	 * if (util::RmVarInt(rain, L"#MyVar#", value)) {
	 *     // Use value
	 * }
	 * @endcode
	 */
	template <typename TMeasure> inline bool RmVarInt( TMeasure *measure, LPCWSTR var, lua_Integer &out ) {
		LPCWSTR value = RmReplaceVariables( measure->rm, var );
		if ( !value || wcscmp( value, var ) == 0 )
			return false;

		try {
			out = (lua_Integer)std::stoll( value );
			return true;
		} catch ( ... ) {
			return false;
		}
	}



	/**
	 * @brief Canonicalize Windows path.
	 *
	 * Converts relative path to absolute and normalizes (removes .., .).
	 * Uses GetFullPathNameW internally.
	 *
	 * @param path Input path (UTF-16).
	 * @return Canonicalized absolute path or empty string on error.
	 *
	 * @note Uses GetFullPathNameW internally.
	 *
	 * @example
	 * @code{.cpp}
	 * std::wstring abs = util::CanonicalizePath(L"..\\file.txt");
	 * // Returns "C:\\full\\path\\file.txt"
	 * @endcode
	 */
	inline std::wstring CanonicalizePath( const std::wstring &path ) {
		if ( path.empty() )
			return {};

		DWORD required = GetFullPathNameW( path.c_str(), 0, nullptr, nullptr );

		if ( required == 0 )
			return {};

		std::wstring buffer( required, L'\0' );

		DWORD len = GetFullPathNameW( path.c_str(), required, buffer.data(), nullptr );

		if ( len == 0 )
			return {};

		buffer.resize( len );
		return buffer;
	}



	/**
	 * @brief Checks whether a string is a valid Rainmeter variable identifier.
	 *
	 * Valid identifiers contain only ASCII letters, digits, or underscore.
	 */
	constexpr inline bool IsValidRainmeterVar( const std::wstring &name ) {
		if ( name.empty() )
			return false;

		// clang-format off
		return std::all_of( name.begin(), name.end(),
			[]( wchar_t ch ) {
				return ( ch == L'@' ) ||
				( ch == L'_' ) ||
				( ch >= L'a' && ch <= L'z' ) ||
				( ch >= L'A' && ch <= L'Z' ) ||
				( ch >= L'0' && ch <= L'9' );
			}
		);
		// clang-format on
	}
} // namespace util
