# Free alternatives

`/alternatives/` has a page for each font in `site/data/alternatives.toml`, a font that costs money or doesn't come with every
device. The app can read the same file.

Each font has the names a document may have for it (`aliases`), a few lines about it, and its `matches`. A match's
`kind` is a promise:

| Kind | On the site | What it says |
| --- | --- | --- |
| `spacing` | Same spacing | Every letter takes up the same room, so lines and pages break where they did |
| `close` | Close spacing | Made to stand in for the font in a document, and to move as little text as possible |
| `look` | Similar look | A similar design, with spacing of its own |

The first two need a `source` that says so. `scripts/alternatives.py check` holds the file to that, and CI runs it.
A catalog font an entry's text names has to be one of its matches, or the check fails. `mentions` lists the names that
are there for another reason, like the Oswald who drew Cooper Black.

The font itself is named and never shown: its makers haven't licensed it to us.
