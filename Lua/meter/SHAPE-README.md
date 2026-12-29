
<div align="center">

  # Meter Shape Module

</div>



## Overview

A builder-style, chainable API for constructing and manipulating Rainmeter
**Shape meters** programmatically.

Rainmeter Shape meters are normally configured through dense, hard-to-read
option strings, e.g.:
Shape=Rectangle 0,0,100,50 | Fill Color 255,0,0 | StrokeWidth 2

This module wraps that syntax behind a Lua DSL, so the same shape can be
built through readable, chainable method calls instead of hand-written
strings:

```lua
local meter = require("meter")
local shape = meter("Background")

SHAPE:rectangle(0, 0, 200, 100)
  :fill(40, 40, 40)
  :strokecolor(255, 255, 255)
  :strokewidth(2)
  :update()
```

It is loaded automatically by the base `meter` factory whenever a meter
with `Meter=Shape` is detected — there is no need to `require` it directly
in most cases.

<br>
<br>


## Features

- **Chainable builder API** — every setter returns the shape instance,
  allowing fluent construction (`shape:rectangle(...):fill(...):update()`).
- **Multiple shape entries per meter** — manage `Shape`, `Shape2`, `Shape3`...
  through `add()`, `shape()`, and `length()`.
- **Geometric primitives** — `rectangle`, `ellipse`, `path`, `polygon`, `polyline`.
- **Short path syntax** — `path()` accepts letters like the SVG ones
  (`M`, `L`, `V`, `H`, `C`/`S`/`Q`, `A`, `Z`) in place of Rainmeter's
  `LineTo` / `CurveTo` / `ArcTo` / `ClosePath` segment names, and the full
  Rainmeter syntax.
- **Stroke configuration** — color, width, line join, start cap, dash pattern,
  dash cap, dash offset.
- **Fill configuration** — solid colors (RGB/RGBA/hex/short-hex/`transparent`),
  linear gradients, and radial gradients.
- **Transformations** — `scale()`, with optional anchor point.
- **Getter/setter symmetry** — most methods act as a getter when called
  without arguments, and as a setter otherwise.

<br>
<br>


## Meter methods

A shape instance exposes `event`, `update`, `show`, `hide` and `option` from
the base meter. Every other meter method is reached through `shape.meter`:

```lua
shape:update()
shape.meter:width( 200 )
local width = shape.meter:width()
```

`shape:scale()` is the Rainmeter `Scale` modifier of that shape entry, while
`shape.meter:scale()` scales the whole meter.

<br>
<br>


## Shape Instances

```lua
local meter = require("meter")
local shape = meter("Graph")

-- Base "Shape"
shape:rectangle(0, 0, 200, 50):fill(20, 20, 20)

-- Adds "Shape2"
local shape2 = shape:add()
shape2:ellipse(100, 25, 30, 30):fill(255, 0, 0)

-- Retrieve an existing shape by index (1 = base Shape)
local existing = shape:shape(2)

-- Count how many active shape entries exist
local total = shape:length()
```

<br>
<br>


## Primitives

### Rectangle
```lua
shape:rectangle(0, 0, 200, 100)              -- x, y, width, height
shape:rectangle(0, 0, 200, 100, 10, 10)      -- with rounded corners (radiusX, radiusY)

local current = shape:rectangle()  -- getter
```

### Ellipse
```lua
shape:ellipse(100, 50, 40, 40)  -- centerX, centerY, radiusX, radiusY

local current = shape:ellipse()  -- getter
```

### Path
```lua
-- short syntax
shape:path("0,0 L 100,0 L 100,50 Z")

-- Rainmeter syntax
shape:path("0,0|LineTo 100,0|SetNoStroke 1|LineTo 100,50|ClosePath 1")

-- Supported commands: M (move), L (line), V (vertical line),
-- H (horizontal line), C/S/Q (curve), A (arc), Z (close path)
```

The letters only shorten the segment names, this is not SVG: the values keep the [Rainmeter order](https://docs.rainmeter.net/manual/meters/shape/#Path), so `A` is written as `ArcTo`, and `C` or `Q` as `CurveTo`. Values may be formulas, `(#W# / 2)`, or variables, `#W#`. A path that cannot be read is ignored, with a warning.

`M` may be used again to draw several parts in one shape, such as `M 0,0 L 10,0 Z M 0,5 L 10,5 Z`: the way to the new point has no stroke. Rainmeter still has a single figure, so keep the fill transparent for separate parts.

### Polygon / Polyline
```lua
shape:polyline({0,0, 50,20, 100,0})          -- open line
shape:polygon({0,0, 50,20, 100,0})           -- automatically closed
```

A geometry method only works on its own shape type, or on an empty slot (a
zero sized rectangle, as created by `add()`). Otherwise nothing is changed and
a warning is logged; a getter returns `nil`.

<br>
<br>


## Stroke
```lua
shape:strokecolor(255, 255, 255)
shape:strokewidth(2)
shape:strokelinejoin("round")        -- "miter" | "bevel" | "round"
shape:strokelinejoin("miter", 10.0)  -- with miter limit
shape:strokestartcap("round")        -- "round" | "square" | "butt"
shape:strokedashes(4, 2)             -- dash length, gap length
shape:strokedashcap("round")
shape:strokedashoffset(10)
```

<br>
<br>


## Fill
```lua
-- Solid color
shape:fill(255, 0, 0)          -- RGB
shape:fill(255, 0, 0, 120)     -- RGBA
shape:fill("FF0000")           -- hex
shape:fill("f00")              -- short hex
shape:fill("transparent")

-- Linear gradient: stops as "position color" or "color ; position"
shape:lgradient(90, "0 255,0,0", "1.0 0,0,255,250")
shape:lgradient(90, "f00 ; 0", "transparent ; 1", "stroke")

-- Radial gradient: centerX, centerY, radius
shape:rgradient(50, 50, 40, "255,0,0;0", "0,0,255;1")
```

<br>
<br>


## Transformations
```lua
shape:scale(1.5)                 -- uniform scale
shape:scale(1.5, 1.5, 50)        -- with anchor X
shape:scale(1.5, 1.5, 50, 50)    -- with anchor X and Y

local value = shape:scale()      -- getter, e.g. "1.5,1.5", defaults to "1,1"
```

<br>
<br>


## Updating

Shape changes are written to the meter's option immediately on each call,
but the meter itself must still be told to redraw:

```lua
shape:rectangle(0, 0, 100, 50):fill(255, 0, 0):update()
```

<br>
<br>


## Limitations

- **`gradient()` is non-functional.** It references an undefined variable
  (`attr`) and can throw when called without a `modifier` argument. Use
  `lgradient()` / `rgradient()` directly instead.
- **`line()` is a stub.** It only prints the matched value and returns
  `self` — it does not define or persist a line shape.
- **Internal path/gradient counters (`paths`, `gradient`) are module-level,
  not per-meter.** Numbering (`paths1`, `gradient1`, ...) is shared across
  all shapes and all meters using this module within the same script scope.
- **State is string-based.** Shape data is stored and mutated as Rainmeter
  option strings (split on `|`), not as structured data, and two instances of
  the same entry do not see each other's changes.
- **`arc` and `curve` primitives are not implemented** as dedicated methods
  (only referenced in comments); use `path()` with the equivalent SVG-style
  commands instead.

<br>
<br>


## Meter Properties
```lua
-- Meter name (read-only)
print(shape.name)

-- Current shape type (read-only, e.g. "rectangle", "ellipse", "path")
print(shape.type)
```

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
