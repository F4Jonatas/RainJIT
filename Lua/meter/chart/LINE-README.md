<div align="center">

  # Line Chart

  ### Live line and area charts on a Shape meter

</div>

<br>
<br>

## Summary
<details>

<summary><ins>Table of contents</ins></summary>

- [Overview](#overview)
- [Features](#green_book-features)
- [Quick Example](#jigsaw-quick-example)
- [Module `chart.line`](#book-module-chartline)
  - [Method `line()`](#large_orange_diamond-method-line)
  - [Series](#large_orange_diamond-series)
  - [Points](#large_orange_diamond-points)
  - [Grid](#large_orange_diamond-grid)
  - [Method `chart:addPoint()`](#large_orange_diamond-method-chartaddpoint)
  - [Method `chart:update()`](#large_orange_diamond-method-chartupdate)
  - [Method `chart:setData()`](#large_orange_diamond-method-chartsetdata)
  - [Method `chart:indexAt()`](#large_orange_diamond-method-chartindexat)
- [Behavior and Limits](#warning-behavior-and-limits)
- [License](#scroll-license)

</details>

<br>
<br>


## Overview

This module draws line charts on a **Rainmeter** [**Shape meter**](https://docs.rainmeter.net/manual/meters/shape/), using the [**Shape module**](../SHAPE-README.md). It is made for values that keep arriving, such as CPU usage or network speed: each series keeps a fixed number of points, and every new value pushes the oldest one out.

The vertical scale is automatic. The bottom of the chart is zero and the top is the largest value of all series, so the lines can be compared with each other. `min` and `max` set other limits.

For parts of a whole, such as the usage of a disk, see the [**Stacked Bar Chart**](./STACKED-README.md).

<br>
<br>


## :green_book: Features

- One or more series on the same scale
- Line, filled area, or both
- Solid colors or gradients
- Dashed lines
- Visible points, with radius, color and border
- Fixed window of points for live data
- Automatic vertical scale, or fixed limits
- Optional grid behind the lines
- Whole data replaced at once, and the point under a position
- Optional bar on the right side of the chart

<br>
<br>


## :jigsaw: Quick Example

### The Skin:

```ini
[cpu]
measure = CPU

[lua]
measure = plugin
plugin  = RainJIT
script  = script.lua

[graph]
meter         = shape
w             = 300
h             = 100
updateDivider = -1
```

### The script:

```lua
local meter   = require("meter")
local measure = require("measure")
local line    = require("meter.chart.line")

local cpu = measure("cpu")

local chart = line({
  meter        = meter("graph"),
  points       = 40,
  width        = 300,
  height       = 100,
  paddingRight = 20,

  series = {
    {
      strokewidth = 2,
      strokecolor = "102,219,252",
      fill        = "102,219,252,60"
    }
  }
})

function rain:update()
  chart:addPoint({ cpu:value() })
end
```

---

<br>
<br>


## :book: Module `chart.line`

```lua
local line = require("meter.chart.line")
```

<br>

### :large_orange_diamond: Method `line()`

Create a chart and draw it.

```lua
-- @param (table) options
-- @return (table) Chart instance
local chart = line(options)
```

| Option          | Type    | Default | Description |
| :---            | :---    | :--:    | :--- |
| `meter`         | meter   |         | **Required.** Shape meter, from `meter(name)` |
| `width`         | number  |         | **Required.** Width of the chart |
| `height`        | number  |         | **Required.** Height of the chart |
| `series`        | table   | `{}`    | List of [**series**](#large_orange_diamond-series) |
| `points`        | number  | `10`    | Points kept in each series |
| `min`           | number  | `0`     | Value at the bottom of the chart |
| `max`           | number  | automatic | Value at the top of the chart |
| `spacing`       | number  |         | Distance between points. Calculated from the width, paddings and `points` |
| `paddingLeft`   | number  | `0`     | Space before the first point |
| `paddingRight`  | number  | `0`     | Space after the chart |
| `paddingTop`    | number  | `0`     | Taken from the height, see [**Behavior and Limits**](#warning-behavior-and-limits) |
| `paddingBottom` | number  | `0`     | Taken from the height, see [**Behavior and Limits**](#warning-behavior-and-limits) |
| `yAxis`         | boolean | `true`  | White bar on the right side. Give a `paddingRight` of about `20` to keep it away from the lines |
| `grid`          | boolean/table | `false` | Grid behind the series. `true` uses the defaults, see [**Grid**](#large_orange_diamond-grid) |

<br>

### :large_orange_diamond: Grid

Lines behind the series, all on one shape. `true` uses the defaults:

| Field        | Type          | Default            | Description |
| :---         | :---          | :--:               | :--- |
| `color`      | string        | `"255,255,255,30"` | Color of the lines |
| `lineWidth`  | number        | `1`                | Thickness of the lines |
| `x`          | table/boolean | automatic          | Vertical lines. `{ stepSize = 4 }` puts one every 4 points, `false` hides them |
| `y`          | table/boolean | automatic          | Horizontal lines. `{ count = 5 }` sets how many, `false` hides them |

The automatic grid aims at cells of about 25 pixels. Horizontal lines divide the scale in equal parts, from its bottom to its top. Vertical lines fall on points, counted from the newest one, and do not move with the data.

```lua
grid = true

grid = { color = "255,255,255,60", x = false, y = { count = 3 } }
```

<br>

### :large_orange_diamond: Series

Each item of `series` is one line of the chart.

| Field           | Type           | Default | Description |
| :---            | :---           | :--:    | :--- |
| `data`          | table          | `{ 0 }` | First values. Missing points are completed with zeros **after** them |
| `strokecolor`   | string         | black   | Color or gradient of the line |
| `strokewidth`   | number/boolean | `1`     | Thickness of the line. `false` draws no line |
| `strokedashes`  | table          |         | `{ dash, gap }` |
| `strokedashcap` | string         |         | [**Cap of the dashes**](https://docs.rainmeter.net/manual/meters/shape/#StrokeDashCap), such as `"round"` |
| `fill`          | string/boolean |         | Color or gradient of the area under the line. Omit or `false` for no area |
| `points`        | boolean/table  | `false` | Draw the points. `true` uses the defaults, see [**Points**](#large_orange_diamond-points) |

Colors accept `"r,g,b"`, `"r,g,b,a"`, Hex and `"transparent"`. A gradient is written as in the [**Shape module**](../SHAPE-README.md), with the angle followed by the stops:

```lua
local chart = line({
  meter  = meter("graph"),
  width  = 300,
  height = 100,

  series = {
    {
      strokecolor = "180 | 102,219,252,20 ; 0 | 102,219,252,255 ; 1",
      fill        = "-90 | 102,219,252,120 ; 0 | 102,219,252,0 ; 0.9"
    },
    {
      strokecolor   = "255,80,220",
      strokedashes  = { 5, 3 },
      strokedashcap = "round"
    }
  }
})
```

<br>

### :large_orange_diamond: Points

A series with `points` draws a circle on each of its points. Use `true` for the defaults, or a table. Do not mistake it for the `points` option of `line()`, which is how many points each series keeps.

| Field    | Type   | Default         | Description |
| :---     | :---   | :--:            | :--- |
| `radius` | number | `3`             | Radius of the point |
| `color`  | string | color of line   | Color or gradient of the points. A gradient line gives the same gradient to its points |
| `border` | table  | none            | `{ width = 1, color = "255,255,255" }`, both fields optional |

```lua
series = {
  { strokecolor = "102,219,252", points = true },
  { strokecolor = "255,80,220", points = { radius = 2, border = { color = "255,255,255" } } },
  { strokewidth = false, strokecolor = "120,255,120", points = true }  -- points only
}
```

When a series draws its points, the chart keeps room for them: the scale is shortened by their radius at the top and at the bottom, so none is cut.

All the points of a series are one more shape in the meter, whatever their number. A border is a second shape, with a ring over the edge of each point. Keep the diameter smaller than the distance between points: where two circles of a series overlap, there is a hole.

<br>

### :large_orange_diamond: Method `chart:addPoint()`

Add one value to each series, in the order of `series`. When a series is full, its oldest value is removed.

```lua
-- @param (table) points - One value for each series
-- @param (boolean) [update=true] - `false` to only store the values
-- @return (number) Largest value of the chart, or `0` when not redrawn
local max = chart:addPoint({ download, upload })
```

The returned value is the top of the scale, useful for a label:

```lua
local max = chart:addPoint({ download, upload })
meter("maximum"):text(tostring(max)):update()
```

<br>

### :large_orange_diamond: Method `chart:update()`

Redraw the chart with the stored values.

```lua
-- @return (number) Largest value of the chart
chart:addPoint({ 42 }, false)
chart:update()
```

<br>

### :large_orange_diamond: Method `chart:setData()`

Replace all the values, for data that does not arrive one point at a time, such as a price history where the user chooses the period. The number of points may change.

```lua
-- @param (table) list - One table of values for each series, in the order of `series`
-- @return (number) Top of the scale
chart:setData({ { 100, 104, 131 }, { 100, 96, 92 } })
```

- The values spread up to the right edge, unless `spacing` was given to `line()`
- An empty table, or none, hides the series. It shows again when it gets values
- The grid is drawn again. `chart.min`, `chart.max` and `chart.grid` may be changed before the call

```lua
chart.min, chart.max = 80, 140
chart.grid = { x = { stepSize = 20 }, y = { count = 7 } }  -- a line every 10
chart:setData(list)
```

<br>

### :large_orange_diamond: Method `chart:indexAt()`

Find the point nearest to a horizontal position, to show its values under the mouse.

```lua
-- @param (number) x - Position from the left of the meter
-- @return (number|nil) Index of the point, from 1. `nil` without values
-- @return (number) Position of that point, from the left of the meter
local index, pointX = chart:indexAt(x)
```

---

<br>
<br>


## :warning: Behavior and Limits

- The scale starts at zero. For negative values, give a `min`
- The automatic top is never below `2`, so `chart:update()` returns at least `2`. A `max` has no such limit
- A value below `min` goes under the chart, down to `height`
- `paddingTop` and `paddingBottom` are added together and taken from the height. The chart is drawn from the top of the meter, so both leave the space below it
- With the data given to `line()` or `addPoint()`, the newest point sits one `spacing` before the right padding
- Do not give more values in `data` than `points`: the extra ones stay in the series
- Give a value for every series in `chart:addPoint()`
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
