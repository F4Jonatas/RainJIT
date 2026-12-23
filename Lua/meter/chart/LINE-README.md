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
  - [Method `chart:addPoint()`](#large_orange_diamond-method-chartaddpoint)
  - [Method `chart:update()`](#large_orange_diamond-method-chartupdate)
- [Behavior and Limits](#warning-behavior-and-limits)
- [License](#scroll-license)

</details>

<br>
<br>


## Overview

This module draws line charts on a **Rainmeter** [**Shape meter**](https://docs.rainmeter.net/manual/meters/shape/), using the [**Shape module**](../SHAPE-README.md). It is made for values that keep arriving, such as CPU usage or network speed: each series keeps a fixed number of points, and every new value pushes the oldest one out.

The vertical scale is automatic. The bottom of the chart is zero and the top is the largest value of all series, so the lines can be compared with each other.

For parts of a whole, such as the usage of a disk, see the [**Stacked Bar Chart**](./STACKED-README.md).

<br>
<br>


## :green_book: Features

- One or more series on the same scale
- Line, filled area, or both
- Solid colors or gradients
- Dashed lines
- Fixed window of points for live data
- Automatic vertical scale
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
| `spacing`       | number  |         | Distance between points. Calculated from the width, paddings and `points` |
| `paddingLeft`   | number  | `0`     | Space before the first point |
| `paddingRight`  | number  | `0`     | Space after the chart |
| `paddingTop`    | number  | `0`     | Taken from the height, see [**Behavior and Limits**](#warning-behavior-and-limits) |
| `paddingBottom` | number  | `0`     | Taken from the height, see [**Behavior and Limits**](#warning-behavior-and-limits) |
| `yAxis`         | boolean | `true`  | White bar on the right side. Give a `paddingRight` of about `20` to keep it away from the lines |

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

---

<br>
<br>


## :warning: Behavior and Limits

- The scale always starts at zero. Negative values are not supported
- The scale never goes below `2`, so `chart:update()` returns at least `2`
- `paddingTop` and `paddingBottom` are added together and taken from the height. The chart is drawn from the top of the meter, so both leave the space below it
- The newest point sits one `spacing` before the right padding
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
