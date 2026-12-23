/**
 * @file lfs_icon.cpp
 * @brief Implementation of the icon extraction (see lfs_icon.hpp).
 * @license GPL v2.0 License
 *
 * IShellItemImageFactory renders the icon at the requested size and WIC writes
 * the PNG.
 */

#include "lfs_icon.hpp"

#include <Utils/filesystem.hpp>

#include <ShlObj.h>
#include <shobjidl_core.h>
#include <wincodec.h>
#include <wrl/client.h>

#include <vector>

#pragma comment( lib, "gdi32.lib" )
#pragma comment( lib, "ole32.lib" )
#pragma comment( lib, "shell32.lib" )
#pragma comment( lib, "windowscodecs.lib" )


namespace lfs {
	namespace {

		using Microsoft::WRL::ComPtr;

		/// Top-down 32-bit BGRA pixels of an image.
		struct Image {
			UINT width = 0;
			UINT height = 0;
			std::vector<BYTE> pixels;
		};



		HRESULT readBitmap( HBITMAP bitmap, Image &image ) {
			BITMAP info{};

			if ( !GetObjectW( bitmap, sizeof( info ), &info ) )
				return E_FAIL;

			image.width = static_cast<UINT>( info.bmWidth );
			image.height = static_cast<UINT>( info.bmHeight < 0 ? -info.bmHeight : info.bmHeight );
			image.pixels.resize( static_cast<size_t>( image.width ) * image.height * 4 );

			BITMAPINFO format{};
			format.bmiHeader.biSize = sizeof( BITMAPINFOHEADER );
			format.bmiHeader.biWidth = static_cast<LONG>( image.width );
			format.bmiHeader.biHeight = -static_cast<LONG>( image.height );
			format.bmiHeader.biPlanes = 1;
			format.bmiHeader.biBitCount = 32;
			format.bmiHeader.biCompression = BI_RGB;

			const HDC dc = GetDC( nullptr );
			const int lines = GetDIBits( dc, bitmap, 0, image.height, image.pixels.data(), &format, DIB_RGB_COLORS );
			ReleaseDC( nullptr, dc );

			return lines == static_cast<int>( image.height ) ? S_OK : E_FAIL;
		}


		/// The Shell returns premultiplied alpha; PNG stores straight alpha.
		void toStraightAlpha( std::vector<BYTE> &pixels ) {
			bool hasAlpha = false;

			for ( size_t i = 3; i < pixels.size() && !hasAlpha; i += 4 )
				hasAlpha = pixels[i] != 0;

			for ( size_t i = 0; i < pixels.size(); i += 4 ) {
				const unsigned alpha = pixels[i + 3];

				// Old icons without an alpha channel come with it all zero.
				if ( !hasAlpha )
					pixels[i + 3] = 255;

				else if ( alpha != 0 && alpha != 255 ) {
					for ( size_t channel = i; channel < i + 3; ++channel ) {
						const unsigned value = pixels[channel] * 255U / alpha;
						pixels[channel] = static_cast<BYTE>( value > 255 ? 255 : value );
					}
				}
			}
		}


		/**
		 * @brief Make a file path absolute and collapse repeated separators.
		 *
		 * The Shell parser rejects both. Namespace names are returned unchanged.
		 */
		std::wstring parsingName( const std::wstring &source ) {
			if ( source.starts_with( L"::" ) || _wcsnicmp( source.c_str(), L"shell:", 6 ) == 0 )
				return source;

			const DWORD size = GetFullPathNameW( source.c_str(), 0, nullptr, nullptr );
			if ( size == 0 )
				return source;

			std::wstring full( size, L'\0' );
			full.resize( GetFullPathNameW( source.c_str(), size, full.data(), nullptr ) );
			return full;
		}


		HRESULT shellImage( const std::wstring &source, UINT size, Image &image ) {
			ComPtr<IShellItemImageFactory> factory;
			HRESULT hr = SHCreateItemFromParsingName( parsingName( source ).c_str(), nullptr, IID_PPV_ARGS( &factory ) );

			if ( FAILED( hr ) )
				return hr;

			const SIZE wanted = { static_cast<LONG>( size ), static_cast<LONG>( size ) };
			HBITMAP bitmap = nullptr;
			hr = factory->GetImage( wanted, SIIGBF_ICONONLY, &bitmap );

			if ( FAILED( hr ) )
				return hr;

			hr = readBitmap( bitmap, image );
			DeleteObject( bitmap );
			return hr;
		}


		HRESULT writePng( const std::wstring &path, Image &image ) {
			ComPtr<IWICImagingFactory> factory;
			ComPtr<IWICStream> stream;
			ComPtr<IWICBitmapEncoder> encoder;
			ComPtr<IWICBitmapFrameEncode> frame;
			WICPixelFormatGUID format = GUID_WICPixelFormat32bppBGRA;

			HRESULT hr = CoCreateInstance( CLSID_WICImagingFactory, nullptr, CLSCTX_INPROC_SERVER, IID_PPV_ARGS( &factory ) );

			if ( SUCCEEDED( hr ) )
				hr = factory->CreateStream( &stream );
			if ( SUCCEEDED( hr ) )
				hr = stream->InitializeFromFilename( path.c_str(), GENERIC_WRITE );
			if ( SUCCEEDED( hr ) )
				hr = factory->CreateEncoder( GUID_ContainerFormatPng, nullptr, &encoder );
			if ( SUCCEEDED( hr ) )
				hr = encoder->Initialize( stream.Get(), WICBitmapEncoderNoCache );
			if ( SUCCEEDED( hr ) )
				hr = encoder->CreateNewFrame( &frame, nullptr );
			if ( SUCCEEDED( hr ) )
				hr = frame->Initialize( nullptr );
			if ( SUCCEEDED( hr ) )
				hr = frame->SetSize( image.width, image.height );
			if ( SUCCEEDED( hr ) )
				hr = frame->SetPixelFormat( &format );
			if ( SUCCEEDED( hr ) && format != GUID_WICPixelFormat32bppBGRA )
				hr = WINCODEC_ERR_UNSUPPORTEDPIXELFORMAT;
			if ( SUCCEEDED( hr ) )
				hr = frame->WritePixels( image.height, image.width * 4, static_cast<UINT>( image.pixels.size() ), image.pixels.data() );
			if ( SUCCEEDED( hr ) )
				hr = frame->Commit();
			if ( SUCCEEDED( hr ) )
				hr = encoder->Commit();

			return hr;
		}


		/// Every COM object is released when this returns, before CoUninitialize.
		HRESULT extract( const std::wstring &source, const std::wstring &output, UINT size ) {
			Image image;
			HRESULT hr = shellImage( source, size, image );

			if ( FAILED( hr ) )
				return hr;

			toStraightAlpha( image.pixels );

			if ( !fs::CreateDirectoriesRecursive( output ) )
				return HRESULT_FROM_WIN32( GetLastError() );

			hr = writePng( output, image );

			if ( FAILED( hr ) )
				DeleteFileW( output.c_str() );

			return hr;
		}

	} // namespace



	HRESULT SaveIcon( const std::wstring &source, const std::wstring &output, UINT size ) {
		const HRESULT com = CoInitializeEx( nullptr, COINIT_APARTMENTTHREADED | COINIT_DISABLE_OLE1DDE );
		const HRESULT hr = extract( source, output, size );

		if ( SUCCEEDED( com ) )
			CoUninitialize();

		return hr;
	}

} // namespace lfs
