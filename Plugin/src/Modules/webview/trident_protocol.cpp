/*
 * SPDX-License-Identifier: GPL-2.0-or-later
 *
 * This program is free software; you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation; either version 2 of the License, or
 * (at your option) any later version.
 *
 * This program is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 * GNU General Public License for more details.
 *
 * You should have received a copy of the GNU General Public License along
 * with this program; if not, write to the Free Software Foundation, Inc.,
 * 51 Franklin Street, Fifth Floor, Boston, MA 02110-1301 USA.
 */


/**
 * @file trident_protocol.cpp
 * @brief Pluggable WinINet/urlmon protocol `skin://` that serves files of the skin through Measure::absPath().
 * @license GPL-2.0-or-later (GNU General Public License v2.0 or later)
 *
 * @details
 * MSHTML loads the sub-resources of a page (`<script src>`, `<link href>`, `<img src>`...) by itself, so
 * Rainmeter variables such as `#@#` cannot be used there (`#` starts a fragment and `@` is the userinfo
 * separator of a URL). This protocol gives pages a URL form that maps onto those variables:
 *
 *  - `skin://@Resources/js/a.js`   -> `#@#js\a.js`
 *  - `skin://Main/web/a.css`       -> `#ROOTCONFIGPATH#Main\web\a.css`
 *
 * The root served is `#ROOTCONFIGPATH#`; for `@Resources` URLs it is the real target of `#@#` (a symbolic link or
 * junction placed by the skin author is followed). Everything is checked twice: lexically (no `..`, no drive
 * letters or stream names, no variable or section-variable syntax) and on the opened file (the final path
 * of the handle, symbolic links and junctions included, must lie inside the root). Script-host files are
 * refused and files that may contain VBScript are scanned like local documents are (see trident_policy.cpp).
 *
 * Limitation: the protocol handler does not know which skin asked. When several skins are loaded, the
 * first live context in which the file exists inside its own ROOTCONFIGPATH answers.
 *
 * Part of the Trident module; see trident_internal.hpp for the overall layout.
 */

#include "trident_internal.hpp"

namespace trident {

	namespace {

		/// CLSID of the protocol handler (only used as the registration key; nothing is written to the registry).
		const CLSID kSkinProtocolClsid = { 0x7a5e1c42, 0x3b6d, 0x4f0a, { 0x9c, 0x21, 0x5d, 0x8e, 0x0b, 0x4a, 0x6f, 0x13 } };

		/// Largest file the protocol serves.
		constexpr ULONGLONG kMaxSkinFileBytes = 32ull * 1024 * 1024;

		/// Longest accepted `skin://` URL / relative path (characters).
		constexpr size_t kMaxSkinUrl = 4096;
		constexpr size_t kMaxSkinPath = 1024;

		std::string ToLowerAscii( std::string s ) {
			std::transform( s.begin(), s.end(), s.begin(), []( unsigned char c ) { return (char)std::tolower( c ); } );
			return s;
		}

		int HexDigit( char c ) {
			if ( c >= '0' && c <= '9' )
				return c - '0';
			if ( c >= 'a' && c <= 'f' )
				return c - 'a' + 10;
			if ( c >= 'A' && c <= 'F' )
				return c - 'A' + 10;
			return -1;
		}

		void LogSkin( Measure *measure, const std::wstring &msg ) {
			if ( measure )
				RN_LOG( measure, LOG_WARNING, ( L"[RainJIT:Trident] [SECURITY] skin:// " + msg ).c_str() );
		}

		/// Lowercase extension (with the dot) of a path, or empty.
		std::wstring ExtensionOf( const std::wstring &path ) {
			const size_t dot = path.find_last_of( L'.' );
			const size_t slash = path.find_last_of( L"\\/" );
			if ( dot == std::wstring::npos || ( slash != std::wstring::npos && dot < slash ) )
				return {};
			std::wstring ext = path.substr( dot );
			CharLowerBuffW( &ext[0], static_cast<DWORD>( ext.size() ) );
			return ext;
		}

		/// MIME type by extension. Unknown types are served as octet-stream (never sniffed into something active).
		const wchar_t *MimeFor( const std::wstring &ext ) {
			static const struct {
				const wchar_t *ext;
				const wchar_t *mime;
			} kMime[] = {
				{ L".js", L"application/x-javascript" },
				{ L".css", L"text/css" },
				{ L".htm", L"text/html" },
				{ L".html", L"text/html" },
				{ L".xhtml", L"application/xhtml+xml" },
				{ L".json", L"application/json" },
				{ L".txt", L"text/plain" },
				{ L".xml", L"text/xml" },
				{ L".svg", L"image/svg+xml" },
				{ L".png", L"image/png" },
				{ L".jpg", L"image/jpeg" },
				{ L".jpeg", L"image/jpeg" },
				{ L".gif", L"image/gif" },
				{ L".bmp", L"image/bmp" },
				{ L".ico", L"image/x-icon" },
				{ L".webp", L"image/webp" },
				{ L".woff", L"application/font-woff" },
				{ L".woff2", L"font/woff2" },
				{ L".ttf", L"application/x-font-ttf" },
				{ L".otf", L"application/x-font-opentype" },
				{ L".eot", L"application/vnd.ms-fontobject" },
			};
			for ( const auto &m : kMime ) {
				if ( ext == m.ext )
					return m.mime;
			}
			return L"application/octet-stream";
		}

		/// Final (symlink-resolved) path of an open handle, folded for comparison; empty on failure.
		std::wstring FinalFoldedPath( HANDLE h ) {
			std::wstring buf( 512, L'\0' );
			for ( int attempt = 0; attempt < 2; ++attempt ) {
				DWORD n = GetFinalPathNameByHandleW( h, &buf[0], static_cast<DWORD>( buf.size() ), FILE_NAME_NORMALIZED | VOLUME_NAME_DOS );
				if ( n == 0 )
					return {};
				if ( n < buf.size() ) {
					buf.resize( n );
					break;
				}
				buf.assign( static_cast<size_t>( n ) + 1, L'\0' );
				if ( attempt == 1 )
					return {};
			}
			if ( buf.compare( 0, 4, L"\\\\?\\" ) == 0 )
				buf.erase( 0, 4 );
			return FoldPath( buf );
		}

		/// Final folded path of a directory (with a trailing '/'), or empty if it cannot be opened.
		std::wstring FinalFoldedDir( const std::wstring &dir ) {
			HANDLE h = CreateFileW( dir.c_str(), 0, FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE, nullptr, OPEN_EXISTING, FILE_FLAG_BACKUP_SEMANTICS, nullptr );
			if ( h == INVALID_HANDLE_VALUE )
				return {};
			std::wstring p = FinalFoldedPath( h );
			CloseHandle( h );
			if ( !p.empty() && p.back() != L'/' )
				p += L'/';
			return p;
		}

		enum class LoadStatus { Ok, NotFound, Denied };

		/// Reads the whole handle into `data`. Returns false on a read error or when the size limit is exceeded.
		bool ReadAll( HANDLE h, std::string &data, bool &tooLarge ) {
			tooLarge = false;
			LARGE_INTEGER size = {};
			if ( !GetFileSizeEx( h, &size ) || size.QuadPart < 0 )
				return false;
			if ( static_cast<ULONGLONG>( size.QuadPart ) > kMaxSkinFileBytes ) {
				tooLarge = true;
				return false;
			}
			data.resize( static_cast<size_t>( size.QuadPart ) );
			size_t done = 0;
			while ( done < data.size() ) {
				DWORD got = 0;
				const DWORD chunk = static_cast<DWORD>( std::min<size_t>( data.size() - done, 1u << 20 ) );
				if ( !ReadFile( h, &data[done], chunk, &got, nullptr ) || got == 0 )
					return false;
				done += got;
			}
			return true;
		}

		/**
		 * @brief Opens `path` and checks that the real file lies inside `rootDir`.
		 *
		 * @param path      Absolute path produced by Measure::absPath().
		 * @param rootDir   Folded, '/'-terminated final path of the root folder.
		 * @param data      Receives the content.
		 * @param reason    Receives a short English reason when the result is not Ok.
		 * @param resolved  Receives the final (symlink-resolved, folded) path of the file when it could be determined.
		 */
		LoadStatus ReadInside( const std::wstring &path, const std::wstring &rootDir, std::string &data, std::wstring &reason, std::wstring &resolved ) {
			HANDLE h = CreateFileW( path.c_str(), GENERIC_READ, FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE, nullptr, OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, nullptr );
			if ( h == INVALID_HANDLE_VALUE )
				return LoadStatus::NotFound;

			LoadStatus status = LoadStatus::Denied;
			BY_HANDLE_FILE_INFORMATION info = {};
			if ( GetFileType( h ) != FILE_TYPE_DISK || !GetFileInformationByHandle( h, &info ) ) {
				reason = L"not a regular file";
			} else if ( info.dwFileAttributes & FILE_ATTRIBUTE_DIRECTORY ) {
				reason = L"is a directory";
				status = LoadStatus::NotFound;
			} else {
				const std::wstring fin = FinalFoldedPath( h );
				resolved = fin;
				if ( rootDir.empty() )
					reason = L"root folder not accessible";
				else if ( fin.empty() )
					reason = L"final path unavailable";
				else if ( fin.compare( 0, rootDir.size(), rootDir ) != 0 )
					reason = L"outside the allowed root";
				else {
					bool tooLarge = false;
					if ( ReadAll( h, data, tooLarge ) )
						status = LoadStatus::Ok;
					else
						reason = tooLarge ? L"file too large" : L"read error";
				}
			}
			CloseHandle( h );
			return status;
		}

		/// Script-host/HTA/HTC files are never served (same list as LocalFileHasVbScript).
		bool IsBlockedExtension( const std::wstring &ext ) {
			static const wchar_t *kBlocked[] = { L".vbs", L".vbe", L".wsf", L".wsh", L".wsc", L".hta", L".htc", L".sct" };
			for ( const wchar_t *b : kBlocked ) {
				if ( ext == b )
					return true;
			}
			return false;
		}

		/// Text-like files that are scanned for VBScript before they are served.
		bool IsScannedExtension( const std::wstring &ext ) {
			static const wchar_t *kScan[] = { L".htm", L".html", L".xhtml", L".xht", L".shtml", L".mht", L".mhtml", L".svg", L".xml", L".xsl", L".xslt", L".txt", L".js" };
			if ( ext.empty() )
				return true;
			for ( const wchar_t *e : kScan ) {
				if ( ext == e )
					return true;
			}
			return false;
		}

		/**
		 * @brief Resolves, validates and reads the file behind a `skin://` URL.
		 *
		 * @param wurl  The URL as handed to the protocol.
		 * @param data  Receives the content on success.
		 * @param mime  Receives the MIME type on success.
		 * @param code  Receives an HTTP-like status (200, 403, 404).
		 * @return S_OK, E_ACCESSDENIED or INET_E_OBJECT_NOT_FOUND.
		 */
		HRESULT LoadSkinFile( const std::wstring &wurl, std::string &data, std::wstring &mime, DWORD &code ) {
			// Snapshot of the live contexts: the mutex is not held while files are read.
			std::vector<std::shared_ptr<Context>> contexts;
			{
				std::lock_guard<std::mutex> lock( g_contextsMutex );
				for ( auto &pair : g_contexts )
					contexts.push_back( pair.second );
			}
			Measure *logMeasure = nullptr;
			for ( auto &ctx : contexts ) {
				if ( ctx->alive && ctx->measure ) {
					logMeasure = ctx->measure;
					break;
				}
			}

			SkinUrlParts parts;
			if ( !ParseSkinUrl( wstring_to_utf8( wurl ), parts ) ) {
				LogSkin( logMeasure, L"blocked (invalid or unsafe URL): " + wurl );
				code = 403;
				return E_ACCESSDENIED;
			}

			const std::wstring ext = ExtensionOf( parts.path );
			if ( IsBlockedExtension( ext ) ) {
				LogSkin( logMeasure, L"blocked (script-host file): " + wurl );
				code = 403;
				return E_ACCESSDENIED;
			}

			const std::wstring prefix = parts.resources ? L"#@#" : L"#ROOTCONFIGPATH#";
			bool denied = false;
			std::wstring deniedReason;
			std::wstring deniedDetail;

			for ( auto &ctx : contexts ) {
				if ( !ctx->alive || !ctx->measure )
					continue;
				Measure *measure = ctx->measure;

				const std::wstring abs = measure->absPath( prefix + parts.path );
				// "@Resources" is often a symbolic link/junction to a shared folder: its own target is the allowed root
				// for those URLs (the link is placed by the skin author). Everything else stays under ROOTCONFIGPATH.
				const std::wstring root = measure->absPath( parts.resources ? L"#@#" : L"#ROOTCONFIGPATH#" );
				// An unresolved variable stays in the text: never open that.
				if ( abs.empty() || root.empty() || abs.find( L'#' ) != std::wstring::npos || root.find( L'#' ) != std::wstring::npos )
					continue;

				const std::wstring rootDir = FinalFoldedDir( root );
				std::string content;
				std::wstring reason;
				std::wstring resolved;
				const LoadStatus st = ReadInside( abs, rootDir, content, reason, resolved );
				if ( st == LoadStatus::NotFound )
					continue;
				if ( st == LoadStatus::Denied ) {
					denied = true;
					deniedReason = reason;
					deniedDetail = L"\n    requested file : " + abs + L"\n    resolved file  : " + resolved + L"\n    allowed root   : " + root + L"\n    resolved root  : " + rootDir +
												 L"\n    (resolved paths are lowercase, with '/')";
					continue;
				}

				if ( IsScannedExtension( ext ) && sanitize::ContainsVbScript( content ) ) {
					LogSkin( measure, L"blocked (VBScript content): " + wurl );
					code = 403;
					return E_ACCESSDENIED;
				}

				data = std::move( content );
				mime = MimeFor( ext );
				code = 200;
				return S_OK;
			}

			if ( denied ) {
				LogSkin( logMeasure, L"blocked (" + deniedReason + L"): " + wurl + deniedDetail );
				code = 403;
				return E_ACCESSDENIED;
			}
			code = 404;
			return INET_E_OBJECT_NOT_FOUND;
		}

		// ---------------------------------------------------------------------
		// IInternetProtocol
		// ---------------------------------------------------------------------

		/**
		 * @brief One load of a `skin://` URL.
		 *
		 * The file is read completely in Start(). With PI_FORCE_ASYNC the result is reported from Continue()
		 * (after IInternetProtocolSink::Switch), otherwise directly from Start().
		 */
		struct SkinProtocol : IInternetProtocol {
			LONG m_ref;
			IInternetProtocolSink *m_sink;
			std::string m_data;
			size_t m_pos;
			std::wstring m_mime;
			HRESULT m_result;
			DWORD m_code;
			bool m_reported;
			PROTOCOLDATA m_pd;

			SkinProtocol() :
				m_ref( 1 ),
				m_sink( nullptr ),
				m_pos( 0 ),
				m_result( S_OK ),
				m_code( 200 ),
				m_reported( false ),
				m_pd() {
			}

			~SkinProtocol() {
				if ( m_sink )
					m_sink->Release();
			}

			STDMETHODIMP QueryInterface( REFIID riid, void **ppv ) override {
				if ( !ppv )
					return E_POINTER;
				if ( riid == IID_IUnknown || riid == IID_IInternetProtocolRoot || riid == IID_IInternetProtocol ) {
					*ppv = static_cast<IInternetProtocol *>( this );
					AddRef();
					return S_OK;
				}
				*ppv = nullptr;
				return E_NOINTERFACE;
			}
			STDMETHODIMP_( ULONG ) AddRef() override {
				return InterlockedIncrement( &m_ref );
			}
			STDMETHODIMP_( ULONG ) Release() override {
				LONG r = InterlockedDecrement( &m_ref );
				if ( r == 0 )
					delete this;
				return r;
			}

			/// Reports data and result to the sink once.
			void Report() {
				if ( m_reported || !m_sink )
					return;
				m_reported = true;
				if ( SUCCEEDED( m_result ) ) {
					m_sink->ReportProgress( BINDSTATUS_VERIFIEDMIMETYPEAVAILABLE, m_mime.c_str() );
					const ULONG size = static_cast<ULONG>( m_data.size() );
					m_sink->ReportData( BSCF_FIRSTDATANOTIFICATION | BSCF_LASTDATANOTIFICATION | BSCF_DATAFULLYAVAILABLE, size, size );
				}
				m_sink->ReportResult( m_result, m_code, nullptr );
			}

			// IInternetProtocolRoot
			STDMETHODIMP Start( LPCWSTR szUrl, IInternetProtocolSink *pSink, IInternetBindInfo *, DWORD grfPI, HANDLE_PTR ) override {
				if ( !szUrl || !pSink )
					return E_INVALIDARG;
				m_sink = pSink;
				m_sink->AddRef();

				m_result = LoadSkinFile( szUrl, m_data, m_mime, m_code );

				if ( grfPI & PI_FORCE_ASYNC ) {
					m_pd.grfFlags = PD_FORCE_SWITCH;
					m_pd.dwState = 1;
					m_pd.pData = nullptr;
					m_pd.cbData = 0;
					m_sink->Switch( &m_pd );
					return E_PENDING;
				}
				Report();
				return S_OK;
			}
			STDMETHODIMP Continue( PROTOCOLDATA * ) override {
				Report();
				return S_OK;
			}
			STDMETHODIMP Abort( HRESULT hrReason, DWORD ) override {
				if ( m_sink && !m_reported ) {
					m_reported = true;
					m_sink->ReportResult( FAILED( hrReason ) ? hrReason : E_ABORT, 0, nullptr );
				}
				m_data.clear();
				m_pos = 0;
				return S_OK;
			}
			STDMETHODIMP Terminate( DWORD ) override {
				if ( m_sink ) {
					m_sink->Release();
					m_sink = nullptr;
				}
				return S_OK;
			}
			STDMETHODIMP Suspend() override {
				return E_NOTIMPL;
			}
			STDMETHODIMP Resume() override {
				return E_NOTIMPL;
			}

			// IInternetProtocol
			STDMETHODIMP Read( void *pv, ULONG cb, ULONG *pcbRead ) override {
				if ( !pv || !pcbRead )
					return E_POINTER;
				*pcbRead = 0;
				const size_t remaining = m_data.size() - m_pos;
				if ( remaining == 0 )
					return S_FALSE;
				const size_t n = std::min<size_t>( remaining, cb );
				if ( n )
					std::memcpy( pv, m_data.data() + m_pos, n );
				m_pos += n;
				*pcbRead = static_cast<ULONG>( n );
				return m_pos < m_data.size() ? S_OK : S_FALSE;
			}
			STDMETHODIMP Seek( LARGE_INTEGER, DWORD, ULARGE_INTEGER * ) override {
				return E_FAIL;
			}
			STDMETHODIMP LockRequest( DWORD ) override {
				return S_OK;
			}
			STDMETHODIMP UnlockRequest() override {
				return S_OK;
			}
		};

		/// Static class factory of the protocol (no reference counting: static lifetime).
		struct SkinProtocolFactory : IClassFactory {
			STDMETHODIMP QueryInterface( REFIID riid, void **ppv ) override {
				if ( !ppv )
					return E_POINTER;
				if ( riid == IID_IUnknown || riid == IID_IClassFactory ) {
					*ppv = static_cast<IClassFactory *>( this );
					return S_OK;
				}
				*ppv = nullptr;
				return E_NOINTERFACE;
			}
			STDMETHODIMP_( ULONG ) AddRef() override {
				return 2;
			}
			STDMETHODIMP_( ULONG ) Release() override {
				return 1;
			}
			STDMETHODIMP CreateInstance( IUnknown *outer, REFIID riid, void **ppv ) override {
				if ( !ppv )
					return E_POINTER;
				*ppv = nullptr;
				if ( outer )
					return CLASS_E_NOAGGREGATION;
				SkinProtocol *p = new SkinProtocol();
				HRESULT hr = p->QueryInterface( riid, ppv );
				p->Release();
				return hr;
			}
			STDMETHODIMP LockServer( BOOL ) override {
				return S_OK;
			}
		};

		SkinProtocolFactory g_skinFactory;
		IInternetSession *g_skinSession = nullptr;

	} // namespace

	// -------------------------------------------------------------------------
	// Public API
	// -------------------------------------------------------------------------

	bool ParseSkinUrl( const std::string &url, SkinUrlParts &out ) {
		out = SkinUrlParts();
		if ( url.size() < 8 || url.size() > kMaxSkinUrl )
			return false;
		if ( ToLowerAscii( url.substr( 0, 7 ) ) != "skin://" )
			return false;

		std::string raw = url.substr( 7 );
		const size_t cut = raw.find_first_of( "?#" );
		if ( cut != std::string::npos )
			raw.resize( cut );

		// Percent-decode; control characters (also encoded ones) are refused, '\' counts as '/'.
		std::string dec;
		dec.reserve( raw.size() );
		for ( size_t i = 0; i < raw.size(); ++i ) {
			unsigned char c = (unsigned char)raw[i];
			if ( c == '%' && i + 2 < raw.size() && HexDigit( raw[i + 1] ) >= 0 && HexDigit( raw[i + 2] ) >= 0 ) {
				c = (unsigned char)( ( HexDigit( raw[i + 1] ) << 4 ) | HexDigit( raw[i + 2] ) );
				i += 2;
			}
			if ( c < 0x20 || c == 0x7F )
				return false;
			// '#', '[' and ']' would be read as Rainmeter variable syntax by absPath(); ':' is a drive or stream name.
			if ( c == '#' || c == '[' || c == ']' || c == ':' || c == '<' || c == '>' || c == '"' || c == '|' || c == '*' || c == '?' )
				return false;
			dec += ( c == '\\' ) ? '/' : (char)c;
		}

		std::vector<std::string> segments;
		size_t start = 0;
		while ( start <= dec.size() ) {
			size_t end = dec.find( '/', start );
			if ( end == std::string::npos )
				end = dec.size();
			std::string seg = dec.substr( start, end - start );
			start = end + 1;
			if ( seg.empty() || seg == "." )
				continue;
			if ( seg == ".." || seg.back() == '.' || seg.back() == ' ' )
				return false; // parent directory; Windows would trim trailing dots/spaces
			segments.push_back( seg );
		}
		if ( segments.empty() )
			return false;

		if ( ToLowerAscii( segments[0] ) == "@resources" ) {
			out.resources = true;
			segments.erase( segments.begin() );
			if ( segments.empty() )
				return false;
		}

		std::string joined;
		for ( size_t i = 0; i < segments.size(); ++i ) {
			if ( i )
				joined += '\\';
			joined += segments[i];
		}
		out.path = utf8_to_wstring( joined );
		if ( out.path.empty() || out.path.size() > kMaxSkinPath )
			return false;
		out.valid = true;
		return true;
	}

	std::wstring SkinUrlToPath( Measure *measure, const std::string &url ) {
		SkinUrlParts parts;
		if ( !measure || !ParseSkinUrl( url, parts ) )
			return {};
		return measure->absPath( ( parts.resources ? L"#@#" : L"#ROOTCONFIGPATH#" ) + parts.path );
	}

	void RegisterSkinProtocol() {
		if ( g_skinSession )
			return;
		IInternetSession *session = nullptr;
		if ( FAILED( CoInternetGetSession( 0, &session, 0 ) ) || !session )
			return;
		if ( SUCCEEDED( session->RegisterNameSpace( &g_skinFactory, kSkinProtocolClsid, L"skin", 0, nullptr, 0 ) ) )
			g_skinSession = session;
		else
			session->Release();
	}

	void UnregisterSkinProtocol() {
		if ( !g_skinSession )
			return;
		g_skinSession->UnregisterNameSpace( &g_skinFactory, L"skin" );
		g_skinSession->Release();
		g_skinSession = nullptr;
	}

} // namespace trident
