-- Off-device tests for the browser's navigation and list building.
-- KOReader modules and the network API are replaced with small fakes, so this
-- checks the plugin's own logic only (not how KOReader draws it).
local t = require("spec/tiny")
local H = require("audiobookshelf/browsehelpers")

-- Fakes ------------------------------------------------------------------------
local shown_messages = {}
local api_calls = {}
local fail = {}

local FakeMenu = {}
FakeMenu.__index = FakeMenu
function FakeMenu:extend(o)
    o = o or {}
    o.__index = o
    setmetatable(o, self)
    return o
end
function FakeMenu:new(o)
    o = o or {}
    setmetatable(o, self)
    if o.init then o:init() end
    return o
end
function FakeMenu.init(self)
    self.paths = {}
    self.page = 1
    self.perpage = 10
    self.shown_title = self.title
    self.left_icon = self.title_bar_left_icon
end
function FakeMenu:switchItemTable(title, item_table, itemnumber)
    self.shown_title = title
    self.item_table = item_table
    self.last_itemnumber = itemnumber
    self.page = itemnumber and math.ceil(itemnumber / self.perpage) or 1
end
function FakeMenu:setTitleBarLeftIcon(icon) self.left_icon = icon end
function FakeMenu:onClose() self.closed = true end

local function make_item(id, title, author, series_name, opts)
    opts = opts or {}
    return {
        id = id,
        media = {
            id = "book-" .. id,
            ebookFormat = (not opts.audio_only) and "epub" or nil,
            metadata = { title = title, authorName = author, seriesName = series_name, series = opts.series },
        },
    }
end

local fixtures = {
    libraries = { { id = "lib1", name = "Ebooks" } },
    all_ebooks = {
        make_item("1", "Mort", "Terry Pratchett", "Discworld #4"),
        make_item("2", "The Long Earth", "Terry Pratchett, Stephen Baxter", ""),
        make_item("3", "Equal Rites", "Terry Pratchett", "Discworld #3"),
    },
    series = {
        { id = "s-disc", name = "Discworld", books = {
            make_item("3", "Equal Rites", "Terry Pratchett", "Discworld #3"),
            make_item("1", "Mort", "Terry Pratchett", "Discworld #4"),
            make_item("9", "Audio Only", "Terry Pratchett", "Discworld #5", { audio_only = true }),
        } },
        { id = "s-audio", name = "Only Audio Series", books = {
            make_item("10", "Listen", "Someone", "Only Audio Series #1", { audio_only = true }),
        } },
    },
    series_items = {
        make_item("3", "Equal Rites", "Terry Pratchett", "Discworld #3", { series = { id = "s-disc", name = "Discworld", sequence = "3" } }),
        make_item("1", "Mort", "Terry Pratchett", "Discworld #4", { series = { id = "s-disc", name = "Discworld", sequence = "4" } }),
        make_item("9", "Audio Only", "Terry Pratchett", "Discworld #5", { audio_only = true, series = { id = "s-disc", sequence = "5" } }),
    },
    authors = {
        { id = "a-sb", name = "Stephen Baxter" },
        { id = "a-nb", name = "No Ebooks Person" },
        { id = "a-tp", name = "Terry Pratchett" },
    },
    collections = {
        { id = "c2", name = "zebra picks", books = { make_item("2", "The Long Earth", "Terry Pratchett, Stephen Baxter", "") } },
        { id = "c1", name = "Favourites", books = {
            make_item("3", "Equal Rites", "Terry Pratchett", "Discworld #3"),
            make_item("1", "Mort", "Terry Pratchett", "Discworld #4"),
        } },
        { id = "c3", name = "Audio stuff", books = { make_item("9", "Audio Only", "x", "", { audio_only = true }) } },
    },
    progress = {
        { libraryItemId = "3", mediaItemId = "book-3", isFinished = true },
        { libraryItemId = "1", mediaItemId = "book-1", isFinished = false, ebookProgress = 0.45 },
    },
}

local FakeApi = {}
local function record(name, ...) table.insert(api_calls, { name = name, args = { ... } }) end
function FakeApi:getLibraries() record("getLibraries"); return not fail.getLibraries and fixtures.libraries or nil end
function FakeApi:getLibraryItems(id) record("getLibraryItems", id); return not fail.getLibraryItems and fixtures.all_ebooks or nil end
function FakeApi:getSearchResults(id, q)
    record("getSearchResults", id, q)
    return { book = { { libraryItem = fixtures.all_ebooks[1] } } }
end
function FakeApi:getFilteredLibraryItems(id, filter, sort)
    record("getFilteredLibraryItems", id, filter, sort)
    if fail.getFilteredLibraryItems then return nil end
    if filter:sub(1, 7) == "series." then return fixtures.series_items end
    return { fixtures.all_ebooks[2], make_item("8", "Audio Baxter", "Stephen Baxter", "", { audio_only = true }) }
end
function FakeApi:getSeries(id) record("getSeries", id); return not fail.getSeries and fixtures.series or nil end
function FakeApi:getCollections(id) record("getCollections", id); return fixtures.collections end
function FakeApi:getAuthors(id) record("getAuthors", id); return fixtures.authors end
function FakeApi:getAllMediaProgress() record("getAllMediaProgress"); return not fail.progress and fixtures.progress or nil end

local FakeSettings = {}
function FakeSettings:readSetting() return "x" end
function FakeSettings:saveSetting() end
function FakeSettings:flush() end

package.preload["audiobookshelf/audiobookshelfapi"] = function() return FakeApi end
package.preload["audiobookshelf/bookdetailswidget"] = function()
    return { new = function(_, o) o.is_details = true; return o end }
end
package.preload["ui/widget/infomessage"] = function()
    return { new = function(_, o) table.insert(shown_messages, o.text); return o end }
end
package.preload["ui/widget/inputdialog"] = function() return {} end
package.preload["ui/widget/multiinputdialog"] = function() return {} end
package.preload["luasettings"] = function() return { open = function() return FakeSettings end } end
package.preload["ui/widget/menu"] = function() return FakeMenu end
package.preload["ui/uimanager"] = function()
    return { show = function(_, w) _G.last_shown_widget = w end, close = function() end }
end
package.preload["gettext"] = function() return function(s) return s end end
package.preload["logger"] = function() return { warn = function() end } end

local Browser = require("audiobookshelf/audiobookshelfbrowser")

local function texts(tbl)
    local out = {}
    for i, row in ipairs(tbl) do out[i] = row.text .. " | " .. tostring(row.mandatory) end
    return table.concat(out, "\n")
end

local function last_call(name)
    for i = #api_calls, 1, -1 do
        if api_calls[i].name == name then return api_calls[i] end
    end
end

-- Tests ------------------------------------------------------------------------
local TICK = H.FINISHED_MARK

t.test("opens on the library list with the settings icon", function()
    local b = Browser:new{}
    t.eq(b.level, "abs")
    t.eq(#b.item_table, 1)
    t.eq(b.item_table[1].text, "Ebooks")
    t.eq(b.left_icon, "appbar.settings")
end)

t.test("picking a library shows the browse menu", function()
    local b = Browser:new{}
    b:onMenuSelect(b.item_table[1])
    t.eq(b.level, "library")
    t.eq(b.shown_title, "Ebooks")
    t.eq(texts(b.item_table), "All Books | nil\nSeries | nil\nAuthors | nil\nCollections | nil")
    t.eq(b.left_icon, "appbar.search")
    t.eq(#b.paths, 1)
end)

t.test("Series list hides series without ebooks and counts ebooks only", function()
    local b = Browser:new{}
    b:onMenuSelect(b.item_table[1])
    b:onMenuSelect(b.item_table[2])
    t.eq(b.level, "series")
    t.eq(texts(b.item_table), "Discworld | 2")
end)

t.test("a series lists ebooks in series order with numbers and read markers", function()
    local b = Browser:new{}
    b:onMenuSelect(b.item_table[1])
    b:onMenuSelect(b.item_table[2])
    b:onMenuSelect(b.item_table[1])
    local call = last_call("getFilteredLibraryItems")
    t.eq(call.args[2], H.makeFilter("series", "s-disc"))
    t.eq(call.args[3], "sequence")
    t.eq(b.level, "series_books")
    t.eq(b.shown_title, "Discworld")
    t.eq(texts(b.item_table),
        "[3] Equal Rites | Terry Pratchett (" .. TICK .. ")\n" ..
        "[4] Mort | Terry Pratchett (45%)")
end)

t.test("back arrow walks back through every level", function()
    local b = Browser:new{}
    b:onMenuSelect(b.item_table[1])
    b:onMenuSelect(b.item_table[2])
    b:onMenuSelect(b.item_table[1])
    b:onReturn()
    t.eq(b.level, "series")
    t.eq(b.item_table[1].text, "Discworld")
    b:onReturn()
    t.eq(b.level, "library")
    t.eq(b.left_icon, "appbar.search")
    b:onReturn()
    t.eq(b.level, "abs")
    t.eq(b.left_icon, "appbar.settings")
    t.eq(b.item_table[1].text, "Ebooks")
    t.eq(#b.paths, 0)
    b:onReturn() -- nothing left: no error
    t.eq(b.level, "abs")
end)

t.test("back arrow returns to the page you were on", function()
    local b = Browser:new{}
    b:onMenuSelect(b.item_table[1])
    b:onMenuSelect(b.item_table[1]) -- All Books
    b.page = 3
    b:onMenuSelect(b.item_table[1]) -- a book: opens details, no navigation
    t.eq(b.level, "books")
    b:loadLibrarySearch("mort")
    t.eq(b.level, "search")
    b:onReturn()
    t.eq(b.level, "books")
    t.eq(b.last_itemnumber, 21)
    t.eq(b.page, 3)
end)

t.test("All Books shows series names in brackets", function()
    local b = Browser:new{}
    b:onMenuSelect(b.item_table[1])
    b:onMenuSelect(b.item_table[1])
    t.eq(b.shown_title, "Ebooks - All Books")
    t.eq(texts(b.item_table),
        "[Discworld #4] Mort | Terry Pratchett (45%)\n" ..
        "The Long Earth | Terry Pratchett, Stephen Baxter\n" ..
        "[Discworld #3] Equal Rites | Terry Pratchett (" .. TICK .. ")")
end)

t.test("Authors list hides authors without ebooks", function()
    local b = Browser:new{}
    b:onMenuSelect(b.item_table[1])
    b:onMenuSelect(b.item_table[3])
    t.eq(texts(b.item_table), "Stephen Baxter | 1\nTerry Pratchett | 3")
    b:onMenuSelect(b.item_table[1])
    local call = last_call("getFilteredLibraryItems")
    t.eq(call.args[2], H.makeFilter("authors", "a-sb"))
    t.eq(call.args[3], "media.metadata.title")
    t.eq(texts(b.item_table), "The Long Earth | Terry Pratchett, Stephen Baxter")
end)

t.test("Collections are sorted A to Z, empty ones hidden, books kept in order", function()
    local b = Browser:new{}
    b:onMenuSelect(b.item_table[1])
    b:onMenuSelect(b.item_table[4])
    t.eq(texts(b.item_table), "Favourites | 2\nzebra picks | 1")
    local before = #api_calls
    b:onMenuSelect(b.item_table[1])
    t.eq(b.level, "collection_books")
    t.eq(texts(b.item_table),
        "[Discworld #3] Equal Rites | Terry Pratchett (" .. TICK .. ")\n" ..
        "[Discworld #4] Mort | Terry Pratchett (45%)")
    -- only the progress request, no second collection request
    t.eq(#api_calls, before + 1)
    t.eq(api_calls[#api_calls].name, "getAllMediaProgress")
end)

t.test("a second search replaces the first instead of stacking", function()
    local b = Browser:new{}
    b:onMenuSelect(b.item_table[1])
    b:loadLibrarySearch("a")
    local depth = #b.paths
    b:loadLibrarySearch("b")
    t.eq(#b.paths, depth)
    b:onReturn()
    t.eq(b.level, "library")
end)

t.test("lists still load without read markers if progress fails", function()
    fail.progress = true
    local b = Browser:new{}
    b:onMenuSelect(b.item_table[1])
    b:onMenuSelect(b.item_table[1])
    t.eq(b.item_table[1].mandatory, "Terry Pratchett")
    fail.progress = nil
end)

t.test("a failed request shows a message and stays on the current list", function()
    fail.getSeries = true
    local count = #shown_messages
    local b = Browser:new{}
    b:onMenuSelect(b.item_table[1])
    b:onMenuSelect(b.item_table[2])
    t.eq(b.level, "library")
    t.eq(#b.paths, 1)
    t.eq(#shown_messages, count + 1)
    fail.getSeries = nil
end)

t.test("tapping a book opens the details page", function()
    local b = Browser:new{}
    b:onMenuSelect(b.item_table[1])
    b:onMenuSelect(b.item_table[1])
    b:onMenuSelect(b.item_table[2])
    t.eq(_G.last_shown_widget.is_details, true)
    t.eq(_G.last_shown_widget.book_id, "2")
end)
