# Free alternatives and missing fonts

`/alternatives/` has a page for each font in `site/data/alternatives.toml`, and `/missing-fonts/` reads a document and
says which fonts it uses, which are free here, and which have a stand-in. The app is to do the same later, from the
same file and by the same rules, so both are kept apart from the site's pages.

## The alternatives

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

## Finding a font by name

`site/assets/js/lib/font-names.js` matches a name from a document. A name is split into words at spaces, punctuation,
and a capital after a small letter, then looked up whole, and again without each word at its end that names a style
(Bold, Italic, MT), until something matches. So "Open Sans SemiBold" and "OpenSans-SemiBoldItalic" are both Open Sans,
and "Archivo Black" is itself and not Archivo. A width isn't a style: Arial Narrow isn't Arial, and has an entry of its
own. Some fonts have style names of their own, like IBM Plex's SmBld and Text, and the list has those names whole.

The catalog comes first, a family's own name before the names in another's files. Then the fonts that come with the
visitor's device (`site/data/built_in.toml`), which are listed with nothing offered for them: Times New Roman anywhere,
Helvetica on Apple's devices, Calibri on Windows. The alternatives come last. The page shows a card for each family, with
the styles its text is in.

`site/tests/font-names.json` has the cases, each a name and the font or page it should find, some with
the family and style it splits into. Any other version of this,
the app's included, has to pass them:

```sh
node site/tests/font-names.mjs site/public    # after a build
```

## Reading a document

`site/assets/js/lib/document-fonts.js` reads the file in the browser, and nothing about it is sent anywhere.

A font counts only when some text is set in it, since files name many that none is: Pages gives every Word file it exports
a Times New Roman default and a Helvetica Neue body style.

- **Word**: each run's font is the one it names, or its character style, paragraph style, table style, or the document's
  defaults, whichever comes first. A style can name the theme's heading or body font. `fontTable.xml` lists every font
  the template mentions, so it's only read for the embedded ones.
- **PowerPoint**: each run's font is the one it names, or its level's in its box, the box it fills in on the layout and the
  master, the master's text styles, or the theme.
- **Excel**: the formats of the cells with something in them, and the runs in its text that name a font.
- **PDF** has a dictionary for each font, by PostScript name. One with its font file inside isn't missing, nor is one
  of the 14 every reader brings along. A locked PDF can't be read.

East Asian and right-to-left fonts count only when the text has such letters. Pages, Keynote and Numbers keep theirs in
a format of Apple's own that isn't read yet.
