/**
 * @file tooltip_renderer.cpp
 * @brief Direct2D / DirectWrite renderer that draws a tooltip into a Surface.
 * @license GPL v2.0 License
 *
 * @details
 * Rendering happens in two passes:
 * 1. Measure: DirectWrite lays out the title and the body text and the image
 *    sizes are resolved, which gives the exact surface size
 * 2. Draw:    Direct2D (DC render target bound to the surface) draws the
 *    background, border, icon, image and text in a single BeginDraw/EndDraw
 *
 * Text goes through DirectWrite, so missing glyphs use the system font
 * fallback and color fonts (emoji) are drawn in color. GDI+ is used only to
 * decode image files and to pre-scale them with high quality filtering.
 */

#include "tooltip_renderer.hpp"

#include "tooltip_gdiplus.hpp"
#include "tooltip_markdown.hpp"
#include "tooltip_text.hpp"

#include <utils/strings.hpp>

#include <wrl/client.h>

#include <algorithm>
#include <cmath>
#include <utility>
#include <vector>

namespace tooltip {

	namespace {

		using Microsoft::WRL::ComPtr;

		constexpr double kPointToPixel = 96.0 / 72.0;
		constexpr double kBlockGap = 6.0;
		constexpr double kColumnGap = 16.0;
		constexpr double kArrowDepth = 7.0;
		constexpr double kArrowHalf = 8.0;
		constexpr double kPi = 3.14159265358979323846;
		constexpr float kUnbounded = 100000.0f;
		constexpr int kMaxSurface = 16384;

		// D2D1_DRAW_TEXT_OPTIONS_ENABLE_COLOR_FONT (Windows 8.1+), spelled as a value so
		// the module still builds with older SDK headers.
		constexpr D2D1_DRAW_TEXT_OPTIONS kColorFont = static_cast<D2D1_DRAW_TEXT_OPTIONS>( 0x4 );



		/// @brief 0xRRGGBBAA to a Direct2D color.
		inline D2D1_COLOR_F toColor( Rgba c ) noexcept {
			return D2D1::ColorF( static_cast<float>( ( c >> 24 ) & 0xFF ) / 255.0f, static_cast<float>( ( c >> 16 ) & 0xFF ) / 255.0f, static_cast<float>( ( c >> 8 ) & 0xFF ) / 255.0f, static_cast<float>( c & 0xFF ) / 255.0f );
		}



		/**
		 * @struct Block
		 * @brief A laid out piece of text and its measured size (device pixels).
		 */
		struct Block {
			ComPtr<IDWriteTextLayout> Layout;

			float Width = 0.0f; ///< Width of the widest line (rounded up).
			float Height = 0.0f; ///< Total height (rounded up).
			float Left = 0.0f; ///< Offset of the text inside the layout box (alignment).
			float FirstLine = 0.0f; ///< Height of the first line.
		};



		/// @brief The title, without marks when Markdown is read.
		markdown::Document readTitle( const std::string &source, const Options &options ) {
			if ( options.Markdown )
				return markdown::parseInline( utf8_to_wstring( source ), options.TextStyles );

			markdown::Document plain;
			plain.Text = utf8_to_wstring( source );
			return plain;
		}



		/// @brief The body, a single part of plain text without Markdown.
		std::vector<markdown::Part> readBody( const std::string &source, const Options &options ) {
			if ( options.Markdown )
				return markdown::parse( utf8_to_wstring( source ), options.TextStyles );

			std::vector<markdown::Part> parts( 1 );
			parts.front().Body.Text = utf8_to_wstring( source );
			return parts;
		}



		/// @brief Applies the fonts of the spans, before the block is measured.
		void applySpans( IDWriteTextLayout *layout, const markdown::Document &document, float sizePx, float pointPx ) {
			for ( const markdown::Span &span : document.Spans ) {
				if ( span.Length == 0 )
					continue;

				const DWRITE_TEXT_RANGE range{ span.Start, span.Length };

				if ( span.Flags & FontFlags::Bold )
					layout->SetFontWeight( DWRITE_FONT_WEIGHT_BOLD, range );

				if ( span.Flags & FontFlags::Italic )
					layout->SetFontStyle( DWRITE_FONT_STYLE_ITALIC, range );

				if ( span.Flags & FontFlags::Underline )
					layout->SetUnderline( TRUE, range );

				if ( span.Flags & FontFlags::Strikeout )
					layout->SetStrikethrough( TRUE, range );

				if ( span.Code )
					layout->SetFontFamilyName( L"Consolas", range );

				if ( span.Points > 0.0 )
					layout->SetFontSize( static_cast<float>( span.Points ) * pointPx, range );
				else if ( span.Factor > 0.0 )
					layout->SetFontSize( sizePx * static_cast<float>( span.Factor ), range );
			}
		}



		/**
		 * @brief Sets the color of the spans. The brushes belong to @p target, so this
		 * runs on every draw.
		 */
		void applyColors( ID2D1RenderTarget *target, IDWriteTextLayout *layout, const markdown::Document &document ) {
			for ( const markdown::Span &span : document.Spans ) {
				if ( !span.Color || span.Length == 0 )
					continue;

				ComPtr<ID2D1SolidColorBrush> brush;

				if ( SUCCEEDED( target->CreateSolidColorBrush( toColor( *span.Color ), brush.GetAddressOf() ) ) )
					layout->SetDrawingEffect( brush.Get(), DWRITE_TEXT_RANGE{ span.Start, span.Length } );
			}
		}



		/**
		 * @brief Adds the rectangles of the links of a block drawn at @p origin.
		 *
		 * @param bounds Part of the surface that was drawn, links outside of it are dropped.
		 */
		void addLinks( std::vector<LinkArea> &areas, IDWriteTextLayout *layout, const markdown::Document &document, D2D1_POINT_2F origin, const RECT &bounds ) {
			for ( const markdown::Link &link : document.Links ) {
				if ( link.Length == 0 )
					continue;

				// One rectangle for each line the link is on
				std::vector<DWRITE_HIT_TEST_METRICS> metrics( 8 );
				UINT32 count = 0;

				HRESULT hr = layout->HitTestTextRange( link.Start, link.Length, origin.x, origin.y, metrics.data(), static_cast<UINT32>( metrics.size() ), &count );

				if ( hr == E_NOT_SUFFICIENT_BUFFER ) {
					metrics.resize( count );
					hr = layout->HitTestTextRange( link.Start, link.Length, origin.x, origin.y, metrics.data(), count, &count );
				}

				if ( FAILED( hr ) )
					continue;

				// What an ellipsis cut off keeps its position past the layout box
				const float right = origin.x + layout->GetMaxWidth();

				for ( UINT32 i = 0; i < count; ++i ) {
					const DWRITE_HIT_TEST_METRICS &m = metrics[i];

					// Cut off entirely by the ellipsis, there is nothing to click
					if ( m.isTrimmed )
						continue;

					RECT area{ static_cast<LONG>( std::floor( m.left ) ), static_cast<LONG>( std::floor( m.top ) ), static_cast<LONG>( std::ceil( ( std::min )( m.left + m.width, right ) ) ), static_cast<LONG>( std::ceil( m.top + m.height ) ) };

					if ( IntersectRect( &area, &area, &bounds ) )
						areas.push_back( { area, link.Url } );
				}
			}
		}



		/**
		 * @brief Returns @p name when the family is installed, "Segoe UI" otherwise.
		 *
		 * DirectWrite would silently pick some default for an unknown family, which
		 * makes a wrong font name hard to notice. Falling back explicitly keeps the
		 * result predictable.
		 */
		std::wstring resolveFamily( IDWriteFactory *factory, const std::string &name ) {
			std::wstring wide = utf8_to_wstring( name );

			if ( wide.empty() )
				return L"Segoe UI";

			ComPtr<IDWriteFontCollection> collection;

			if ( SUCCEEDED( factory->GetSystemFontCollection( collection.GetAddressOf(), FALSE ) ) && collection ) {
				UINT32 index = 0;
				BOOL exists = FALSE;

				if ( SUCCEEDED( collection->FindFamilyName( wide.c_str(), &index, &exists ) ) && exists )
					return wide;
			}

			return L"Segoe UI";
		}



		/**
		 * @brief Builds and measures a text block.
		 *
		 * @param limit    Maximum block width. kUnbounded means no limit.
		 * @param wrap     Wrap lines at @p limit. When false the text is one line per
		 *                 explicit newline and is trimmed with an ellipsis if @p ellipsis.
		 * @param ellipsis Trim overflowing text with "…" (lines that do not wrap).
		 */
		bool buildBlock( IDWriteFactory *factory, Block &block, const markdown::Document &document, const std::wstring &family, float sizePx, float pointPx, std::uint8_t style, float limit, bool wrap, Align align, bool ellipsis ) {

			const std::wstring &text = document.Text;

			ComPtr<IDWriteTextFormat> format;

			// clang-format off
	HRESULT hr = factory->CreateTextFormat(
		family.c_str(),
		nullptr,
		( style & FontFlags::Bold )   ? DWRITE_FONT_WEIGHT_BOLD  : DWRITE_FONT_WEIGHT_NORMAL,
		( style & FontFlags::Italic ) ? DWRITE_FONT_STYLE_ITALIC : DWRITE_FONT_STYLE_NORMAL,
		DWRITE_FONT_STRETCH_NORMAL,
		( std::max )( 1.0f, sizePx ),
		TextEngine::locale(),
		format.GetAddressOf()
	);
			// clang-format on

			if ( FAILED( hr ) )
				return false;

			format->SetWordWrapping( wrap ? DWRITE_WORD_WRAPPING_WRAP : DWRITE_WORD_WRAPPING_NO_WRAP );
			format->SetParagraphAlignment( DWRITE_PARAGRAPH_ALIGNMENT_NEAR );

			switch ( align ) {
			case Align::Center:
				format->SetTextAlignment( DWRITE_TEXT_ALIGNMENT_CENTER );
				break;
			case Align::Right:
				format->SetTextAlignment( DWRITE_TEXT_ALIGNMENT_TRAILING );
				break;
			default:
				format->SetTextAlignment( DWRITE_TEXT_ALIGNMENT_LEADING );
				break;
			}

			// clang-format off
	hr = factory->CreateTextLayout(
		text.c_str(),
		static_cast<UINT32>( text.size() ),
		format.Get(),
		wrap ? limit : kUnbounded,
		kUnbounded,
		block.Layout.GetAddressOf()
	);
			// clang-format on

			if ( FAILED( hr ) )
				return false;

			const DWRITE_TEXT_RANGE all{ 0, static_cast<UINT32>( text.size() ) };

			if ( style & FontFlags::Underline )
				block.Layout->SetUnderline( TRUE, all );

			if ( style & FontFlags::Strikeout )
				block.Layout->SetStrikethrough( TRUE, all );

			applySpans( block.Layout.Get(), document, sizePx, pointPx );

			if ( ellipsis ) {
				ComPtr<IDWriteInlineObject> sign;

				if ( SUCCEEDED( factory->CreateEllipsisTrimmingSign( block.Layout.Get(), sign.GetAddressOf() ) ) ) {
					const DWRITE_TRIMMING trimming{ DWRITE_TRIMMING_GRANULARITY_CHARACTER, 0, 0 };
					block.Layout->SetTrimming( &trimming, sign.Get() );
				}
			}

			DWRITE_TEXT_METRICS metrics{};

			if ( FAILED( block.Layout->GetMetrics( &metrics ) ) )
				return false;

			// +1 keeps the last glyph from being clipped by rounding.
			const float width = ( std::min )( std::ceil( metrics.width ) + 1.0f, limit );

			if ( !wrap ) {
				// Single line blocks: shrink the layout box to the text (or to the limit, which
				// engages the ellipsis) so the alignment of explicit lines is relative to it.
				block.Layout->SetMaxWidth( width );

				if ( FAILED( block.Layout->GetMetrics( &metrics ) ) )
					return false;
			}

			block.Width = width;
			block.Height = std::ceil( metrics.height );
			block.Left = metrics.left;
			block.FirstLine = block.Height;

			// Only the first line is asked for, the call still reports how many exist
			DWRITE_LINE_METRICS line{};
			UINT32 lines = 0;

			block.Layout->GetLineMetrics( &line, 1, &lines );

			if ( lines > 1 ) {
				std::vector<DWRITE_LINE_METRICS> every( lines );

				if ( SUCCEEDED( block.Layout->GetLineMetrics( every.data(), lines, &lines ) ) )
					block.FirstLine = every.front().height;
			}

			return true;
		}



		/**
		 * @struct Piece
		 * @brief A laid out run of lines or table cell, placed inside the body.
		 */
		struct Piece {
			markdown::Document Doc;
			Block Text;

			float Span = 0.0f; ///< Width that Options::Alignment places as a whole.
			float X = 0.0f; ///< Offset inside that width.
			float Y = 0.0f; ///< Offset from the top of the body.
		};



		/**
		 * @struct Body
		 * @brief The pieces of the body and their size.
		 */
		struct Body {
			std::vector<Piece> Pieces;
			float Width = 0.0f;
			float Height = 0.0f;
		};



		/// @brief What every block of the body is built with.
		struct TextSetup {
			IDWriteFactory *Factory;
			const std::wstring &Family;
			float SizePx;
			float PointPx;
			std::uint8_t Style;
			float Limit; ///< Width of the content.
			Align Alignment;
			bool Wrap; ///< Options::Wrap
		};



		/// @brief Adds a run of lines below what the body already has.
		bool addText( Body &body, const TextSetup &setup, markdown::Document document ) {
			Piece piece;
			piece.Doc = std::move( document );

			if ( !buildBlock( setup.Factory, piece.Text, piece.Doc, setup.Family, setup.SizePx, setup.PointPx, setup.Style, setup.Limit, setup.Wrap, setup.Alignment, !setup.Wrap ) )
				return false;

			// The layout box is as wide as the limit, its own offset is taken out
			piece.Span = piece.Text.Width;
			piece.X = -piece.Text.Left;
			piece.Y = body.Height;

			body.Width = ( std::max )( body.Width, piece.Text.Width );
			body.Height += piece.Text.Height;
			body.Pieces.push_back( std::move( piece ) );
			return true;
		}



		/**
		 * @brief Widths of the columns: the ones of their text, or, when the table
		 * does not fit, the narrow ones keep theirs and the wide ones share the rest.
		 */
		std::vector<float> fitColumns( const std::vector<float> &natural, float available ) {
			std::vector<float> widths( natural );
			float total = 0.0f;

			for ( const float width : natural )
				total += width;

			if ( total <= available )
				return widths;

			std::vector<bool> kept( natural.size(), false );
			std::size_t open = natural.size();
			float rest = available;
			bool changed = true;

			while ( changed && open > 0 ) {
				const float share = rest / static_cast<float>( open );
				changed = false;

				for ( std::size_t c = 0; c < natural.size(); ++c ) {
					if ( !kept[c] && natural[c] <= share ) {
						kept[c] = true;
						rest -= natural[c];
						--open;
						changed = true;
					}
				}
			}

			for ( std::size_t c = 0; c < natural.size(); ++c ) {
				if ( !kept[c] )
					widths[c] = ( std::max )( 1.0f, std::floor( rest / static_cast<float>( open ) ) );
			}

			return widths;
		}



		/// @brief Adds a table below what the body already has.
		bool addTable( Body &body, const TextSetup &setup, const markdown::Part &table, float gap ) {
			std::size_t columns = 0;

			for ( const auto &row : table.Rows )
				columns = ( std::max )( columns, row.size() );

			if ( columns == 0 )
				return true;

			auto styleOf = [&]( std::size_t row ) -> std::uint8_t {
				return row == 0 && table.Header ? static_cast<std::uint8_t>( setup.Style | FontFlags::Bold ) : setup.Style;
			};

			// Width of each column with every cell in one line
			std::vector<float> natural( columns, 0.0f );

			for ( std::size_t r = 0; r < table.Rows.size(); ++r ) {
				for ( std::size_t c = 0; c < table.Rows[r].size(); ++c ) {
					Block block;

					if ( !buildBlock( setup.Factory, block, table.Rows[r][c], setup.Family, setup.SizePx, setup.PointPx, styleOf( r ), kUnbounded, false, Align::Left, false ) )
						return false;

					natural[c] = ( std::max )( natural[c], block.Width );
				}
			}

			const float gaps = gap * static_cast<float>( columns - 1 );
			const std::vector<float> widths = fitColumns( natural, setup.Limit - gaps );

			float span = gaps;

			for ( const float width : widths )
				span += width;

			// With more columns than room, the gaps alone go past the limit
			span = ( std::min )( span, setup.Limit );

			for ( std::size_t r = 0; r < table.Rows.size(); ++r ) {
				float x = 0.0f;
				float rowH = 0.0f;

				for ( std::size_t c = 0; c < columns; ++c ) {
					// A short row still has the height of a line
					Piece piece;

					if ( c < table.Rows[r].size() )
						piece.Doc = table.Rows[r][c];

					const Align align = c < table.Columns.size() ? table.Columns[c] : Align::Left;

					if ( !buildBlock( setup.Factory, piece.Text, piece.Doc, setup.Family, setup.SizePx, setup.PointPx, styleOf( r ), widths[c], setup.Wrap, align, !setup.Wrap ) )
						return false;

					// A cell that does not wrap still takes its column, for the alignment
					if ( !setup.Wrap )
						piece.Text.Layout->SetMaxWidth( widths[c] );

					piece.Span = span;
					piece.X = x;
					piece.Y = body.Height;

					rowH = ( std::max )( rowH, piece.Text.Height );
					x += widths[c] + gap;
					body.Pieces.push_back( std::move( piece ) );
				}

				body.Height += rowH;
			}

			body.Width = ( std::max )( body.Width, span );
			return true;
		}



		/**
		 * @brief Pre-scales a GDI+ bitmap with high quality filtering and uploads it as a Direct2D bitmap.
		 */
		ComPtr<ID2D1Bitmap> uploadBitmap( ID2D1RenderTarget *target, Gdiplus::Bitmap *source, int width, int height ) {
			ComPtr<ID2D1Bitmap> result;

			if ( !source || width < 1 || height < 1 )
				return result;

			const int srcW = static_cast<int>( source->GetWidth() );
			const int srcH = static_cast<int>( source->GetHeight() );

			if ( srcW < 1 || srcH < 1 )
				return result;

			Gdiplus::Bitmap scaled( width, height, PixelFormat32bppPARGB );

			if ( scaled.GetLastStatus() != Gdiplus::Ok )
				return result;

			{
				Gdiplus::Graphics g( &scaled );
				g.SetCompositingMode( Gdiplus::CompositingModeSourceCopy );
				g.SetInterpolationMode( Gdiplus::InterpolationModeHighQualityBicubic );
				g.SetPixelOffsetMode( Gdiplus::PixelOffsetModeHalf );

				Gdiplus::ImageAttributes attributes;
				attributes.SetWrapMode( Gdiplus::WrapModeTileFlipXY );

				// clang-format off
		g.DrawImage(
			source,
			Gdiplus::Rect( 0, 0, width, height ),
			0, 0, srcW, srcH,
			Gdiplus::UnitPixel,
			&attributes
		);
				// clang-format on
			}

			Gdiplus::BitmapData data{};
			const Gdiplus::Rect whole( 0, 0, width, height );

			if ( scaled.LockBits( &whole, Gdiplus::ImageLockModeRead, PixelFormat32bppPARGB, &data ) != Gdiplus::Ok )
				return result;

			// clang-format off
	const D2D1_BITMAP_PROPERTIES properties = D2D1::BitmapProperties(
		D2D1::PixelFormat( DXGI_FORMAT_B8G8R8A8_UNORM, D2D1_ALPHA_MODE_PREMULTIPLIED ),
		96.0f,
		96.0f
	);

	target->CreateBitmap(
		D2D1::SizeU( static_cast<UINT32>( width ), static_cast<UINT32>( height ) ),
		data.Scan0,
		static_cast<UINT32>( data.Stride ),
		properties,
		result.GetAddressOf()
	);
			// clang-format on

			scaled.UnlockBits( &data );

			return result;
		}



		/// @brief Start / end points of a gradient line for a rectangle, matching GDI+ unscaled angles.
		void gradientLine( double angleDegrees, float w, float h, D2D1_POINT_2F &start, D2D1_POINT_2F &end ) {
			const double a = angleDegrees * kPi / 180.0;
			const double dx = std::cos( a );
			const double dy = std::sin( a );
			const double half = 0.5 * ( std::fabs( w * dx ) + std::fabs( h * dy ) );
			const double cx = w / 2.0;
			const double cy = h / 2.0;

			start = D2D1::Point2F( static_cast<float>( cx - dx * half ), static_cast<float>( cy - dy * half ) );
			end = D2D1::Point2F( static_cast<float>( cx + dx * half ), static_cast<float>( cy + dy * half ) );
		}



		ComPtr<ID2D1Brush> makeFillBrush( ID2D1RenderTarget *target, const Fill &fill, float w, float h ) {
			ComPtr<ID2D1Brush> brush;

			if ( fill.Gradient ) {
				const D2D1_GRADIENT_STOP stops[2] = { { 0.0f, toColor( fill.From ) }, { 1.0f, toColor( fill.To ) } };

				ComPtr<ID2D1GradientStopCollection> collection;

				if ( SUCCEEDED( target->CreateGradientStopCollection( stops, 2, collection.GetAddressOf() ) ) ) {
					D2D1_LINEAR_GRADIENT_BRUSH_PROPERTIES properties{};
					gradientLine( fill.Angle, w, h, properties.startPoint, properties.endPoint );

					ComPtr<ID2D1LinearGradientBrush> gradient;

					if ( SUCCEEDED( target->CreateLinearGradientBrush( properties, collection.Get(), gradient.GetAddressOf() ) ) ) {
						gradient.As( &brush );
						return brush;
					}
				}
			}

			ComPtr<ID2D1SolidColorBrush> solid;

			if ( SUCCEEDED( target->CreateSolidColorBrush( toColor( fill.From ), solid.GetAddressOf() ) ) )
				solid.As( &brush );

			return brush;
		}



		/**
		 * @brief Outline of a rounded box with a triangle on one side.
		 *
		 * @param box   Rounded rectangle, already inset for the border.
		 * @param side  Side of the box that gets the triangle.
		 * @param pos   Center of the triangle along that side, -1 for the middle.
		 * @param depth Height of the triangle.
		 * @param half  Half of its base.
		 */
		ComPtr<ID2D1PathGeometry> makeBalloon( const D2D1_ROUNDED_RECT &box, Placement side, float pos, float depth, float half ) {
			ComPtr<ID2D1PathGeometry> result;
			ID2D1Factory *factory = TextEngine::d2d();

			if ( !factory )
				return result;

			const D2D1_RECT_F &r = box.rect;
			const bool across = side == Placement::Top || side == Placement::Bottom;

			// Keep the base clear of the round corners
			const float from = ( across ? r.left : r.top ) + box.radiusX + half;
			const float to = ( across ? r.right : r.bottom ) - box.radiusX - half;
			const float middle = ( across ? r.left + r.right : r.top + r.bottom ) / 2.0f;
			const float at = pos < 0.0f || to < from ? middle : ( std::clamp )( pos, from, to );

			const float edge = side == Placement::Top ? r.top : side == Placement::Bottom ? r.bottom : side == Placement::Left ? r.left : r.right;
			const float out = side == Placement::Top || side == Placement::Left ? -1.0f : 1.0f;

			auto point = [&]( float along, float away ) {
				return across ? D2D1::Point2F( along, away ) : D2D1::Point2F( away, along );
			};

			ComPtr<ID2D1RoundedRectangleGeometry> body;
			ComPtr<ID2D1PathGeometry> tail;
			ComPtr<ID2D1PathGeometry> joined;
			ComPtr<ID2D1GeometrySink> sink;

			if ( FAILED( factory->CreateRoundedRectangleGeometry( box, body.GetAddressOf() ) ) || FAILED( factory->CreatePathGeometry( tail.GetAddressOf() ) ) || FAILED( tail->Open( sink.GetAddressOf() ) ) )
				return result;

			// The base goes one pixel into the box, so the union leaves no seam
			sink->BeginFigure( point( at - half, edge - out ), D2D1_FIGURE_BEGIN_FILLED );
			sink->AddLine( point( at, edge + out * depth ) );
			sink->AddLine( point( at + half, edge - out ) );
			sink->EndFigure( D2D1_FIGURE_END_CLOSED );

			if ( FAILED( sink->Close() ) )
				return result;

			sink.Reset();

			if ( FAILED( factory->CreatePathGeometry( joined.GetAddressOf() ) ) || FAILED( joined->Open( sink.GetAddressOf() ) ) )
				return result;

			const HRESULT combined = body->CombineWithGeometry( tail.Get(), D2D1_COMBINE_MODE_UNION, nullptr, sink.Get() );

			if ( SUCCEEDED( sink->Close() ) && SUCCEEDED( combined ) )
				result = joined;

			return result;
		}



		bool renderImpl( Surface &surface, const RenderRequest &rq ) {
			IDWriteFactory *factory = TextEngine::dwrite();

			if ( !factory )
				return false;

			const Options &o = rq.Opts;
			const double s = rq.Scale > 0.0 ? rq.Scale : 1.0;

			// Metrics in device pixels
			const float ml = static_cast<float>( o.Padding.Left * s );
			const float mt = static_cast<float>( o.Padding.Top * s );
			const float mr = static_cast<float>( o.Padding.Right * s );
			const float mb = static_cast<float>( o.Padding.Bottom * s );
			const float borderW = static_cast<float>( o.BorderWidth * s );
			const float blockGap = static_cast<float>( kBlockGap * s );
			const int iconPx = ( std::max )( 1, static_cast<int>( std::lround( o.IconSize * s ) ) );
			const float iconGap = static_cast<float>( o.IconGap * s );

			const bool hasTitle = !o.Title.empty();
			const bool hasIcon = hasTitle && rq.Icon != nullptr;
			const bool hasImage = rq.Image != nullptr;
			const bool hasText = !rq.Text.empty();

			// The tail takes room next to the box
			const float depth = rq.ArrowSide == Placement::Cursor ? 0.0f : static_cast<float>( std::round( kArrowDepth * s ) );
			const float depthX = rq.ArrowSide == Placement::Left || rq.ArrowSide == Placement::Right ? depth : 0.0f;
			const float depthY = depth - depthX;

			// The tooltip never grows past the work area, with or without maxWidth
			const float maxW = static_cast<float>( rq.MaxWidth > 0 ? ( std::min )( rq.MaxWidth, kMaxSurface ) : kMaxSurface ) - depthX;
			const float maxH = static_cast<float>( rq.MaxHeight > 0 ? ( std::min )( rq.MaxHeight, kMaxSurface ) : kMaxSurface ) - depthY;
			const float outerW = o.MaxWidth > 0.0 ? ( std::min )( static_cast<float>( o.MaxWidth * s ), maxW ) : maxW;

			const float limit = ( std::max )( 1.0f, outerW - ml - mr );

			// Text blocks
			const std::wstring textFamily = resolveFamily( factory, o.Font );
			const std::wstring titleFamily = o.TitleFont.empty() ? textFamily : resolveFamily( factory, o.TitleFont );

			const float textPx = static_cast<float>( o.FontSize * s * kPointToPixel );
			const double titleSize = o.TitleFontSize > 0.0 ? o.TitleFontSize : o.FontSize + 1.0;
			const float titlePx = static_cast<float>( titleSize * s * kPointToPixel );

			Block title;
			Body body;

			// The title has no headings, lists or tables
			const markdown::Document titleDoc = hasTitle ? readTitle( o.Title, o ) : markdown::Document{};
			const float pointPx = static_cast<float>( s * kPointToPixel );

			float rowW = 0.0f;
			float rowH = 0.0f;

			if ( hasTitle ) {
				const float avail = hasIcon ? ( std::max )( 1.0f, limit - static_cast<float>( iconPx ) - iconGap ) : limit;

				// clang-format off
		if ( !buildBlock( factory, title, titleDoc, titleFamily, titlePx, pointPx,
		                  o.TitleFontStyle, avail, o.Wrap, o.Wrap ? o.Alignment : Align::Left, !o.Wrap ) )
			return false;
				// clang-format on

				rowW = title.Width + ( hasIcon ? static_cast<float>( iconPx ) + iconGap : 0.0f );
				rowH = ( std::max )( title.Height, hasIcon ? static_cast<float>( iconPx ) : 0.0f );
			}

			int imageW = 0;
			int imageH = 0;

			if ( hasImage ) {
				const float srcW = static_cast<float>( rq.Image->GetWidth() );
				const float srcH = static_cast<float>( rq.Image->GetHeight() );

				if ( srcW < 1.0f || srcH < 1.0f )
					return false;

				float w = 0.0f;
				float h = 0.0f;

				if ( o.ImageWidth > 0.0 && o.ImageHeight > 0.0 ) {
					w = static_cast<float>( o.ImageWidth * s );
					h = static_cast<float>( o.ImageHeight * s );
				} else if ( o.ImageWidth > 0.0 ) {
					w = static_cast<float>( o.ImageWidth * s );
					h = w * srcH / srcW;
				} else if ( o.ImageHeight > 0.0 ) {
					h = static_cast<float>( o.ImageHeight * s );
					w = h * srcW / srcH;
				} else {
					w = static_cast<float>( srcW * s );
					h = static_cast<float>( srcH * s );
				}

				if ( w > limit ) {
					h *= limit / w;
					w = limit;
				}

				const float limitH = ( std::max )( 1.0f, maxH - mt - mb );

				if ( h > limitH ) {
					w *= limitH / h;
					h = limitH;
				}

				imageW = ( std::max )( 1, static_cast<int>( std::lround( w ) ) );
				imageH = ( std::max )( 1, static_cast<int>( std::lround( h ) ) );
			}

			if ( hasText ) {
				const TextSetup setup{ factory, textFamily, textPx, pointPx, o.FontStyle, limit, o.Alignment, o.Wrap };
				const float columnGap = static_cast<float>( kColumnGap * s );

				for ( markdown::Part &part : readBody( rq.Text, o ) ) {
					const bool ok = part.Rows.empty() ? addText( body, setup, std::move( part.Body ) ) : addTable( body, setup, part, columnGap );

					if ( !ok )
						return false;
				}
			}

			const int blocks = ( hasTitle ? 1 : 0 ) + ( hasImage ? 1 : 0 ) + ( hasText ? 1 : 0 );

			const float contentW = ( std::max )( { rowW, static_cast<float>( imageW ), body.Width } );
			float contentH = rowH + static_cast<float>( imageH ) + body.Height;

			if ( blocks > 1 )
				contentH += blockGap * static_cast<float>( blocks - 1 );

			const float fullH = std::ceil( contentH + mt + mb );
			const bool clipped = fullH > maxH;

			const int width = static_cast<int>( ( std::clamp )( std::ceil( contentW + ml + mr ), 1.0f, maxW ) );
			const int height = static_cast<int>( ( std::clamp )( fullH, 1.0f, maxH ) );

			// Corner radius.
			// With a backdrop the system clips the window itself, so the drawn shape must
			// match the system corner (8 = round / default, 4 = small, 0 = none).
			double radius = o.Radius;

			if ( o.Effect != Backdrop::None ) {
				switch ( o.BackdropCorner ) {
				case Corner::Small:
					radius = 4.0;
					break;
				case Corner::None:
					radius = 0.0;
					break;
				default:
					radius = 8.0;
					break;
				}
			}

			// Draw pass: the box is shifted when the tail is above or to the left of it
			const int surfaceW = width + static_cast<int>( depthX );
			const int surfaceH = height + static_cast<int>( depthY );
			const float boxX = rq.ArrowSide == Placement::Left ? depth : 0.0f;
			const float boxY = rq.ArrowSide == Placement::Top ? depth : 0.0f;

			if ( !surface.resize( surfaceW, surfaceH ) )
				return false;

			surface.clear();

			auto alignX = [&]( float blockW ) -> float {
				switch ( o.Alignment ) {
				case Align::Center:
					return ( contentW - blockW ) / 2.0f;
				case Align::Right:
					return contentW - blockW;
				default:
					return 0.0f;
				}
			};

			auto draw = [&]() -> HRESULT {
				ID2D1DCRenderTarget *rt = TextEngine::target();

				if ( !rt )
					return E_FAIL;

				const RECT bounds{ 0, 0, surfaceW, surfaceH };
				HRESULT hr = rt->BindDC( surface.Dc, &bounds );

				if ( FAILED( hr ) )
					return hr;

				// A second attempt after a lost target must not add the links twice
				surface.Links.clear();

				// Part of the box that shows content, in surface pixels
				const RECT shown{ static_cast<LONG>( boxX ), static_cast<LONG>( boxY ), static_cast<LONG>( boxX ) + width, static_cast<LONG>( boxY + ( clipped ? ( std::max )( 0.0f, static_cast<float>( height ) - mb ) : static_cast<float>( height ) ) ) };

				rt->BeginDraw();
				rt->SetTransform( D2D1::Matrix3x2F::Identity() );
				rt->SetAntialiasMode( D2D1_ANTIALIAS_MODE_PER_PRIMITIVE );
				rt->SetTextAntialiasMode( D2D1_TEXT_ANTIALIAS_MODE_GRAYSCALE );
				rt->Clear( D2D1::ColorF( 0.0f, 0.0f, 0.0f, 0.0f ) );

				// background + border (the border is centered on the same path as the fill)
				{
					const D2D1_RECT_F rect = D2D1::RectF( boxX + borderW / 2.0f, boxY + borderW / 2.0f, boxX + static_cast<float>( width ) - borderW / 2.0f, boxY + static_cast<float>( height ) - borderW / 2.0f );

					const float r = ( std::min )( static_cast<float>( radius * s ), ( std::min )( rect.right - rect.left, rect.bottom - rect.top ) / 2.0f );

					const D2D1_ROUNDED_RECT rounded = D2D1::RoundedRect( rect, r, r );

					ComPtr<ID2D1PathGeometry> balloon;

					if ( depth > 0.0f )
						balloon = makeBalloon( rounded, rq.ArrowSide, static_cast<float>( rq.ArrowPos ), depth, static_cast<float>( kArrowHalf * s ) );

					ComPtr<ID2D1Brush> fill = makeFillBrush( rt, o.Background, static_cast<float>( surfaceW ), static_cast<float>( surfaceH ) );

					if ( fill ) {
						if ( balloon )
							rt->FillGeometry( balloon.Get(), fill.Get() );
						else
							rt->FillRoundedRectangle( rounded, fill.Get() );
					}

					if ( borderW > 0.0f && ( o.BorderColor & 0xFF ) != 0 ) {
						ComPtr<ID2D1SolidColorBrush> border;

						if ( SUCCEEDED( rt->CreateSolidColorBrush( toColor( o.BorderColor ), border.GetAddressOf() ) ) ) {
							if ( balloon )
								rt->DrawGeometry( balloon.Get(), border.Get(), borderW );
							else
								rt->DrawRoundedRectangle( rounded, border.Get(), borderW );
						}
					}
				}

				// The content is laid out relative to the box
				rt->SetTransform( D2D1::Matrix3x2F::Translation( boxX, boxY ) );

				float y = mt;

				// Content that does not fit stops at the bottom margin
				if ( clipped )
					rt->PushAxisAlignedClip( D2D1::RectF( 0.0f, 0.0f, static_cast<float>( width ), ( std::max )( 0.0f, static_cast<float>( height ) - mb ) ), D2D1_ANTIALIAS_MODE_ALIASED );

				// title row
				if ( hasTitle ) {
					float x = ml + alignX( rowW );
					const float titleTop = ( rowH - title.Height ) / 2.0f;

					if ( hasIcon ) {
						ComPtr<ID2D1Bitmap> icon = uploadBitmap( rt, rq.Icon, iconPx, iconPx );

						if ( icon ) {
							// Beside the first line, without leaving the row
							const float top = std::round( y + ( std::max )( 0.0f, titleTop + ( title.FirstLine - static_cast<float>( iconPx ) ) / 2.0f ) );
							const float left = std::round( x );

							// clang-format off
					rt->DrawBitmap(
						icon.Get(),
						D2D1::RectF( left, top, left + static_cast<float>( iconPx ), top + static_cast<float>( iconPx ) ),
						1.0f,
						D2D1_BITMAP_INTERPOLATION_MODE_LINEAR
					);
							// clang-format on
						}

						x += static_cast<float>( iconPx ) + iconGap;
					}

					ComPtr<ID2D1SolidColorBrush> brush;

					if ( SUCCEEDED( rt->CreateSolidColorBrush( toColor( o.TitleColor.value_or( o.TextColor ) ), brush.GetAddressOf() ) ) ) {
						const D2D1_POINT_2F at = D2D1::Point2F( x - title.Left, y + titleTop );

						applyColors( rt, title.Layout.Get(), titleDoc );
						rt->DrawTextLayout( at, title.Layout.Get(), brush.Get(), kColorFont );
						addLinks( surface.Links, title.Layout.Get(), titleDoc, D2D1::Point2F( at.x + boxX, at.y + boxY ), shown );
					}

					y += rowH + blockGap;
				}

				// image
				if ( hasImage ) {
					ComPtr<ID2D1Bitmap> image = uploadBitmap( rt, rq.Image, imageW, imageH );

					if ( image ) {
						const float left = std::round( ml + alignX( static_cast<float>( imageW ) ) );
						const float top = std::round( y );

						// clang-format off
				rt->DrawBitmap(
					image.Get(),
					D2D1::RectF( left, top, left + static_cast<float>( imageW ), top + static_cast<float>( imageH ) ),
					static_cast<float>( o.ImageOpacity ) / 255.0f,
					D2D1_BITMAP_INTERPOLATION_MODE_LINEAR
				);
						// clang-format on
					}

					y += static_cast<float>( imageH ) + blockGap;
				}

				// text
				if ( hasText ) {
					ComPtr<ID2D1SolidColorBrush> brush;

					if ( SUCCEEDED( rt->CreateSolidColorBrush( toColor( o.TextColor ), brush.GetAddressOf() ) ) ) {
						for ( const Piece &piece : body.Pieces ) {
							const D2D1_POINT_2F at = D2D1::Point2F( ml + alignX( piece.Span ) + piece.X, y + piece.Y );

							applyColors( rt, piece.Text.Layout.Get(), piece.Doc );
							rt->DrawTextLayout( at, piece.Text.Layout.Get(), brush.Get(), kColorFont );
							addLinks( surface.Links, piece.Text.Layout.Get(), piece.Doc, D2D1::Point2F( at.x + boxX, at.y + boxY ), shown );
						}
					}
				}

				if ( clipped )
					rt->PopAxisAlignedClip();

				return rt->EndDraw();
			};

			HRESULT hr = draw();

			if ( hr == D2DERR_RECREATE_TARGET ) {
				TextEngine::resetTarget();
				hr = draw();
			}

			return SUCCEEDED( hr );
		}

	} // namespace



	bool Renderer::render( Surface &surface, const RenderRequest &request ) noexcept {
		try {
			return renderImpl( surface, request );
		} catch ( ... ) {
			return false;
		}
	}



	std::unique_ptr<Gdiplus::Bitmap> Renderer::load( const std::string &path ) noexcept {
		try {
			const std::wstring wide = utf8_to_wstring( path );

			Gdiplus::Bitmap source( wide.c_str(), FALSE );
			if ( source.GetLastStatus() != Gdiplus::Ok )
				return nullptr;

			const INT w = static_cast<INT>( source.GetWidth() );
			const INT h = static_cast<INT>( source.GetHeight() );

			if ( w <= 0 || h <= 0 )
				return nullptr;

			auto copy = std::make_unique<Gdiplus::Bitmap>( w, h, PixelFormat32bppPARGB );
			if ( copy->GetLastStatus() != Gdiplus::Ok )
				return nullptr;

			{
				Gdiplus::Graphics g( copy.get() );
				g.SetCompositingMode( Gdiplus::CompositingModeSourceCopy );
				g.DrawImage( &source, Gdiplus::Rect( 0, 0, w, h ) );
			}

			return copy;
		} catch ( ... ) {
			return nullptr;
		}
	}

} // namespace tooltip
