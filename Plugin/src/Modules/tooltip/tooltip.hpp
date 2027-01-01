/**
 * @file tooltip.hpp
 * @brief Custom layered tooltip bound to a Lua object.
 * @license GPL v2.0 License
 *
 * Provides a lightweight tooltip drawn with Direct2D / DirectWrite into a
 * per-pixel-alpha layered window. The bitmap is rendered only when the
 * content or style changes; moving or fading the tooltip never redraws it.
 *
 * @details
 * - All strings exposed to Lua are UTF-8
 * - Colors are 0xRRGGBBAA numbers or Rainmeter strings
 * - The text and the title read a small Markdown (see tooltip_markdown.hpp)
 * - `interactive` tooltips stay under the pointer and have clickable links
 * - Text uses the system font fallback and color glyphs (emoji)
 * - Every tooltip owns its own window and a content-sized bitmap
 * - `fadeDuration` animates show / hide (and `destroy( fadeDuration )`)
 * - Lifetime is tied to the Lua userdata: `destroy()` or `__gc` release
 *   the window, so no Finalize hook is required in the plugin
 *
 * @example
 * @code{.lua}
 * local tooltip = require("tooltip")
 * local tt = tooltip("Hello 😀", { title = "Info", timeout = 3000, fadeDuration = 200 })
 * tt:update("World")
 * tt:destroy( 200 )
 * @endcode
 */

#pragma once

#include <Windows.h>

#include <memory>
#include <optional>
#include <string>

#include "tooltip_options.hpp"
#include "tooltip_surface.hpp"
#include "tooltip_window.hpp"

struct lua_State;
struct Measure;

namespace Gdiplus {
	class Bitmap;
}

namespace tooltip {

	/**
	 * @struct FileStamp
	 * @brief Tells whether an image file changed. All zeros when it cannot be read.
	 */
	struct FileStamp {
		ULONGLONG Time = 0;
		ULONGLONG Size = 0;

		bool operator==( const FileStamp & ) const = default;
	};



	/**
	 * @struct Tooltip
	 * @brief A single tooltip: options, content, window and cached bitmaps.
	 *
	 * This struct is not copyable. It is heap-allocated by the Lua constructor
	 * and owned by a userdata.
	 */
	struct Tooltip {

		/// @brief Current merged options.
		Options Opts;

		/// @brief Current body text (UTF-8).
		std::string Text;

		/// @brief Pending warning for the host to log (cleared by takeWarning()).
		std::string Warning;

		/// @brief Layered window.
		Window Win;

		/// @brief Content-sized pixel surface.
		Surface Canvas;

		/// @brief Cached title icon.
		std::unique_ptr<Gdiplus::Bitmap> Icon;

		/// @brief Cached image.
		std::unique_ptr<Gdiplus::Bitmap> Image;

		/// @brief Path that produced @ref Icon.
		std::string IconPath;

		/// @brief Path that produced @ref Image.
		std::string ImagePath;

		/// @brief State of the file behind @ref Icon.
		FileStamp IconStamp;

		/// @brief State of the file behind @ref Image.
		FileStamp ImageStamp;

		/// @brief Work area size that limited the last render.
		SIZE LastLimit{};

		/// @brief Main Lua state, owner of @ref Anchor.
		lua_State *State = nullptr;

		/// @brief Registry reference that keeps the userdata alive during `destroy( fade )`.
		int Anchor = -2; // LUA_NOREF

		/// @brief Rainmeter measure API handle, for the zoom of the skin.
		void *Rm = nullptr;

		/// @brief Tail drawn by the last render.
		Placement ArrowSide = Placement::Cursor;
		int ArrowPos = -1;

		/// @brief Zoom and DPI scale of the last render.
		double LastScale = 0.0;

		/// @brief Cursor position the tooltip was last placed from.
		POINT Spot{};

		/// @brief True once the log said why the tail is not drawn.
		bool ArrowWarned = false;

		/// @name True once the log said what `interactive` does not go with
		/// @{
		bool FollowWarned = false;
		bool ClickThroughWarned = false;
		bool LinkWarned = false;
		/// @}

		/// @brief True while this tooltip holds a Runtime reference.
		bool Acquired = false;

		/// @name Backdrop state last applied to the window
		/// @{
		Backdrop AppliedEffect = Backdrop::None;
		Corner AppliedCorner = Corner::Default;
		std::optional<bool> AppliedDark;
		std::optional<Rgba> AppliedTint;
		/// @}



		Tooltip();
		~Tooltip();

		Tooltip( const Tooltip & ) = delete;
		Tooltip &operator=( const Tooltip & ) = delete;



		/**
		 * @brief Acquires shared resources, creates the window and shows the tooltip.
		 *
		 * @param text    Initial body text (UTF-8, may be empty).
		 * @param options Initial options.
		 * @return true on success. On failure the object is left destroyed.
		 */
		bool open( std::string text, Options options ) noexcept;

		/**
		 * @brief Replaces text/options and refreshes the tooltip.
		 *
		 * @param options Merged options.
		 * @param text    New body text.
		 * @param dirty   What changed (decides redraw vs. move).
		 * @return true on success.
		 */
		bool commit( Options options, std::string text, const Dirty &dirty ) noexcept;

		/**
		 * @brief Moves the tooltip to an absolute position without redrawing.
		 *
		 * @param x Screen X.
		 * @param y Screen Y.
		 */
		bool moveTo( int x, int y ) noexcept;

		/// @brief Shows the tooltip (fade-in when fadeDuration is set) and restarts the auto-hide timer.
		void show() noexcept;

		/// @brief Hides the tooltip (fade-out when fadeDuration is set).
		void hide() noexcept;

		/// @brief True when the tooltip is currently visible.
		bool visible() const noexcept;

		/// @brief True until the tooltip is destroyed.
		bool alive() const noexcept;

		/// @brief Releases the window, bitmaps and the Runtime reference at once (idempotent).
		void destroy() noexcept;

		/**
		 * @brief Destroys the tooltip after an optional fade-out.
		 *
		 * The resources are released when the fade ends, even if the script dropped
		 * the object. Showing or updating the tooltip during the fade cancels the
		 * destruction; hiding it does not.
		 *
		 * @param fadeMs Fade-out time. 0 is the same as destroy().
		 */
		void close( std::uint32_t fadeMs ) noexcept;

		/// @brief Window callback: the window destroyed itself at the end of a fade-out.
		static void onGone( void *context ) noexcept;

		/// @brief Window callback: positions the tooltip at the current cursor.
		static void onPlace( void *context ) noexcept;

		/**
		 * @brief Window callback: a link was clicked.
		 *
		 * Calls `onlink` of the script, or opens http and https addresses.
		 */
		static void onLink( void *context, const std::wstring &url ) noexcept;

		/// @brief Returns and clears the pending warning.
		std::string takeWarning() noexcept;

		/**
		 * @brief Re-renders (if needed), repositions and presents the window.
		 *
		 * @param dirty What changed since the last refresh.
		 * @return true on success.
		 */
		bool refresh( const Dirty &dirty ) noexcept;

		/**
		 * @brief Reloads icon/image bitmaps when their paths or files changed.
		 *
		 * @return true when a bitmap was reloaded.
		 */
		bool loadImages();

		/**
		 * @brief Holds a reference to the userdata, so `__gc` cannot cut a destroy fade.
		 *
		 * @param L     Lua state running the call.
		 * @param index Stack index of the userdata.
		 */
		void anchor( lua_State *L, int index );

		/// @brief Drops the reference taken by anchor() (idempotent).
		void unanchor() noexcept;

		/**
		 * @brief Applies the backdrop options to the window when they changed.
		 *
		 * Adds a warning when the operating system does not support the effect.
		 */
		void applyBackdrop();

		/// @brief Throwing implementation behind refresh().
		bool refreshImpl( const Dirty &dirty );
	};

} // namespace tooltip



/**
 * @brief Lua module entry point for Tooltip.
 *
 * Called when Lua executes `require("tooltip")`.
 *
 * @param L Lua state.
 * @return 1 (module table with __call metamethod).
 *
 * @note Requires a Measure* pointer as upvalue 1.
 */
extern "C" int luaopen_tooltip( lua_State *L );



namespace tooltip {

	/**
	 * @brief Register the tooltip Lua module into package.preload.
	 *
	 * Consistent with depot::RegisterModule, xml::RegisterModule and
	 * html::RegisterModule.
	 *
	 * @param L    Lua state.
	 * @param measure Rainmeter measure context (passed as upvalue to luaopen_tooltip).
	 *
	 * @example
	 * @code{.cpp}
	 * tooltip::RegisterModule( L, rain );
	 * @endcode
	 */
	void RegisterModule( lua_State *L, Measure *measure );

} // namespace tooltip
