<div align="center">

  # LFS

  ### Files and folders from Lua, with UTF-8 paths

</div>

<br>
<br>

## Summary
<details>

<summary><ins>Table of contents</ins></summary>

- [Overview](#overview)
- [Features](#green_book-features)
- [Quick Example](#jigsaw-quick-example)
- [Module `lfs`](#book-module-lfs)
  - [Method `lfs.attributes()`](#large_orange_diamond-method-lfsattributes)
  - [Method `lfs.symlinkattributes()`](#large_orange_diamond-method-lfssymlinkattributes)
  - [Method `lfs.exists()`](#large_orange_diamond-method-lfsexists)
  - [Method `lfs.dir()`](#large_orange_diamond-method-lfsdir)
  - [Method `lfs.mkdir()`](#large_orange_diamond-method-lfsmkdir)
  - [Method `lfs.rmkdir()`](#large_orange_diamond-method-lfsrmkdir)
  - [Method `lfs.rmdir()`](#large_orange_diamond-method-lfsrmdir)
  - [Method `lfs.currentdir()` · `lfs.chdir()`](#large_orange_diamond-method-lfscurrentdir--lfschdir)
  - [Method `lfs.touch()`](#large_orange_diamond-method-lfstouch)
  - [Method `lfs.link()`](#large_orange_diamond-method-lfslink)
  - [Method `lfs.lock()` · `lfs.unlock()`](#large_orange_diamond-method-lfslock--lfsunlock)
  - [Method `lfs.lock_dir()`](#large_orange_diamond-method-lfslock_dir)
  - [Method `lfs.setmode()`](#large_orange_diamond-method-lfssetmode)
  - [Method `lfs.normalize()`](#large_orange_diamond-method-lfsnormalize)
  - [Method `lfs.dirname()`](#large_orange_diamond-method-lfsdirname)
  - [Method `lfs.selectFolder()`](#large_orange_diamond-method-lfsselectfolder)
  - [Method `lfs.icon()`](#large_orange_diamond-method-lfsicon)
- [Behavior and Limits](#warning-behavior-and-limits)
- [License](#scroll-license)

</details>

<br>
<br>


## Overview

This module gives Lua access to files and folders. It follows the API of [**LuaFileSystem**](https://lunarmodules.github.io/luafilesystem/), so existing scripts keep working, and it is built into **RainJIT**: there is no extra DLL to install.

It was written for Windows and **Rainmeter**. Paths are UTF-8, so names with accents or any other alphabet work, and long paths are supported. It also adds functions that skins usually need: creating a whole folder tree, choosing a folder with the Windows dialog and saving the icon of a file as an image.

<br>
<br>


## :green_book: Features

- Compatible with the [**LuaFileSystem**](https://lunarmodules.github.io/luafilesystem/) API
- UTF-8 paths and long paths
- Recursive folder creation ([**`lfs.rmkdir()`**](#large_orange_diamond-method-lfsrmkdir))
- Windows folder selection dialog ([**`lfs.selectFolder()`**](#large_orange_diamond-method-lfsselectfolder))
- File, folder and application icons as **PNG** ([**`lfs.icon()`**](#large_orange_diamond-method-lfsicon))
- Symbolic links and junctions
- Errors are returned as values (`nil, message`)

<br>
<br>


## :jigsaw: Quick Example

### List the files of the Skin folder:

```lua
local lfs = require("lfs")
local folder = rain:var("#CURRENTPATH#")

for name in lfs.dir(folder) do
  if name ~= "." and name ~= ".." then
    local mode = lfs.attributes(folder .. name, "mode")
    print(name, mode)
  end
end
```


### Choose a folder and remember it:

```lua
local lfs = require("lfs")
local depot = require("depot")
local dp = depot()

function chooseFolder()
  local path = lfs.selectFolder("Choose a folder")

  if path then
    dp:set("path", path)
  end
end
```

> [!IMPORTANT]
> Load the module with `require("lfs")`, not with [**`import()`**](../../README.md#large_orange_diamond-method-import).

---

<br>
<br>


## :book: Module `lfs`

### :large_orange_diamond: Method `lfs.attributes()`

Get information about a file or folder. Links are followed.

| Field          | Type   | Description                                                  |
| :--            | :--:   | :--                                                          |
| `mode`         | string | `file`, `directory`, `char device`, `named pipe` or `other`  |
| `size`         | number | Size in bytes                                                |
| `modification` | number | Last change of the content (seconds, same as `os.time()`)    |
| `access`       | number | Last access                                                  |
| `change`       | number | Creation time                                                |
| `permissions`  | string | Like `rw-rw-rw-`                                             |
| `dev`, `rdev`  | number | Drive number                                                 |
| `ino`, `nlink`, `uid`, `gid` | number | Kept for compatibility, of little use on Windows |

```lua
-- @usage lfs.attributes(path [, name | table])
-- @param (string) path
-- @param (string|table) [name] - One field, or a table to fill
-- @return (table|string|number) All fields, or the requested one
-- @return (nil, string, number) On failure: nil, message, error code
-- @raise Error if the field name does not exist

local info = lfs.attributes("C:/Windows/notepad.exe")
print(info.size, info.modification)

-- Only one field
local size = lfs.attributes("C:/Windows/notepad.exe", "size")

-- Date of the last change, formatted
print(os.date("%d/%m/%Y %H:%M", info.modification))
```

<br>


### :large_orange_diamond: Method `lfs.symlinkattributes()`

Same as [**`lfs.attributes()`**](#large_orange_diamond-method-lfsattributes), but a symbolic link or junction is reported as itself: `mode` is `link`. The table also has the `target` field, with the final path.

```lua
-- @usage lfs.symlinkattributes(path [, name])
-- @param (string) path
-- @param (string) [name] - A field of lfs.attributes() or "target"
-- @return (table|string|number)
-- @return (nil, string) On failure: nil, message

local path = "C:/Users/All Users"

if lfs.symlinkattributes(path, "mode") == "link" then
  print(lfs.symlinkattributes(path, "target")) -- C:\ProgramData
end
```

<br>


### :large_orange_diamond: Method `lfs.exists()`

Check if a file or folder exists.

```lua
-- @usage lfs.exists(path)
-- @param (string) path
-- @return (boolean)

if not lfs.exists(rain:var("#CURRENTPATH#settings.json")) then
  print("First run")
end
```

<br>


### :large_orange_diamond: Method `lfs.dir()`

Iterate over the names inside a folder. The names `.` and `..` are included.

> [!NOTE]
> A folder that does not exist does not raise an error: the loop simply does not run.

> [!WARNING]
> The loop runs on the **Rainmeter** main thread. Walking a very large folder tree freezes the Skin.

```lua
-- @usage lfs.dir(path)
-- @param (string) path
-- @return (function) Iterator
-- @return (userdata) Folder object, with :next() and :close()

for name in lfs.dir("C:/Windows") do
  print(name)
end

-- Manual use
local iterator, folder = lfs.dir("C:/Windows")
print(folder:next())
folder:close()
```

<br>


### :large_orange_diamond: Method `lfs.mkdir()`

Create one folder. The parent folder must exist.

```lua
-- @usage lfs.mkdir(path)
-- @param (string) path
-- @return (boolean) true on success
-- @return (nil, string, number) On failure: nil, message, error code

local ok, err = lfs.mkdir(rain:var("#CURRENTPATH#cache"))

if not ok then
  print(err) -- e.g. "File exists"
end
```

<br>


### :large_orange_diamond: Method `lfs.rmkdir()`

Create a folder and every missing parent. It succeeds if the folder already exists.

```lua
-- @usage lfs.rmkdir(path)
-- @param (string) path - With "/" or "\"
-- @return (boolean) true on success
-- @return (nil, string) On failure: nil, message

lfs.rmkdir(rain:var("#CURRENTPATH#cache/icons/large"))
```

<br>


### :large_orange_diamond: Method `lfs.rmdir()`

Remove an empty folder.

```lua
-- @usage lfs.rmdir(path)
-- @param (string) path
-- @return (boolean) true on success
-- @return (nil, string, number) On failure: nil, message, error code

lfs.rmdir(rain:var("#CURRENTPATH#cache"))
```

> [!TIP]
> To remove a file, use the standard Lua function `os.remove()`.

<br>


### :large_orange_diamond: Method `lfs.currentdir()` · `lfs.chdir()`

Get or change the working directory.

> [!WARNING]
> The working directory belongs to the whole **Rainmeter** process: changing it affects every Skin. Prefer absolute paths.

```lua
-- @usage lfs.currentdir()
-- @return (string)

-- @usage lfs.chdir(path)
-- @param (string) path
-- @return (boolean) true on success
-- @return (nil, string) On failure: nil, message

print(lfs.currentdir())
lfs.chdir(rain:var("#CURRENTPATH#"))
```

<br>


### :large_orange_diamond: Method `lfs.touch()`

Set the access and modification times of a file.

```lua
-- @usage lfs.touch(path [, access [, modification]])
-- @param (string) path - A file (folders are not accepted)
-- @param (number) [access] - Seconds, same as os.time()
-- @param (number) [modification=access]
-- @return (boolean) true on success
-- @return (nil, string, number) On failure: nil, message, error code

local file = rain:var("#CURRENTPATH#last-run.txt")

-- Now
lfs.touch(file)

-- A specific date
lfs.touch(file, os.time({ year = 2026, month = 1, day = 1 }))
```

<br>


### :large_orange_diamond: Method `lfs.link()`

Create a hard link or a symbolic link.

> [!IMPORTANT]
> Symbolic links require the **Windows Developer Mode** or administrator rights. Hard links only work with files, on the same drive.

```lua
-- @usage lfs.link(old, new [, symbolic])
-- @param (string) old - Existing file or folder
-- @param (string) new - Link to create
-- @param (boolean) [symbolic=false]
-- @return (boolean) true on success
-- @return (nil, string) On failure: nil, message

lfs.link("D:/music/song.mp3", "D:/favorites/song.mp3")
lfs.link("D:/music", "D:/shortcuts/music", true)
```

<br>


### :large_orange_diamond: Method `lfs.lock()` · `lfs.unlock()`

Lock a region of an open file, so other processes cannot change it.

> [!NOTE]
> On Windows both `r` and `w` are exclusive locks.

```lua
-- @usage lfs.lock(file, mode [, start [, length]])
-- @usage lfs.unlock(file [, start [, length]])
-- @param (file) file - Handle returned by io.open()
-- @param (string) mode - "r" or "w"
-- @param (number) [start=0]
-- @param (number) [length=0] - 0 means the whole file
-- @return (boolean) true on success
-- @return (nil, string) On failure: nil, message

local file = io.open(rain:var("#CURRENTPATH#data.txt"), "r+")

if lfs.lock(file, "w") then
  file:write("content")
  file:flush()
  lfs.unlock(file)
end

file:close()
```

<br>


### :large_orange_diamond: Method `lfs.lock_dir()`

Lock a folder, so two scripts do not work in it at the same time. A file named `lockfile.lfs` is created inside it and removed when the lock is released.

```lua
-- @usage lfs.lock_dir(path)
-- @param (string) path
-- @return (userdata) Lock object, with :free()
-- @return (nil, string) If already locked: nil, "File exists"

local lock, err = lfs.lock_dir(rain:var("#CURRENTPATH#cache"))

if lock then
  -- ...
  lock:free()
end
```

<br>


### :large_orange_diamond: Method `lfs.setmode()`

Change the mode of an open file between binary and text.

```lua
-- @usage lfs.setmode(file, mode)
-- @param (file) file - Handle returned by io.open()
-- @param (string) mode - "binary" or "text"
-- @return (boolean, string) true and the previous mode
-- @return (nil, string) On failure: nil, message

local ok, previous = lfs.setmode(file, "binary")
```

<br>


### :large_orange_diamond: Method `lfs.normalize()`

Replace backslashes with forward slashes.

```lua
-- @usage lfs.normalize(path)
-- @param (string) path
-- @return (string)

print(lfs.normalize("C:\\Windows\\Fonts")) -- C:/Windows/Fonts
```

<br>


### :large_orange_diamond: Method `lfs.dirname()`

Get the parent part of a path, with the trailing slash. The path is returned unchanged when there is no parent.

```lua
-- @usage lfs.dirname(path)
-- @param (string) path
-- @return (string)

print(lfs.dirname("C:\\Windows\\notepad.exe")) -- C:/Windows/
print(lfs.dirname("C:/Windows/Fonts/"))        -- C:/Windows/
print(lfs.dirname("notepad.exe"))              -- notepad.exe
```

<br>


### :large_orange_diamond: Method `lfs.selectFolder()`

Open the Windows folder selection dialog.

> [!IMPORTANT]
> The Skin stops while the dialog is open.

```lua
-- @usage lfs.selectFolder([title [, flags]])
-- @param (string) [title="Select a folder"] - Accepts line breaks
-- @param (number) [flags] - BROWSEINFO flags of the Windows API
-- @return (string|nil) Selected folder, or nil if canceled

local path = lfs.selectFolder("Choose your music folder")
```

> [!TIP]
> See the [**BROWSEINFO flags**](https://learn.microsoft.com/en-us/windows/win32/api/shlobj_core/ns-shlobj_core-browseinfow) for the other options.

<br>


### :large_orange_diamond: Method `lfs.icon()`

Save the icon that Windows shows for an item as a **PNG** file with transparency. The missing folders of the destination are created.

The item can be a file, a folder or a **Windows Shell** name, such as an installed application (`shell:AppsFolder\...`) or a special folder (`::{GUID}`).

> [!TIP]
> Save the icons once and check them with [**`lfs.exists()`**](#large_orange_diamond-method-lfsexists) before extracting again.

```lua
-- @usage lfs.icon(path, output [, size])
-- @param (string) path - File, folder or Shell name
-- @param (string) output - PNG file to write
-- @param (number) [size=48] - From 16 to 256
-- @return (boolean) true on success
-- @return (nil, string) On failure: nil, message
-- @raise Error if size is out of range

local cache = rain:var("#CURRENTPATH#cache/")
local image = cache .. "notepad.png"

if lfs.exists(image) or lfs.icon("C:/Windows/notepad.exe", image, 64) then
  rain:bang("!SetOption", "MeterIcon", "ImageName", image)
end

-- Installed application and "This PC"
lfs.icon("shell:AppsFolder\\Microsoft.WindowsCalculator_8wekyb3d8bbwe!App", cache .. "calc.png")
lfs.icon("::{20D04FE0-3AEA-1069-A2D8-08002B30309D}", cache .. "pc.png")
```

---

<br>
<br>


## :warning: Behavior and Limits

- Paths are UTF-8 and accept `/` and `\`.
- **Windows Shell** names (`shell:...` and `::{GUID}`, such as `shell:AppsFolder` or "This PC") cannot be read, even when they point to a real folder, as `shell:Downloads` does. [**`lfs.attributes()`**](#large_orange_diamond-method-lfsattributes) returns `nil, message`, [**`lfs.exists()`**](#large_orange_diamond-method-lfsexists) returns `false` and [**`lfs.dir()`**](#large_orange_diamond-method-lfsdir) lists nothing, **without raising an error**. Use the real path of the folder. Only [**`lfs.icon()`**](#large_orange_diamond-method-lfsicon) accepts these names.
- **Rainmeter** variables are not expanded. Use [**`rain:var()`**](../../README.md#large_orange_diamond-method-rainvar) or [**`rain:absPath()`**](../../README.md#large_orange_diamond-method-rainabspath).
- Relative paths are resolved against the working directory of **Rainmeter**, not the Skin folder.
- All functions run on the main thread: long operations freeze the Skin until they finish.
- Wrong argument types raise a Lua error. Failures of the operation are returned as `nil, message`.
- The module does not create a global `lfs`: keep the value returned by `require()`.

---

<br>
<br>


## :scroll: License

Licensed under the **GPL v2.0 License**.

The API and its behavior follow [**LuaFileSystem**](https://github.com/lunarmodules/luafilesystem), by the Kepler Project and the LuaFileSystem authors, licensed under the **MIT License - Copyright (C) 2003-2010 Kepler Project, Copyright (C) 2010-2022 The LuaFileSystem authors**.<br>
The original copyright and permission notice is preserved in [**`lfs.hpp`**](../../Plugin/src/Modules/lfs/lfs.hpp).

<br>
<br>


<div align="center">
  For more information, visit the <b><a href="../../README.md">RainJIT documentation</a></b>
</div>

<br>
<br>
