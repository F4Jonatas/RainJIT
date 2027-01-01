<div align="center">

  # Tooltip

  ### Custom layered tooltips for Lua

  <br>
  <br>


  <img src="../images/tooltip-logo.png" alt="LOGO" width="200" height="200">

</div>




## Summary

<details>

<summary><ins>Table of contents</ins></summary>

- [Overview](#overview)
  - [Colors and Units](#beginner-colors-and-units)
  - [Merging Options](#beginner-merging-options)
  - [Markdown](#beginner-markdown)
  - [Interactive Tooltips and Links](#beginner-interactive-tooltips-and-links)
- [Features](#green_book-features)
- [Quick Example](#jigsaw-quick-example)
- [Module `tooltip`](#book-module-tooltip)
  - [Method `tooltip()`](#large_orange_diamond-method-tooltip)
  - [Options](#large_orange_diamond-options)
  - [Method `tt:update()`](#large_orange_diamond-method-ttupdate)
  - [Method `tt:destroy()`](#large_orange_diamond-method-ttdestroy)
  - [Method `tt:show()`](#large_orange_diamond-method-ttshow)
  - [Method `tt:hide()`](#large_orange_diamond-method-tthide)
  - [Method `tt:move()`](#large_orange_diamond-method-ttmove)
  - [Method `tt:size()`](#large_orange_diamond-method-ttsize)
  - [Method `tt:isVisible()`](#large_orange_diamond-method-ttisvisible)
  - [Method `tt:isHovered()`](#large_orange_diamond-method-ttishovered)
  - [Method `tt:hwnd()`](#large_orange_diamond-method-tthwnd)
  - [Function `tooltip.escape()`](#large_orange_diamond-function-tooltipescape)
- [Links](#paperclip-links)
- [License](#scroll-license)

</details>

<br>
<br>


## Overview

Tooltip is a lightweight and fully customizable tooltip module for [**RainJIT**](https://github.com/F4Jonatas/RainJIT). Each tooltip is a per-pixel-alpha **layered window** drawn with [**Direct2D**](https://learn.microsoft.com/en-us/windows/win32/direct2d/direct2d-portal) and [**DirectWrite**](https://learn.microsoft.com/en-us/windows/win32/directwrite/direct-write-portal), so it supports rounded corners, gradients, borders, icons, images, color emoji and system backdrop materials (acrylic and mica).<br>

The bitmap is drawn **only when the content or the style changes**. Moving a tooltip never redraws it, which keeps the cost of a tooltip that follows the mouse close to zero.

A tooltip is composed of up to three blocks, stacked from top to bottom:

- **Title row** — optional icon followed by the title
- **Image** — optional picture
- **Text** — optional body text

<br>


### :beginner: Colors and Units

- **Colors** are numbers in the `0xRRGGBBAA` format, e.g. `0xFF0000FF` is opaque red and `0x00000080` is 50% transparent black (negative values produced by the LuaJIT `bit` library are accepted), or strings as in Rainmeter: `"#RRGGBB"`, `"#RRGGBBAA"` (the `#` is optional), `"R,G,B"` and `"R,G,B,A"`. A color without alpha is opaque, so `rain:var("COLOR_UP")` can be used directly.
- **Sizes** (margins, radius, icon size, image size, offsets, `maxWidth`) are expressed in logical pixels at 96 DPI and are scaled automatically by the DPI of the monitor where the tooltip is displayed.
- **Font sizes** are expressed in points.
- **Strings** are UTF-8.
- **Paths** (`icon` and `image`) must be absolute.

<br>


### :beginner: Merging Options

The `options` table is **merged** with the previous options, so only the keys present in the table are changed:

- A missing key (or `nil`) keeps the current value.
- `false` removes optional entries: `x`, `y`, `title`, `titleFont`, `titleColor`, `icon`, `image`, `styles`, `onlink`, `timeout`, `fadeDuration`, `backdrop` and `backdropTint`.
- `styles` is replaced as a whole, it is not merged name by name.
- An invalid value raises a Lua error describing the offending option.

<br>


### :beginner: Markdown

The text and the title read a small part of Markdown. It is on by default; `markdown = false` shows the text as it is.

| Written | Shown |
| :-- | :-- |
| `# Title`, `## Title`, `### Title` | Heading (text only) |
| `- item`, `* item` | List item (text only) |
| `**bold**`, `__bold__` | **bold** |
| `*italic*`, `_italic_` | *italic* |
| `***both***` | ***both*** |
| `~~strike~~` | ~~strike~~ |
| `` `code` `` | Fixed width font |
| `[text]{#ff5050}`, `[text]{255,80,80}` | Colored text |
| `[text]{name}` | The style `name` of `styles` |
| `[text](https://...)` | Link, see [Interactive Tooltips](#beginner-interactive-tooltips-and-links) |
| `\| a \| b \|` | Table row (text only) |
| `\*` | A mark as it is |

A table is a run of lines that start and end with `|`. A line such as `|:--|--:|`, as the first or the second one, aligns the columns: `:--` left, `--:` right, `:-:` center. As the second one, it also makes the first line a header, drawn in bold. Cells take the marks of a line, and a table that does not fit wraps the text of its widest columns, or cuts it with `wrap = false`. Write `\|` for a `|` inside a cell.

```lua
local tt = tooltip(table.concat({
  "|          |  Low |  High |",
  "|:---------|-----:|------:|",
  "| Day      | 210.10 | 214.90 |",
  "| 52 weeks | 164.08 | 260.10 |",
}, "\n"))
```

- Apart from tables, nothing spans two lines: a mark that does not close on its line is shown as written.
- `_` inside a word is not a mark, so `my_file_name` stays as it is.
- Text that comes from outside (a news title, a file name, a path) goes through [`tooltip.escape`](#large_orange_diamond-function-tooltipescape).

```lua
local tt = tooltip("**Apple** [+4,20%]{up}\n[last trade 16:00]{muted}", {
  styles = {
    up    = "82,214,160",
    muted = { color = "150,150,150", fontStyle = "italic", fontSize = 9 },
  },
})
```

<br>


### :beginner: Interactive Tooltips and Links

With `interactive = true` the tooltip takes the mouse:

- It stays where it appeared, so the pointer can reach it: `update` does not move it to the cursor. It appears at the cursor again after it was hidden, and `x`, `y`, `placement` and the offsets move it as usual.
- `hide` and `timeout` wait a moment, so the pointer can reach the tooltip, and it stays while the pointer is on it. It hides after the pointer leaves. `show` or `update` cancel the request.
- A click on `[text](url)` hides the tooltip and calls `onlink(url)`. Without `onlink`, `http` and `https` addresses open in the browser and any other is ignored with a warning.
- A click on the tooltip itself does not hide it.

```lua
local tt = tooltip("[RainJIT](https://github.com/F4Jonatas/RainJIT)", {
  interactive = true,
})

-- the script decides what a link does
tt:update(nil, { onlink = function(url) rain:bang(url) end })
```

> [!IMPORTANT]
> - `followCursor` and `clickThrough = true` do not work with `interactive` and log a warning.
> - When one script shows a tooltip for many items, the pointer may cross another item on its way to the tooltip. Wait a moment before changing the content.
> - Transparent parts of the background let the mouse through, so keep `backgroundColor` opaque enough.

<br>


## :green_book: Features

- Per-pixel alpha, anti-aliased rendering with Direct2D / DirectWrite
- Color emoji and automatic system font fallback
- Small Markdown with colored text, named styles and tables
- Interactive tooltips with clickable links
- Colors as numbers or as Rainmeter strings
- Fade-in / fade-out animation with `fadeDuration`
- Redraws only when the content or the style changes; moving never redraws
- Content-sized bitmap, with no full-screen buffers
- Title with optional icon, body text and image blocks
- Solid or gradient background, rounded corners, border and margins
- Text wrapping with `maxWidth` and left, center or right alignment
- Per-monitor DPI scaling
- Follows the cursor (with screen-edge flipping) or stays at a fixed screen position
- Optional auto-hide `timeout`
- Non-activating window, click-through unless `interactive`
- Backdrop materials: `acrylic` (Windows 10 1803+), `mica` and `micaAlt` (Windows 11 22H2+)
- The window is released by `destroy()` or by the Lua garbage collector
- Unknown option keys are reported in the Rainmeter log
- Full UTF-8 support

<br>
<br>


## :jigsaw: Quick Example

**Creating a tooltip only needs the text. By default it appears next to the cursor.**<br>
**To do so, the easiest way is to use the method [`tooltip`](#large_orange_diamond-method-tooltip) of the Lua API.**

```lua
-- @see https://github.com/F4Jonatas/RainJIT#large_orange_diamond-method-import
local tooltip = import("tooltip")

local tt = tooltip("Hello, world!")
```


**All options are optional. The following code creates a styled tooltip that hides itself after 3 seconds.**

```lua
-- @see https://github.com/F4Jonatas/RainJIT#large_orange_diamond-method-import
local tooltip = import("tooltip")

local tt = tooltip("The file was saved.", {
  title           = "Done",
  titleColor      = 0x7CFC00FF,
  backgroundColor = { 0x202020F0, 0x404040F0, 90 },
  borderColor     = 0x808080FF,
  radius          = 8,
  margin          = { 12, 8, 12, 8 },
  timeout         = 3000,
})
```


**Text accepts any Unicode character, including color emoji. `fadeDuration` animates the show, the hide and the `timeout`.**

```lua
local tt = tooltip("Backup finished ✅ 🎉", {
  title        = "Backup",
  timeout      = 2500,
  fadeDuration = 200,
})
```


**An existing tooltip is changed with [`update`](#large_orange_diamond-method-ttupdate) and released with [`destroy`](#large_orange_diamond-method-ttdestroy).**

```lua
tt:update("Saving...")
tt:update(nil, { x = 100, y = 100 }) -- only moves
tt:destroy( 200 )                    -- fades out, then destroys
```

> [!WARNING]
> Keep a reference to the returned object. When it is garbage collected, the tooltip window is destroyed.

---

<br>
<br>


## :book: Module `tooltip`

### :large_orange_diamond: Method `tooltip()`

This method creates a new tooltip and shows it immediately.<br>
If the options are invalid or the window cannot be created, the method raises an error.

The text may be omitted (`nil`) when the tooltip only shows an image.

```lua
-- @usage tooltip(text [, options])
-- @param (string|number|nil|false) text - Body text
-- @param (table) [options] - Options table, see Options
-- @return (userdata) Tooltip instance

local tt = tooltip("Text")
local tt2 = tooltip("Text", { title = "Title", timeout = 2000 })
local tt3 = tooltip(nil, { image = "C:\\images\\photo.png", imageWidth = 160 })
```

<br>


### :large_orange_diamond: Options

All options are optional.

**Placement**

- **x**, **y** (`number|false`) Absolute screen position. When omitted, the tooltip follows the cursor. Use `false` to follow the cursor again.
- **offsetX**, **offsetY** (`number`, default `16`) Distance from the cursor. Used only when following the cursor.

- **placement** (`string|false`, default `false`) Puts the tooltip on one side of the anchor point, centered on it: `"top"`, `"bottom"`, `"left"` or `"right"`. The anchor is `x`, `y`, or the cursor. The distance is `offsetY` for top and bottom, `offsetX` for left and right.
- **arrow** (`boolean`, default `false`) Balloon tail pointing to the anchor. Needs a `placement`, and is not drawn with a `backdrop`.
- **followCursor** (`boolean`, default `false`) Moves with the pointer while it is over Rainmeter windows. Only when `x` and `y` are not set.
- **delay** (`number|false`, default `0`) Time in milliseconds before a hidden tooltip appears. `hide`, `destroy`, a click (see `hideOnClick`) or an open menu cancel it. `update` changes the content without restarting the wait.

> [!NOTE]
> The tooltip is flipped to the other side of the anchor when it would leave the screen, and is always clamped to the work area of its monitor.

> [!NOTE]
> While a tooltip waits for its `delay`, `isVisible` returns `false`. Call `hide` without checking it, so the pending appearance is cancelled.

> [!NOTE]
> The size follows the DPI of the monitor and the zoom of the skin. Hiding the skin hides its tooltips.

**Text**

- **font** (`string`, default `"Segoe UI"`) Font family. Falls back to `"Segoe UI"` if it is not installed. Characters missing in the font (symbols, CJK, emoji) are drawn with the system font fallback, and color emoji are drawn in color.
- **fontSize** (`number`, default `12`) Font size in points.
- **fontStyle** (`string`, default `"regular"`) Any combination of `regular`, `bold`, `italic`, `underline` and `strikeout`, e.g. `"bold italic"`.
- **textColor** (`color`, default `0xFFFFFFFF`) Text color.
- **markdown** (`boolean`, default `true`) Reads [Markdown](#beginner-markdown) in the text and the title.
- **styles** (`table|false`) Named styles of `[text]{name}`. Each one is a color, or `{ color =, fontStyle =, fontSize = }`. `fontStyle` adds to the style of the block. A style named `link` changes the links.
- **align** (`string`, default `"left"`) Alignment of the blocks: `"left"`, `"center"` or `"right"`.
- **maxWidth** (`number`, default `0`) Maximum outer width, margins included. `0` wraps only at the width of the screen.
- **wrap** (`boolean`, default `true`) What does not fit in the width goes to the next line, in the title, the text and the table cells. With `false`, each line that does not fit is cut with `…`, so what is at its end is not seen.

> [!NOTE]
> A tooltip never grows past the work area of its monitor. Text that does not fit in the height is cut at the bottom margin, and a large image is scaled down.

**Title and icon**

- **title** (`string|false`) Title shown above the text. A long one wraps (see `wrap`), and the icon stays beside its first line.
- **titleFont** (`string|false`) Title font family. Defaults to `font`.
- **titleFontSize** (`number`, default `0`) Title font size in points. `0` uses `fontSize + 1`.
- **titleFontStyle** (`string`, default `"bold"`) Same values as `fontStyle`.
- **titleColor** (`color|false`) Title color. Defaults to `textColor`.
- **icon** (`string|false`) Absolute path of an icon image. Shown only when a title exists.
- **iconSize** (`number`, default `16`) Icon width and height.
- **iconGap** (`number`, default `6`) Space between the icon and the title.

**Image**

- **image** (`string|false`) Absolute path of an image. PNG, JPG, BMP, GIF (first frame) and ICO are supported. The file is copied and never kept locked.
- **imageWidth**, **imageHeight** (`number`, default `0`) Image size. `0` keeps the original size. When only one of them is set, the aspect ratio is preserved.
- **imageOpacity** (`number`, default `255`) Image opacity from `0` to `255`.

> [!NOTE]
> An image or icon whose file changed is read again on the next `update`.

**Box**

- **backgroundColor** (`color|table`, default `0x202020E0`) A color, or a gradient `{ color1, color2 [, angle] }`. The default angle is `90`.
- **borderColor** (`color`, default `0x606060FF`) Border color.
- **borderWidth** (`number`, default `1`) Border width. `0` disables the border.
- **radius** (`number`, default `6`) Corner radius.
- **margin** (`number|table`, default `8`) Inner spacing. A number applies to all sides, or use `{ left, top, right, bottom }`.

**Window**

- **opacity** (`number`, default `255`) Opacity of the whole tooltip from `0` to `255`.
- **timeout** (`number|false`, default `0`) Time in milliseconds before the tooltip hides itself. `0` or `false` disables it.
- **fadeDuration** (`number|false`, default `0`) Fade time in milliseconds used by the show, hide and `timeout` animations. `0` or `false` disables it. Fading only changes the window opacity, so the bitmap is never redrawn.
- **topmost** (`boolean`, default `true`) Keeps the tooltip above other windows.
- **clickThrough** (`boolean`, default `true`) Lets mouse input pass through the tooltip. Ignored when `interactive`.
- **interactive** (`boolean`, default `false`) Stays under the pointer and makes links clickable, see [Interactive Tooltips](#beginner-interactive-tooltips-and-links).
- **onlink** (`function|false`) Receives the address of a clicked link.
- **hideOnClick** (`boolean`, default `true`) Hides the tooltip when a mouse button is pressed or the wheel turns on a Rainmeter window. The next `show` or `update` brings it back.

> [!NOTE]
> While a Rainmeter menu is open, `tooltip()`, `update` and `show` do not put a tooltip on screen, so it never covers the menu.

**Backdrop** (`acrylic`: Windows 10 1803 or newer; `mica` and `micaAlt`: Windows 11 22H2 or newer)

- **backdrop** (`string|false`) Material applied behind the tooltip: `"acrylic"`, `"mica"`, `"micaAlt"` or `"none"`. Use `false` to remove it.
- **backdropCorner** (`string`, default `"default"`) Corner style used by the system: `"round"`, `"small"`, `"none"` or `"default"`.
- **dark** (`boolean|string`) `true` forces the dark variant, `false` forces the light one and `"auto"` follows the system theme (default). It mainly affects `mica` and `micaAlt`.
- **backdropTint** (`color|false`) Acrylic tint. When omitted, it follows `dark`. The alpha is the tint strength.

> [!NOTE]
> - Acrylic is applied with `SetWindowCompositionAttribute`, so it stays blurred while the tooltip is not the active window.
> - The material is visible only where the background is translucent. Use a low alpha in `backgroundColor`, e.g. `0x20202040`.
> - While a backdrop is active, the system border is removed, so only the tooltip's own `borderColor` and `borderWidth` are visible. The system only rounds the corners.
> - While a backdrop is active, the drawn corner follows `backdropCorner` (`round` and `default` = 8, `small` = 4, `none` = 0) instead of `radius`, so the drawn shape matches the shape clipped by the system.
> - On older systems the backdrop options are ignored and a warning is written to the Rainmeter log. The final result may vary depending on the Windows build.
> - `mica` and `micaAlt` are best-effort on a layered window and may fall back to a flat color on some builds.

```lua
local tt = tooltip("Acrylic", {
  backdrop        = "acrylic",
  backdropCorner  = "round",
  dark            = true,
  backgroundColor = 0x20202040,
})
```

<br>


### :large_orange_diamond: Method `tt:update()`

This method changes the text and/or the options of a tooltip and **makes it visible**.<br>
The options are merged with the previous ones. The bitmap is redrawn only when something visual changed; a pure position change only moves the window.

```lua
-- @usage tt:update(text [, options])
-- @param (string|number|nil|false) text - nil keeps the text, false clears it
-- @param (table) [options] - Options table, see Options
-- @return (nil)

local tt = tooltip("First")

tt:update("Second")                        -- changes the text
tt:update(nil, { x = 100, y = 100 })       -- only moves
tt:update(nil, { title = false })          -- removes the title
tt:update(nil, { x = false, y = false })   -- follows the cursor again
```

<br>


### :large_orange_diamond: Method `tt:destroy()`

This method destroys the tooltip window and releases all of its resources. It can be called more than once.<br>
Without an argument the tooltip is destroyed at once. With a fade duration it fades out first, even if the script drops its reference; calling `show` or `update` during the fade cancels the destruction, `hide` does not.<br>
After it, every method except `destroy`, `size`, `isVisible`, `isHovered` and `hwnd` raises an error.

```lua
-- @usage tt:destroy([fadeDuration])
-- @param (number|nil|false) [fadeDuration] - Fade-out time in milliseconds
-- @return (nil)

local tt = tooltip("Bye")
tt:destroy()        -- immediate

local tt2 = tooltip("Bye")
tt2:destroy( 200 )  -- fades out for 200 ms
```

<br>


### :large_orange_diamond: Method `tt:show()`

This method shows the tooltip again (with a fade-in when `fadeDuration` is set) and restarts the auto-hide timer.

```lua
-- @usage tt:show()
-- @return (nil)

local tt = tooltip("Hello", { timeout = 2000 })

-- after it hides itself
tt:show()
```

<br>


### :large_orange_diamond: Method `tt:hide()`

This method hides the tooltip without destroying it. It fades out when `fadeDuration` is set. An `interactive` tooltip first waits for the pointer.

```lua
-- @usage tt:hide()
-- @return (nil)

tt:hide()
```

<br>


### :large_orange_diamond: Method `tt:move()`

This method moves the tooltip to an absolute screen position without redrawing it.<br>
To follow the cursor again, use `tt:update(nil, { x = false, y = false })`.

```lua
-- @usage tt:move(x, y)
-- @param (number) x - Screen X
-- @param (number) y - Screen Y
-- @return (nil)

tt:move(200, 120)
```

<br>


### :large_orange_diamond: Method `tt:size()`

This method returns the width and height of the tooltip in screen pixels, tail included, or `nil` if it was destroyed. The size is known even while the tooltip is hidden or waiting for its `delay`.

```lua
-- @usage tt:size()
-- @return (number, number|nil) Width and height

local width, height = tt:size()
```

<br>


### :large_orange_diamond: Method `tt:isVisible()`

This method returns `true` if the tooltip is currently visible, including while it is fading out. It returns `false` after the tooltip was hidden, was hidden by `timeout` or was destroyed.

```lua
-- @usage tt:isVisible()
-- @return (boolean)

if tt:isVisible() then
  tt:hide()
end
```

<br>


### :large_orange_diamond: Method `tt:isHovered()`

This method returns `true` while the pointer is on an `interactive` tooltip. It tells whether to keep its content up to date after the pointer left what opened it.

```lua
-- @usage tt:isHovered()
-- @return (boolean)

if tt:isHovered() then
  tt:update("News arrived")
end
```

<br>


### :large_orange_diamond: Method `tt:hwnd()`

This method returns the native window handle of the tooltip, or `nil` if it was destroyed.

```lua
-- @usage tt:hwnd()
-- @return (number|nil) Window handle

print( tt:hwnd() )
```

<br>


### :large_orange_diamond: Function `tooltip.escape()`

This function of the module puts a backslash before every character that could be a Markdown mark, so the text is shown exactly as it is.

```lua
-- @usage tooltip.escape(text)
-- @param (string) text - Text from outside the script
-- @return (string)

tt:update("- [" .. tooltip.escape(title) .. "](" .. url .. ")")
```

---

<br>
<br>


## :paperclip: Links

- [**BeautifulToolTip** — AutoHotkey tooltip that inspired this module](https://github.com/telppa/BeautifulToolTip)
- [**Color font support (DirectWrite / Direct2D)**](https://learn.microsoft.com/en-us/windows/win32/DirectWrite/color-fonts)
- [**Layered Windows**](https://learn.microsoft.com/en-us/windows/win32/winmsg/window-features#layered-windows)
- [**UpdateLayeredWindow**](https://learn.microsoft.com/en-us/windows/win32/api/winuser/nf-winuser-updatelayeredwindow)
- [**DWM_SYSTEMBACKDROP_TYPE**](https://learn.microsoft.com/en-us/windows/win32/api/dwmapi/ne-dwmapi-dwm_systembackdrop_type)
- [**DWMWINDOWATTRIBUTE**](https://learn.microsoft.com/en-us/windows/win32/api/dwmapi/ne-dwmapi-dwmwindowattribute)

---

<br>
<br>


## :scroll: License

Licensed under the **GPL v2.0 License**.<br>

> [!NOTE]
> Tooltip relies on the Windows Direct2D, DirectWrite, GDI+ (image decoding) and DWM system components, which are provided by the operating system and are not redistributed.

---

<br>
<br>


<div align="center">
  For more information, visit the <b><a href="../../README.md">RainJIT documentation</a></b>
</div>

<br>
<br>
