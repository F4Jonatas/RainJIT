
<div align="center">

  # Timer Module for RainJIT

  ### On-demand timers with millisecond intervals

</div>


## Overview
The `timer` module runs Lua callbacks at an interval of your choice, independent of the skin `Update`. Nothing runs until a timer is played, so an idle skin costs nothing.

Callbacks run on Rainmeter's main thread. The module never sends a bang: what to update is decided by your callback.

Names and behavior follow the JavaScript [**Animation**](https://developer.mozilla.org/en-US/docs/Web/API/Animation) object where it applies. Every time is in **milliseconds**.

<br>


```lua
local timer = require( 'timer' )

local clock = timer.every( 100, function( dt, elapsed, count )
  if count >= 50 then
    return false
  end
end )

clock:play()
```

<br>


## :bar_chart: Why use it

Measured on a Windows 11 laptop with Rainmeter software rendering. Each value is shown for two runs, and your numbers will differ.

### A real animation

A 350x600 color picker skin animated with `meter.animate`, asking for one frame every 16 ms and changing only the clock that drives it.

| Clock | Frame interval (median) | Frames per second | 95% of frames within | Frames drawn |
| :-- | --: | --: | --: | --: |
| **`timer`, `'high'`** | **16.0 / 16.0 ms** | **62** | **16.5 / 16.5 ms** | **512 / 512** |
| `timer`, `'system'` | 20.5 / 15.9 ms | 49 to 63 | 24.7 / 16.6 ms | 421 / 487 |
| `ActionTimer` | 20.7 / 20.7 ms | 48 | 28.6 / 30.9 ms | 413 / 410 |
| `Update=16` with `rain:update` | 22.1 / 22.4 ms | 45 | 36.3 / 33.9 ms | 344 / 349 |
| `!Delay 16` loop | 31.3 / 31.6 ms | 32 | 50.3 / 47.6 ms | 276 / 274 |

CPU use was 2% to 4% of one core with the skin idle and 3% to 6% on Rainmeter's main thread while animating, with every clock. The total across all cores, mostly spent drawing, varied too much between runs to compare (65% to 170% of one core). More frames do mean more drawing.

### Interval accuracy

Average time between calls, with an empty callback:

| Asked | `ActionTimer` | `timer`, `'high'` | `timer`, `'system'` |
| --: | --: | --: | --: |
| 1 ms | 10.3 / 10.3 ms | **1.3 / 1.3 ms** | 10.5 / 10.3 ms |
| 10 ms | 17.2 / 17.5 ms | **10.0 / 10.0 ms** | 10.6 / 10.1 ms |
| 16 ms | 20.6 / 20.6 ms | **16.0 / 16.0 ms** | 16.1 / 16.0 ms |
| 100 ms | 105.2 / 106.0 ms | **100.0 / 100.0 ms** | 100.0 / 99.9 ms |

At 1 ms, `'high'` used 7% to 9% of one core, against 1% to 2% for the others, as it was called about eight times as often. At the other intervals the CPU differences were within the noise.

<br>


## :book: Module `timer`

### :large_orange_diamond: Method `timer.every()`

Creates a timer that repeats. It does not start by itself.

```lua
-- @usage timer.every( ms, callback )
-- @param (number) ms - Interval. Values below 1 become 1
-- @param (function) callback - Called as callback( dt, elapsed, count )
-- @return (userdata) Timer

-- dt      (number) Time since the previous call
-- elapsed (number) Running time of the timer, pauses excluded
-- count   (number) Number of calls
```

Return `false` from the callback to finish the timer.

<br>


### :large_orange_diamond: Method `timer.after()`

Creates a timer that calls the function once. It does not start by itself.

```lua
-- @usage timer.after( ms, callback )
timer.after( 500, function()
  print( 'done' )
end ):play()
```

<br>


### :large_orange_diamond: Property `timer.precision`

```lua
timer.precision = 'system' -- default: 'high'
```

| Value | Behavior |
| :-- | :-- |
| `'high'` | High resolution Windows timer, follows intervals of a few milliseconds |
| `'system'` | Follows the Windows timer resolution (about 10 to 15.6 ms), wakes the CPU less at very short intervals |

It applies to every timer of the Measure, running ones included. Windows older than 10 version 1803 always uses `'system'`.

<br>


## :book: Timer object

Every method returns the timer itself.

| Method | Effect |
| :-- | :-- |
| `play()` | Starts; resumes when paused; starts over when finished; nothing when running |
| `pause()` | Freezes `elapsed` and `count` |
| `cancel()` | Stops and goes back to zero |
| `restart()` | Goes back to zero and starts, even if it never ran |
| `reverse()` | Inverts the direction and starts. Nothing on a timer that never ran |
| `delete()` | Removes the timer, which cannot run again |

Going backwards, `dt` is negative, `elapsed` and `count` decrease, and the timer finishes when `elapsed` reaches zero.

| Property (read-only) | Value |
| :-- | :-- |
| `playState` | `'idle'`, `'running'`, `'paused'` or `'finished'` |
| `interval` | Interval of the timer |
| `count` | Number of calls |
| `elapsed` | Running time |

<br>


## :pushpin: Notes

- A running timer keeps running even if you do not keep the returned value.
- When Rainmeter is busy, missed calls are skipped instead of fired in a burst. `dt` then covers the whole gap.
- An error inside a callback is logged and finishes that timer.
- Timers die with the Measure, on skin refresh or unload.
- A very short interval in `'high'` precision uses noticeably more CPU. Use the longest interval that looks good.

<br>
<br>


<div align="center">
  For more information, visit the <b><a href="../../README.md">RainJIT documentation</a></b>
</div>

<br>
<br>
