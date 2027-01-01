/**
 * @file vault.cpp
 * @brief Master password of the depot files: header record, window and waiting measures.
 * @license GPL v2.0 License
 */

#include "depot.hpp"

#include <Includes/measure.hpp>

#include <commctrl.h>

#include <map>
#include <set>
#include <tuple>

#pragma comment( lib, "comctl32.lib" )



namespace depot::vault {

namespace {

	/**
	 * Record that holds the password data. A record of a Depot never starts
	 * with NUL before encoding, because the config name is never empty.
	 */
	const std::string &metaName() {
		static const std::string name = crypto::encode( std::string_view( "\0vault", 6 ) );
		return name;
	}

	/** Version of the header record. */
	constexpr char kMetaVersion = 1;

	constexpr std::size_t kWrappedSize = crypto::kNonceSize + crypto::kTagSize + crypto::kKeySize;
	constexpr std::size_t kMetaSize    = 1 + 4 + crypto::kSaltSize + kWrappedSize;

	constexpr int ID_PASSWORD = 100;
	constexpr int ID_CONFIRM  = 101;



	/** Content of the header record. */
	struct Meta {
		std::uint32_t iterations = 0;
		crypto::Salt salt{};
		std::string wrapped;
	};

	/** Data key of a file that was unlocked. */
	struct Unlocked {
		crypto::Salt salt{};
		crypto::Key key{};
	};

	/** A locked file in use. */
	struct Pending {
		std::filesystem::path file;
		std::set<Measure *> waiting;
		HWND window = nullptr;
	};

	/** State of one password window. */
	struct Dialog {
		std::filesystem::path file;
		bool creating = false;
		HWND password = nullptr;
		HWND confirm  = nullptr;
		HWND error    = nullptr;
		HFONT font    = nullptr;
	};

	/** Unlocked files by normalized path. */
	std::map<std::wstring, Unlocked> keyring;

	/** Locked files by normalized path. */
	std::map<std::wstring, Pending> pending;



	std::optional<Meta> parseMeta( std::string_view raw ) {
		if ( raw.size() != kMetaSize || raw[0] != kMetaVersion )
			return std::nullopt;

		Meta meta;
		std::memcpy( &meta.iterations, raw.data() + 1, 4 );
		std::memcpy( meta.salt.data(), raw.data() + 5, crypto::kSaltSize );
		meta.wrapped = std::string( raw.substr( 5 + crypto::kSaltSize ) );

		return meta;
	}



	/** Write the header and every record, encrypted, into a new database. */
	bool writeProtected( const std::filesystem::path &file, const std::string &header,
		const std::vector<std::pair<std::string, std::string>> &records, const crypto::Key &key ) {
		kamoodb::Database db;

		if ( db.open( file ) != kamoodb::Status::Ok || db.put( metaName(), header ) != kamoodb::Status::Ok )
			return false;

		for ( const auto &[name, stored] : records ) {
			const auto sealed = crypto::seal( key, crypto::encode( stored ), name );

			if ( !sealed || db.put( name, *sealed ) != kamoodb::Status::Ok )
				return false;
		}

		return db.flush() == kamoodb::Status::Ok;
	}



	/**
	 * @brief Set the password of a file that has none.
	 *
	 * The file is written again from the start and then replaces the old one, so
	 * no unprotected value is left in its free space.
	 *
	 * @return The unlocked data, or nullopt on failure, with the file untouched.
	 * @pre The mutex of the store is held and the database is open.
	 */
	std::optional<Unlocked> createPassword( Store &store, std::string_view password ) {
		Unlocked unlocked;
		crypto::Key wrapKey{};

		if ( !crypto::random( unlocked.salt.data(), unlocked.salt.size() ) ||
			!crypto::random( unlocked.key.data(), unlocked.key.size() ) ||
			!crypto::derive( password, unlocked.salt, crypto::kIterations, wrapKey ) )
			return std::nullopt;

		const std::string_view dataKeyBytes( reinterpret_cast<const char *>( unlocked.key.data() ), unlocked.key.size() );
		const auto wrapped = crypto::seal( wrapKey, dataKeyBytes, metaName() );
		SecureZeroMemory( wrapKey.data(), wrapKey.size() );

		if ( !wrapped )
			return std::nullopt;

		std::string header( 1, kMetaVersion );
		header.append( reinterpret_cast<const char *>( &crypto::kIterations ), 4 );
		header.append( reinterpret_cast<const char *>( unlocked.salt.data() ), unlocked.salt.size() );
		header.append( *wrapped );

		std::vector<std::tuple<std::uint64_t, std::string, std::string>> found;
		store.db.for_each( [&]( const kamoodb::Entry &e ) {
			found.emplace_back( e.seq, e.key, e.value );
		} );

		// Keep the creation order in the new file
		std::sort( found.begin(), found.end() );

		std::vector<std::pair<std::string, std::string>> records;
		for ( auto &[seq, name, stored] : found )
			records.emplace_back( std::move( name ), std::move( stored ) );

		std::filesystem::path temp = store.path;
		temp += L".tmp";

		std::error_code ec;
		std::filesystem::remove( temp, ec );

		if ( !writeProtected( temp, header, records, unlocked.key ) ) {
			std::filesystem::remove( temp, ec );
			return std::nullopt;
		}

		store.db.close();
		store.status = kamoodb::Status::NotOpen;

		if ( !MoveFileExW( temp.c_str(), store.path.c_str(), MOVEFILE_REPLACE_EXISTING | MOVEFILE_WRITE_THROUGH ) ) {
			std::filesystem::remove( temp, ec );
			return std::nullopt;
		}

		return unlocked;
	}



	/**
	 * @brief Check a password against the header record.
	 *
	 * @return The unlocked data, or nullopt when the password is wrong.
	 */
	std::optional<Unlocked> openPassword( const Meta &meta, std::string_view password ) {
		crypto::Key wrapKey{};

		if ( !crypto::derive( password, meta.salt, meta.iterations, wrapKey ) )
			return std::nullopt;

		auto plain = crypto::open( wrapKey, meta.wrapped, metaName() );
		SecureZeroMemory( wrapKey.data(), wrapKey.size() );

		if ( !plain || plain->size() != crypto::kKeySize )
			return std::nullopt;

		Unlocked unlocked;
		unlocked.salt = meta.salt;
		std::memcpy( unlocked.key.data(), plain->data(), crypto::kKeySize );
		SecureZeroMemory( plain->data(), plain->size() );

		return unlocked;
	}



	/** Read the text of a password field, the caller must wipe it. */
	std::string readPassword( HWND edit ) {
		std::wstring wide( static_cast<size_t>( GetWindowTextLengthW( edit ) ) + 1, L'\0' );
		const int length = GetWindowTextW( edit, wide.data(), static_cast<int>( wide.size() ) );
		wide.resize( static_cast<size_t>( length ) );

		std::string utf8 = wstring_to_utf8( wide );
		SecureZeroMemory( wide.data(), wide.size() * sizeof( wchar_t ) );

		return utf8;
	}



	void wipe( std::string &text ) {
		SecureZeroMemory( text.data(), text.size() );
		text.clear();
	}



	/** Unlock the file and release the measures that waited for it. */
	void accept( HWND window, const std::filesystem::path &file, const Unlocked &unlocked ) {
		const std::wstring path = Registry::normalize( file );
		keyring[path]           = unlocked;

		std::set<Measure *> waiting;
		if ( auto it = pending.find( path ); it != pending.end() ) {
			waiting = std::move( it->second.waiting );
			pending.erase( it );
		}

		DestroyWindow( window );

		for ( Measure *measure : waiting )
			measure->releaseInit();
	}



	/** Handle the OK button. The dialog is destroyed when the password is accepted. */
	void submit( HWND window, Dialog &dialog ) {
		std::string password = readPassword( dialog.password );

		if ( password.empty() ) {
			SetWindowTextW( dialog.error, L"Type the password." );
			return;
		}

		if ( dialog.creating ) {
			std::string confirm = readPassword( dialog.confirm );
			const bool equal    = confirm == password;
			wipe( confirm );

			if ( !equal ) {
				wipe( password );
				SetWindowTextW( dialog.error, L"The passwords do not match." );
				return;
			}
		}

		const HCURSOR cursor = SetCursor( LoadCursorW( nullptr, IDC_WAIT ) );
		const std::filesystem::path file = dialog.file;
		const wchar_t *failure           = nullptr;
		std::optional<Unlocked> unlocked;

		{
			auto store = Registry::instance().acquire( file );
			std::lock_guard<std::mutex> lock( store->mutex );

			if ( !store->ensure( true ) )
				failure = L"The depot file cannot be opened.";

			else if ( const auto raw = store->db.get( metaName() ) ) {
				const auto meta = parseMeta( *raw );

				if ( !meta )
					failure = L"The depot file is damaged.";

				else if ( !( unlocked = openPassword( *meta, password ) ) )
					failure = L"Wrong password.";
			}

			else if ( !( unlocked = createPassword( *store, password ) ) )
				failure = L"The password could not be saved.";
		}

		wipe( password );
		SetCursor( cursor );

		if ( unlocked ) {
			accept( window, file, *unlocked );
			return;
		}

		SetWindowTextW( dialog.error, failure );
		SetWindowTextW( dialog.password, L"" );

		if ( dialog.confirm )
			SetWindowTextW( dialog.confirm, L"" );

		SetFocus( dialog.password );
	}



	/** Enter, Esc and Tab: Rainmeter's message loop does not treat them as a dialog would. */
	LRESULT CALLBACK keyProc(
		HWND control, UINT message, WPARAM wParam, LPARAM lParam, UINT_PTR id, DWORD_PTR ) {
		if ( message == WM_KEYDOWN ) {
			const HWND window = GetParent( control );

			if ( wParam == VK_RETURN ) {
				const int command = GetDlgCtrlID( control ) == IDCANCEL ? IDCANCEL : IDOK;
				PostMessageW( window, WM_COMMAND, command, 0 );
				return 0;
			}

			if ( wParam == VK_ESCAPE ) {
				PostMessageW( window, WM_COMMAND, IDCANCEL, 0 );
				return 0;
			}

			if ( wParam == VK_TAB ) {
				SetFocus( GetNextDlgTabItem( window, control, GetKeyState( VK_SHIFT ) < 0 ) );
				return 0;
			}
		}

		if ( message == WM_CHAR && ( wParam == VK_RETURN || wParam == VK_ESCAPE || wParam == VK_TAB ) )
			return 0;

		if ( message == WM_NCDESTROY )
			RemoveWindowSubclass( control, keyProc, id );

		return DefSubclassProc( control, message, wParam, lParam );
	}



	LRESULT CALLBACK dialogProc( HWND window, UINT message, WPARAM wParam, LPARAM lParam ) {
		if ( message == WM_NCCREATE ) {
			const auto *create = reinterpret_cast<CREATESTRUCTW *>( lParam );
			SetWindowLongPtrW( window, GWLP_USERDATA, reinterpret_cast<LONG_PTR>( create->lpCreateParams ) );
		}

		auto *dialog = reinterpret_cast<Dialog *>( GetWindowLongPtrW( window, GWLP_USERDATA ) );

		switch ( message ) {
			case WM_COMMAND:
				if ( dialog && LOWORD( wParam ) == IDOK ) {
					submit( window, *dialog );
					return 0;
				}

				if ( LOWORD( wParam ) == IDCANCEL ) {
					DestroyWindow( window );
					return 0;
				}
				break;

			case WM_CLOSE:
				DestroyWindow( window );
				return 0;

			case WM_NCDESTROY:
				// A cancelled file stays locked, its measures keep waiting
				for ( auto &[path, entry] : pending ) {
					if ( entry.window == window )
						entry.window = nullptr;
				}

				if ( dialog ) {
					SetWindowLongPtrW( window, GWLP_USERDATA, 0 );
					DeleteObject( dialog->font );
					delete dialog;
				}
				break;
		}

		return DefWindowProcW( window, message, wParam, lParam );
	}



	/**
	 * @brief Keep the plugin DLL loaded until the process ends.
	 *
	 * Rainmeter unloads the DLL with its last measure, which would lose the keys
	 * and leave an open window without its code.
	 */
	HMODULE pinModule() {
		static HMODULE module = nullptr;

		if ( !module )
			GetModuleHandleExW( GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS | GET_MODULE_HANDLE_EX_FLAG_PIN,
				reinterpret_cast<LPCWSTR>( &dialogProc ), &module );

		return module;
	}



	HWND openWindow( const std::filesystem::path &file, bool creating ) {
		const HMODULE instance = pinModule();

		static bool registered = false;
		if ( !registered ) {
			WNDCLASSEXW wc{ sizeof( wc ) };
			wc.lpfnWndProc   = dialogProc;
			wc.hInstance     = instance;
			wc.hCursor       = LoadCursorW( nullptr, IDC_ARROW );
			wc.hbrBackground = reinterpret_cast<HBRUSH>( COLOR_BTNFACE + 1 );
			wc.lpszClassName = L"RainJIT_DepotPassword";

			if ( !RegisterClassExW( &wc ) )
				return nullptr;

			registered = true;
		}

		const HDC screen = GetDC( nullptr );
		const int dpi    = GetDeviceCaps( screen, LOGPIXELSY );
		ReleaseDC( nullptr, screen );

		const auto px = [dpi]( int value ) {
			return MulDiv( value, dpi, 96 );
		};

		const int width  = 380;
		const int height = creating ? 250 : 170;

		constexpr DWORD style    = WS_POPUP | WS_CAPTION | WS_SYSMENU;
		constexpr DWORD extended = WS_EX_TOPMOST | WS_EX_DLGMODALFRAME;

		RECT rect{ 0, 0, px( width ), px( height ) };
		AdjustWindowRectEx( &rect, style, FALSE, extended );

		RECT work{};
		SystemParametersInfoW( SPI_GETWORKAREA, 0, &work, 0 );

		const int w = rect.right - rect.left;
		const int h = rect.bottom - rect.top;

		auto *dialog     = new Dialog;
		dialog->file     = file;
		dialog->creating = creating;

		NONCLIENTMETRICSW metrics{ sizeof( metrics ) };
		SystemParametersInfoW( SPI_GETNONCLIENTMETRICS, sizeof( metrics ), &metrics, 0 );
		dialog->font = CreateFontIndirectW( &metrics.lfMessageFont );

		const HWND window = CreateWindowExW( extended, L"RainJIT_DepotPassword", L"RainJIT - Depot", style,
			work.left + ( work.right - work.left - w ) / 2, work.top + ( work.bottom - work.top - h ) / 2, w, h, nullptr,
			nullptr, instance, dialog );

		if ( !window ) {
			DeleteObject( dialog->font );
			delete dialog;
			return nullptr;
		}

		const auto add = [&]( const wchar_t *type, const wchar_t *text, DWORD childStyle, int x, int y, int cw, int ch,
							 int id, DWORD childExtended = 0 ) {
			const HWND control = CreateWindowExW( childExtended, type, text, WS_CHILD | WS_VISIBLE | childStyle, px( x ),
				px( y ), px( cw ), px( ch ), window, reinterpret_cast<HMENU>( static_cast<INT_PTR>( id ) ), instance, nullptr );

			SendMessageW( control, WM_SETFONT, reinterpret_cast<WPARAM>( dialog->font ), TRUE );

			if ( childStyle & WS_TABSTOP )
				SetWindowSubclass( control, keyProc, 1, 0 );

			return control;
		};

		constexpr DWORD editStyle = WS_TABSTOP | ES_PASSWORD | ES_AUTOHSCROLL;
		const int inner           = width - 24;
		int y                     = 12;

		add( L"STATIC", creating ? L"Create the master password of the depot:" : L"Type the master password of the depot:",
			0, 12, y, inner, 18, 0 );
		y += 20;

		add( L"STATIC", file.c_str(), SS_PATHELLIPSIS | SS_NOPREFIX, 12, y, inner, 18, 0 );
		y += 24;

		if ( creating ) {
			add( L"STATIC", L"If you forget it, the stored data cannot be recovered.", 0, 12, y, inner, 18, 0 );
			y += 24;
		}

		dialog->password = add( L"EDIT", L"", editStyle, 12, y, inner, 24, ID_PASSWORD, WS_EX_CLIENTEDGE );
		y += 30;

		if ( creating ) {
			add( L"STATIC", L"Type it again:", 0, 12, y, inner, 18, 0 );
			y += 20;

			dialog->confirm = add( L"EDIT", L"", editStyle, 12, y, inner, 24, ID_CONFIRM, WS_EX_CLIENTEDGE );
			y += 30;
		}

		dialog->error = add( L"STATIC", L"", 0, 12, y, inner, 18, 0 );
		y += 24;

		add( L"BUTTON", L"OK", WS_TABSTOP | BS_DEFPUSHBUTTON, width - 196, y, 88, 28, IDOK );
		add( L"BUTTON", L"Cancel", WS_TABSTOP, width - 100, y, 88, 28, IDCANCEL );

		ShowWindow( window, SW_SHOW );
		SetForegroundWindow( window );
		SetFocus( dialog->password );

		return window;
	}

} // namespace



Access access( Store &store ) {
	Access result;

	const auto raw = store.db.get( metaName() );
	if ( !raw )
		return result;

	// A file that was deleted and created again has another salt
	const auto meta = parseMeta( *raw );
	const auto it   = keyring.find( Registry::normalize( store.path ) );

	if ( meta && it != keyring.end() && meta->salt == it->second.salt )
		result.key = it->second.key;
	else
		result.locked = true;

	return result;
}



void require( const std::shared_ptr<Store> &store, Measure *measure ) {
	Pending &entry = pending[Registry::normalize( store->path )];
	entry.file     = store->path;

	if ( !measure->initCalled && entry.waiting.insert( measure ).second )
		measure->holdInit();

	if ( entry.window ) {
		SetForegroundWindow( entry.window );
		return;
	}

	entry.window = openWindow( entry.file, false );

	if ( !entry.window )
		RmLog( measure->rm, LOG_ERROR, L"[RainJIT:Depot] cannot open the password window" );
}



const char *askPassword( const std::shared_ptr<Store> &store, Measure *measure ) {
	bool creating = true;
	{
		std::lock_guard<std::mutex> lock( store->mutex );

		if ( store->ensure( false ) ) {
			const Access current = access( *store );

			if ( current.key )
				return "the file already has a password";

			creating = !current.locked;
		}

		else if ( store->status != kamoodb::Status::NotFound )
			return kamoodb::to_string( store->status );
	}

	Pending &entry = pending[Registry::normalize( store->path )];
	entry.file     = store->path;

	if ( entry.window )
		SetForegroundWindow( entry.window );
	else
		entry.window = openWindow( entry.file, creating );

	if ( !entry.window ) {
		RmLog( measure->rm, LOG_ERROR, L"[RainJIT:Depot] cannot open the password window" );
		return "cannot open the password window";
	}

	return nullptr;
}



void forget( Measure *measure ) {
	for ( auto &[path, entry] : pending )
		entry.waiting.erase( measure );
}

} // namespace depot::vault
