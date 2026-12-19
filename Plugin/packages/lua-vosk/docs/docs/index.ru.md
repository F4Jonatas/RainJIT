# Введение

Вы можете найти библиотеку [lua-vosk](https://github.com/igor725/lua-vosk) на [моей странице GitHub](https://github.com/igor725).

## Зависимости
1. [LuaJIT](https://luajit.org/)/[Lua](https://lua.org/) >= 5.1
2. [Библиотека Vosk](https://github.com/alphacep/vosk-api/releases/latest)

## Сборка

Откройте `lua-vosk.sln` в Visual Studio 2022 и соберите проект `lua-vosk`.
Конфигурации `Debug` и `Release` поддерживают `x86` и `x64`.

DLL создаётся в:

```text
build\<architecture>\<configuration>\luavosk.dll
```
