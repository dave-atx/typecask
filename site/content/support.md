---
title: Support
description: How to get help with Typecask, report a bug, or ask for a font to be added or corrected.
---

## Something's wrong

Open an issue in [GitHub Issues](https://github.com/dave-atx/typecask/issues). For a bug, include
your device, your iOS version, and which font was involved. That's usually enough to reproduce it.

## A font is missing, or wrong

Ask for it in [GitHub Issues](https://github.com/dave-atx/typecask/issues) too. A wrong license, a
design style in the wrong collection or a preview that doesn't look right are all worth reporting.

A font only ships if a license can be found for it that allows redistribution. If a family you're
looking for isn't in the catalog, that's the most likely reason.

## Common questions

### How do I install a font on my computer?

Download the family from its page here. On a Mac, open the font files and click Install in Font Book. On Windows,
extract the zip, select the font files, right-click and choose Install. On Linux, copy them to
`~/.local/share/fonts` and run `fc-cache -f`. With [Homebrew](https://brew.sh) on a Mac or Linux, the command on
the font's page does it all.

### A font says "Built into iOS" and won't install

iOS already ships a font under that same internal name, so registering another copy fails and every
app has the font anyway. Nothing is broken.

### I installed a font and can't find it in an app

Not every app can use installed fonts. Pages, Keynote, Numbers, Procreate and plenty of others can;
some apps use only their own bundled faces. Check
Settings&nbsp;&rsaquo;&nbsp;General&nbsp;&rsaquo;&nbsp;Fonts first: if it's listed there, the font
installed correctly.

### A font I installed disappeared

Fonts can be removed in Settings&nbsp;&rsaquo;&nbsp;General&nbsp;&rsaquo;&nbsp;Fonts, and Typecask
notices and shows the font as not installed again. Reinstalling it from the app brings it back.

### Does uninstalling Typecask remove my fonts?

The system keeps its own copy, so fonts stay installed through app updates and reinstalls. To remove
one, use Typecask or Settings before you delete the app.

{{% since "1.2" %}}

### Can I add fonts I bought elsewhere?

Yes, in My Fonts, for any font the catalog doesn't have, like one you bought from a foundry. Add
TrueType or OpenType files, or zip archives of them, with the + button, by dragging them in, or with
Open With in Files. Each gets a page with its specimen and Try It Out, and Install there walks you
through installing it for every app.

### Why does a font I added install through Settings?

iOS lets an app install fonts for every app only from its own catalog. A font you add installs the way
iOS allows for anyone's: Safari downloads a configuration profile, and you install it in
Settings&nbsp;&rsaquo;&nbsp;General&nbsp;&rsaquo;&nbsp;VPN&nbsp;&amp;&nbsp;Device&nbsp;Management,
under Downloaded Profile. Settings says the profile isn't signed, which is expected for one an app
makes. Delete the profile there to remove the font. Other apps get only a variable font's default
style, since a profile can't install its other named styles as fonts of their own.

{{% /since %}}

### What are Nerd Fonts?

Fixed-width faces patched with an extra icon set, so a shell prompt, a status line or a file tree
renders the glyphs it expects. If you don't already know what they're for, you don't need them.

### What's this about Apple's fonts?

The app lists the fonts built into iOS and the extra ones
Settings&nbsp;&rsaquo;&nbsp;General&nbsp;&rsaquo;&nbsp;Fonts&nbsp;&rsaquo;&nbsp;More&nbsp;Fonts can
download, so you can see what you already have before installing anything. Typecask can't install
those; only Settings can make them available to every app.

## Requirements

iOS or iPadOS 27 or later, on iPhone or iPad.
