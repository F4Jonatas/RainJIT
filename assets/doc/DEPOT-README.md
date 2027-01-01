
<div align="center">

  # Depot Module for RainJIT

  ### Key-value storage shared by the skins of a config

  <br>

  <img src="../images/depot-logo.png" alt="LOGO" height="200">
</div>


## Overview

The depot stores strings, numbers and booleans in a single binary file, `#@#.depot`, shared by every skin of the config. Nothing is readable in the file, and a **master password** can be added.

The database is [KamooDB](https://github.com/jweinst1/KamooDB), rewritten for Windows.

<br>


## :closed_lock_with_key: Password

A file has **no password** by default: no window opens and every skin reads and writes right away. The names and values are only encoded, which hides them from a text editor but **is not protection**: whoever knows the code of the plugin can decode them.

`depot:password()` opens a window that creates the password. The file is then written again with every value encrypted (AES-256). The names stay only encoded.

```ini
[MeterPassword]
Meter=String
Text=Protect the depot
LeftMouseUpAction=[!CommandMeasure mScript "dp:password()"]
```

```lua
local depot = require( 'depot' )
dp = depot() -- global, so !CommandMeasure can reach it
```

With a password:

- The first skin that calls `depot()` opens the password window.
- The password is asked **once**, and the file stays unlocked until Rainmeter closes.
- A skin that waits for the password runs neither `rain:init()` nor `rain:update()`, and ignores `!CommandMeasure`.
- A wrong password can be typed again. After **Cancel**, refresh the skin to open the window again.
- While the file is unlocked, any skin can read it.

> [!WARNING]
> There is no way to recover a forgotten password. The stored values are lost.

> [!IMPORTANT]
> A skin that must work with a password calls `depot()` at the top of the script and reads the values **inside `rain:init()`**. A value read at the top of the script, before the password, is the default.

```lua
local depot = require( 'depot' )
local dp = depot()

function rain:init()
  local volume = dp:get( 'volume', 50 )
end
```

<br>


## :book: Module `depot`

### :large_orange_diamond: Method `depot()`

```lua
-- @usage depot([ options ])
-- @param (string) options.config - Root config. Default: "#ROOTCONFIG#"
-- @param (string) options.skin - Skin folder below the root config. Default: the current one. ".." is the parent folder
-- @param (string) options.group - Group of names. Default: none
-- @param (string) options.filepath - Another file. Default: "#@#.depot" of the config
-- @return (userdata) A Depot instance

local own    = depot()
local theme  = depot{ group = 'theme' }
local parent = depot{ skin = '..' }                             -- from RainJIT\Radio.net\Controls
local other  = depot{ config = 'ilistro', skin = 'calendar' }   -- ilistro\@Resources\.depot
local custom = depot{ filepath = 'D:\\data\\my.depot' }
```

Each folder is a skin of its own, nothing is inherited from the parent folder. As in a database, `config`, `skin`, `group` and the variable names ignore the case: they are stored in upper case, and `keys()` and `name()` return them so. The values are kept as written. A file of another config or a custom file has its own password.

<br>


### :large_orange_diamond: Method `depot:set()`

```lua
-- @usage depot:set( name, value )
-- @param (string) name - Not empty
-- @param (string|number|boolean|nil) value - nil deletes the name
-- @return (boolean) true, or false
-- @return (string) Reason of the failure, such as "locked"

dp:set( 'volume', 42 )
dp:set( 'volume', nil )
```

<br>


### :large_orange_diamond: Method `depot:get()`

A value comes back with the type it was written with: `"001"` stays a string.

```lua
-- @usage depot:get( name [, default [, raw]] )
-- @param (string) name - Variable name
-- @param (any) default - Returned when the name does not exist or the file is locked
-- @param (boolean) raw - Return a number or boolean as a string
-- @return (any) The value, the default, or nil

local volume = dp:get( 'volume', 100 )
```

<br>


### :large_orange_diamond: Other methods

| Method | Return |
| :-- | :-- |
| `depot:has( name )` | `true` if the name exists |
| `depot:remove( name )` | `true`, or `false` and the reason |
| `depot:clear()` | Deletes the group of the instance. `true`, or `false` and the reason |
| `depot:keys()` | Names of the group, in the order they were created |
| `depot:values()` | Values, in the order of `keys()` |
| `depot:name()` | `config\skin\group` |
| `depot:filePath()` | Path of the file |
| `depot:password()` | Opens the window that creates the password, or asks for it. `true`, or `false` and the reason |

While the file is locked, `has()` is `false` and `keys()` and `values()` are empty.

---

<br>


## :warning: Limitations

- A password cannot be changed or removed.
- With a password, a depot first created after `rain:init()` does not hold the skin: the window opens and `get()` returns the default until the password is typed.
- The file is opened exclusively, another program cannot read it while Rainmeter uses it.
- There is no write-ahead log and no automatic copy of the file.
- The INI files of the former version (`#@#depot\...\main.depot`) are not migrated.

---

<br>


## :scroll: License

Licensed under the **GPL v2.0 License**.

<div align="center">
  For more information, visit the <b><a href="../../README.md">RainJIT documentation</a></b>
</div>
