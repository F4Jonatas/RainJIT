# lua-vosk
This library uses [vosk-api](https://github.com/alphacep/vosk-api) to perform offline speech recognition.

## Dependencies
1. [LuaJIT](https://luajit.org/)/[Lua](https://lua.org/) >= 5.1
2. [Vosk library](https://github.com/alphacep/vosk-api/releases/latest)

## Getting started

The guide has been moved to [my site](https://docs.igvx.ru/lua-vosk). If it is not available, you can read the docs inside the "docs" folder in this repository.

## Visual Studio 2022

Open `lua-vosk.sln` inside this folder and build the `lua-vosk` project. The
default configuration uses the LuaJIT package at `../luajit` and writes the
DLL to `build/<architecture>/<configuration>/luavosk.dll`.

To use another LuaJIT installation, set the `LuaJitDir` MSBuild property to a
folder containing `include` and `lib/<architecture>/lua51_static.lib`.
