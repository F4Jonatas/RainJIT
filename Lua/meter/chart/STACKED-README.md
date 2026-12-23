<div align="center">

  # Stacked Bar Chart

  ### One bar split into proportional segments

</div>

<br>
<br>

## Summary
<details>

<summary><ins>Table of contents</ins></summary>

- [Overview](#overview)
- [Features](#green_book-features)
- [Quick Example](#jigsaw-quick-example)
- [Module `chart.stacked`](#book-module-chartstacked)
  - [Method `stacked()`](#large_orange_diamond-method-stacked)
  - [Data](#large_orange_diamond-data)
  - [Stripes](#large_orange_diamond-stripes)
  - [Method `chart:set()`](#large_orange_diamond-method-chartset)
  - [Method `chart:total()`](#large_orange_diamond-method-charttotal)
  - [Method `chart:update()`](#large_orange_diamond-method-chartupdate)
  - [Method `chart:items()`](#large_orange_diamond-method-chartitems)
  - [Method `chart:segmentAt()`](#large_orange_diamond-method-chartsegmentat)
- [Behavior and Limits](#warning-behavior-and-limits)
- [License](#scroll-license)

</details>

<br>
<br>


## Overview

This module draws a horizontal stacked bar on a **Rainmeter** [**Shape meter**](https://docs.rainmeter.net/manual/meters/shape/), using the [**Shape module**](../SHAPE-README.md). It shows how a whole is divided, such as the space used by each type of file.

By default the segments fill the whole bar, which is known as a *100% stacked bar*. With a `total` larger than the sum of the values, the rest of the bar stays empty, as in a disk usage bar.

Titles and legends are left to the Skin: [**`chart:items()`**](#large_orange_diamond-method-chartitems) returns everything needed to write them.

For values over time, see the [**Line Chart**](./LINE-README.md).

<br>
<br>


## :green_book: Features

- Full bar, or a part of a larger total
- Rounded corners on the bar or on each segment
- Gap between segments and minimum width for small values
- Keep only the largest items and group the rest as **Others**
- Optional sorting
- Background track
- Diagonal stripes, for the whole chart or one segment
- Data for legends, tooltips and clicks

<br>
<br>


## :jigsaw: Quick Example

### The Skin:

```ini
[lua]
measure = plugin
plugin  = RainJIT
script  = script.lua

[bar]
meter         = shape
shape         = rectangle 0, 0, 200, 30 | fill color 0, 0, 0, 1 | strokeWidth 0
updateDivider = -1
```

### The script:

```lua
local meter   = require("meter")
local stacked = require("meter.chart.stacked")

local chart = stacked({
  meter   = meter("bar"),
  width   = 200,
  height  = 30,
  radius  = 8,
  limit   = 3,
  stripes = true,

  data = {
    { label = "Videos",    value = 5400, color = "255,122,48" },
    { label = "Images",    value = 2100, color = "52,130,255" },
    { label = "Documents", value = 900,  color = "255,204,77" },
    { label = "Audio",     value = 300 },
    { label = "Fonts",     value = 40 }
  }
})

-- Videos, Images, Documents and Others
for index, item in ipairs(chart:items()) do
  print(item.label, item.value, item.percent)
end
```

---

<br>
<br>


## :book: Module `chart.stacked`

```lua
local stacked = require("meter.chart.stacked")
```

<br>

### :large_orange_diamond: Method `stacked()`

Create a chart and draw it.

```lua
-- @param (table) options
-- @return (table) Chart instance
local chart = stacked(options)
```

| Option          | Type          | Default          | Description |
| :---            | :---          | :--:             | :--- |
| `meter`         | meter         |                  | **Required.** Shape meter, from `meter(name)` |
| `width`         | number        | `100`            | Length of the bar |
| `height`        | number        | `12`             | Height of the bar |
| `x` `y`         | number        | `0`              | Position inside the meter |
| `radius`        | number        | `4`              | Corners of the whole bar |
| `segmentRadius` | number        | `0`              | Corners of each segment |
| `gap`           | number        | `2`              | Space between segments |
| `minWidth`      | number        | `2`              | Smallest visible segment |
| `data`          | table         | `{}`             | List of [**items**](#large_orange_diamond-data) |
| `total`         | number        | sum of the items | Value of the whole bar |
| `sort`          | boolean       | `false`          | Largest first |
| `limit`         | number        |                  | Items kept. The smaller ones become one |
| `others`        | table         |                  | `label` and `color` of that item. Default: `"Others"`, grey |
| `track`         | string/boolean | `"255,255,255,25"` | Background color of the bar, `false` for none |
| `stripes`       | boolean/table | `false`          | [**Stripes**](#large_orange_diamond-stripes) over the segments |

<br>

### :large_orange_diamond: Data

Each item of `data` is one segment, drawn in the order of the list.

| Field     | Type          | Description |
| :---      | :---          | :--- |
| `label`   | string        | Name, returned by `chart:items()` |
| `value`   | number        | Size of the segment. Zero and negative values are not drawn |
| `color`   | string        | Color or gradient. Omitted: one of six default colors |
| `stripes` | boolean/table | Replaces the `stripes` option for this item |

Colors are written as in the [**Shape module**](../SHAPE-README.md): `"r,g,b"`, `"r,g,b,a"`, Hex, `"transparent"`, or a gradient such as `"0 | 255,122,48 ; 0 | 255,80,80 ; 1"`.

<br>

### :large_orange_diamond: Stripes

Use `true` for the default stripes, or a table to change them. Missing fields keep their default.

```lua
local chart = stacked({
  meter   = meter("bar"),
  width   = 200,
  stripes = {
    width   = 3,                -- thickness of a stripe
    spacing = 4,                -- space between stripes
    angle   = 45,               -- degrees
    color   = "255,255,255,45"
  },
  data = {
    { label = "Used", value = 70 },
    { label = "Free", value = 30, stripes = false }
  }
})
```

<br>

### :large_orange_diamond: Method `chart:set()`

Replace the values and redraw.

```lua
-- @param (table) data - List of items
-- @param (boolean) [update=true] - `false` to only store the values
-- @return (table) Chart instance
chart:set({
  { label = "Videos", value = 30 },
  { label = "Images", value = 70 }
})
```

<br>

### :large_orange_diamond: Method `chart:total()`

Get or set the value that fills the whole bar. A total smaller than the sum of the items is ignored.

```lua
-- @param (number|boolean) [value] - `false` to use the sum again. Omit to read
-- @return (number|table) Current value when read, else the chart instance
chart:total(diskCapacity)
chart:update()
```

<br>

### :large_orange_diamond: Method `chart:update()`

Redraw the bar with the stored values.

```lua
-- @return (table) Items drawn
chart:update()
```

<br>

### :large_orange_diamond: Method `chart:items()`

Items of the last drawing, in the order of the bar.

| Field     | Description |
| :---      | :--- |
| `label`   | Name of the item |
| `value`   | Value of the item |
| `percent` | Share of the whole bar, from `0` to `100` |
| `color`   | Color used |
| `x`       | Position of the segment inside the meter |
| `width`   | Width of the segment |

A legend with the String meters `legend1`, `legend2` and so on:

```lua
for index, item in ipairs(chart:items()) do
  local text = string.format("%s %.0f%%", item.label, item.percent)
  meter("legend" .. index):text(text):update()
end
```

<br>

### :large_orange_diamond: Method `chart:segmentAt()`

Item under a horizontal position.

```lua
-- @param (number) x - Position inside the meter
-- @return (table|nil) Item, or `nil` over a gap or the empty part
local item = chart:segmentAt(x)
```

A tooltip that follows the segment under the mouse:

```lua
meter("bar"):event("over", function(self, event)
  local item = chart:segmentAt(event.cursor.left)

  if item then
    self:option("toolTipText", item.label)
  end
end)
```

---

<br>
<br>


## :warning: Behavior and Limits

- The chart adds its shapes after the ones the meter already has, so a shape of the Skin stays behind the bar
- The bar is horizontal only
- `percent` is relative to the whole bar, including the empty part
- The `Others` item is always the last one, even with `sort`
- Small values are widened to `minWidth`, taking the space from the larger segments
- When `meter` is not a Shape meter, a warning is logged and the chart does nothing

<br>
<br>


## :scroll: License

Licensed under the **GPL v2.0 License**.


<br>
<br>


<div align="center">
  For more information, visit the <b><a href="../../../README.md">RainJIT documentation</a></b>
</div>

<br>
<br>
