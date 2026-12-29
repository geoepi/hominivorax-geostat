# Maintaining the study website

[GitHub Pages](https://geoepi.github.io/hominivorax-geostat/) serves the files in `docs/` on `main`. The same directory contains the Markdown guides for the research workflow. Keep those guides and the existing public URLs when refreshing the site.

## Build and inspect

Run these commands from the repository root with Python 3.9 or later, the Python package `lxml`, and Pandoc or Quarto on the command path.

```sh
python website/build.py
python -m http.server 8080 --directory _site --bind 127.0.0.1
```

Open [the staged site](http://127.0.0.1:8080/) in a browser. Use HTTP so the map player can load the animation. A full `quarto render` also runs the builder after rendering the homepage. Individual tutorial renders run separately. The site build uses saved examples and needs no research data or model run.

The build checks local links, section and search targets, citations, and the RPI download. It also compares the walkthrough code, output, tables and figures against the previous Quarto render. Inspect the weekly controls, the homepage RPI map, and the examples before publishing.

## Publish

Copy the staged files into `docs/` without deleting other files in that directory. Review the source and rendered changes together. Keep `_site/` out of Git.

```sh
cp -R _site/. docs/
python website/check.py docs
git diff --check
```

## Source files

- Edit the homepage in `index.qmd`. The RPI caption, lesson text, citation downloads, and navigation are in `website/build.py`.
- The Figure 6 examples stay visible until the next featured week. The week displayed beside the controls always follows the maps. Edit the default Figure 6B example and Table 6 in `index.qmd`, and the examples for 6A and 6C in `website/assets/player.js`.
- The displayed [RPI map](https://geoepi.github.io/hominivorax-geostat/#rpi) is an author-supplied update to Figure 7. The homepage and its download link use the same `website/assets/rpi_class.webp` file. Keep the distinction from the paper clear.
- The four original tutorial QMD files remain at the repository root. The files in `website/frozen/` preserve their reviewed HTML output. The plots retain their existing paths under `docs/`. When refreshing an example, update the saved output and plots together, then check the lesson against the new render.
- The player reads the first 212 weekly pairs in `images/animation.gif` (2022-W01 through 2026-W04). The last eight frames repeat the opening weeks. The WebP reference frames in `website/assets/` let the player jump to a week quickly. If the animation changes, regenerate those frames, check the date sequence and update the player before publication.
- `home.html` and `model2.html` forward older links to the homepage and model chapter. Query parameters and section links carry over. Bookmarks to individual lines of the older model open the corresponding code block.
- The former `guide.html` address only redirects. Its bookmarks open the corresponding homepage section or the list of public files in the Simulation chapter.
