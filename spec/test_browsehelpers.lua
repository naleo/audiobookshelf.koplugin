-- Off-device tests for audiobookshelf/browsehelpers.lua
-- Run from the plugin folder: luajit spec/run.lua
local H = require("audiobookshelf/browsehelpers")
local t = require("spec/tiny")

t.test("base64 matches the standard encoding", function()
    t.eq(H.base64(""), "")
    t.eq(H.base64("f"), "Zg==")
    t.eq(H.base64("fo"), "Zm8=")
    t.eq(H.base64("foo"), "Zm9v")
    t.eq(H.base64("ebook"), "ZWJvb2s=")
    t.eq(H.base64("8a4f0c1e-1b2c-4d5e-9f00-0123456789ab"),
        "OGE0ZjBjMWUtMWIyYy00ZDVlLTlmMDAtMDEyMzQ1Njc4OWFi")
end)

t.test("makeFilter matches the plugin's existing ebooks filter", function()
    -- the original code hard-codes "ebooks.ZWJvb2s%3D"
    t.eq(H.makeFilter("ebooks", "ebook"), "ebooks.ZWJvb2s%3D")
    t.eq(H.makeFilter("series", "abc"), "series.YWJj")
end)

t.test("hasEbook: minified, expanded and audio-only items", function()
    t.eq(H.hasEbook({ media = { ebookFormat = "epub" } }), true)
    t.eq(H.hasEbook({ media = { ebookFile = { ebookFormat = "pdf" } } }), true)
    t.eq(H.hasEbook({ media = { numAudioFiles = 3 } }), false)
    t.eq(H.hasEbook({ media = { ebookFormat = "" } }), false)
    t.eq(H.hasEbook({}), false)
    t.eq(H.hasEbook(nil), false)
end)

t.test("isAudioOnly: audio without an ebook, minified or expanded", function()
    t.eq(H.isAudioOnly({ media = { numAudioFiles = 3 } }), true)
    t.eq(H.isAudioOnly({ media = { numTracks = 1 } }), true)
    t.eq(H.isAudioOnly({ media = { audioFiles = { {} } } }), true)
    t.eq(H.isAudioOnly({ media = { numAudioFiles = 3, ebookFormat = "epub" } }), false)
    t.eq(H.isAudioOnly({ media = { numAudioFiles = 0, audioFiles = {} } }), false)
    t.eq(H.isAudioOnly(nil), false)
end)

t.test("browsableOnly keeps ebooks and audiobooks in order, drops empty items", function()
    local items = {
        { id = "a", media = { ebookFormat = "epub" } },
        { id = "b", media = {} },
        { id = "c", media = { numAudioFiles = 2 } },
        { id = "d", media = { ebookFormat = "pdf" } },
    }
    local out = H.browsableOnly(items)
    t.eq(#out, 3)
    t.eq(out[1].id, "a")
    t.eq(out[2].id, "c")
    t.eq(out[3].id, "d")
    t.eq(#H.browsableOnly(nil), 0)
end)

t.test("friendlySize uses binary units", function()
    t.eq(H.friendlySize(nil), nil)
    t.eq(H.friendlySize(0), nil)
    t.eq(H.friendlySize(500), "500 B")
    t.eq(H.friendlySize(2048), "2 KB")
    t.eq(H.friendlySize(412 * 1024 * 1024), "412 MB")
    t.eq(H.friendlySize(1.4 * 1024 * 1024 * 1024), "1.4 GB")
end)

t.test("itemSize prefers media.size, falls back to the item size", function()
    t.eq(H.itemSize({ size = 5, media = { size = 9 } }), 9)
    t.eq(H.itemSize({ size = 5, media = {} }), 5)
    t.eq(H.itemSize({ media = {} }), nil)
end)

t.test("progressMarker: finished, reading, unread", function()
    t.eq(H.progressMarker({ isFinished = true, ebookProgress = 0.4 }), H.FINISHED_MARK)
    t.eq(H.progressMarker({ isFinished = false, ebookProgress = 0.45 }), "45%")
    t.eq(H.progressMarker({ isFinished = false, ebookProgress = 0.001 }), "1%")
    t.eq(H.progressMarker({ isFinished = false, ebookProgress = 0.999 }), "99%")
    t.eq(H.progressMarker({ isFinished = false, ebookProgress = 0 }), nil)
    t.eq(H.progressMarker({ isFinished = false }), nil)
    t.eq(H.progressMarker(nil), nil)
end)

t.test("progressMarker for audiobooks uses listening progress", function()
    t.eq(H.progressMarker({ isFinished = false, progress = 0.3, ebookProgress = 0.9 }, true), "30%")
    t.eq(H.progressMarker({ isFinished = false, progress = 0.3, ebookProgress = 0.9 }, false), "90%")
    t.eq(H.progressMarker({ isFinished = true, progress = 0.3 }, true), H.FINISHED_MARK)
    t.eq(H.progressMarker({ isFinished = false, progress = 0 }, true), nil)
end)

t.test("findProgress matches by library item id or book id", function()
    local index = H.indexProgress({
        { libraryItemId = "li1", mediaItemId = "b1", isFinished = true },
        { libraryItemId = nil, mediaItemId = "b2", ebookProgress = 0.5 },
    })
    t.eq(H.findProgress(index, { id = "li1", media = { id = "b1" } }).isFinished, true)
    t.eq(H.findProgress(index, { id = "li2", media = { id = "b2" } }).ebookProgress, 0.5)
    t.eq(H.findProgress(index, { id = "li3", media = { id = "b3" } }), nil)
end)

local function item(id, title, author, series_name, extra)
    local it = {
        id = id,
        media = {
            id = "book-" .. id,
            ebookFormat = "epub",
            metadata = { title = title, authorName = author, seriesName = series_name },
        },
    }
    for k, v in pairs(extra or {}) do it.media.metadata[k] = v end
    return it
end

t.test("bookRow outside a series view shows the series name", function()
    local index = H.indexProgress({ { libraryItemId = "1", isFinished = true } })
    local row = H.bookRow(item("1", "Equal Rites", "Terry Pratchett", "Discworld #3"), { progress = index })
    t.eq(row.text, "[Discworld #3] Equal Rites")
    t.eq(row.mandatory, "Terry Pratchett (" .. H.FINISHED_MARK .. ")")
    t.eq(row.type, "book")
    t.eq(row.id, "1")
end)

t.test("bookRow shows every series a book is in", function()
    local row = H.bookRow(item("2", "Guards! Guards!", "Terry Pratchett", "Discworld #8, City Watch #1"), {})
    t.eq(row.text, "[Discworld #8, City Watch #1] Guards! Guards!")
    t.eq(row.mandatory, "Terry Pratchett")
end)

t.test("bookRow without a series has no brackets", function()
    local index = H.indexProgress({ { libraryItemId = "3", ebookProgress = 0.45 } })
    local row = H.bookRow(item("3", "The Long Earth", "Terry Pratchett", ""), { progress = index })
    t.eq(row.text, "The Long Earth")
    t.eq(row.mandatory, "Terry Pratchett (45%)")
end)

t.test("bookRow inside a series view shows only the number", function()
    local it = item("4", "Equal Rites", "Terry Pratchett", "Discworld #3")
    local row = H.bookRow(it, { in_series = true, sequence = "3" })
    t.eq(row.text, "[3] Equal Rites")
    local row2 = H.bookRow(it, { in_series = true, sequence = nil })
    t.eq(row2.text, "Equal Rites")
end)

t.test("bookRow marks audiobooks with size and listening progress", function()
    local audio = {
        id = "a1",
        media = {
            id = "book-a1", numAudioFiles = 4, size = 412 * 1024 * 1024,
            metadata = { title = "Sourcery", authorName = "Terry Pratchett", seriesName = "Discworld #5" },
        },
    }
    local index = H.indexProgress({ { libraryItemId = "a1", progress = 0.45 } })
    local row = H.bookRow(audio, { progress = index })
    t.eq(row.text, "[Discworld #5] Sourcery (audio, 412 MB)")
    t.eq(row.mandatory, "Terry Pratchett (45%)")
    t.eq(row.type, "audiobook")
    local in_series = H.bookRow(audio, { in_series = true, sequence = "5", audio_label = "audio" })
    t.eq(in_series.text, "[5] Sourcery (audio, 412 MB)")
    audio.media.size = nil
    t.eq(H.bookRow(audio, {}).text, "[Discworld #5] Sourcery (audio)")
end)

t.test("bookRow with no author still shows the marker", function()
    local index = H.indexProgress({ { libraryItemId = "5", isFinished = true } })
    local row = H.bookRow(item("5", "Anon", "", nil), { progress = index })
    t.eq(row.mandatory, "(" .. H.FINISHED_MARK .. ")")
    local row2 = H.bookRow(item("6", "Anon", nil, nil), {})
    t.eq(row2.mandatory, nil)
end)

t.test("seriesSequence reads the series-filter field", function()
    t.eq(H.seriesSequence(item("1", "x", "y", "", { series = { id = "s", name = "S", sequence = "2.5" } })), "2.5")
    t.eq(H.seriesSequence(item("1", "x", "y", "", { series = { { id = "s", sequence = "7" } } })), "7")
    t.eq(H.seriesSequence(item("1", "x", "y", "")), nil)
end)

t.test("countBooksPerAuthor handles co-authors and commas in names", function()
    local authors = {
        { id = "tp", name = "Terry Pratchett" },
        { id = "sb", name = "Stephen Baxter" },
        { id = "nobody", name = "Nobody" },
        { id = "jr", name = "Smith, Jr." },
    }
    local ebooks = {
        item("1", "Mort", "Terry Pratchett"),
        item("2", "The Long Earth", "Terry Pratchett, Stephen Baxter"),
        item("3", "Odd", "Smith, Jr."),
    }
    local counts = H.countBooksPerAuthor(authors, ebooks)
    t.eq(counts.tp, 2)
    t.eq(counts.sb, 1)
    t.eq(counts.nobody, 0)
    t.eq(counts.jr, 1)
end)

t.test("sortByName is case-insensitive", function()
    local list = H.sortByName({ { name = "beta" }, { name = "Alpha" }, { name = "gamma" } })
    t.eq(list[1].name, "Alpha")
    t.eq(list[2].name, "beta")
    t.eq(list[3].name, "gamma")
end)
