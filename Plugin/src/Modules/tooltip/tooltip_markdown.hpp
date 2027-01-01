/**
 * @file tooltip_markdown.hpp
 * @brief Small Markdown reader for the text of the tooltip.
 * @license GPL v2.0 License
 *
 * @details
 * Only what a tooltip needs. Apart from tables, nothing spans two lines:
 * - `# `, `## ` and `### ` headings, `- ` and `* ` list items
 * - `**bold**`, `*italic*`, `***both***`, `~~strike~~`, `` `code` ``
 * - `_italic_` and `__bold__`, not inside a word
 * - `[text]{style}` with a name of `styles` or a color
 * - `[text](url)` links
 * - `| a | b |` lines make a table. A `|:--|--:|` line as the first or second
 *   one aligns the columns, as the second one it also makes the first a header
 * - a backslash before a punctuation mark keeps it as it is
 *
 * Anything that does not close is shown as it was written.
 */

#pragma once

#include <cstddef>
#include <cstdint>
#include <optional>
#include <string>
#include <string_view>
#include <vector>

#include "tooltip_options.hpp"

namespace tooltip::markdown {

	/**
	 * @struct Span
	 * @brief Attributes of a range of the clean text.
	 *
	 * Spans are listed from the outer one to the inner one, so applying them in
	 * order lets the inner color and size win.
	 */
	struct Span {
		std::uint32_t Start = 0; ///< UTF-16 units.
		std::uint32_t Length = 0;
		std::uint8_t Flags = 0; ///< FontFlags, added to the ones of the block.
		bool Code = false; ///< Fixed width font.
		std::optional<Rgba> Color;
		double Factor = 0.0; ///< Font size relative to the block, 0 keeps it.
		double Points = 0.0; ///< Font size in points, 0 keeps it.
	};



	/**
	 * @struct Link
	 * @brief A range of the clean text that opens an address.
	 */
	struct Link {
		std::uint32_t Start = 0;
		std::uint32_t Length = 0;
		std::wstring Url;
	};



	/**
	 * @struct Document
	 * @brief The text without the marks, and what they asked for.
	 */
	struct Document {
		std::wstring Text;
		std::vector<Span> Spans;
		std::vector<Link> Links;
	};



	/**
	 * @struct Part
	 * @brief A run of lines of text, or a table. Parts are drawn one below the other.
	 */
	struct Part {
		Document Body; ///< Used when @ref Rows is empty.
		std::vector<std::vector<Document>> Rows; ///< Cells of a table.
		std::vector<Align> Columns; ///< Alignment of each column of the table.
		bool Header = false; ///< The first row is the header.
	};



	/**
	 * @brief Reads the marks of one line of text, without headings, lists and tables.
	 *
	 * @param source Text with marks, such as the title.
	 * @param styles Named styles of `[text]{name}`. The `link` one styles the links.
	 */
	Document parseInline( std::wstring_view source, const Styles &styles );

	/**
	 * @brief Reads the marks of a text of many lines.
	 *
	 * @param source Text with marks.
	 * @param styles Same as parseInline().
	 */
	std::vector<Part> parse( std::wstring_view source, const Styles &styles );

	/**
	 * @brief Puts a backslash before every character that could be a mark.
	 *
	 * @param text UTF-8 text, such as a title that came from the network.
	 */
	std::string escape( std::string_view text );

} // namespace tooltip::markdown
