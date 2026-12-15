## Unreleased

Add a browse menu after picking a library: All Books, Series, Authors and Collections
* Series list A to Z; a series shows its books in series-number order
* Authors list A to Z; an author shows their books A to Z by title
* Collections list A to Z; a collection shows its books in the order set in Audiobookshelf
* Audiobooks are listed browse-only, marked `(audio, 412 MB)`; tapping one shows "Audiobook – download not supported yet"
* Series, authors and collections with no books are hidden; their counts include eBooks and audiobooks

Book rows now show series info and reading status
* Left: `[Discworld #3] Title` (just `[3] Title` inside a series)
* Right: `Author (✓)` when finished, `Author (45%)` while reading or listening, read from the user's Audiobookshelf progress

Add a back arrow to return to the previous list (and the page you were on); search now works from every list inside a library

Add off-device tests in `spec/` (run with `luajit spec/run.lua`)

## 0.1.3 (2025-12-01)

Merged a PR with a bunch of error handling (#12)

## 0.1.2 (2025-04-26)

Fix issue #6 where if a book has an unsafe character in the filename.  This sanitizes the name using util.getSafeFilename

## 0.1.1 (2025-04-25)

Add search functionality

Allow user to update settings from plugin

## 0.1.0 (2025-04-14)

First functionality to allow user to download books

## 0.0.1 (2025-04-10)

Initial release
