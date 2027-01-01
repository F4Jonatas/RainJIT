<div align="center">

  # Animate

  ### Easily create and control animations

  <br>

  <img src="../../assets/images/animate-logo.png" alt="LOGO" width="200" height="200">

</div>

<br>
<br>


## Overview

Keyframe animations for meters, inspired by `Element.animate()` of the Web Animations API.

The values are interpolated with the functions of `tween.easing` and applied to a meter. The frames are driven by the native [**`timer`**](../../assets/doc/TIMER-README.md) module, only while something is moving, so the skin does not need an `Update` function for its animations and can use `Update=-1`.

While at least one animation is running the module sends one `!Redraw` per frame, after all of them were applied. It never sends `!Refresh`.

All times are in **milliseconds**.

<br>
<br>


## :green_book: Features

- `from → to` or keyframes by percent
- Multiple easing functions (via tween module)
- Optional start delay (`:delay()`)
- Text typed letter by letter, with an optional scramble
- Functions for each frame, for the end and for points of the animation
- `play`, `pause`, `reverse`, `restart`, `finish` and `cancel`
- Nothing starts without `:play()`

<br>
<br>


## :jigsaw: Quick Example

```lua
local meter   = require("meter")
local animate = require("meter.animate")

local label = meter("label")

local fade = animate(label, 1500, "outQuad")
  :keyframes({
    from   = { fontalpha = 255, translateX = 0  },
    ['50'] = { fontalpha = 0,   translateX = 10 },
    to     = { fontalpha = 255, translateX = 0  }
  })
  :on('50', function()
    label:text("next"):update()
  end)

fade:play()
```

---

<br>
<br>


## :book: Module `animate`

### :large_orange_diamond: Method `animate()`

Create an animation. It does nothing until [**`:play()`**](#large_orange_diamond-method-aplay).

```lua
-- @param (table) meter - Target meter instance
-- @param (number) [duration] - Milliseconds. Left out only with :scramble()
-- @param (string|function) [easing="linear"] - Name in tween.easing, or function(time, begin, change, duration)
-- @return (table) Animation instance
local a = animate(meter, duration, easing)
```

The easing is applied between each pair of keyframes.

<br>

### :diamond_shape_with_a_dot_inside: Property `animate.interval`

Time between two frames, in milliseconds. Default `16`. A new value is used the next time an animation is played.

```lua
animate.interval = 50 -- 20 frames a second
```

<br>
<br>


## :book: Keyframes

### :large_orange_diamond: Method `a:from()` and `a:to()`

Set the first and the last keyframe.

```lua
-- @param (table) attributes - Property names and values
-- @return (table) Animation instance
a:from({ x = 0 }):to({ x = 100 })
```

<br>

### :large_orange_diamond: Method `a:keyframes()`

Set all the keyframes. The names are `from`, `to` or a percent written as a **string** (`'0'` is `from` and `'100'` is `to`).

- The first and the last are required.
- A keyframe between them may have only some of the properties.
- Every property must be in the first and in the last one.
- A number as name raises an error, as Lua would read it as an array.

```lua
-- @param (table) frames - Keyframe names and their values
-- @return (table) Animation instance
a:keyframes({
  from   = { opacity = 255, scale = 1 },
  ['30'] = { opacity = 0 },
  to     = { opacity = 255, scale = 2 }
})
```

> [!IMPORTANT]
> For each property, a method with its name is preferred, first of the instance and then of its base meter, as methods are generally more complete than setting an option. The methods must exist within the [**Module meter**](./METER-README.md) and its submodules. Without one, the option of the meter is set.

> [!NOTE]
> A table with a method for each property can be used in place of a meter. The method receives the value as text. Its `update` method, when it has one, is called after each frame.
>
> ```lua
> local counter = {}
>
> function counter:value(text)
>   rain:var("VALUE", text)
> end
>
> animate(counter, 500):from({ value = 0 }):to({ value = 100 }):play()
> ```

<br>
<br>


## :book: Text

The `text` property types a String meter letter by letter (_typewriter_). Only the `Text` option changes, so a `Prefix` stays in place.

```lua
animate(label, 2000)
  :from({ text = '' })
  :to({ text = 'Celebrate the last and the first day of the year.' })
  :play()
```

- `from` must be empty, and there is no `text` in a keyframe in the middle.
- Accented letters are kept whole.
- `reverse()` erases, as a backspace.
- An easing that goes past the end, such as `outBack`, stops at the text.
- A `!Redraw` is sent only when the letters change.

> [!NOTE]
> Rainmeter reads `#` and `[` in the text as variables and sections. To keep a space at the end of a `Prefix`, write it in quotes: `Prefix="Quote of the day: "`.

<br>

### :large_orange_diamond: Method `a:scramble()`

Each letter shows random characters before it settles (_text scramble_, or _decode_ effect). The duration comes from the two numbers, so it is left out of `animate()`.

```lua
-- @param (number) letters - Letters scrambling at a time
-- @param (number) ms - Time each letter scrambles before it settles
-- @return (table) Animation instance
animate(label)
  :from({ text = '' })
  :to({ text = 'Skin Bundle' })
  :scramble(2, 150) -- 900 ms: 150 * (11 + 2 - 1) / 2
  :play()
```

The random characters change every 50 ms. Spaces are not scrambled. A monospaced font keeps the width from changing.

<br>
<br>


## :book: Control

All methods return the animation.

| Method | What it does |
| :-- | :-- |
| `a:play()` | Starts, resumes a pause, or starts over when finished |
| `a:pause()` | Stops keeping the current values |
| `a:reverse()` | Goes back from the current point, without delay, and starts. Nothing on an animation never played or cancelled |
| `a:restart()` | Starts from the beginning, whatever the state |
| `a:finish()` | Jumps to the end and calls its functions. The caller sends the `!Redraw` |
| `a:cancel()` | Stops and puts the meter back on the first keyframe, even if never played |

<br>

### :large_orange_diamond: Method `a:play()`

Applies the first keyframe at once and starts the clock on the next frame. The time the script spends busy before that frame is not counted.

```lua
local a = animate(meter, 300):from({ x = 0 }):to({ x = 100 })

a:play()
```

<br>

### :large_orange_diamond: Method `a:delay()`

```lua
-- @param (number) ms - Delay before the animation starts
-- @return (table) Animation instance
a:delay(250)
```

<br>
<br>


## :book: Functions of the animation

### :large_orange_diamond: Method `a:onupdate()`

Called after each frame, with the values already applied. It is not called during the delay or while paused.

```lua
a:onupdate(function(self)
  print(self.progress) -- from 0 to 1
end)
```

<br>

### :large_orange_diamond: Method `a:onfinish()`

Called when the animation ends, after the last frame of all the animations was applied.

```lua
-- goes back and forth forever
a:onfinish(function(self)
  self:reverse()
end)
```

<br>

### :large_orange_diamond: Method `a:on()`

Called once in each run, when the progress reaches a point, even when a frame jumps over it. Several functions can be added.

```lua
-- @param (string) point - '0' to '100'
-- @param (function) callback - Receives the animation
-- @return (table) Animation instance
a:on('50', function(self) end)
```

The point counts by progress: going back, `'25'` is at 25% of the way back.

<br>
<br>


## :book: Properties _read-only_

| Property | Description |
| :-- | :-- |
| `playState` | `"idle"`, `"running"`, `"paused"` or `"finished"` |
| `playbackRate` | `1` going forward, `-1` going back |
| `progress` | Time fraction of the current run, from 0 to 1 in both directions. Not eased, delay not counted |
| `current` | Last values applied to the meter |
| `fromValues` | Values of the first keyframe |
| `toValues` | Values of the last keyframe |
| `duration` | Duration of one run |
| `delayTime` | Configured delay |
| `meter` | Target of the animation |

---

<br>
<br>


# Future Extensions

Potential extensions include:

- `iterations` and `direction` options
- `fill` option
- Adjustable `playbackRate`
- Timeline composition

---

<br>
<br>


## :scroll: License

Licensed under the **GPL v2.0 License**.


<br>
<br>


<div align="center">
  For more information, visit the <b><a href="../../README.md">RainJIT documentation</a></b>
</div>

<br>
<br>
