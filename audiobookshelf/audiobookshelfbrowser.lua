local AudiobookshelfApi = require("audiobookshelf/audiobookshelfapi")
local BookDetailsWidget = require("audiobookshelf/bookdetailswidget")
local BrowseHelpers = require("audiobookshelf/browsehelpers")
local InfoMessage = require("ui/widget/infomessage")
local InputDialog = require("ui/widget/inputdialog")
local LuaSettings = require("luasettings")
local Menu = require("ui/widget/menu")
local MultiInputDialog = require("ui/widget/multiinputdialog")
local UIManager = require("ui/uimanager")
local _ = require("gettext")
local logger = require("logger")

local AudiobookshelfBrowser = Menu:extend{
    no_title = false,
    title = _("Audiobookshelf Browser"),
    is_popout = false,
    is_borderless = true,
    title_bar_left_icon = "appbar.settings",
    show_parent = nil
}

-- levels:
-- abs              list of libraries
-- library          browse menu: All Books / Series / Authors / Collections
-- books            all books in the library (ebooks, plus audiobooks browse-only)
-- series           list of series
-- series_books     books in one series, in series-number order
-- authors          list of authors
-- author_books     books by one author
-- collections      list of collections
-- collection_books books in one collection, in collection order
-- search           search results
--
-- Every time a new list is shown the current one is pushed onto self.paths,
-- so the back arrow (onReturn) can restore it, including the page you were on.
function AudiobookshelfBrowser:init()
    local config_file = string.gsub(debug.getinfo(1).source, "^@(.+/)[^/]+$", "%1") .. "/../audiobookshelf_config.lua"
    self.abs_settings = LuaSettings:open(config_file)
    self.abs_settings:saveSetting("token", self.abs_settings:readSetting("token"))
    self.abs_settings:flush()
    self.show_parent = self
    self.level = "abs"
    self.current_title = self.title
    if self.item then
    else
        self.item_table = self:genItemTableFromLibraries()
    end
    Menu.init(self)
end

function AudiobookshelfBrowser:genItemTableFromLibraries()
    local item_table = {}
    local libraries = AudiobookshelfApi:getLibraries()
    if not libraries then
        UIManager:show(InfoMessage:new{
            text = _("Could not reach Audiobookshelf server. Check network and settings."),
            timeout = 2,
        })
        return item_table
    end
    for _, library in ipairs(libraries) do
        table.insert(item_table, {
            text = library.name,
            type = "library",
            id = library.id,
        })
    end
    return item_table
end

-- Navigation -----------------------------------------------------------------

-- Show a list. Unless `replace` is set, the current list is remembered first so
-- the back arrow can return to it.
function AudiobookshelfBrowser:showList(level, title, item_table, replace)
    if not replace then
        table.insert(self.paths, {
            level = self.level,
            title = self.current_title,
            item_table = self.item_table,
            page = self.page,
        })
    end
    self.level = level
    self.current_title = title
    self:setTitleBarLeftIcon(level == "abs" and "appbar.settings" or "appbar.search")
    self:switchItemTable(title, item_table)
end

-- Back arrow at the bottom of the list.
function AudiobookshelfBrowser:onReturn()
    local previous = table.remove(self.paths)
    if not previous then return true end
    self.level = previous.level
    self.current_title = previous.title
    self:setTitleBarLeftIcon(previous.level == "abs" and "appbar.settings" or "appbar.search")
    local itemnumber
    if previous.page and self.perpage and previous.page > 1 then
        itemnumber = (previous.page - 1) * self.perpage + 1
    end
    self:switchItemTable(previous.title, previous.item_table, itemnumber)
    return true
end

function AudiobookshelfBrowser:showError(text)
    UIManager:show(InfoMessage:new{
        text = text,
        timeout = 2,
    })
end

function AudiobookshelfBrowser:onMenuSelect(item)
    if item.type == "library" then
        self.library_id = item.id
        self.library_name = item.text
        self:openLibraryMenu()
    elseif item.type == "view" then
        if item.view == "books" then
            self:openLibrary(self.library_id, self.library_name .. " - " .. _("All Books"))
        elseif item.view == "series" then
            self:openSeriesList()
        elseif item.view == "authors" then
            self:openAuthorList()
        elseif item.view == "collections" then
            self:openCollectionList()
        end
    elseif item.type == "series" then
        self:openSeries(item.id, item.text)
    elseif item.type == "author" then
        self:openAuthor(item.id, item.text)
    elseif item.type == "collection" then
        self:openCollection(item.text, item.books)
    elseif item.type == "audiobook" then
        -- audiobooks are listed browse-only for now
        UIManager:show(InfoMessage:new{
            text = _("Audiobook – download not supported yet."),
            timeout = 2,
        })
    elseif item.type == "book" then
        -- Pass a zero-argument closure so the child calls the parent correctly
        local bookdetailswidget = BookDetailsWidget:new{
            book_id = item.id,
            onCloseParent = function()
                self:onClose()
            end,
        }
        UIManager:show(bookdetailswidget, "flashui")
    end
    return true
end

function AudiobookshelfBrowser:onLeftButtonTap()
    if self.level == "abs" then
        self:configAudiobookshelf()
    else
        self:ShowSearch()
    end
end

function AudiobookshelfBrowser:configAudiobookshelf()
    local hint_server = "Audiobookshelf Server Url"
    local text_server = self.abs_settings:readSetting("server", "")
    local hint_token = "Audiobookshelf API Token"
    local text_token = self.abs_settings:readSetting("token", "")
    local title = "Audiobookshelf Settings"
    self.settings_dialog = MultiInputDialog:new {
        title = title,
        fields = {
            {
                text = text_server,
                input_type = "string",
                hint = hint_server
            },
            {
                text = text_token,
                input_type = "string",
                hint = hint_token
            }
        },
        buttons = {
            {
                {
                    text = "Cancel",
                    id = "close",
                    callback = function()
                        self.settings_dialog:onClose()
                        UIManager:close(self.settings_dialog)
                    end
                },
                {
                    text = "Save",
                    callback = function()
                        local fields = self.settings_dialog:getFields()
                        logger.warn(fields)

                        self.abs_settings:saveSetting("server", fields[1])
                        self.abs_settings:saveSetting("token", fields[2])
                        self.abs_settings:flush()

                        self.settings_dialog:onClose()
                        UIManager:close(self.settings_dialog)

                        UIManager:show(InfoMessage:new{
                            text = "Settings saved",
                            timeout = 1
                        })
                    end
                }
            }
        }
    }
    UIManager:show(self.settings_dialog)
    self.settings_dialog:onShowKeyboard()
end

function AudiobookshelfBrowser:ShowSearch()
    self.search_dialog = InputDialog:new{
        title = "Search",
        input = self.search_value,
        buttons = {
            {
                {
                    text = "Cancel",
                    id = "close",
                    enabled = true,
                    callback = function()
                        self.search_dialog:onClose()
                        UIManager:close(self.search_dialog)
                    end
                },
                {
                    text = "Search",
                    enabled = true,
                    callback = function()
                        self.search_value = self.search_dialog:getInputText()
                        self:search()
                    end
                }
            }
        }
    }
    UIManager:show(self.search_dialog)
    self.search_dialog:onShowKeyboard()
end

function AudiobookshelfBrowser:search()
    if self.search_value then
        self.search_dialog:onClose()
        UIManager:close(self.search_dialog)
        if string.len(self.search_value) > 0 then
            self:loadLibrarySearch(self.search_value)
        end
    end
end

-- Reading progress ------------------------------------------------------------

-- Progress for every item the user has started, indexed for BrowseHelpers.
-- On failure the lists still load, just without read markers.
function AudiobookshelfBrowser:loadProgressIndex()
    local progress = AudiobookshelfApi:getAllMediaProgress()
    if not progress then
        logger.warn("AudiobookshelfBrowser: could not load reading progress; showing lists without read markers")
        return {}
    end
    return BrowseHelpers.indexProgress(progress)
end

-- Build book rows. `in_series` shows "[3] Title" using each item's series number.
function AudiobookshelfBrowser:bookRows(items, in_series)
    local progress = self:loadProgressIndex()
    local audio_label = _("audio")
    local tbl = {}
    for _i, item in ipairs(items) do
        table.insert(tbl, BrowseHelpers.bookRow(item, {
            progress = progress,
            in_series = in_series,
            sequence = in_series and BrowseHelpers.seriesSequence(item) or nil,
            audio_label = audio_label,
        }))
    end
    return tbl
end

-- Lists -------------------------------------------------------------------------

function AudiobookshelfBrowser:loadLibrarySearch(search)
    local libraryItems = AudiobookshelfApi:getSearchResults(self.library_id, search)
    if not libraryItems or not libraryItems.book then
        self:showError(_("Search failed. Check network and settings."))
        return
    end
    local items = {}
    for _, result in ipairs(libraryItems.book) do
        if result.libraryItem then
            table.insert(items, result.libraryItem)
        end
    end
    items = BrowseHelpers.browsableOnly(items)
    -- a second search from the results page replaces the results instead of stacking them
    self:showList("search", _("Search Results"), self:bookRows(items, false), self.level == "search")
end

-- The browse menu shown after picking a library.
function AudiobookshelfBrowser:openLibraryMenu()
    local tbl = {
        { text = _("All Books"), type = "view", view = "books" },
        { text = _("Series"), type = "view", view = "series" },
        { text = _("Authors"), type = "view", view = "authors" },
        { text = _("Collections"), type = "view", view = "collections" },
    }
    self:showList("library", self.library_name, tbl)
    return true
end

-- All books in the library (ebooks and audiobooks), A to Z by title.
function AudiobookshelfBrowser:openLibrary(id, name)
    local libraryItems = AudiobookshelfApi:getLibraryItems(id, { include_audio = true })
    if not libraryItems then
        self:showError(_("Could not load library. Check network and settings."))
        return false
    end
    self:showList("books", name, self:bookRows(BrowseHelpers.browsableOnly(libraryItems), false))
    return true
end

-- Series that contain at least one book, A to Z. The count is all books
-- (ebooks and audiobooks).
function AudiobookshelfBrowser:openSeriesList()
    local series_list = AudiobookshelfApi:getSeries(self.library_id)
    if not series_list then
        self:showError(_("Could not load series. Check network and settings."))
        return false
    end
    local tbl = {}
    for _, series in ipairs(series_list) do
        local book_count = #BrowseHelpers.browsableOnly(series.books)
        if book_count > 0 then
            table.insert(tbl, {
                id = series.id,
                text = series.name,
                mandatory = tostring(book_count),
                type = "series",
            })
        end
    end
    self:showList("series", self.library_name .. " - " .. _("Series"), tbl)
    return true
end

-- Books in one series, in series-number order (books without a number last).
function AudiobookshelfBrowser:openSeries(series_id, series_name)
    local filter = BrowseHelpers.makeFilter("series", series_id)
    local items = AudiobookshelfApi:getFilteredLibraryItems(self.library_id, filter, "sequence")
    if not items then
        self:showError(_("Could not load series. Check network and settings."))
        return false
    end
    self:showList("series_books", series_name, self:bookRows(BrowseHelpers.browsableOnly(items), true))
    return true
end

-- Authors with at least one book, A to Z by first name. The count is all books.
function AudiobookshelfBrowser:openAuthorList()
    local authors = AudiobookshelfApi:getAuthors(self.library_id)
    local items = authors and AudiobookshelfApi:getLibraryItems(self.library_id, { include_audio = true })
    if not authors or not items then
        self:showError(_("Could not load authors. Check network and settings."))
        return false
    end
    local counts = BrowseHelpers.countBooksPerAuthor(authors, BrowseHelpers.browsableOnly(items))
    local tbl = {}
    for _, author in ipairs(authors) do
        local n = counts[author.id] or 0
        if n > 0 then
            table.insert(tbl, {
                id = author.id,
                text = author.name,
                mandatory = tostring(n),
                type = "author",
            })
        end
    end
    self:showList("authors", self.library_name .. " - " .. _("Authors"), tbl)
    return true
end

-- Books by one author, A to Z by title.
function AudiobookshelfBrowser:openAuthor(author_id, author_name)
    local filter = BrowseHelpers.makeFilter("authors", author_id)
    local items = AudiobookshelfApi:getFilteredLibraryItems(self.library_id, filter, "media.metadata.title")
    if not items then
        self:showError(_("Could not load author. Check network and settings."))
        return false
    end
    self:showList("author_books", author_name, self:bookRows(BrowseHelpers.browsableOnly(items), false))
    return true
end

-- Collections with at least one book, A to Z. The count is all books.
function AudiobookshelfBrowser:openCollectionList()
    local collections = AudiobookshelfApi:getCollections(self.library_id)
    if not collections then
        self:showError(_("Could not load collections. Check network and settings."))
        return false
    end
    local tbl = {}
    for _, collection in ipairs(collections) do
        local books = BrowseHelpers.browsableOnly(collection.books)
        if #books > 0 then
            table.insert(tbl, {
                id = collection.id,
                text = collection.name,
                mandatory = tostring(#books),
                type = "collection",
                books = books,
            })
        end
    end
    BrowseHelpers.sortByName(tbl, "text")
    self:showList("collections", self.library_name .. " - " .. _("Collections"), tbl)
    return true
end

-- Books in one collection, in the order set in Audiobookshelf.
-- The books come with the collection list, so no extra request is needed.
function AudiobookshelfBrowser:openCollection(name, books)
    self:showList("collection_books", name, self:bookRows(books or {}, false))
    return true
end

return AudiobookshelfBrowser
