
<div align="center">

  # HTML Module

  ### Built for efficient web scraping with Lua

  <br>
  <br>


  <img src="../images/html-logo.png" alt="LOGO" height="200">

</div>



## Overview

A lightweight, read‑only HTML parsing module for Lua, built on top of [**Google’s Gumbo HTML5 parser**](https://github.com/google/gumbo-parser).<br>
Designed for **web scraping** and **DOM querying**, with [**CSS selector support**](https://developer.mozilla.org/en-US/docs/Web/CSS/Guides/Selectors), including [**attribute operators**](https://developer.mozilla.org/en-US/docs/Web/CSS/Reference/Selectors/Attribute_selectors) and basic [**pseudo‑classes**](https://developer.mozilla.org/pt-BR/docs/Web/CSS/Reference/Selectors/Pseudo-classes#%C3%ADndice_de_pseudo-classes_padr%C3%A3o).

<br>
<br>


## :green_book: Features

- **Parse HTML** into a DOM tree – fast, compliant with HTML5.
- **CSS‑like selectors** (subset):
  - Tag, ID, class (e.g. `div`, `#main`, `.info`)
  - Attribute presence and value matching (`[href]`, `[type="text"]`)
  - Attribute operators: `=` (equals), `^=` (starts with), `$=` (ends with), `*=` (contains)
  - Pseudo‑classes: `:first‑child`, `:last‑child`, `:empty`
  - Combinators: descendant (space), direct child (`>`), group (`,`)
- **Traversal methods** – on nodes: children, parent, text content, attributes.
- **Node list** – with common helpers (`count`, `first`, `last`, `eq`, `text`, `attr`).
- **Deduplicated results** – no duplicate nodes in query outputs.
- **Zero modification** – the DOM is immutable, perfect for scraping.

<br>
<br>


## :jigsaw: Quick Example

```lua
local html = require("html")
local doc  = html.parse([[
<html>
<body>
  <div id="content">
    <h1>News</h1>
    <ul class="items">
      <li><a href="/a.html">First</a></li>
      <li><a href="/b.html">Second</a></li>
    </ul>
  </div>
</body>
</html>
]])

-- Find all links inside the items list
local links = doc:find("ul.items li a")
print("Found " .. links:count() .. " links")

-- Extract each link's href and text
for i = 1, links:count() do
  local link = links:eq(i)
  print( link:attr("href"), link:text())
end

-- Get the first heading text
local heading = doc:find("h1"):first()
print( heading:text())  -- "News"

-- Direct child selector
local direct_children = doc:root():find("body > div")
print( direct_children:count())  -- 1
```

---

<br>
<br>


## :book: API Reference

### :large_orange_diamond: Method `html.parse(html_string)`

Parses a string containing HTML and returns an [**HtmlDocument**](#large_orange_diamond-method-docroot---htmldocument) object.

```lua
local doc = html.parse("<html>...</html>")
```

<br>


### :large_orange_diamond: Method `doc:root()` - _HtmlDocument_

Returns the root [**HtmlNode**](#large_orange_diamond-method-nodename---htmlnode) of the document.

<br>


### :large_orange_diamond: Method `doc:find()` - _HtmlDocument_

Returns an [**HtmlNodeList**](#large_orange_diamond-method-listcount---htmlnodelist) of all elements matching the CSS selector (relative to document root).

<br>


### :large_orange_diamond: Method `node:name()` - _HtmlNode_

Tag name (e.g. `"div"`, `"a"`). Returns `nil` for non‑element nodes.

<br>


### :large_orange_diamond: Method `node:text()` - _HtmlNode_

Recursively extracts all text inside the node (concatenated).

<br>


### :large_orange_diamond: Method `node:attr()` - _HtmlNode_

Value of the given attribute, or `nil` if not present.

<br>


### :large_orange_diamond: Method `node:children()` - _HtmlNode_

Returns an [**HtmlNodeList**](#large_orange_diamond-method-listcount---htmlnodelist) of direct element children.

<br>


### :large_orange_diamond: Method `node:parent()` - _HtmlNode_

Parent node (as [**HtmlNode**](#large_orange_diamond-method-nodename---htmlnode)) or `nil` if none.

<br>


### :large_orange_diamond: Method `node:find()` - _HtmlNode_

Returns an [**HtmlNodeList**](#large_orange_diamond-method-listcount---htmlnodelist) of all descendants matching the selector.

<br>


### :large_orange_diamond: Method `list:count()` - _HtmlNodeList_

Number of nodes in the list.

<br>


### :large_orange_diamond: Method `list:first()` - _HtmlNodeList_

First node, or `nil` if empty.

<br>


### :large_orange_diamond: Method `list:last()` - _HtmlNodeList_

Last node, or `nil` if empty.

<br>


### :large_orange_diamond: Method `list:eq()` - _HtmlNodeList_

Node at 1‑based `index`, or `nil`.

<br>


### :large_orange_diamond: Method `list:text()` - _HtmlNodeList_

Concatenated text of all nodes (recursive).

<br>


### :large_orange_diamond: Method `list:attr()` - _HtmlNodeList_

Value of the first attribute `name` found in the list, or `nil`.

<br>


> [!NOTE]
> Node lists are not iterable by default in Lua, but you can use `count()` and `eq()` in a loop.<br>
> (Future versions may add `__len` and `__index` for `ipairs` support.)


---

<br>
<br>


## Supported CSS Selectors

### Basic selectors

| Example           | Description                       |
| :--               | :--                               |
| `div`             | All `<div>` elements.             |
| `#main`           | Element with id `"main"`.         |
| `.active`         | Elements with class `"active"`.   |
| `div.box`         | `<div>` with class `"box"`.       |
| `div#main.active` | `<div id="main" class="active">`. |


### Attribute selectors

| Example              | Description                     |
| :--                  | :--                             |
| `a[href]`            | `<a>` with an `href` attribute. |
| `input[type="text"]` | Attribute equals `"text"`.      |
| `a[href^="https"]`   | `href` starts with `"https"`.   |
| `a[href$=".pdf"]`    | `href` ends with `".pdf"`.      |
| `a[href*="example"]` | `href` contains `"example"`.    |


### Pseudo‑classes

| Example         | Description                                      |
| :--             | :--                                              |
| `p:first-child` | `<p>` that is the first child of its parent.     |
| `p:last-child`  | `<p>` that is the last child.                    |
| `div:empty`     | `<div>` with no children (including text nodes). |


### Combinators

| Example   | Description                                 |
| :--       | :--                                         |
| `div a`   | Any `<a>` descendant of a `<div>`.          |
| `div > a` | `<a>` that is a direct child of a `<div>`.  |
| `div, a`  | All `<div>` and all `<a>` elements (union). |

---

<br>
<br>


## Limitations

- **Read‑only** – No methods to modify the DOM. Use for scraping only.
- **No support for**:
  - Pseudo‑classes: `:nth-child`, `:not`, `:has`, `:contains`, etc.
  - Attribute operators: `~=`, `|=`.
  - Combinators: `+` (adjacent sibling), `~` (general sibling).
  - Selector specificity or `:is()` / `:where()`.
- **Whitespace sensitivity** – Selectors should not contain extra spaces inside attribute brackets or around combinators (e.g., `div > a` works, but `div> a` may fail). Use spaces consistently.
- **No XPath support**.
- **Memory** – The entire DOM is kept in memory until the `HtmlDocument` is garbage collected. For huge documents, consider streaming parsers.

---

<br>
<br>


## Technical Notes

- **Parsing** – **Gumbo** produces a read‑only tree. This module wraps it in lightweight userdata objects.
- **Selector matching** – Implements a recursive descent matcher.
  Results are automatically **deduplicated** to avoid duplicates caused by multiple matching paths.
- **Performance** – For small to medium documents (up to a few MB) it is very fast. For huge pages, consider limiting selector complexity.
- **Garbage collection** – The underlying `GumboOutput` is freed when the `HtmlDocument` is collected. Node and node list objects hold only references to the document and raw pointers to tree nodes.

---

<br>
<br>


## :scroll: License

Licensed under the **GPL v2.0 License**.

> [!NOTE]
> This module uses **Gumbo HTML Parser**, distributed under the **Apache License 2.0**.
>
> Copyright 2010 Google Inc.
>
> The **Gumbo** source code and its original license are available in the accompanying third-party license notices.

---

<br>
<br>


<div align="center">
  For more information, visit the <b><a href="../../README.md">RainJIT documentation</a></b>
</div>

<br>
<br>

