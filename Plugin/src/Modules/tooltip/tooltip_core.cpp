/**
 * @file tooltip_core.cpp
 * @brief Tooltip lifecycle, positioning and refresh logic.
 * @license GPL v2.0 License
 *
 * @details
 * Refresh strategy (the reason this tooltip is cheap):
 * - Render only when content/style changed, the monitor DPI changed or
 *   there is no bitmap yet
 * - Present (UpdateLayeredWindow) only after a render or a style change
 * - Otherwise only SetWindowPos is used to move the window
 * - Fading only changes the constant alpha of the window (see Window)
 */

#include "tooltip.hpp"

#include "tooltip_gdiplus.hpp"
#include "tooltip_renderer.hpp"
#include "tooltip_runtime.hpp"

#include <RainmeterAPI.hpp>
#include <utils/strings.hpp>

#include <algorithm>
#include <cmath>
#include <cstdlib>
#include <utility>

namespace tooltip {



	namespace {

		FileStamp stampOf( const std::string &path ) {
			FileStamp stamp;
			WIN32_FILE_ATTRIBUTE_DATA data{};

			if ( !path.empty() && GetFileAttributesExW( utf8_to_wstring( path ).c_str(), GetFileExInfoStandard, &data ) ) {
				stamp.Time = ( static_cast<ULONGLONG>( data.ftLastWriteTime.dwHighDateTime ) << 32 ) | data.ftLastWriteTime.dwLowDateTime;
				stamp.Size = ( static_cast<ULONGLONG>( data.nFileSizeHigh ) << 32 ) | data.nFileSizeLow;
			}

			return stamp;
		}



		/// @brief Loads @p path again when it or its file differs from what is cached.
		bool reloadBitmap( const std::string &path, std::string &cachedPath, FileStamp &cachedStamp, std::unique_ptr<Gdiplus::Bitmap> &bitmap, const char *kind, std::string &warning ) {
			const FileStamp stamp = stampOf( path );

			if ( path == cachedPath && stamp == cachedStamp )
				return false;

			cachedPath = path;
			cachedStamp = stamp;
			bitmap = path.empty() ? nullptr : Renderer::load( path );

			if ( !path.empty() && !bitmap )
				warning += std::string( "failed to load " ) + kind + ": " + path + "\n";

			return true;
		}

	} // namespace



	Tooltip::Tooltip() = default;



	Tooltip::~Tooltip() {
		destroy();
	}



	bool Tooltip::open( std::string text, Options options ) noexcept {
		try {
			if ( !Runtime::acquire() ) {
				Warning = "failed to initialize the rendering engine (GDI+, Direct2D or DirectWrite)";
				return false;
			}

			Acquired = true;

			Opts = std::move( options );
			Text = std::move( text );

			if ( !Win.create( Opts.Topmost, Opts.ClickThrough && !Opts.Interactive ) ) {
				Warning = "failed to create the window";
				destroy();
				return false;
			}

			Win.OnGone = &Tooltip::onGone;
			Win.OnPlace = &Tooltip::onPlace;
			Win.OnLink = &Tooltip::onLink;
			Win.Content = &Canvas;
			Win.Context = this;

			Dirty dirty;
			dirty.Render = true;
			dirty.Place = true;
			dirty.Style = true;
			dirty.Timer = true;
			dirty.Show = true;

			if ( !refresh( dirty ) ) {
				destroy();
				return false;
			}

			return true;
		} catch ( ... ) {
			destroy();
			return false;
		}
	}



	bool Tooltip::commit( Options options, std::string text, const Dirty &dirty ) noexcept {
		std::swap( Opts, options );
		Text.swap( text );

		if ( refresh( dirty ) )
			return true;

		// Keep the options that match what is on screen
		std::swap( Opts, options );
		Text.swap( text );

		return false;
	}



	bool Tooltip::moveTo( int x, int y ) noexcept {
		try {
			Opts.X = x;
			Opts.Y = y;
		} catch ( ... ) {
			return false;
		}

		Dirty dirty;
		dirty.Place = true;

		return refresh( dirty );
	}



	void Tooltip::show() noexcept {
		if ( !alive() )
			return;

		Win.AutoFadeMs = Opts.FadeDuration;
		Win.show( Opts.FadeDuration, true );
		Win.setTimeout( Opts.Timeout );
		unanchor();
	}



	void Tooltip::hide() noexcept {
		Win.AutoFadeMs = Opts.FadeDuration;
		Win.hide( Opts.FadeDuration );
	}



	bool Tooltip::visible() const noexcept {
		return Win.visible();
	}



	bool Tooltip::alive() const noexcept {
		return Win.Handle != nullptr;
	}



	void Tooltip::destroy() noexcept {
		Win.destroy();
		Canvas.release();

		// GDI+ objects must die before the runtime is released.
		Icon.reset();
		Image.reset();
		IconPath.clear();
		ImagePath.clear();
		IconStamp = {};
		ImageStamp = {};

		if ( Acquired ) {
			Acquired = false;
			Runtime::release();
		}

		// Last: the userdata is free to be collected from here on
		unanchor();
	}



	void Tooltip::close( std::uint32_t fadeMs ) noexcept {
		if ( fadeMs == 0 || !alive() || !Win.visible() ) {
			destroy();
			return;
		}

		Win.AutoFadeMs = Opts.FadeDuration;
		Win.close( fadeMs );
	}



	void Tooltip::onGone( void *context ) noexcept {
		// The window is already gone: release everything else (bitmaps, runtime reference).
		if ( context )
			static_cast<Tooltip *>( context )->destroy();
	}



	void Tooltip::onPlace( void *context ) noexcept {
		Dirty dirty;
		dirty.Place = true;

		if ( context )
			static_cast<Tooltip *>( context )->refresh( dirty );
	}



	std::string Tooltip::takeWarning() noexcept {
		std::string out;
		out.swap( Warning );
		return out;
	}



	bool Tooltip::loadImages() {
		const bool image = reloadBitmap( Opts.Image, ImagePath, ImageStamp, Image, "image", Warning );
		const bool icon = reloadBitmap( Opts.Icon, IconPath, IconStamp, Icon, "icon", Warning );

		return image || icon;
	}



	void Tooltip::applyBackdrop() {
		if ( Opts.Effect == AppliedEffect && Opts.BackdropCorner == AppliedCorner && Opts.Dark == AppliedDark && Opts.BackdropTint == AppliedTint )
			return;

		// Only touch the system when a backdrop is (or was) involved.
		const bool involved = Opts.Effect != Backdrop::None || AppliedEffect != Backdrop::None;

		AppliedEffect = Opts.Effect;
		AppliedCorner = Opts.BackdropCorner;
		AppliedDark = Opts.Dark;
		AppliedTint = Opts.BackdropTint;

		if ( !involved )
			return;

		const BackdropResult result = Win.setBackdrop( Opts.Effect, Opts.BackdropCorner, Opts.Dark, Opts.BackdropTint );

		if ( result == BackdropResult::Unsupported ) {
			if ( Opts.Effect == Backdrop::Acrylic )
				Warning += "acrylic requires Windows 10 1803 (build 17134) or newer\n";
			else
				Warning += "mica requires Windows 11 22H2 (build 22621) or newer\n";
		} else if ( result == BackdropResult::Failed )
			Warning += "failed to apply the backdrop\n";
	}



	bool Tooltip::refreshImpl( const Dirty &dirty ) {
		if ( !alive() )
			return false;

		POINT cursor{};
		GetCursorPos( &cursor );

		// An interactive tooltip stays where it appeared, or it could not be reached
		if ( Opts.Interactive && !dirty.Place && Win.visible() )
			cursor = Spot;
		else
			Spot = cursor;

		const POINT anchor{ Opts.X ? static_cast<LONG>( *Opts.X ) : cursor.x, Opts.Y ? static_cast<LONG>( *Opts.Y ) : cursor.y };

		const MonitorInfo monitor = MonitorInfo::at( anchor );

		const RECT &work = monitor.Work;
		const SIZE limit{ work.right - work.left, work.bottom - work.top };

		// DPI of the monitor and zoom of the skin, like its meters
		const double zoom = Rm ? static_cast<double>( RmGetSkinZoomScale( Rm ) ) : 1.0;
		const double scale = static_cast<double>( monitor.Dpi ) / 96.0 * ( zoom > 0.0 ? zoom : 1.0 );

		// The tail needs a side to point from, and a backdrop would fill around it
		const bool placed = Opts.Side != Placement::Cursor;
		const bool arrow = Opts.Arrow && placed && Opts.Effect == Backdrop::None;

		if ( Opts.Arrow && !arrow && !ArrowWarned ) {
			ArrowWarned = true;
			Warning += placed ? "arrow is not drawn with a backdrop\n" : "arrow needs a placement\n";
		}

		// Render only when needed
		bool rendered = false;
		const bool reloaded = ( dirty.Render || dirty.Show || Canvas.Bits == nullptr ) && loadImages();

		auto render = [&]( Placement side, int pos ) -> bool {
			const RenderRequest request{ Opts, Text, Icon.get(), Image.get(), scale, static_cast<int>( limit.cx ), static_cast<int>( limit.cy ), side, pos };

			if ( !Renderer::render( Canvas, request ) ) {
				// The surface may be half drawn: render again next time
				Canvas.release();
				Warning += "failed to draw the tooltip\n";
				return false;
			}

			ArrowSide = side;
			ArrowPos = pos;
			LastScale = scale;
			LastLimit = limit;
			rendered = true;
			return true;
		};

		// The side the tail has before knowing whether the tooltip must flip
		const Placement wanted = arrow ? opposite( Opts.Side ) : Placement::Cursor;
		const bool tailKept = ArrowSide == wanted || ( arrow && ArrowSide == Opts.Side );

		if ( dirty.Render || reloaded || Canvas.Bits == nullptr || !tailKept || scale != LastScale || limit.cx != LastLimit.cx || limit.cy != LastLimit.cy ) {
			if ( !render( tailKept ? ArrowSide : wanted, tailKept ? ArrowPos : -1 ) )
				return false;
		}

		// Position: flip near the edges, then clamp
		const int offsetX = static_cast<int>( std::lround( Opts.OffsetX * scale ) );
		const int offsetY = static_cast<int>( std::lround( Opts.OffsetY * scale ) );
		const int w = Canvas.Width;
		const int h = Canvas.Height;

		int x = 0;
		int y = 0;
		Placement side = Opts.Side;

		if ( placed ) {
			const int ax = static_cast<int>( anchor.x );
			const int ay = static_cast<int>( anchor.y );

			// Other side when it does not fit on the one asked for but fits there
			const bool before = side == Placement::Top || side == Placement::Left;
			const bool across = side == Placement::Top || side == Placement::Bottom;
			const int need = across ? offsetY + h : offsetX + w;
			const int roomBefore = across ? ay - static_cast<int>( work.top ) : ax - static_cast<int>( work.left );
			const int roomAfter = across ? static_cast<int>( work.bottom ) - ay : static_cast<int>( work.right ) - ax;

			if ( need > ( before ? roomBefore : roomAfter ) && need <= ( before ? roomAfter : roomBefore ) )
				side = opposite( side );

			x = side == Placement::Left ? ax - offsetX - w : side == Placement::Right ? ax + offsetX : ax - w / 2;
			y = side == Placement::Top ? ay - offsetY - h : side == Placement::Bottom ? ay + offsetY : ay - h / 2;
		} else {
			if ( Opts.X )
				x = *Opts.X;
			else {
				x = static_cast<int>( cursor.x ) + offsetX;

				if ( x + w > work.right )
					x = static_cast<int>( cursor.x ) - offsetX - w;
			}

			if ( Opts.Y )
				y = *Opts.Y;
			else {
				y = static_cast<int>( cursor.y ) + offsetY;

				if ( y + h > work.bottom )
					y = static_cast<int>( cursor.y ) - offsetY - h;
			}
		}

		x = ( std::max )( static_cast<int>( work.left ), ( std::min )( x, static_cast<int>( work.right ) - w ) );
		y = ( std::max )( static_cast<int>( work.top ), ( std::min )( y, static_cast<int>( work.bottom ) - h ) );

		// Point the tail at the anchor, also when flipped or pushed by an edge
		if ( arrow ) {
			const bool across = side == Placement::Top || side == Placement::Bottom;
			const int length = across ? w : h;
			const int at = ( std::clamp )( static_cast<int>( across ? anchor.x - x : anchor.y - y ), 0, length );
			const int pos = std::abs( at - length / 2 ) <= 1 ? -1 : at;

			if ( ( opposite( side ) != ArrowSide || pos != ArrowPos ) && !render( opposite( side ), pos ) )
				return false;
		}

		// Window attributes
		Win.AutoFadeMs = Opts.FadeDuration;
		Win.HideOnClick = Opts.HideOnClick;
		Win.DelayMs = Opts.Delay;
		// A tooltip that follows the pointer can never be reached
		Win.FollowCursor = Opts.FollowCursor && !Opts.X && !Opts.Y && !Opts.Interactive;

		if ( Opts.Interactive && Opts.FollowCursor && !FollowWarned ) {
			FollowWarned = true;
			Warning += "followCursor does not work with interactive\n";
		}

		if ( Opts.Interactive && Opts.ClickThroughAsked && !ClickThroughWarned ) {
			ClickThroughWarned = true;
			Warning += "clickThrough does not work with interactive\n";
		}

		if ( !Opts.Interactive && !Canvas.Links.empty() && !LinkWarned ) {
			LinkWarned = true;
			Warning += "links need interactive = true\n";
		}

		if ( dirty.Style ) {
			Win.setTopmost( Opts.Topmost );
			Win.setClickThrough( Opts.ClickThrough && !Opts.Interactive );
			Win.setInteractive( Opts.Interactive );
			Win.setLevel( Opts.Opacity );
			applyBackdrop();
		}

		// Present or just move
		if ( rendered || dirty.Style ) {
			if ( !Win.present( Canvas, x, y ) )
				return false;
		} else
			Win.moveTo( x, y );

		// Visibility (fade-in) and timer
		if ( dirty.Show ) {
			Win.show( Opts.FadeDuration, rendered );
			unanchor();
		}

		if ( dirty.Show || dirty.Timer )
			Win.setTimeout( Opts.Timeout );

		return true;
	}



	bool Tooltip::refresh( const Dirty &dirty ) noexcept {
		try {
			return refreshImpl( dirty );
		} catch ( ... ) {
			return false;
		}
	}

} // namespace tooltip
