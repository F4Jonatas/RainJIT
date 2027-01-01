/**
 * @file websocket_tls.hpp
 * @brief Client side TLS for wss:// connections, on the Schannel of Windows
 * @license GPL v2.0 License
 */

#pragma once

#include <memory>
#include <string>
#include <string_view>


namespace websocket::tls {

	/**
	 * @class Session
	 * @brief TLS state of one client connection. It does no I/O: bytes go in and come out as strings.
	 *
	 * Used by the network thread only.
	 */
	class Session {
	public:
		Session();
		~Session();

		Session( const Session & ) = delete;
		Session &operator=( const Session & ) = delete;

		/**
		 * @brief Starts the handshake.
		 * @param host Server name, checked against the certificate.
		 * @param verify false accepts any certificate (self-signed devices).
		 * @param out Bytes to send to the server are appended here.
		 * @param error Reason of a failure.
		 * @return false on failure.
		 */
		bool Open( const std::string &host, bool verify, std::string &out, std::string &error );

		/**
		 * @brief Consumes bytes received from the server.
		 * @param data Received bytes.
		 * @param plain Decrypted data is appended here.
		 * @param out Bytes to send to the server are appended here.
		 * @param error Reason of a failure.
		 * @return false on failure: the connection must be dropped.
		 */
		bool Receive( std::string_view data, std::string &plain, std::string &out, std::string &error );

		/**
		 * @brief Encrypts data. Only valid while Ready().
		 * @param plain Data to send.
		 * @param out The records are appended here.
		 * @return false on failure.
		 */
		bool Encrypt( std::string_view plain, std::string &out );

		/// The handshake is done and data can be encrypted.
		bool Ready() const;

	private:
		struct State;
		std::unique_ptr<State> state_;
	};

} // namespace websocket::tls
