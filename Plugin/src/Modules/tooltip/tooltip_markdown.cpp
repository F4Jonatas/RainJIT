/**
 * @file tooltip_markdown.cpp
 * @brief Small Markdown reader for the text of the tooltip.
 * @license GPL v2.0 License
 */

#include "tooltip_markdown.hpp"

#include <utils/strings.hpp>

#include <Windows.h>

#include <algorithm>

namespace tooltip::markdown {

	namespace {

		/// @brief Deepest nesting read, so a hostile text cannot exhaust the stack.
		constexpr int kMaxDepth = 16;

		constexpr Rgba kLinkColor = 0x6CB6FFFF;

		constexpr std::size_t kNone = std::wstring_view::npos;



		bool isPunct( wchar_t c ) noexcept {
			return ( c >= L'!' && c <= L'/' ) || ( c >= L':' && c <= L'@' ) || ( c >= L'[' && c <= L'`' ) || ( c >= L'{' && c <= L'~' );
		}



		bool isSpace( wchar_t c ) noexcept {
			return c == L' ' || c == L'\t' || c == 0x00A0;
		}



		bool isWord( wchar_t c ) noexcept {
			return IsCharAlphaNumericW( c ) != FALSE;
		}



		std::wstring_view trim( std::wstring_view text ) noexcept {
			while ( !text.empty() && isSpace( text.front() ) )
				text.remove_prefix( 1 );

			while ( !text.empty() && isSpace( text.back() ) )
				text.remove_suffix( 1 );

			return text;
		}



		/**
		 * @struct Reader
		 * @brief Reads one line into a document.
		 */
		struct Reader {
			std::wstring_view Line;
			const Styles &Named;
			Document &Out;



			std::uint32_t position() const noexcept {
				return static_cast<std::uint32_t>( Out.Text.size() );
			}



			/// @brief Closing backtick of the one at @p i, kNone when there is none.
			std::size_t codeEnd( std::size_t i, std::size_t to ) const noexcept {
				const std::size_t end = Line.find( L'`', i + 1 );
				return end != kNone && end < to && end > i + 1 ? end : kNone;
			}



			/// @brief Closing mark of the one at @p i, counting the nested ones.
			std::size_t matching( std::size_t i, std::size_t to, wchar_t open, wchar_t close ) const noexcept {
				int level = 0;

				for ( std::size_t j = i; j < to; ++j ) {
					const wchar_t c = Line[j];

					if ( c == L'\\' )
						++j;
					else if ( c == L'`' && open == L'[' ) {
						const std::size_t end = codeEnd( j, to );

						if ( end != kNone )
							j = end;
					} else if ( c == open )
						++level;
					else if ( c == close && --level == 0 )
						return j;
				}

				return kNone;
			}



			/// @brief Last character of the link or style that starts at @p i, kNone when it is neither.
			std::size_t bracketLast( std::size_t i, std::size_t to ) const noexcept {
				const std::size_t end = matching( i, to, L'[', L']' );

				if ( end == kNone || end + 1 >= to )
					return kNone;

				if ( Line[end + 1] == L'(' )
					return matching( end + 1, to, L'(', L')' );

				if ( Line[end + 1] == L'{' )
					return matching( end + 1, to, L'{', L'}' );

				return kNone;
			}



			/// @brief Start of the run of @p n marks that closes an emphasis, kNone when there is none.
			std::size_t closer( std::size_t from, std::size_t to, wchar_t mark, std::size_t n ) const noexcept {
				for ( std::size_t j = from; j < to; ) {
					const wchar_t c = Line[j];

					if ( c == L'\\' ) {
						j += 2;
						continue;
					}

					if ( c == L'`' ) {
						const std::size_t end = codeEnd( j, to );
						j = end != kNone ? end + 1 : j + 1;
						continue;
					}

					if ( c == L'[' ) {
						const std::size_t last = bracketLast( j, to );
						j = last != kNone ? last + 1 : j + 1;
						continue;
					}

					if ( c != mark ) {
						++j;
						continue;
					}

					std::size_t m = 1;

					while ( j + m < to && Line[j + m] == mark )
						++m;

					// A run of three also closes one or two, the rest of it stays inside
					const bool fits = n == 3 ? m == 3 : m == n || m == 3;

					if ( fits && !isSpace( Line[j - 1] ) && !( mark == L'_' && j + m < Line.size() && isWord( Line[j + m] ) ) )
						return j + m - n;

					j += m;
				}

				return kNone;
			}



			void write( std::size_t from, std::size_t to, int depth ) {
				for ( std::size_t i = from; i < to; ) {
					const wchar_t c = Line[i];

					if ( c == L'\\' && i + 1 < to && isPunct( Line[i + 1] ) ) {
						Out.Text.push_back( Line[i + 1] );
						i += 2;
						continue;
					}

					if ( c == L'`' ) {
						const std::size_t end = codeEnd( i, to );

						if ( end != kNone ) {
							Span span;
							span.Start = position();
							span.Length = static_cast<std::uint32_t>( end - i - 1 );
							span.Code = true;

							Out.Text.append( Line.substr( i + 1, end - i - 1 ) );
							Out.Spans.push_back( span );
							i = end + 1;
							continue;
						}
					}

					if ( c == L'[' && depth < kMaxDepth && bracket( i, to, depth ) )
						continue;

					if ( c == L'*' || c == L'_' || c == L'~' ) {
						std::size_t n = 1;

						while ( i + n < to && Line[i + n] == c )
							++n;

						if ( depth < kMaxDepth && emphasis( i, n, to, depth ) )
							continue;

						Out.Text.append( n, c );
						i += n;
						continue;
					}

					Out.Text.push_back( c );
					++i;
				}
			}



			/// @brief Writes the span @p span around the text between @p from and @p to.
			void wrap( Span span, std::size_t from, std::size_t to, int depth ) {
				const std::size_t index = Out.Spans.size();

				span.Start = position();
				Out.Spans.push_back( span );

				write( from, to, depth + 1 );

				Out.Spans[index].Length = position() - Out.Spans[index].Start;
			}



			bool emphasis( std::size_t &i, std::size_t n, std::size_t to, int depth ) {
				const wchar_t mark = Line[i];
				const std::size_t after = i + n;

				if ( n > 3 || ( mark == L'~' && n != 2 ) || after >= to || isSpace( Line[after] ) )
					return false;

				if ( mark == L'_' && i > 0 && isWord( Line[i - 1] ) )
					return false;

				const std::size_t end = closer( after, to, mark, n );

				if ( end == kNone || end <= after )
					return false;

				Span span;

				if ( mark == L'~' )
					span.Flags = FontFlags::Strikeout;
				else {
					if ( n != 1 )
						span.Flags = FontFlags::Bold;

					if ( n != 2 )
						span.Flags = static_cast<std::uint8_t>( span.Flags | FontFlags::Italic );
				}

				wrap( span, after, end, depth );
				i = end + n;
				return true;
			}



			/// @brief `[text](url)` or `[text]{style}`.
			bool bracket( std::size_t &i, std::size_t to, int depth ) {
				const std::size_t last = bracketLast( i, to );

				if ( last == kNone )
					return false;

				const std::size_t end = matching( i, to, L'[', L']' );

				if ( end == i + 1 )
					return false;

				const std::wstring_view inside = trim( Line.substr( end + 2, last - end - 2 ) );

				if ( inside.empty() )
					return false;

				Span span;

				if ( Line[end + 1] == L'(' ) {
					Link link;
					link.Start = position();

					for ( std::size_t j = 0; j < inside.size(); ++j ) {
						if ( inside[j] == L'\\' && j + 1 < inside.size() && isPunct( inside[j + 1] ) )
							++j;

						link.Url.push_back( inside[j] );
					}

					span.Color = kLinkColor;
					span.Flags = FontFlags::Underline;

					// `styles.link` replaces the underline and, when it has one, the color
					if ( const auto found = Named.find( "link" ); found != Named.end() ) {
						span.Flags = found->second.Flags;
						span.Points = found->second.Size;

						if ( found->second.Color )
							span.Color = found->second.Color;
					}

					const std::size_t index = Out.Links.size();
					Out.Links.push_back( std::move( link ) );

					wrap( span, i + 1, end, depth );

					Out.Links[index].Length = position() - Out.Links[index].Start;
				} else {
					const std::string name = wstring_to_utf8( std::wstring( inside ) );

					if ( const auto found = Named.find( name ); found != Named.end() ) {
						span.Color = found->second.Color;
						span.Flags = found->second.Flags;
						span.Points = found->second.Size;
					} else {
						Rgba color = 0;

						if ( !parseColor( name, color ) )
							return false;

						span.Color = color;
					}

					wrap( span, i + 1, end, depth );
				}

				i = last + 1;
				return true;
			}
		};



		/// @brief Headings and list items, then the marks of the rest of the line.
		void readLine( std::wstring_view line, const Styles &styles, Document &out ) {
			Reader reader{ line, styles, out };
			std::size_t from = 0;
			std::size_t level = 0;

			while ( level < line.size() && level < 4 && line[level] == L'#' )
				++level;

			if ( level >= 1 && level <= 3 && level < line.size() && line[level] == L' ' ) {
				Span span;
				span.Flags = FontFlags::Bold;
				span.Factor = level == 1 ? 1.35 : level == 2 ? 1.2 : 1.1;

				reader.wrap( span, level + 1, line.size(), 0 );
				return;
			}

			std::size_t indent = 0;

			while ( indent < line.size() && line[indent] == L' ' )
				++indent;

			if ( indent + 1 < line.size() && ( line[indent] == L'-' || line[indent] == L'*' ) && line[indent + 1] == L' ' ) {
				out.Text.append( indent, L' ' );
				out.Text.append( L"\u2022  " );
				from = indent + 2;
			}

			reader.write( from, line.size(), 0 );
		}



		/**
		 * @brief Cells of a `| a | b |` line.
		 *
		 * @return false when the line is not a row of a table. A `|` inside code, a
		 *         link or a style, or after a backslash, does not end a cell.
		 */
		bool splitRow( std::wstring_view line, const Styles &styles, std::vector<std::wstring_view> &cells ) {
			line = trim( line );
			cells.clear();

			if ( line.size() < 2 || line.front() != L'|' || line.back() != L'|' )
				return false;

			Document unused;
			const Reader reader{ line, styles, unused };
			std::size_t start = 1;

			for ( std::size_t j = 1; j < line.size(); ++j ) {
				const wchar_t c = line[j];

				if ( c == L'\\' )
					++j;
				else if ( c == L'`' ) {
					const std::size_t end = reader.codeEnd( j, line.size() );

					if ( end != kNone )
						j = end;
				} else if ( c == L'[' ) {
					const std::size_t last = reader.bracketLast( j, line.size() );

					if ( last != kNone )
						j = last;
				} else if ( c == L'|' ) {
					cells.push_back( trim( line.substr( start, j - start ) ) );
					start = j + 1;
				}
			}

			// The last mark must close the last cell
			return start == line.size();
		}



		/// @brief Reads a `|:--|--:|` row into the alignment of the columns.
		bool readRule( const std::vector<std::wstring_view> &cells, std::vector<Align> &columns ) {
			std::vector<Align> read;

			for ( std::wstring_view cell : cells ) {
				const bool left = !cell.empty() && cell.front() == L':';

				if ( left )
					cell.remove_prefix( 1 );

				const bool right = !cell.empty() && cell.back() == L':';

				if ( right )
					cell.remove_suffix( 1 );

				if ( cell.empty() || cell.find_first_not_of( L'-' ) != kNone )
					return false;

				read.push_back( right ? ( left ? Align::Center : Align::Right ) : Align::Left );
			}

			columns = std::move( read );
			return true;
		}

	} // namespace



	Document parseInline( std::wstring_view source, const Styles &styles ) {
		Document out;
		Reader reader{ source, styles, out };

		reader.write( 0, source.size(), 0 );
		return out;
	}



	std::vector<Part> parse( std::wstring_view source, const Styles &styles ) {
		std::vector<Part> parts;
		std::vector<std::wstring_view> cells;

		// Whether the last part is a table, or lines of text
		bool table = false;
		std::size_t start = 0;

		while ( start <= source.size() ) {
			const std::size_t newline = source.find( L'\n', start );
			const std::size_t end = newline == kNone ? source.size() : newline;

			std::wstring_view line = source.substr( start, end - start );

			if ( !line.empty() && line.back() == L'\r' )
				line.remove_suffix( 1 );

			if ( splitRow( line, styles, cells ) ) {
				if ( parts.empty() || !table ) {
					parts.emplace_back();
					table = true;
				}

				Part &part = parts.back();

				// The rule is the first or the second line, elsewhere it is a row like any other
				const bool rule = part.Rows.size() <= 1 && part.Columns.empty() && readRule( cells, part.Columns );

				if ( rule )
					part.Header = part.Rows.size() == 1;
				else {
					std::vector<Document> row;
					row.reserve( cells.size() );

					for ( const std::wstring_view cell : cells )
						row.push_back( parseInline( cell, styles ) );

					part.Rows.push_back( std::move( row ) );
				}
			} else {
				if ( parts.empty() || table ) {
					parts.emplace_back();
					table = false;
				} else
					parts.back().Body.Text.push_back( L'\n' );

				readLine( line, styles, parts.back().Body );
			}

			if ( newline == kNone )
				break;

			start = newline + 1;
		}

		return parts;
	}



	std::string escape( std::string_view text ) {
		constexpr std::string_view marks = "\\`*_~[](){}#-|";

		std::string out;
		out.reserve( text.size() );

		for ( const char c : text ) {
			if ( marks.find( c ) != std::string_view::npos )
				out.push_back( '\\' );

			out.push_back( c );
		}

		return out;
	}

} // namespace tooltip::markdown
