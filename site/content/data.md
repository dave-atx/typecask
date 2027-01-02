---
title: Public data
wide: true
description: Every font in Typecask as JSON, to build on. Names, styles, axes, languages, licenses, and downloads, free to use for anything.
---

The whole catalog is here as JSON, for a launcher extension, a script, a blog post, or whatever you have in mind.
There's no key and no sign-up, and a page's own scripts can read it.

- [/data/v1/fonts.json](/data/v1/fonts.json) has every font, a few fields each: name, style, scripts, popularity, and
  the dates it was added and updated.
- [/data/v1/fonts/inter.json](/data/v1/fonts/inter.json) is one font in full. Use the name in its page's address.

One font's file also has:

`styles`
: Every style its makers released, with its weight, width, and PostScript name.

`axes`, `features`, `characters`
: A variable font's axes, its OpenType features, and how many characters it has.

`featureNames`
: What its designer calls its stylistic sets and character variants, by tag, like `ss01`.

`languages`
: Codes like `vi` and `sr-Latn`. A language counts only when the font has every letter it needs.

`measures`
: Of its regular style. `xHeight` and `capHeight` are parts of the em. `width` and `weight` are parts of the x-height, so
  fonts drawn at different sizes compare. `slant` is how far it leans for each unit up. `contrast` is how many times
  thicker its thick strokes are than its thin ones.

`similar`
: The fonts whose letters look most like its own, nearest first.

`license`, `designers`, `foundries`, `homepage`
: Who made it, and the terms it comes under.

`download`
: A zip of the whole family.

`homebrew`
: The name to give `brew install --cask`.

A field that doesn't apply is null, or not there.

## What you can count on

Fields may be added to `v1`, but none will be renamed or dropped. If that has to happen, it'll be in a `v2`. The data
changes when a new version of the app comes out, most often every week or two, and `release` says which one it's from.

## License

The data is under [CC0](https://creativecommons.org/publicdomain/zero/1.0/): use it for anything, without asking or
crediting. The fonts themselves aren't. Each keeps its own license, which `license` names and links.

Please link a font's page or its download rather than loading it into a web page from here.
[Google Fonts](https://fonts.google.com) is built for that.
