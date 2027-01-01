
<div align="center">

  # i18n

  ### Translations for RainJIT skins

</div>


## Overview

The `i18n` module translates the texts of a skin. The source text is the key, so a text without translation is shown as written.

The language is the one of Windows. Only its file is loaded, and none when it is the language the skin is written in.

<br>
<br>


## :green_book: Features

- The source text is the key
- Language taken from Windows, or chosen by the skin
- Plural forms with the rules of Windows
- Named values with `%{name}`
- Warning in the log for a missing or broken file

<br>
<br>


## :jigsaw: Quick Example

```lua
local i18n = require("i18n")

i18n.language()

print(i18n("Feels like"))
print(i18n("Hello %{name}", { name = "Ana" }))
print(i18n({ one = "%{count} day", other = "%{count} days" }, { count = 3 }))
```

The translations of the skin go in `locales/pt-br.lua`:

```lua
return {
  ["Feels like"]    = "Sensação",
  ["Hello %{name}"] = "Olá, %{name}",

  ["%{count} days"] = {
    zero  = "Nenhum dia",
    one   = "%{count} dia",
    other = "%{count} dias"
  }
}
```

---

<br>
<br>


## :book: Locale files

A file is named after the Windows code of its language, such as `pt-br.lua`, `en-gb.lua` or `fr-fr.lua`, and returns a table from source texts to translations.

It is searched in these folders, and the first one found is used:

1. `@Vault\lua\locales`
2. `@Resources\lua\locales`
3. `lua\locales` of the skin
4. `locales` of the skin

> [!IMPORTANT]
> The name must match exactly. `en-gb` does not use the file of `en-us`, and `pt-pt` does not use the file of `pt-br`.

<br>
<br>


## :book: Module `i18n`

### :large_orange_diamond: Method `i18n.language()`

Reads the language of Windows and loads its file. Call it once in the skin: the other scripts only need `require("i18n")`.

```lua
-- @param (table) [options]
-- @param (string) [options.default="en-us"] - Language the source texts are written in
-- @param (string) [options.locale] - Language to use instead of the one of Windows
i18n.language(options)
```

```lua
i18n.language()                      -- texts written in en-us
i18n.language({ default = "pt-br" }) -- texts written in pt-br
i18n.language({ locale = "en-us" })  -- ignores the Windows language
```

The codes are not case sensitive.

| Situation | Result |
| :-- | :-- |
| Language equal to `default` | No file is searched, the source texts are shown |
| File of the language found | Its translations are used |
| File not found | Source texts and a warning in the log |
| File with an error | Source texts and the error in the log |

<br>

### :large_orange_diamond: Method `i18n()`

Translates a text.

```lua
-- @param (string|table) text - Source text, or plural forms
-- @param (table) [data] - Values of the marks, and count for plurals
-- @return (string) Translated text, or the source text
i18n(text, data)
```

<br>

### :large_orange_diamond: Values

Each `%{name}` is replaced with `data.name`. The translation can change their order, and a mark without value is kept as written.

```lua
-- ["%{city}, %{temp}°"] = "%{temp}° em %{city}"
i18n("%{city}, %{temp}°", { city = "Rio", temp = 31 })
```

<br>

### :large_orange_diamond: Plural

Give the forms of the source language in place of the text. `other` is required, and it is also the key of the translation.

```lua
local days = { one = "%{count} day", other = "%{count} days" }

i18n(days, { count = 1 })
i18n(days, { count = 5 })
```

The categories are `zero`, `one`, `two`, `few`, `many` and `other`. Which of them a language uses is decided by Windows:

| Language | `one` | `few` | `many` | `other` |
| :-- | :-- | :-- | :-- | :-- |
| `en-us` | 1 | | | 0, 2, 1.5 |
| `pt-br` | 0, 1, 1.5 | | 1000000 | 2, 100 |
| `ru-ru` | 1, 21 | 2, 3 | 0, 5, 11 | 1.5 |
| `ja-jp` | | | | every number |

The form is chosen as follows:

1. `zero`, when `count` is 0 and it exists.
2. The category of the number.
3. `other`, when the category is missing or there is no `count`.

A text without translation uses the forms of the call, with the rules of `default`.

> [!NOTE]
> In `pt-br` the rule of 0 is `one`, as in "0 dia". Add a `zero` form to write it another way.

> [!NOTE]
> Windows older than 10 version 1903 has no plural rules: 1 is `one` and every other number is `other`.

<br>

### :diamond_shape_with_a_dot_inside: Property `i18n.path`

Prefix of the locale files, empty by default. Set it before `language()`.

```lua
i18n.path = "myproject." -- loads myproject.locales.pt-br
```

<br>

### :diamond_shape_with_a_dot_inside: Properties _read-only_

| Property | Description |
| :-- | :-- |
| `locale` | Language in use, in lowercase |
| `default` | Language the source texts are written in |

---

<br>
<br>


## :paperclip: Links

- [**i18n.lua** by Enrique García Cota — inspiration of the plural forms and of the `%{name}` values](https://github.com/kikito/i18n.lua), GitHub [**@kikito**](https://github.com/kikito)
- [**Language plural rules** of Unicode CLDR](https://cldr.unicode.org/index/cldr-spec/plural-rules)
- [**ICU** in Windows](https://learn.microsoft.com/en-us/windows/win32/intl/international-components-for-unicode--icu-)

---

<br>
<br>


## :scroll: License

Licensed under the **GPL v2.0 License**.<br>

---

<br>
<br>


<div align="center">
  For more information, visit the <b><a href="../../README.md">RainJIT documentation</a></b>
</div>

<br>
<br>
