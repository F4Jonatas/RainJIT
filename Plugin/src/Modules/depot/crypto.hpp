/**
 * @file crypto.hpp
 * @brief Encryption helpers of the depot, on the Windows CNG API.
 * @license GPL v2.0 License
 *
 * AES-256-GCM for the data and PBKDF2-HMAC-SHA256 for the master password.
 * No third party code.
 */

#pragma once

#ifndef NOMINMAX
	#define NOMINMAX
#endif
#include <Windows.h>
#include <bcrypt.h>

#include <array>
#include <cstddef>
#include <cstdint>
#include <optional>
#include <string>
#include <string_view>

#pragma comment( lib, "bcrypt.lib" )



namespace depot::crypto {

inline constexpr std::size_t   kKeySize    = 32;
inline constexpr std::size_t   kSaltSize   = 16;
inline constexpr std::size_t   kNonceSize  = 12;
inline constexpr std::size_t   kTagSize    = 16;
inline constexpr std::uint32_t kIterations = 600000;

/// @brief AES-256 key.
using Key = std::array<unsigned char, kKeySize>;

/// @brief PBKDF2 salt.
using Salt = std::array<unsigned char, kSaltSize>;



/**
 * @brief Encode or decode, so nothing is readable in the file.
 *
 * XOR with a fixed stream that depends only on the position: applying it twice
 * gives the data back, and the encoded form of a prefix is the prefix of the
 * encoded form. This is not encryption, the protection is the password.
 *
 * @param[in] data Bytes to encode or decode.
 * @return The result, with the same size.
 */
inline std::string encode( std::string_view data ) {
	// clang-format off
	static constexpr unsigned char kPad[16] = {
		0x9D, 0x4B, 0xE2, 0x17, 0x6C, 0xF8, 0x35, 0xA1,
		0x52, 0xCE, 0x0B, 0x79, 0xD4, 0x86, 0x2F, 0xB3
	};
	// clang-format on

	std::string result( data );

	for ( std::size_t i = 0; i < result.size(); ++i )
		result[i] = static_cast<char>(
			static_cast<unsigned char>( result[i] ) ^ kPad[i & 15] ^ static_cast<unsigned char>( i * 29 ) );

	return result;
}



/**
 * @brief Fill a buffer with random bytes from the system generator.
 *
 * @param[out] data Buffer to fill.
 * @param[in]  size Size of the buffer in bytes.
 * @return true on success.
 */
inline bool random( void *data, std::size_t size ) noexcept {
	return BCRYPT_SUCCESS( BCryptGenRandom(
		nullptr, static_cast<PUCHAR>( data ), static_cast<ULONG>( size ), BCRYPT_USE_SYSTEM_PREFERRED_RNG ) );
}



/**
 * @brief Derive a key from the master password (PBKDF2-HMAC-SHA256).
 *
 * @param[in]  password   Password in UTF-8.
 * @param[in]  salt       Salt stored with the database.
 * @param[in]  iterations Iteration count stored with the database.
 * @param[out] key        Derived key.
 * @return true on success.
 */
inline bool derive( std::string_view password, const Salt &salt, std::uint32_t iterations, Key &key ) noexcept {
	BCRYPT_ALG_HANDLE algorithm = nullptr;

	if ( !BCRYPT_SUCCESS( BCryptOpenAlgorithmProvider(
				 &algorithm, BCRYPT_SHA256_ALGORITHM, nullptr, BCRYPT_ALG_HANDLE_HMAC_FLAG ) ) )
		return false;

	// clang-format off
	const NTSTATUS status = BCryptDeriveKeyPBKDF2(
		algorithm,
		reinterpret_cast<PUCHAR>( const_cast<char *>( password.data() ) ),
		static_cast<ULONG>( password.size() ),
		const_cast<PUCHAR>( salt.data() ),
		static_cast<ULONG>( salt.size() ),
		iterations,
		key.data(),
		static_cast<ULONG>( key.size() ),
		0
	);
	// clang-format on

	BCryptCloseAlgorithmProvider( algorithm, 0 );
	return BCRYPT_SUCCESS( status );
}



/**
 * @brief Run one AES-256-GCM operation.
 *
 * @param[in]     encrypt True to encrypt, false to decrypt.
 * @param[in]     key     Key.
 * @param[in]     nonce   kNonceSize bytes.
 * @param[in,out] tag     kTagSize bytes: written when encrypting, checked when decrypting.
 * @param[in]     aad     Data that is authenticated but not encrypted.
 * @param[in]     input   Data to process.
 * @param[out]    output  Buffer with the size of the input.
 * @return true on success (when decrypting, also that the tag matched).
 */
inline bool gcm( bool encrypt, const Key &key, unsigned char *nonce, unsigned char *tag, std::string_view aad,
	std::string_view input, unsigned char *output ) noexcept {
	BCRYPT_ALG_HANDLE algorithm = nullptr;
	BCRYPT_KEY_HANDLE handle    = nullptr;
	bool ok                     = false;

	if ( !BCRYPT_SUCCESS( BCryptOpenAlgorithmProvider( &algorithm, BCRYPT_AES_ALGORITHM, nullptr, 0 ) ) )
		return false;

	if ( BCRYPT_SUCCESS( BCryptSetProperty( algorithm, BCRYPT_CHAINING_MODE,
				 reinterpret_cast<PUCHAR>( const_cast<wchar_t *>( BCRYPT_CHAIN_MODE_GCM ) ), sizeof( BCRYPT_CHAIN_MODE_GCM ),
				 0 ) ) &&
		BCRYPT_SUCCESS( BCryptGenerateSymmetricKey(
			algorithm, &handle, nullptr, 0, const_cast<PUCHAR>( key.data() ), static_cast<ULONG>( key.size() ), 0 ) ) ) {

		BCRYPT_AUTHENTICATED_CIPHER_MODE_INFO info;
		BCRYPT_INIT_AUTH_MODE_INFO( info );
		info.pbNonce    = nonce;
		info.cbNonce    = static_cast<ULONG>( kNonceSize );
		info.pbTag      = tag;
		info.cbTag      = static_cast<ULONG>( kTagSize );
		info.pbAuthData = reinterpret_cast<PUCHAR>( const_cast<char *>( aad.data() ) );
		info.cbAuthData = static_cast<ULONG>( aad.size() );

		PUCHAR source     = reinterpret_cast<PUCHAR>( const_cast<char *>( input.data() ) );
		const ULONG size  = static_cast<ULONG>( input.size() );
		ULONG written     = 0;
		const auto action = encrypt ? BCryptEncrypt : BCryptDecrypt;

		ok = BCRYPT_SUCCESS( action( handle, source, size, &info, nullptr, 0, output, size, &written, 0 ) );
	}

	if ( handle )
		BCryptDestroyKey( handle );

	BCryptCloseAlgorithmProvider( algorithm, 0 );
	return ok;
}



/**
 * @brief Encrypt a value.
 *
 * @param[in] key   Key.
 * @param[in] plain Value to protect.
 * @param[in] aad   Name the value is bound to.
 * @return `nonce + tag + ciphertext`, or nullopt on failure.
 */
inline std::optional<std::string> seal( const Key &key, std::string_view plain, std::string_view aad ) {
	std::string sealed( kNonceSize + kTagSize + plain.size(), '\0' );
	auto *bytes = reinterpret_cast<unsigned char *>( sealed.data() );

	if ( !random( bytes, kNonceSize ) ||
		!gcm( true, key, bytes, bytes + kNonceSize, aad, plain, bytes + kNonceSize + kTagSize ) )
		return std::nullopt;

	return sealed;
}



/**
 * @brief Decrypt a value made by seal().
 *
 * @param[in] key    Key.
 * @param[in] sealed `nonce + tag + ciphertext`.
 * @param[in] aad    Name the value is bound to.
 * @return The value, or nullopt when the key or the name is wrong or the data
 *         was changed.
 */
inline std::optional<std::string> open( const Key &key, std::string_view sealed, std::string_view aad ) {
	if ( sealed.size() < kNonceSize + kTagSize )
		return std::nullopt;

	std::array<unsigned char, kNonceSize> nonce{};
	std::array<unsigned char, kTagSize> tag{};
	sealed.copy( reinterpret_cast<char *>( nonce.data() ), kNonceSize, 0 );
	sealed.copy( reinterpret_cast<char *>( tag.data() ), kTagSize, kNonceSize );

	const std::string_view cipher = sealed.substr( kNonceSize + kTagSize );
	std::string plain( cipher.size(), '\0' );

	if ( !gcm( false, key, nonce.data(), tag.data(), aad, cipher, reinterpret_cast<unsigned char *>( plain.data() ) ) )
		return std::nullopt;

	return plain;
}

} // namespace depot::crypto
