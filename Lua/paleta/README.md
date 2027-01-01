<div align="center">

  # Paleta Module

  ### Colors from images for Rainmeter Skins

  <br>
  <br>


  <img src="../../assets/images/paleta-logo.png" alt="LOGO" width="200" height="200">

</div>




## Summary

<details>

<summary><ins>Table of contents</ins></summary>

- [Overview](#overview)
- [Features](#green_book-features)
- [Quick Example](#jigsaw-quick-example)
- [Module `paleta`](#book-module-paleta)
  - [Method `paleta.load()`](#large_orange_diamond-method-paletaload)
  - [Method `image:vibrant()`](#large_orange_diamond-method-imagevibrant)
  - [Method `image:extract()`](#large_orange_diamond-method-imageextract)
  - [Method `paleta.wallpaper()`](#large_orange_diamond-method-paletawallpaper)
  - [Method `paleta.system()`](#large_orange_diamond-method-paletasystem)
  - [Method `paleta.close()`](#large_orange_diamond-method-paletaclose)
  - [Object `Swatch`](#diamond_shape_with_a_dot_inside-object-swatch)
- [Matching the Vibrant.js demo](#matching-the-vibrantjs-demo)
- [Color profiles](#color-profiles)
- [Example skin](#example-skin)
- [Limitations](#warning-limitations)
- [Links](#paperclip-links)
- [License](#scroll-license)

</details>

<br>
<br>


## Overview

Paleta reads an image and returns colors to paint a Skin with, such as the accent of a music cover or the text color over a wallpaper. It is written in Lua for **RainJIT** and needs no plugin besides it: images are decoded by [**WIC**](https://learn.microsoft.com/en-us/windows/win32/wic/-wic-lh) through the LuaJIT FFI.

It offers two independent sets of colors:

| Method      | Returns                                       | Use it for                                                                                                   |
| :--         | :--                                           | :--                                                                                                          |
| `vibrant()` | Six roles, such as `Vibrant` and `DarkMuted`  | Accents, as chosen by [**Vibrant.js**](https://jariz.github.io/vibrant.js/)                                  |
| `extract()` | Backgrounds, texts, light and dark tones      | A complete theme with readable text. Inspired by [**Chameleon**](https://github.com/socks-the-fox/Chameleon) |

<br>
<br>


## :green_book: Features

- **Vibrant.js palette** – same roles and selection as the web library
- **Skin theme** – text colors with a guaranteed WCAG contrast ratio
- **Wallpaper** – finds the image of the Windows wallpaper, per monitor
- **System colors** – accent color of Windows, its tones and the dark theme
- **Color profiles** – pixels are converted to sRGB, as browsers do
- **Resizing** – read the image at any width or height
- **Transparency** – transparent pixels are left out of the palette
- **Unicode paths** – file paths are UTF-8

> [!IMPORTANT]
> **Requirements**<br>
> Windows and LuaJIT with FFI, both provided by RainJIT.

---

<br>
<br>


## :jigsaw: Quick Example

Copy the `paleta` folder to a folder that `require` searches, such as `@Resources\lua`.

```lua
local paleta = require("paleta")

function rain:init()
  -- WIC needs an absolute path.
  local image, err = paleta.load( rain:absPath("cover.jpg"))
  if not image then return end

  local vibrant = image:vibrant()
  local theme = image:extract()

  paleta.close()

  -- Each color is { r, g, b }
  rain:var("Background", table.concat( theme.Background1, ","))
  rain:var("Text", table.concat( theme.Foreground1, ","))

  -- A role can be absent
  if vibrant.Vibrant then
    rain:var("Accent", table.concat( vibrant.Vibrant, ","))
  end

  rain:bang("updateMeter", "*")
  rain:bang("redraw")
end
```

---

<br>
<br>


## :book: Module `paleta`

### :large_orange_diamond: Method `paleta.load()`

Loads an image. The file is read once, and both `vibrant()` and `extract()` work on the pixels kept in memory.

```lua
-- @usage paleta.load( filepath [, width [, height]] )
-- @param (string) filepath - Image file path (UTF-8, absolute).
-- @param (number) width - Resize to this width. Alone, keeps the aspect ratio.
-- @param (number) height - Resize to this height. Alone, keeps the aspect ratio.
-- @return (table) The image object, or nil
-- @return (string) Error message, when the first value is nil

local image = paleta.load( rain:absPath("photo.jpg"))
local small = paleta.load( rain:absPath("photo.jpg"), 300)

local missing, err = paleta.load("C:\\nothing.jpg")  -- nil, "WIC failed to ..."
```

> [!NOTE]
> The error message is also printed to the Rainmeter log.

The size read is in `image.data.width` and `image.data.height`.

<br>


### :large_orange_diamond: Method `image:vibrant()`

Extracts the palette of [**Vibrant.js**](https://github.com/jariz/vibrant.js): the image is quantized and one color is chosen for each role.

```lua
-- @usage image:vibrant( [count [, quality]] )
-- @param (number) count - Colors of the quantized palette (2-256). Default: 64
-- @param (number) quality - Reads one of every `quality` pixels. Default: 5
-- @return (table) { Vibrant = { r, g, b }, Muted = { r, g, b }, ... }

local colors = image:vibrant()
local best = image:vibrant( 64, 1 )  -- reads every pixel, slower
```

`quality` follows Vibrant.js: **1 is the highest quality**. Values below 1 are treated as 1.

| Role           | Lightness    | Saturation   |
| :--            | :--:         | :--:         |
| `Vibrant`      | 0.30 – 0.70  | 0.35 – 1.00  |
| `LightVibrant` | 0.55 – 1.00  | 0.35 – 1.00  |
| `DarkVibrant`  | 0.00 – 0.45  | 0.35 – 1.00  |
| `Muted`        | 0.30 – 0.70  | 0.00 – 0.40  |
| `LightMuted`   | 0.55 – 1.00  | 0.00 – 0.40  |
| `DarkMuted`    | 0.00 – 0.45  | 0.00 – 0.40  |

The roles are filled in the order of the table, and a color used by one role is not available to the next ones.

> [!IMPORTANT]
> A role without a suitable color is **absent** from the result. Only `Vibrant` and `DarkVibrant` are derived from each other when one of them is missing.

After the call, the object also holds:

```lua
image.swatches.Vibrant  -- Swatch of the role (or nil)
image.palette           -- list with every quantized Swatch
image.colors            -- colors already extracted, by name
```

> [!NOTE]
> Pixels with alpha below 125 and pixels almost white (every channel above 250) are not read, as in Vibrant.js.

<br>


### :large_orange_diamond: Method `image:extract()`

Extracts the colors of a skin theme. The names follow the [**Chameleon**](https://github.com/socks-the-fox/Chameleon) plugin, and the calculations follow ideas popular in Android libraries (Palette and Material).

```lua
-- @usage image:extract()
-- @return (table) Named { r, g, b } colors, plus Luminance

local theme = image:extract()

print( table.concat( theme.Background1, ',' ))
print( theme.Luminance )
```

| Name              | Description                                                       |
| :--               | :--                                                               |
| `Background1`     | Dominant color, favoring the borders of the image                 |
| `Background2`     | Second background, from the image or a near tone of `Background1` |
| `Foreground1`     | Text color, contrast of at least **4.5:1** on `Background1`       |
| `Foreground2`     | Title color, contrast of at least **3:1** on `Background1`        |
| `Light1`–`Light4` | Light tones of the most expressive color (L* 95, 87, 79, 70)      |
| `Dark1`–`Dark4`   | Dark tones of the most expressive color (L* 10, 18, 27, 36)       |
| `Average`         | Mean color of the image, computed in linear light                 |
| `Luminance`       | Mean perceived lightness (L*), from 0 (black) to 1 (white)        |
| `Gray`            | `Luminance` as a color: the gray with that lightness              |

`Luminance` follows the eye: 0.5 is the middle gray, so it tells whether a dark or a light interface suits the image. It is a number, while `Gray` is `{ r, g, b }` like the other colors.

```lua
local isDark = theme.Luminance < 0.5

meter("Box"):option("SolidColor", table.concat( theme.Gray, ","))
```

The result barely depends on the size of the image, because it is computed on a thumbnail. An image without color gives gray tones, and a fully transparent one gives a neutral theme.

<br>


### :large_orange_diamond: Method `paleta.wallpaper()`

Finds the image of the Windows wallpaper. The path can be given to `paleta.load()`.

```lua
-- @usage paleta.wallpaper( [monitor] )
-- @param (number) monitor - Monitor number, from 1. Optional.
-- @return (string) Absolute path (UTF-8), or nil
-- @return (string) Error message, when the first value is nil

local path = paleta.wallpaper()

if path then
  local theme = paleta.load( path ):extract()
end

local second = paleta.wallpaper( 2 )  -- image of the second monitor
```

The sources are asked from the fastest to the slowest one:

| Order | Source                                     | Note                                    |
| :--:  | :--                                        | :--                                     |
| 1     | Path registered by Windows                 | The original image                      |
| 2     | `Themes\TranscodedWallpaper`               | Copy kept by Windows, without extension |
| 3     | `IDesktopWallpaper` interface (Windows 8+) | Knows the monitors                      |

With a `monitor`, the interface is asked first, since only it knows the image of each one.

It returns `nil` and a message with a solid color background, or when the monitor does not exist.

> [!NOTE]
> The monitors are numbered in the order of Windows, which may differ from the order of Rainmeter.

To follow the changes of the wallpaper, call it from time to time and load the image again when the path changes.

<br>


### :large_orange_diamond: Method `paleta.system()`

Reads the accent color and the theme of Windows from the registry. It reads no image, and its module is only loaded on the first call.

```lua
-- @usage paleta.system()
-- @return (table) Named { r, g, b } colors, plus AppsDark and SystemDark, or nil
-- @return (string) Error message, when the first value is nil

local colors = paleta.system()

if colors then
  rain:var( 'Accent', table.concat( colors.Accent, ',' ))
end
```

| Name              | Description                                          |
| :--               | :--                                                  |
| `Accent`          | Accent color of Windows                              |
| `Light1`–`Light3` | Light tones of the accent, `Light1` is the lightest  |
| `Dark1`–`Dark3`   | Dark tones of the accent, `Dark1` is the darkest     |
| `AppsDark`        | `true` when applications use the dark theme          |
| `SystemDark`      | `true` when the taskbar and the Start menu are dark  |

The values are read on each call, so call it again to follow the changes.

> [!NOTE]
> The tones come from the registry value `AccentPalette`, which Microsoft does not document.

<br>


### :large_orange_diamond: Method `paleta.close()`

Releases WIC. Call it after the images are loaded; a later `paleta.load()` starts it again.

```lua
-- @usage paleta.close()
-- @return (nil)

paleta.close()
```

The images already loaded keep working, since their pixels are in memory.

<br>


### :diamond_shape_with_a_dot_inside: Object `Swatch`

A palette color and the number of pixels it represents. Found in `image.swatches` and `image.palette`.

```lua
local swatch = image.swatches.Vibrant

swatch:rgb()         -- 227, 76, 74
swatch:hex()         -- "#e34c4a"
swatch:hsl()         -- hue, saturation and lightness (0-1)
swatch.population    -- number of pixels
swatch:titleColor()  -- "#ffffff" or "#000000", readable over the swatch
swatch:bodyColor()   -- same, for small text
```

---

<br>
<br>


## Matching the Vibrant.js demo

The palette depends on the size of the image that is read. Vibrant.js reads the size in which the `img` element is **shown**, not the size of the file, so the [demo page](https://jariz.github.io/vibrant.js/) gives different colors when the window changes.

To compare with a web page, pass the width shown by the browser:

```lua
local image = paleta.load( rain:absPath("3.jpg"), 525 )
local colors = image:vibrant( 64, 5 )
```

> [!NOTE]
> Small differences can remain between decoders and browsers, and near a limit they can change the color of a role.

Vibrant.js means to score the candidates of a role, but a bug makes every score infinite, so the first candidate wins. Paleta reproduces this on purpose, to give the same palette.

---

<br>
<br>


## Color profiles

Pixels are converted to sRGB before any calculation, with no option to set:

| Image                                  | Conversion                          |
| :--                                    | :--                                 |
| Without profile, or EXIF sRGB          | None                                |
| ICC matrix profile (Adobe RGB, P3, …)  | By the module, as browsers do       |
| Other profiles (LUT, CMYK)             | By WIC                              |

---

<br>
<br>


## Example skin

[**Skins/Paleta**](../../Skins/Paleta) shows four images with the colors of `vibrant()` below each one and the colors of `extract()` at the side. The last row has the colors of `system()`. Hovering a meter shows the name of its color and its value in each format of `cor` with the [**tooltip**](../../assets/doc/TOOLTIP-README.md) module.

The variable `VIBRANT_WIDTH` of the skin sets the width read from the images; `0` keeps the original size.


<div align="center">
  <img src="../../assets/images/screenshot/skin-paleta.png" alt="LOGO" height="700">
</div>

---

<br>
<br>


## :warning: Limitations

| Limitation       | Description                                                       |
| :--              | :--                                                               |
| Blocking         | Images are processed on the skin thread                           |
| First frame only | Animated images give the colors of the first frame                |
| EXIF orientation | Not applied: `width` and `height` refer to the stored image       |
| Image formats    | The ones that WIC has a codec for on the system                   |
| LUT and CMYK     | Conversion left to WIC, not yet tested with a real image          |
| Live wallpapers  | Programs that draw over the desktop are not seen by `wallpaper()` |

> [!TIP]
> Load an image only when it changes, not on every update of the skin.

---

<br>
<br>


## Files

| File            | Content                               |
| :--             | :--                                   |
| `init.lua`      | Public interface and `vibrant()`      |
| `theme.lua`     | Calculations of `extract()`           |
| `swatch.lua`    | The `Swatch` object                   |
| `vbox.lua`      | Color quantizer (Modified Median Cut) |
| `wic.lua`       | Image loading and resizing            |
| `wallpaper.lua` | Finds the Windows wallpaper           |
| `system.lua`    | Accent color and theme of Windows     |
| `icc.lua`       | Color profile conversion              |

---

<br>
<br>


## :paperclip: Links

- [**Vibrant.js** by Jari Zwarts — library reproduced by `vibrant()`](https://github.com/jariz/vibrant.js)
- [**quantize.js** by Nick Rabinowitz and Olivier Lesnicki — quantizer ported to Lua](https://github.com/olivierlesnicki/quantize)
- [**Color Thief** by Lokesh Dhakar](https://github.com/lokesh/color-thief)
- [**Android Palette**](https://developer.android.com/reference/androidx/palette/graphics/Palette)
- [**Chameleon** by socks-the-fox — inspiration of `extract()`](https://github.com/socks-the-fox/Chameleon)
- [**Oklab** color space](https://bottosson.github.io/posts/oklab/)
- [**WCAG contrast**](https://www.w3.org/TR/WCAG21/#contrast-minimum)

---

<br>
<br>


## :scroll: License

Licensed under the **GPL v2.0 License**.<br>

> [!NOTE]
> `vbox.lua` is a port of quantize.js, distributed under the MIT License. The original notice is kept in the file header.

---

<br>
<br>


<div align="center">
  For more information, visit the <b><a href="../../README.md">RainJIT documentation</a></b>
</div>

<br>
<br>
