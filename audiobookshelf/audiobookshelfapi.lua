local config = require("audiobookshelf_config")
local T = require("ffi/util").template
local JSON = require("json")
local http = require("socket.http")
local ltn12 = require("ltn12")
local socketutil = require("socketutil")
local socket = require("socket")
local logger = require("logger")
local RenderImage = require("ui/renderimage")
local util = require("util")
local LuaSettings = require("luasettings")

local VERSION = require("audiobookshelf_version")

local config_file = string.gsub(debug.getinfo(1).source, "^@(.+/)[^/]+$", "%1") .. "/../audiobookshelf_config.lua"
local AudiobookshelfApi = {
    abs_settings = LuaSettings:open(config_file)
}

function AudiobookshelfApi:getLibraries()
    local sink = {}
    local request = {
        url = self.abs_settings:readSetting("server") .. "/api/libraries",
        method = "GET",
        headers = {
            ["Authorization"] = "Bearer " .. self.abs_settings:readSetting("token"),
            ["User-Agent"] = T("audiobookshelf.koplugin/%1", table.concat(VERSION, ".")),
        },
        sink = ltn12.sink.table(sink),
    }
    socketutil:set_timeout()
    local ok, code, _, status = pcall(function() return socket.skip(1, http.request(request)) end)
    local response = table.concat(sink)
    socketutil:reset_timeout()
    if not ok then
        logger.warn("AudiobookshelfApi: http request failed in getLibraries:", code)
        return nil
    end
    if code == 200 and response ~= "" then
        local _, result = pcall(JSON.decode, response)
        return result.libraries
    end
    logger.warn("AudiobookshelfApi: cannot get libraries", status or code)
    logger.warn("AudiobookshelfApi: error:", response)
    return nil
end

-- opts.include_audio: also return items without an ebook (audiobooks); the
-- caller decides what to show.
function AudiobookshelfApi:getLibraryItems(id, opts)
    local sink = {}
    -- this is "ebooks" base64 encoded, and the URL encoded, to only return library items with ebooks
    local filters = (opts and opts.include_audio) and "" or ("filter=ebooks." .. "ZWJvb2s%3D&")
    local request = {
        url = self.abs_settings:readSetting("server") .. "/api/libraries/" .. id .. "/items?" .. filters .. "sort=media.metadata.title&limit=0",
        method = "GET",
        headers = {
            ["Authorization"] = "Bearer " .. self.abs_settings:readSetting("token"),
            ["User-Agent"] = T("audiobookshelf.koplugin/%1", table.concat(VERSION, ".")),
        },
        sink = ltn12.sink.table(sink),
    }
    socketutil:set_timeout()
    local ok, code, _, status = pcall(function() return socket.skip(1, http.request(request)) end)
    local response = table.concat(sink)
    socketutil:reset_timeout()
    if not ok then
        logger.warn("AudiobookshelfApi: http request failed in getLibraryItems:", code)
        return nil
    end
    if code == 200 and response ~= "" then
        local _, result = pcall(JSON.decode, response, JSON.decode.simple)
        return result.results
    end
    logger.warn("AudiobookshelfApi: cannot get library items for library", id ,status or code)
    logger.warn("AudiobookshelfApi: error:", response)
    return nil
end

function AudiobookshelfApi:getLibraryItem(id)
    local sink = {}
    local request = {
        url = self.abs_settings:readSetting("server") .. "/api/items/" .. id .. "?expanded=1",
        method = "GET",
        headers = {
            ["Authorization"] = "Bearer " .. self.abs_settings:readSetting("token"),
            ["User-Agent"] = T("audiobookshelf.koplugin/%1", table.concat(VERSION, ".")),
        },
        sink = ltn12.sink.table(sink),
    }
    socketutil:set_timeout()
    local ok, code, _, status = pcall(function() return socket.skip(1, http.request(request)) end)
    local response = table.concat(sink)
    socketutil:reset_timeout()
    if not ok then
        logger.warn("AudiobookshelfApi: http request failed in getLibraryItem:", code)
        return nil
    end
    if code == 200 and response ~= "" then
        local _, result = pcall(JSON.decode, response, JSON.decode.simple)
        return result
    end
    logger.warn("AudiobookshelfApi: cannot get library item", id ,status or code)
    logger.warn("AudiobookshelfApi: error:", response)
    return nil
end

function AudiobookshelfApi:downloadFile(id, ino, filename, local_path)
    socketutil:set_timeout(socketutil.FILE_BLOCK_TIMEOUT, socketutil.FILE_TOTAL_TIMEOUT)
    local outfile, err = io.open(local_path .. "/" .. filename, "w")
    if not outfile then
        logger.warn("AudiobookshelfApi: cannot open local file for writing:", local_path .. "/" .. filename, err)
        socketutil:reset_timeout()
        return nil
    end
    local request = {
        url = self.abs_settings:readSetting("server") .. "/api/items/" .. id .. "/file/" .. ino .. "/download",
        method = "GET",
        headers = {
            ["Authorization"] = "Bearer " .. self.abs_settings:readSetting("token"),
            ["User-Agent"] = T("audiobookshelf.koplugin/%1", table.concat(VERSION, ".")),
        },
        sink = ltn12.sink.file(outfile),
    }
    local ok, code, _, status = pcall(function() return socket.skip(1, http.request(request)) end)
    socketutil:reset_timeout()
    if not ok or code ~= 200 then
        logger.warn("AudiobookshelfApi: cannot download file:", id , ino, status or code)
    end
    return code
end

function AudiobookshelfApi:getLibraryItemCover(id)
    local sink = {}
    local request = {
        url = self.abs_settings:readSetting("server") .. "/api/items/" .. id .. "/cover?format=webp",
        method = "GET",
        headers = {
            ["Authorization"] = "Bearer " .. self.abs_settings:readSetting("token"),
            ["User-Agent"] = T("audiobookshelf.koplugin/%1", table.concat(VERSION, ".")),
        },
        sink = ltn12.sink.table(sink),
    }
    socketutil:set_timeout()
    local ok, code, _, status = pcall(function() return socket.skip(1, http.request(request)) end)
    local response = table.concat(sink)
    socketutil:reset_timeout()
    if not ok then
        logger.warn("AudiobookshelfApi: http request failed in getLibraryItemCover:", code)
        return nil
    end
    if code == 200 and response ~= "" then
        local result = RenderImage:renderImageData(response, #response)
        return result
    end
    logger.warn("AudiobookshelfApi: cannot get library item cover", id ,status or code)
    logger.warn("AudiobookshelfApi: error:", response)
    return nil
end

function AudiobookshelfApi:getSearchResults(id, search_query)
    local sink = {}
    local url_encoded_search_string = util.urlEncode(search_query)
    -- this is "ebooks" base64 encoded, and the URL encoded, to only return library items with ebooks
    local filters = "ebooks." .. "ZWJvb2s%3D"
    local request = {
        url = self.abs_settings:readSetting("server") .. "/api/libraries/" .. id .. "/search?q=" .. url_encoded_search_string .. "&filter=" .. filters,
        method = "GET",
        headers = {
            ["Authorization"] = "Bearer " .. self.abs_settings:readSetting("token"),
            ["User-Agent"] = T("audiobookshelf.koplugin/%1", table.concat(VERSION, ".")),
        },
        sink = ltn12.sink.table(sink),
    }
    socketutil:set_timeout()
    local ok, code, _, status = pcall(function() return socket.skip(1, http.request(request)) end)
    local response = table.concat(sink)
    socketutil:reset_timeout()
    if not ok then
        logger.warn("AudiobookshelfApi: http request failed in getSearchResults:", code)
        return nil
    end
    if code == 200 and response ~= "" then
        local _, result = pcall(JSON.decode, response, JSON.decode.simple)
        return result
    end
    logger.warn("AudiobookshelfApi: cannot search library", id ,search_query, status or code)
    logger.warn("AudiobookshelfApi: error:", response)
    return nil
end

-- Shared GET helper for the browse views below. Returns the decoded JSON table,
-- or nil on any failure (the reason is logged with `context`).
function AudiobookshelfApi:getJson(path, context)
    local sink = {}
    local request = {
        url = self.abs_settings:readSetting("server") .. path,
        method = "GET",
        headers = {
            ["Authorization"] = "Bearer " .. self.abs_settings:readSetting("token"),
            ["User-Agent"] = T("audiobookshelf.koplugin/%1", table.concat(VERSION, ".")),
        },
        sink = ltn12.sink.table(sink),
    }
    socketutil:set_timeout()
    local ok, code, _, status = pcall(function() return socket.skip(1, http.request(request)) end)
    local response = table.concat(sink)
    socketutil:reset_timeout()
    if not ok then
        logger.warn("AudiobookshelfApi: http request failed in", context, code)
        return nil
    end
    if code == 200 and response ~= "" then
        local decoded, result = pcall(JSON.decode, response, JSON.decode.simple)
        if decoded and type(result) == "table" then
            return result
        end
        logger.warn("AudiobookshelfApi: could not decode response in", context)
        return nil
    end
    logger.warn("AudiobookshelfApi: request failed in", context, status or code)
    logger.warn("AudiobookshelfApi: error:", response)
    return nil
end

-- Library items matching one server-side filter, e.g. "series.<base64>" or
-- "authors.<base64>" (see BrowseHelpers.makeFilter). The server accepts only one
-- filter per request, so the caller decides which items to show.
function AudiobookshelfApi:getFilteredLibraryItems(id, filter, sort)
    local path = "/api/libraries/" .. id .. "/items?filter=" .. filter
        .. "&sort=" .. (sort or "media.metadata.title") .. "&limit=0"
    local result = self:getJson(path, "getFilteredLibraryItems")
    return result and result.results
end

-- All series in a library, sorted by name. Each series includes its books.
-- Paged, because this endpoint returns nothing when limit=0.
function AudiobookshelfApi:getSeries(id)
    local all, page, limit = {}, 0, 100
    while true do
        local result = self:getJson("/api/libraries/" .. id .. "/series?sort=name&limit=" .. limit .. "&page=" .. page, "getSeries")
        if not result or type(result.results) ~= "table" then
            return nil
        end
        for _, series in ipairs(result.results) do
            table.insert(all, series)
        end
        local total = tonumber(result.total) or 0
        if #result.results < limit or #all >= total then
            break
        end
        page = page + 1
    end
    return all
end

-- All collections in a library. Each collection includes its books, in the
-- order set in Audiobookshelf.
function AudiobookshelfApi:getCollections(id)
    local result = self:getJson("/api/libraries/" .. id .. "/collections", "getCollections")
    return result and result.results
end

-- All authors in a library, sorted by name.
function AudiobookshelfApi:getAuthors(id)
    local result = self:getJson("/api/libraries/" .. id .. "/authors?sort=name", "getAuthors")
    return result and (result.authors or result.results)
end

-- The current user's progress for every item they have started.
function AudiobookshelfApi:getAllMediaProgress()
    local result = self:getJson("/api/me/progress", "getAllMediaProgress")
    return result and result.mediaProgress
end

return AudiobookshelfApi
