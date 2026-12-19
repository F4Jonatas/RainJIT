# Getting started

You can find the [lua-vosk](https://github.com/igor725/lua-vosk) library on [my GitHub page](https://github.com/igor725).

## Dependencies
1. [LuaJIT](https://luajit.org/)/[Lua](https://lua.org/) >= 5.1
2. [Vosk library](https://github.com/alphacep/vosk-api/releases/latest)

## Building

Open `lua-vosk.sln` in Visual Studio 2022 and build the `lua-vosk` project.
Both `Debug` and `Release` configurations support `x86` and `x64`.

The output DLL is written to:

```text
build\<architecture>\<configuration>\luavosk.dll
```
