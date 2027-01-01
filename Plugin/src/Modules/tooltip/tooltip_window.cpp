/**
 * @file tooltip_window.cpp
 * @brief Layered tooltip window, fade animation and monitor helpers implementation.
 * @license GPL v2.0 License
 */

#include "tooltip_window.hpp"

#include <windowsx.h>

#include <algorithm>
#include <cmath>
#include <cstdlib>
#include <cwchar>

#pragma comment( lib, "advapi32.lib" )

namespace tooltip {

	namespace {

		constexpr const wchar_t *kClassName = L"RainJIT.Tooltip";
		constexpr UINT_PTR kTimeoutTimer = 1;
		constexpr UINT_PTR kFadeTimer = 2;
		constexpr UINT_PTR kDelayTimer = 3;
		constexpr UINT_PTR kGraceTimer = 4;
		constexpr UINT kGrace = 400; // ms the pointer has to reach an interactive tooltip
		constexpr UINT kFadeInterval = 15; // ms (the system timer resolution is ~15.6 ms)
		constexpr std::uint32_t kMaxFade = 60000; // ms



		/**
		 * @brief Window procedure of the tooltip window.
		 *
		 * Refuses activation and forwards the timers and the mouse to the owning
		 * Window. Mouse messages only arrive without click-through.
		 */
		LRESULT CALLBACK windowProc( HWND hwnd, UINT msg, WPARAM wParam, LPARAM lParam ) {
			if ( msg == WM_MOUSEACTIVATE )
				return MA_NOACTIVATE;

			auto *self = reinterpret_cast<Window *>( GetWindowLongPtrW( hwnd, GWLP_USERDATA ) );

			if ( !self || self->Handle != hwnd )
				return DefWindowProcW( hwnd, msg, wParam, lParam );

			switch ( msg ) {
			case WM_TIMER:
				self->onTimer( static_cast<UINT_PTR>( wParam ) );
				return 0;

			case WM_MOUSEMOVE:
				self->onPointer();
				return 0;

			case WM_MOUSELEAVE:
				self->onLeave();
				return 0;

			case WM_LBUTTONUP:
				// Nothing may touch the Window after this: the script can destroy it
				self->onClick( POINT{ GET_X_LPARAM( lParam ), GET_Y_LPARAM( lParam ) } );
				return 0;

			case WM_SETCURSOR: {
				POINT point{};

				if ( LOWORD( lParam ) == HTCLIENT && GetCursorPos( &point ) && ScreenToClient( hwnd, &point ) && self->linkAt( point ) ) {
					SetCursor( LoadCursorW( nullptr, IDC_HAND ) );
					return TRUE;
				}

				break;
			}

			default:
				break;
			}

			return DefWindowProcW( hwnd, msg, wParam, lParam );
		}



		HHOOK g_mouseHook = nullptr;
		HWINEVENTHOOK g_hideHook = nullptr;



		/// @brief True while the calling thread runs a menu loop.
		bool menuOpen() noexcept {
			GUITHREADINFO info{};
			info.cbSize = sizeof( info );

			return GetGUIThreadInfo( GetCurrentThreadId(), &info ) && ( info.flags & ( GUI_INMENUMODE | GUI_POPUPMENUMODE | GUI_SYSTEMMENUMODE ) ) != 0;
		}



		/// @brief Button presses and wheel turns. Draggable skins get the non-client ones.
		bool isPress( WPARAM message ) noexcept {
			switch ( message ) {
			case WM_LBUTTONDOWN:
			case WM_LBUTTONDBLCLK:
			case WM_RBUTTONDOWN:
			case WM_RBUTTONDBLCLK:
			case WM_MBUTTONDOWN:
			case WM_MBUTTONDBLCLK:
			case WM_XBUTTONDOWN:
			case WM_XBUTTONDBLCLK:
			case WM_NCLBUTTONDOWN:
			case WM_NCLBUTTONDBLCLK:
			case WM_NCRBUTTONDOWN:
			case WM_NCRBUTTONDBLCLK:
			case WM_NCMBUTTONDOWN:
			case WM_NCMBUTTONDBLCLK:
			case WM_NCXBUTTONDOWN:
			case WM_NCXBUTTONDBLCLK:
			case WM_MOUSEWHEEL:
			case WM_MOUSEHWHEEL:
				return true;

			default:
				return false;
			}
		}



		/// @brief The Window behind a thread window, or nullptr when it is not a tooltip.
		Window *tooltipOf( HWND hwnd ) noexcept {
			wchar_t name[32]{};

			if ( GetClassNameW( hwnd, name, 32 ) == 0 || std::wcscmp( name, kClassName ) != 0 )
				return nullptr;

			auto *self = reinterpret_cast<Window *>( GetWindowLongPtrW( hwnd, GWLP_USERDATA ) );

			return self && self->Handle == hwnd ? self : nullptr;
		}



		/**
		 * @brief EnumThreadWindows callback: hides the tooltips that asked for it.
		 *
		 * @p target is the window of the press: an interactive tooltip stays when it
		 * is pressed itself.
		 */
		BOOL CALLBACK hidePressed( HWND hwnd, LPARAM target ) {
			Window *self = tooltipOf( hwnd );

			if ( self && self->HideOnClick && !( self->Interactive && hwnd == reinterpret_cast<HWND>( target ) ) && ( self->visible() || self->pending() ) )
				self->dismiss( self->AutoFadeMs );

			return TRUE;
		}



		/// @brief EnumThreadWindows callback: moves the tooltips that follow the pointer.
		BOOL CALLBACK follow( HWND hwnd, LPARAM ) {
			Window *self = tooltipOf( hwnd );

			if ( self && self->FollowCursor && self->OnPlace && self->visible() )
				self->OnPlace( self->Context );

			return TRUE;
		}



		/// @brief EnumThreadWindows callback: hides the tooltips of the skin in @p skin.
		BOOL CALLBACK hideOfSkin( HWND hwnd, LPARAM skin ) {
			Window *self = tooltipOf( hwnd );

			if ( self && self->Skin == reinterpret_cast<HWND>( skin ) && ( self->visible() || self->pending() ) )
				self->dismiss( self->AutoFadeMs );

			return TRUE;
		}



		/**
		 * @brief WH_MOUSE hook of the main thread.
		 *
		 * Runs before the message is dispatched, so an action of the skin can still
		 * show the tooltip again.
		 */
		LRESULT CALLBACK mouseProc( int code, WPARAM wParam, LPARAM lParam ) {
			if ( code == HC_ACTION ) {
				const auto *mouse = reinterpret_cast<const MOUSEHOOKSTRUCT *>( lParam );

				if ( isPress( wParam ) )
					EnumThreadWindows( GetCurrentThreadId(), hidePressed, reinterpret_cast<LPARAM>( mouse ? mouse->hwnd : nullptr ) );
				else if ( wParam == WM_MOUSEMOVE || wParam == WM_NCMOUSEMOVE )
					EnumThreadWindows( GetCurrentThreadId(), follow, 0 );
			}

			return CallNextHookEx( nullptr, code, wParam, lParam );
		}



		/// @brief Window event of the main thread: a window was hidden.
		void CALLBACK windowHidden( HWINEVENTHOOK, DWORD, HWND hwnd, LONG object, LONG child, DWORD, DWORD ) {
			// The event arrives later: the window may be visible again
			if ( hwnd && object == OBJID_WINDOW && child == CHILDID_SELF && !IsWindowVisible( hwnd ) )
				EnumThreadWindows( GetCurrentThreadId(), hideOfSkin, reinterpret_cast<LPARAM>( hwnd ) );
		}



		using GetDpiForMonitorFn = HRESULT( WINAPI * )( HMONITOR, int, UINT *, UINT * );



		/// @brief Resolves shcore!GetDpiForMonitor lazily (not available before Windows 8.1).
		GetDpiForMonitorFn resolveGetDpiForMonitor() noexcept {
			static const GetDpiForMonitorFn fn = []() -> GetDpiForMonitorFn {
				HMODULE shcore = LoadLibraryW( L"shcore.dll" );

				if ( !shcore )
					return nullptr;

				return reinterpret_cast<GetDpiForMonitorFn>( GetProcAddress( shcore, "GetDpiForMonitor" ) );
			}();

			return fn;
		}



		// System backdrop, resolved at runtime so the module builds with any SDK

		// DWM attribute ids (dwmapi.h, Windows 11 SDK)
		constexpr DWORD kDwmUseImmersiveDarkMode = 20;
		constexpr DWORD kDwmWindowCornerPref = 33;
		constexpr DWORD kDwmBorderColor = 34;
		constexpr DWORD kDwmSystemBackdropType = 38;

		constexpr DWORD kDwmColorDefault = 0xFFFFFFFF;
		constexpr DWORD kDwmColorNone = 0xFFFFFFFE;

		// SetWindowCompositionAttribute ids and accent states (undocumented, stable since Windows 10)
		constexpr DWORD kWcaForceActiveWindowAppearance = 15;
		constexpr DWORD kWcaAccentPolicy = 19;
		constexpr DWORD kAccentDisabled = 0;
		constexpr DWORD kAccentAcrylicBlurBehind = 4;

		constexpr DWORD kBuildAcrylicAccent = 17134; // Windows 10 1803
		constexpr DWORD kBuildWindows11 = 22000;
		constexpr DWORD kBuildSystemBackdrop = 22621; // Windows 11 22H2

		/// @brief Same layout as MARGINS.
		struct DwmMargins {
			int Left;
			int Right;
			int Top;
			int Bottom;
		};

		/// @brief Same layout as ACCENT_POLICY.
		struct AccentPolicy {
			DWORD State;
			DWORD Flags;
			DWORD GradientColor; // 0xAABBGGRR
			DWORD AnimationId;
		};

		/// @brief Same layout as WINDOWCOMPOSITIONATTRIBDATA.
		struct CompositionAttribData {
			DWORD Attrib;
			PVOID Data;
			SIZE_T Size;
		};

		using DwmSetWindowAttributeFn = HRESULT( WINAPI * )( HWND, DWORD, LPCVOID, DWORD );
		using DwmExtendFrameIntoClientAreaFn = HRESULT( WINAPI * )( HWND, const DwmMargins * );
		using SetWindowCompositionAttributeFn = BOOL( WINAPI * )( HWND, CompositionAttribData * );



		HMODULE dwmModule() noexcept {
			static const HMODULE module = LoadLibraryW( L"dwmapi.dll" );
			return module;
		}



		DwmSetWindowAttributeFn resolveDwmSetWindowAttribute() noexcept {
			static const DwmSetWindowAttributeFn fn = []() -> DwmSetWindowAttributeFn {
				HMODULE dwm = dwmModule();
				return dwm ? reinterpret_cast<DwmSetWindowAttributeFn>( GetProcAddress( dwm, "DwmSetWindowAttribute" ) ) : nullptr;
			}();

			return fn;
		}



		DwmExtendFrameIntoClientAreaFn resolveDwmExtendFrame() noexcept {
			static const DwmExtendFrameIntoClientAreaFn fn = []() -> DwmExtendFrameIntoClientAreaFn {
				HMODULE dwm = dwmModule();
				return dwm ? reinterpret_cast<DwmExtendFrameIntoClientAreaFn>( GetProcAddress( dwm, "DwmExtendFrameIntoClientArea" ) ) : nullptr;
			}();

			return fn;
		}



		SetWindowCompositionAttributeFn resolveSetWindowCompositionAttribute() noexcept {
			static const SetWindowCompositionAttributeFn fn = []() -> SetWindowCompositionAttributeFn {
				HMODULE user32 = GetModuleHandleW( L"user32.dll" );
				return user32 ? reinterpret_cast<SetWindowCompositionAttributeFn>( GetProcAddress( user32, "SetWindowCompositionAttribute" ) ) : nullptr;
			}();

			return fn;
		}



		/// @brief Windows build number via RtlGetVersion (not affected by manifest shims).
		DWORD windowsBuild() noexcept {
			static const DWORD build = []() -> DWORD {
				using RtlGetVersionFn = LONG( WINAPI * )( OSVERSIONINFOW * );

				HMODULE ntdll = GetModuleHandleW( L"ntdll.dll" );
				auto fn = ntdll ? reinterpret_cast<RtlGetVersionFn>( GetProcAddress( ntdll, "RtlGetVersion" ) ) : nullptr;

				if ( !fn )
					return 0;

				OSVERSIONINFOW info{};
				info.dwOSVersionInfoSize = sizeof( info );

				return fn( &info ) == 0 ? info.dwBuildNumber : 0;
			}();

			return build;
		}



		/// @brief True when apps are using the dark theme (HKCU Personalize\AppsUseLightTheme == 0).
		bool systemUsesDarkTheme() noexcept {
			DWORD value = 1;
			DWORD size = sizeof( value );

			// clang-format off
	const LSTATUS status = RegGetValueW(
		HKEY_CURRENT_USER,
		L"Software\\Microsoft\\Windows\\CurrentVersion\\Themes\\Personalize",
		L"AppsUseLightTheme",
		RRF_RT_REG_DWORD,
		nullptr,
		&value,
		&size
	);
			// clang-format on

			return status == ERROR_SUCCESS && value == 0;
		}

	} // namespace



	MonitorInfo MonitorInfo::at( POINT point ) noexcept {
		MonitorInfo info;

		HMONITOR monitor = MonitorFromPoint( point, MONITOR_DEFAULTTONEAREST );

		MONITORINFO mi{};
		mi.cbSize = sizeof( mi );

		if ( monitor && GetMonitorInfoW( monitor, &mi ) )
			info.Work = mi.rcWork;
		else
			SystemParametersInfoW( SPI_GETWORKAREA, 0, &info.Work, 0 );

		if ( auto fn = resolveGetDpiForMonitor(); fn && monitor ) {
			UINT dpiX = 96;
			UINT dpiY = 96;

			// 0 = MDT_EFFECTIVE_DPI
			if ( SUCCEEDED( fn( monitor, 0, &dpiX, &dpiY ) ) && dpiX > 0 )
				info.Dpi = dpiX;
		}

		return info;
	}



	Window::~Window() {
		destroy();
	}



	HINSTANCE Window::module() noexcept {
		HMODULE handle = nullptr;

		// clang-format off
	GetModuleHandleExW(
		GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS | GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT,
		reinterpret_cast<LPCWSTR>( &windowProc ),
		&handle
	);
		// clang-format on

		return handle;
	}



	bool Window::registerClass() noexcept {
		WNDCLASSEXW wc{};
		wc.cbSize = sizeof( wc );
		wc.lpfnWndProc = windowProc;
		wc.hInstance = module();
		wc.hCursor = LoadCursorW( nullptr, IDC_ARROW );
		wc.lpszClassName = kClassName;

		if ( RegisterClassExW( &wc ) )
			return true;

		return GetLastError() == ERROR_CLASS_ALREADY_EXISTS;
	}



	void Window::unregisterClass() noexcept {
		UnregisterClassW( kClassName, module() );
	}



	void Window::installHook() noexcept {
		if ( !g_mouseHook )
			g_mouseHook = SetWindowsHookExW( WH_MOUSE, mouseProc, nullptr, GetCurrentThreadId() );

		if ( !g_hideHook )
			g_hideHook = SetWinEventHook( EVENT_OBJECT_HIDE, EVENT_OBJECT_HIDE, nullptr, windowHidden, GetCurrentProcessId(), GetCurrentThreadId(), WINEVENT_OUTOFCONTEXT );
	}



	void Window::removeHook() noexcept {
		if ( g_mouseHook ) {
			UnhookWindowsHookEx( g_mouseHook );
			g_mouseHook = nullptr;
		}

		if ( g_hideHook ) {
			UnhookWinEvent( g_hideHook );
			g_hideHook = nullptr;
		}
	}



	bool Window::create( bool topmost, bool clickThrough ) noexcept {
		Topmost = topmost;

		DWORD exStyle = WS_EX_LAYERED | WS_EX_TOOLWINDOW | WS_EX_NOACTIVATE;

		if ( topmost )
			exStyle |= WS_EX_TOPMOST;

		if ( clickThrough )
			exStyle |= WS_EX_TRANSPARENT;

		// clang-format off
	Handle = CreateWindowExW(
		exStyle,
		kClassName,
		L"",
		WS_POPUP,
		0, 0, 1, 1,
		nullptr,
		nullptr,
		module(),
		nullptr
	);
		// clang-format on

		if ( !Handle )
			return false;

		SetWindowLongPtrW( Handle, GWLP_USERDATA, reinterpret_cast<LONG_PTR>( this ) );

		Current = 0;
		Fading = false;
		Then = After::None;
		Pending = false;
		Hovered = false;
		HideRequested = false;

		return true;
	}



	void Window::destroy() noexcept {
		if ( !Handle )
			return;

		HWND handle = Handle;

		// Detach first: the window procedure must not reach this object while the
		// window is being torn down. The window timers die with the window.
		Handle = nullptr;
		Fading = false;
		Then = After::None;
		Pending = false;
		Hovered = false;
		HideRequested = false;

		SetWindowLongPtrW( handle, GWLP_USERDATA, 0 );
		DestroyWindow( handle );
	}



	void Window::finish() noexcept {
		const GoneFn fn = OnGone;
		void *context = Context;

		destroy();

		if ( fn )
			fn( context );
	}



	bool Window::present( const Surface &surface, int x, int y ) noexcept {
		if ( !Handle || !surface.Dc )
			return false;

		POINT destination{ x, y };
		POINT source{ 0, 0 };
		SIZE size{ surface.Width, surface.Height };

		BLENDFUNCTION blend{};
		blend.BlendOp = AC_SRC_OVER;
		blend.SourceConstantAlpha = Current;
		blend.AlphaFormat = AC_SRC_ALPHA;

		// clang-format off
	return UpdateLayeredWindow(
		Handle,
		nullptr,
		&destination,
		&size,
		surface.Dc,
		&source,
		0,
		&blend,
		ULW_ALPHA
	) != FALSE;
		// clang-format on
	}



	void Window::moveTo( int x, int y ) noexcept {
		if ( !Handle )
			return;

		SetWindowPos( Handle, nullptr, x, y, 0, 0, SWP_NOSIZE | SWP_NOZORDER | SWP_NOACTIVATE );
	}



	void Window::applyAlpha( std::uint8_t alpha ) noexcept {
		Current = alpha;

		if ( !Handle )
			return;

		BLENDFUNCTION blend{};
		blend.BlendOp = AC_SRC_OVER;
		blend.SourceConstantAlpha = alpha;
		blend.AlphaFormat = AC_SRC_ALPHA;

		// Only the blend function changes: no source DC, no bitmap upload.
		UpdateLayeredWindow( Handle, nullptr, nullptr, nullptr, nullptr, nullptr, 0, &blend, ULW_ALPHA );
	}



	void Window::stopFade() noexcept {
		if ( Fading ) {
			Fading = false;

			if ( Handle )
				KillTimer( Handle, kFadeTimer );
		}
	}



	void Window::fadeTo( std::uint8_t target, std::uint32_t ms, After then ) noexcept {
		if ( !Handle )
			return;

		ms = ( std::min )( ms, kMaxFade );

		if ( ms == 0 || target == Current ) {
			stopFade();
			applyAlpha( target );

			Then = then;
			complete();
			return;
		}

		// A partial fade (e.g. interrupted halfway) keeps the same speed as a full one.
		const std::uint32_t span = ( std::max )( static_cast<std::uint32_t>( Level ), 1u );
		const std::uint32_t distance = static_cast<std::uint32_t>( std::abs( static_cast<int>( target ) - static_cast<int>( Current ) ) );

		FadeFrom = Current;
		FadeTo = target;
		FadeMs = ( std::max )( 1u, ( std::min )( ms, ms * distance / span ) );
		FadeStart = GetTickCount64();
		Then = then;
		Fading = true;

		SetTimer( Handle, kFadeTimer, kFadeInterval, nullptr );
	}



	void Window::tick() noexcept {
		if ( !Fading || !Handle ) {
			stopFade();
			return;
		}

		const ULONGLONG elapsed = GetTickCount64() - FadeStart;

		if ( elapsed >= FadeMs ) {
			stopFade();
			applyAlpha( FadeTo );
			complete();
			return;
		}

		// smoothstep easing
		double t = static_cast<double>( elapsed ) / static_cast<double>( FadeMs );
		t = t * t * ( 3.0 - 2.0 * t );

		const int value = static_cast<int>( FadeFrom ) + static_cast<int>( std::lround( ( static_cast<double>( FadeTo ) - static_cast<double>( FadeFrom ) ) * t ) );

		applyAlpha( static_cast<std::uint8_t>( ( std::clamp )( value, 0, 255 ) ) );
	}



	void Window::complete() noexcept {
		const After then = Then;
		Then = After::None;

		switch ( then ) {
		case After::Hide:
			if ( Handle ) {
				KillTimer( Handle, kTimeoutTimer );
				conceal();
			}
			break;

		case After::Destroy:
			finish();
			break;

		default:
			break;
		}
	}



	void Window::onTimer( UINT_PTR id ) noexcept {
		if ( id == kFadeTimer ) {
			tick();
			return;
		}

		if ( id == kTimeoutTimer ) {
			KillTimer( Handle, kTimeoutTimer );
			hide( AutoFadeMs );
			return;
		}

		if ( id == kGraceTimer ) {
			KillTimer( Handle, kGraceTimer );

			// Still requested: a pointer that comes back during the fade revives it
			if ( HideRequested && !Hovered && visible() )
				fadeTo( 0, AutoFadeMs, After::Hide );

			return;
		}

		if ( id == kDelayTimer ) {
			cancelDelay();

			if ( menuOpen() )
				return;

			// The pointer moved since the call
			if ( OnPlace )
				OnPlace( Context );

			appear( AutoFadeMs );
			setTimeout( TimeoutMs );
		}
	}



	void Window::cancelDelay() noexcept {
		if ( Pending ) {
			Pending = false;

			if ( Handle )
				KillTimer( Handle, kDelayTimer );
		}
	}



	void Window::appear( std::uint32_t fadeMs ) noexcept {
		if ( !Handle )
			return;

		stopFade();
		applyAlpha( fadeMs == 0 ? Level : 0 );

		ShowWindow( Handle, SW_SHOWNOACTIVATE );
		raise();

		if ( fadeMs != 0 )
			fadeTo( Level, fadeMs, After::None );
	}



	void Window::show( std::uint32_t fadeMs, bool raiseIt ) noexcept {
		if ( !Handle )
			return;

		// Showing cancels a pending hide / destroy.
		Then = After::None;

		// With the pointer on it, a hide that was asked for still applies when it leaves
		if ( !Hovered )
			resetPointer();

		// Never over a menu: only settle a fade that was running
		if ( menuOpen() ) {
			cancelDelay();

			if ( Fading ) {
				stopFade();

				if ( FadeTo == 0 )
					conceal();
				else
					applyAlpha( Level );
			}

			return;
		}

		if ( !visible() ) {
			// A running delay is not restarted, so updates do not postpone it
			if ( Pending && DelayMs != 0 )
				return;

			cancelDelay();

			if ( DelayMs != 0 && SetTimer( Handle, kDelayTimer, DelayMs, nullptr ) != 0 ) {
				Pending = true;
				return;
			}

			appear( fadeMs );
			return;
		}

		// Already visible: fade back in when it was fading out (or is not at full level).
		if ( ( Fading && FadeTo != Level ) || ( !Fading && Current != Level ) ) {
			fadeTo( Level, fadeMs, After::None );

			if ( raiseIt )
				raise();

			return;
		}

		if ( raiseIt )
			raise();
	}



	void Window::hide( std::uint32_t fadeMs ) noexcept {
		if ( !Handle )
			return;

		if ( !Interactive || Then == After::Destroy || !visible() ) {
			dismiss( fadeMs );
			return;
		}

		KillTimer( Handle, kTimeoutTimer );
		HideRequested = true;

		// Time for the pointer to get here, onLeave() starts it when it is here already
		if ( !Hovered && !( Fading && FadeTo == 0 ) )
			SetTimer( Handle, kGraceTimer, kGrace, nullptr );
	}



	void Window::dismiss( std::uint32_t fadeMs ) noexcept {
		if ( !Handle )
			return;

		KillTimer( Handle, kTimeoutTimer );
		KillTimer( Handle, kGraceTimer );
		HideRequested = false;
		cancelDelay();

		// A destroy fade is already taking the tooltip off the screen
		if ( Then == After::Destroy )
			return;

		if ( !visible() ) {
			stopFade();
			Then = After::None;
			return;
		}

		if ( fadeMs == 0 ) {
			stopFade();
			Then = After::None;
			conceal();
			return;
		}

		fadeTo( 0, fadeMs, After::Hide );
	}



	void Window::resetPointer() noexcept {
		Hovered = false;
		HideRequested = false;

		if ( Handle )
			KillTimer( Handle, kGraceTimer );
	}



	void Window::conceal() noexcept {
		resetPointer();

		if ( Handle )
			ShowWindow( Handle, SW_HIDE );
	}



	void Window::setInteractive( bool interactive ) noexcept {
		if ( Interactive == interactive )
			return;

		Interactive = interactive;

		// A hide that was waiting happens now
		const bool waiting = HideRequested;
		resetPointer();

		if ( waiting )
			dismiss( AutoFadeMs );
	}



	const LinkArea *Window::linkAt( POINT point ) const noexcept {
		if ( !Interactive || !Content )
			return nullptr;

		for ( const LinkArea &link : Content->Links ) {
			if ( PtInRect( &link.Area, point ) )
				return &link;
		}

		return nullptr;
	}



	void Window::onPointer() noexcept {
		if ( !Handle || !Interactive || Hovered )
			return;

		Hovered = true;
		KillTimer( Handle, kGraceTimer );

		TRACKMOUSEEVENT track{ sizeof( track ), TME_LEAVE, Handle, 0 };
		TrackMouseEvent( &track );

		// It was fading out after the wait: back in
		if ( HideRequested && Fading && FadeTo == 0 )
			fadeTo( Level, AutoFadeMs, After::None );
	}



	void Window::onLeave() noexcept {
		if ( !Handle )
			return;

		Hovered = false;

		if ( HideRequested && visible() )
			SetTimer( Handle, kGraceTimer, kGrace, nullptr );
	}



	void Window::onClick( POINT point ) {
		const LinkArea *link = linkAt( point );

		if ( !link )
			return;

		const std::wstring url = link->Url;
		const LinkFn fn = OnLink;
		void *context = Context;

		dismiss( AutoFadeMs );

		// Last: the script may destroy the tooltip
		if ( fn )
			fn( context, url );
	}



	void Window::close( std::uint32_t fadeMs ) noexcept {
		if ( !Handle )
			return;

		KillTimer( Handle, kTimeoutTimer );
		KillTimer( Handle, kGraceTimer );
		HideRequested = false;

		if ( fadeMs == 0 || !visible() ) {
			finish();
			return;
		}

		fadeTo( 0, fadeMs, After::Destroy );
	}



	void Window::raise() noexcept {
		if ( !Handle || !Topmost )
			return;

		SetWindowPos( Handle, HWND_TOPMOST, 0, 0, 0, 0, SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE );
	}



	bool Window::visible() const noexcept {
		return Handle && IsWindowVisible( Handle ) != FALSE;
	}



	void Window::setTopmost( bool topmost ) noexcept {
		// Setting the same style again would raise the window, maybe over a menu
		if ( !Handle || Topmost == topmost )
			return;

		Topmost = topmost;

		// clang-format off
	SetWindowPos(
		Handle,
		topmost ? HWND_TOPMOST : HWND_NOTOPMOST,
		0, 0, 0, 0,
		SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE
	);
		// clang-format on
	}



	void Window::setClickThrough( bool clickThrough ) noexcept {
		if ( !Handle )
			return;

		LONG_PTR style = GetWindowLongPtrW( Handle, GWL_EXSTYLE );

		if ( clickThrough )
			style |= WS_EX_TRANSPARENT;
		else
			style &= ~static_cast<LONG_PTR>( WS_EX_TRANSPARENT );

		SetWindowLongPtrW( Handle, GWL_EXSTYLE, style );
	}



	void Window::setLevel( std::uint8_t level ) noexcept {
		Level = level;

		if ( !Handle || !visible() )
			return;

		if ( Fading ) {
			// Fading in: retarget. Fading out: the level applies on the next show.
			if ( FadeTo != 0 )
				FadeTo = level;

			return;
		}

		if ( Current != level )
			applyAlpha( level );
	}



	void Window::setTimeout( std::uint32_t milliseconds ) noexcept {
		TimeoutMs = milliseconds;

		if ( !Handle )
			return;

		if ( milliseconds == 0 || Pending )
			KillTimer( Handle, kTimeoutTimer );
		else
			SetTimer( Handle, kTimeoutTimer, milliseconds, nullptr );
	}



	BackdropResult Window::setBackdrop( Backdrop effect, Corner corner, std::optional<bool> dark, std::optional<Rgba> tint ) noexcept {
		if ( !Handle )
			return BackdropResult::Failed;

		const bool acrylic = effect == Backdrop::Acrylic;
		const bool mica = effect == Backdrop::Mica || effect == Backdrop::MicaAlt;
		const bool active = acrylic || mica;
		const DWORD build = windowsBuild();

		// Nothing could have been applied on systems older than the accent policy.
		if ( !active && build < kBuildAcrylicAccent )
			return BackdropResult::Ok;

		if ( acrylic && build < kBuildAcrylicAccent )
			return BackdropResult::Unsupported;

		if ( mica && build < kBuildSystemBackdrop )
			return BackdropResult::Unsupported;

		const bool useDark = dark.value_or( systemUsesDarkTheme() );

		const auto setComposition = resolveSetWindowCompositionAttribute();

		if ( acrylic && !setComposition )
			return BackdropResult::Unsupported;

		bool ok = true;

		// Accent policy: acrylic on, anything else off
		if ( setComposition ) {
			AccentPolicy policy{};

			if ( acrylic ) {
				// Rgba 0xRRGGBBAA -> 0xAABBGGRR. Acrylic does not accept a tint with alpha 0.
				const Rgba t = tint.value_or( useDark ? 0x00000001u : 0xFFFFFF01u );
				const DWORD r = ( t >> 24 ) & 0xFF;
				const DWORD g = ( t >> 16 ) & 0xFF;
				const DWORD b = ( t >> 8 ) & 0xFF;
				const DWORD a = ( std::max<DWORD> )( 1, static_cast<DWORD>( t & 0xFF ) );

				policy.State = kAccentAcrylicBlurBehind;
				policy.Flags = 0;
				policy.GradientColor = ( a << 24 ) | ( b << 16 ) | ( g << 8 ) | r;
			} else
				policy.State = kAccentDisabled;

			CompositionAttribData data{ kWcaAccentPolicy, &policy, sizeof( policy ) };
			const BOOL result = setComposition( Handle, &data );

			if ( acrylic )
				ok = result != FALSE;
		}

		// DWM attributes (Windows 11)
		if ( build >= kBuildWindows11 ) {
			if ( const auto setAttribute = resolveDwmSetWindowAttribute() ) {
				// DWM_WINDOW_CORNER_PREFERENCE: 0 default, 1 do not round, 2 round, 3 round small
				DWORD cornerPreference = 0;

				if ( active ) {
					switch ( corner ) {
					case Corner::None:
						cornerPreference = 1;
						break;
					case Corner::Round:
						cornerPreference = 2;
						break;
					case Corner::Small:
						cornerPreference = 3;
						break;
					default:
						cornerPreference = 0;
						break;
					}
				}

				// While a backdrop is active DWM draws no border: the tooltip border has priority.
				const DWORD border = active ? kDwmColorNone : kDwmColorDefault;
				const BOOL dwmDark = useDark ? TRUE : FALSE;

				setAttribute( Handle, kDwmUseImmersiveDarkMode, &dwmDark, sizeof( dwmDark ) );
				setAttribute( Handle, kDwmWindowCornerPref, &cornerPreference, sizeof( cornerPreference ) );
				setAttribute( Handle, kDwmBorderColor, &border, sizeof( border ) );

				if ( build >= kBuildSystemBackdrop ) {
					// DWM_SYSTEMBACKDROP_TYPE: 1 none, 2 mica, 4 mica alt (tabbed).
					// Acrylic goes through the accent policy, so DWM must draw nothing.
					DWORD type = 1;

					if ( effect == Backdrop::Mica )
						type = 2;
					else if ( effect == Backdrop::MicaAlt )
						type = 4;

					const HRESULT result = setAttribute( Handle, kDwmSystemBackdropType, &type, sizeof( type ) );

					if ( mica )
						ok = SUCCEEDED( result );

					// Mica is rendered in the "frame" area, which must cover the whole window.
					if ( const auto extend = resolveDwmExtendFrame() ) {
						const DwmMargins margins = mica ? DwmMargins{ -1, -1, -1, -1 } : DwmMargins{ 0, 0, 0, 0 };
						extend( Handle, &margins );
					}

					// Mica is drawn only for the active window: keep the active look.
					if ( setComposition ) {
						BOOL force = mica ? TRUE : FALSE;
						CompositionAttribData data{ kWcaForceActiveWindowAppearance, &force, sizeof( force ) };
						setComposition( Handle, &data );
					}
				}
			}
		}

		return ok ? BackdropResult::Ok : BackdropResult::Failed;
	}

} // namespace tooltip
