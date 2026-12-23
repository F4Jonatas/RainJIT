/**
 * @file lfs_icon.hpp
 * @brief Extraction of Windows Shell icons to PNG files.
 * @license GPL v2.0 License
 */

#pragma once

#include <Windows.h>

#include <string>

namespace lfs {

	/**
	 * @brief Save the icon the Shell shows for an item as a PNG file.
	 *
	 * The source may be anything the Shell can parse: a file, a folder or a
	 * namespace name such as `shell:AppsFolder\<id>`. Missing parent folders of
	 * the output are created.
	 *
	 * @param source File path with backslashes, or Shell namespace name (UTF-16).
	 * @param output Path of the PNG file to write (UTF-16).
	 * @param size   Width and height in pixels.
	 * @return S_OK, or the error of the step that failed.
	 */
	HRESULT SaveIcon( const std::wstring &source, const std::wstring &output, UINT size );

} // namespace lfs
