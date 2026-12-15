# Audiobookshelf for KOReader

This is a a KOReader plugin to allow you to browse and download books from an Audiobookshelf Server

## Installation

1. Unzip the release into your KOReader plugins directory
2. Copy the `audiobookshelf_config.example.lua` file to `audiobookshelf_config.lua`
3. Add your Audiobookshelf user's API key as `token` in the config file.  This can be found on your audiobookshelf server at Settings > Users > Click your username
4. Add the `server` to the config file, specifically the url of your server (no trailing slash)

## Usage

The Audiobookshelf Browser can be found in the tools menu. 

![FileManager_2025-04-14_164132](https://github.com/user-attachments/assets/99ccfb5c-67b7-47a9-bdd0-cca2ece99c4e)

Once open, you can view the list of libraries available to your Audiobookshelf user

![FileManager_2025-04-14_171731](https://github.com/user-attachments/assets/09d924c7-96d1-41d1-b68e-614da964cd63)

Click on one, and you get a browse menu for that library:

| Entry | What it lists |
|---|---|
| **All Books** | Every book in the library, A to Z by title |
| **Series** | Every series, A to Z. Open one to see its books in series-number order (1, 2, 3 … 10; books without a number last) |
| **Authors** | Every author, A to Z. Open one to see their books, A to Z by title |
| **Collections** | Every collection, A to Z. Open one to see its books in the order set in Audiobookshelf |

eBooks can be downloaded as before. Audiobooks are listed too, but browse-only: they are marked `(audio, size)` and tapping one shows "Audiobook – download not supported yet". Series, authors and collections with no books are hidden. The number on the right of a series, author or collection is how many books it has (eBooks and audiobooks together).

Use the back arrow at the bottom of the list to go back one level (it returns to the page you were on). The search icon (top left) searches the whole library from any of these lists. Audiobookshelf returns at most 12 books per search.

![FileManager_2025-04-14_171903](https://github.com/user-attachments/assets/423a5c74-2578-4361-bc5a-acdfc3286ddf)

### How books are shown

Each book row shows the series on the left and the author and reading status on the right:

```
[Discworld #3] Equal Rites                        Terry Pratchett (✓)
[Discworld #5] Sourcery (audio, 412 MB)           Terry Pratchett (30%)
[Discworld #8, City Watch #1] Guards! Guards!     Terry Pratchett (45%)
The Long Earth                                    Terry Pratchett
```

* Inside a series, only the series number is shown: `[3] Equal Rites`.
* `(audio, 412 MB)` marks an audiobook and its total size.
* `(✓)` means finished, `(45%)` means in progress, nothing means not started. eBooks use reading progress; audiobooks use listening progress.
* Progress comes from your Audiobookshelf account (the Audiobookshelf web reader, apps or player, or marking a book as finished there). This plugin does not send reading progress from KOReader back to Audiobookshelf, so books read only in KOReader show as not started.
* If the reading status can't be loaded, the lists still load without it.

If you click on a book, you go to the Book Details page, which gives details about the book, including a list of Downloadable files:

![FileManager_2025-04-14_172035](https://github.com/user-attachments/assets/43c94cb7-28d1-4931-a658-8e321c528ea9)

Click on the name of one of the Downloadable files, and follow the process to download the eBook.

![FileManager_2025-04-14_172211](https://github.com/user-attachments/assets/a05ce960-48ae-4bf7-a5a3-54b161a3b211)

## Development

Off-device tests for the browse lists live in `spec/` (they are not included in release zips). They use small fakes in place of KOReader and the server, so they only need LuaJIT (or Lua 5.1). From the plugin folder:

```
luajit spec/run.lua
```
