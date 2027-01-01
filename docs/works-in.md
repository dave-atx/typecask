# Works in

`/works-in/` says which iPhone and iPad apps show installed fonts, with the steps for each, from
`site/data/works_in.toml`. An app's page exists only once someone has tried it on a device. The steps there now were
written from the makers' help pages, not from the apps.

To see the untested pages, build with `HUGO_PARAMS_SHOWUNTESTED=true`. They say they're untested, and search engines
are told to skip them.

## Testing an app

Use a real iPhone or iPad. In Typecask, install Caveat (one that iOS doesn't have, and easy to spot) and Inter (several
styles). Then for each app:

1. Close the app if it's open, and open it again.
2. Follow the page's steps. Fix any whose words don't match the screen.
3. Is Caveat in the list, and does text set in it look like Caveat?
4. Is Inter there, with its Bold?
5. Close the app and open the document again. Is it still in Caveat?
6. Uninstall Caveat in Typecask. What does the app show then? Add it to `notes` if it's surprising.

If step 3 fails, set `shows = false`, and rewrite `about`, `steps` and `notes` to say what to do instead.

Then add what you tested with, under the app's `fonts`, with the app's version from its App Store page:

```toml
tested = { date = "2027-01-15", device = "iPad Pro", ios = "27.2", app = "14.4" }
```

Word and PowerPoint need the most care: posts on Microsoft's forum say fonts installed by other apps haven't shown up
since iOS 14. If that's still so, the home page's list of apps (`site/layouts/home.html`) has to lose Word too.

Try them all again after each major iOS release.
