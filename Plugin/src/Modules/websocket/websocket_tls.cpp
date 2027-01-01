/**
 * @file websocket_tls.cpp
 * @brief Client side TLS for wss:// connections, on the Schannel of Windows
 * @license GPL v2.0 License
 */

#ifndef WIN32_LEAN_AND_MEAN
	#define WIN32_LEAN_AND_MEAN
#endif
#ifndef NOMINMAX
	#define NOMINMAX
#endif
#ifndef SECURITY_WIN32
	#define SECURITY_WIN32
#endif

#include <Windows.h>
#include <security.h>
#include <schannel.h>

#include "websocket_tls.hpp"

#include <Utils/strings.hpp>

#include <algorithm>
#include <cstdio>

#ifdef _MSC_VER
	#pragma comment( lib, "secur32.lib" )
#endif


namespace websocket::tls {

	/// Largest amount of undecoded handshake data kept (certificate chains).
	static constexpr size_t MAX_HANDSHAKE_BYTES = 262144;

	struct Session::State {
		CredHandle credentials = {};
		CtxtHandle context = {};
		SecPkgContext_StreamSizes sizes = {};
		std::wstring target;
		std::string buffer; // received, not decoded yet
		ULONG flags = 0;
		bool hasCredentials = false;
		bool hasContext = false;
		bool ready = false;

		~State() {
			if ( hasContext )
				DeleteSecurityContext( &context );

			if ( hasCredentials )
				FreeCredentialsHandle( &credentials );
		}

		bool Handshake( std::string &out, std::string &error );
		bool Decrypt( std::string &plain, std::string &error );
	};



	static std::string Describe( SECURITY_STATUS status ) {
		const char *reason = "TLS failed";

		if ( status == SEC_E_UNTRUSTED_ROOT )
			reason = "TLS failed: the certificate is not trusted (a self-signed one needs rejectUnauthorized = false)";
		else if ( status == SEC_E_WRONG_PRINCIPAL )
			reason = "TLS failed: the certificate is for another host name";
		else if ( status == SEC_E_CERT_EXPIRED )
			reason = "TLS failed: the certificate has expired";

		char code[24] = {};
		snprintf( code, sizeof( code ), " (0x%08lX)", static_cast<unsigned long>( status ) );

		return std::string( reason ) + code;
	}



	// Feeds `buffer` to Schannel until it needs more data or the handshake is done.
	bool Session::State::Handshake( std::string &out, std::string &error ) {
		bool askedForCertificate = false;

		while ( true ) {
			SecBuffer input[2] = {
				{ static_cast<ULONG>( buffer.size() ), SECBUFFER_TOKEN, buffer.data() },
				{ 0, SECBUFFER_EMPTY, nullptr }
			};
			SecBufferDesc inputDesc = { SECBUFFER_VERSION, 2, input };

			SecBuffer output = { 0, SECBUFFER_TOKEN, nullptr };
			SecBufferDesc outputDesc = { SECBUFFER_VERSION, 1, &output };

			const bool first = !hasContext;
			ULONG attributes = 0;

			const SECURITY_STATUS status = InitializeSecurityContextW(
				&credentials, first ? nullptr : &context, target.data(), flags, 0, 0,
				first ? nullptr : &inputDesc, 0, first ? &context : nullptr, &outputDesc, &attributes, nullptr );

			if ( status == SEC_E_INCOMPLETE_MESSAGE ) {
				if ( buffer.size() <= MAX_HANDSHAKE_BYTES )
					return true;

				error = "TLS failed: the server handshake is too large";
				return false;
			}

			// Also present on failure: the alert that tells the server why.
			if ( output.pvBuffer ) {
				out.append( static_cast<const char *>( output.pvBuffer ), output.cbBuffer );
				FreeContextBuffer( output.pvBuffer );
			}

			// The server asked for a client certificate: go on without one.
			if ( status == SEC_I_INCOMPLETE_CREDENTIALS && !askedForCertificate ) {
				askedForCertificate = true;
				continue;
			}

			if ( status != SEC_E_OK && status != SEC_I_CONTINUE_NEEDED ) {
				error = Describe( status );
				return false;
			}

			hasContext = true;

			if ( !first ) {
				if ( input[1].BufferType == SECBUFFER_EXTRA )
					buffer.erase( 0, buffer.size() - input[1].cbBuffer );
				else
					buffer.clear();
			}

			if ( status == SEC_E_OK ) {
				const SECURITY_STATUS query = QueryContextAttributesW( &context, SECPKG_ATTR_STREAM_SIZES, &sizes );
				if ( query != SEC_E_OK ) {
					error = Describe( query );
					return false;
				}

				ready = true;
				return true;
			}

			if ( buffer.empty() )
				return true;
		}
	}



	// Decodes every complete record of `buffer`. Leaves `ready` false when the server
	// starts a new handshake.
	bool Session::State::Decrypt( std::string &plain, std::string &error ) {
		while ( !buffer.empty() ) {
			SecBuffer buffers[4] = {
				{ static_cast<ULONG>( buffer.size() ), SECBUFFER_DATA, buffer.data() },
				{ 0, SECBUFFER_EMPTY, nullptr },
				{ 0, SECBUFFER_EMPTY, nullptr },
				{ 0, SECBUFFER_EMPTY, nullptr }
			};
			SecBufferDesc desc = { SECBUFFER_VERSION, 4, buffers };

			const SECURITY_STATUS status = DecryptMessage( &context, &desc, 0, nullptr );

			if ( status == SEC_E_INCOMPLETE_MESSAGE )
				return true;

			if ( status != SEC_E_OK && status != SEC_I_RENEGOTIATE && status != SEC_I_CONTEXT_EXPIRED ) {
				error = Describe( status );
				return false;
			}

			// The buffers point inside `buffer`: copy before changing it.
			std::string rest;

			for ( const SecBuffer &part : buffers ) {
				if ( part.BufferType == SECBUFFER_DATA )
					plain.append( static_cast<const char *>( part.pvBuffer ), part.cbBuffer );
				else if ( part.BufferType == SECBUFFER_EXTRA )
					rest.assign( static_cast<const char *>( part.pvBuffer ), part.cbBuffer );
			}

			buffer.swap( rest );

			// close_notify: the server hangs up next.
			if ( status == SEC_I_CONTEXT_EXPIRED ) {
				buffer.clear();
				return true;
			}

			if ( status == SEC_I_RENEGOTIATE ) {
				ready = false;
				return true;
			}
		}

		return true;
	}



	Session::Session() :
		state_( std::make_unique<State>() ) {
	}

	Session::~Session() = default;



	bool Session::Open( const std::string &host, bool verify, std::string &out, std::string &error ) {
		State &s = *state_;
		s.target = utf8_to_wstring( host );

		SCHANNEL_CRED config = {};
		config.dwVersion = SCHANNEL_CRED_VERSION;
		config.dwFlags = SCH_CRED_NO_DEFAULT_CREDS | ( verify ? SCH_CRED_AUTO_CRED_VALIDATION : SCH_CRED_MANUAL_CRED_VALIDATION );

		SECURITY_STATUS status = AcquireCredentialsHandleW(
			nullptr, const_cast<LPWSTR>( UNISP_NAME_W ), SECPKG_CRED_OUTBOUND, nullptr, &config, nullptr, nullptr, &s.credentials, nullptr );

		if ( status != SEC_E_OK ) {
			error = Describe( status );
			return false;
		}

		s.hasCredentials = true;
		s.flags = ISC_REQ_SEQUENCE_DETECT | ISC_REQ_REPLAY_DETECT | ISC_REQ_CONFIDENTIALITY | ISC_REQ_EXTENDED_ERROR | ISC_REQ_ALLOCATE_MEMORY | ISC_REQ_STREAM;

		if ( !verify )
			s.flags |= ISC_REQ_MANUAL_CRED_VALIDATION;

		return s.Handshake( out, error );
	}



	bool Session::Receive( std::string_view data, std::string &plain, std::string &out, std::string &error ) {
		State &s = *state_;
		s.buffer.append( data );

		while ( true ) {
			if ( !s.ready ) {
				if ( !s.Handshake( out, error ) )
					return false;

				if ( !s.ready )
					return true;
			}

			if ( !s.Decrypt( plain, error ) )
				return false;

			if ( s.ready )
				return true;
		}
	}



	bool Session::Encrypt( std::string_view plain, std::string &out ) {
		State &s = *state_;
		if ( !s.ready )
			return false;

		std::string record;

		for ( size_t offset = 0; offset < plain.size(); ) {
			const size_t length = std::min<size_t>( plain.size() - offset, s.sizes.cbMaximumMessage );

			record.assign( s.sizes.cbHeader + length + s.sizes.cbTrailer, '\0' );
			record.replace( s.sizes.cbHeader, length, plain.substr( offset, length ) );

			SecBuffer buffers[4] = {
				{ s.sizes.cbHeader, SECBUFFER_STREAM_HEADER, record.data() },
				{ static_cast<ULONG>( length ), SECBUFFER_DATA, record.data() + s.sizes.cbHeader },
				{ s.sizes.cbTrailer, SECBUFFER_STREAM_TRAILER, record.data() + s.sizes.cbHeader + length },
				{ 0, SECBUFFER_EMPTY, nullptr }
			};
			SecBufferDesc desc = { SECBUFFER_VERSION, 4, buffers };

			if ( EncryptMessage( &s.context, 0, &desc, 0 ) != SEC_E_OK )
				return false;

			out.append( record.data(), static_cast<size_t>( buffers[0].cbBuffer ) + buffers[1].cbBuffer + buffers[2].cbBuffer );
			offset += length;
		}

		return true;
	}



	bool Session::Ready() const {
		return state_->ready;
	}

} // namespace websocket::tls
