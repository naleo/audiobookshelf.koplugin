--[[
Pure helper functions for the library browser: no KOReader or network
dependencies, so they can be tested off-device (see spec/).

They turn Audiobookshelf API data into the rows shown in the browser:
  left  ("text")      : [series info] Title            (audiobooks: + " (audio, 412 MB)")
  right ("mandatory") : Author (read marker)
]]

local BrowseHelpers = {}

-- Checkmark shown for finished books. KOReader's own widgets use the same character.
BrowseHelpers.FINISHED_MARK = "\u{2713}"

local B64_CHARS = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"

--- Standard base64 encoding (with "=" padding). Plain arithmetic, so it works in
--- any Lua 5.1 / LuaJIT without extra libraries.
function BrowseHelpers.base64(str)
    local out = {}
    for i = 1, #str, 3 do
        local a, b, c = str:byte(i, i + 2)
        local n = a * 65536 + (b or 0) * 256 + (c or 0)
        local c1 = math.floor(n / 262144) % 64
        local c2 = math.floor(n / 4096) % 64
        local c3 = math.floor(n / 64) % 64
        local c4 = n % 64
        out[#out + 1] = B64_CHARS:sub(c1 + 1, c1 + 1)
        out[#out + 1] = B64_CHARS:sub(c2 + 1, c2 + 1)
        out[#out + 1] = b and B64_CHARS:sub(c3 + 1, c3 + 1) or "="
        out[#out + 1] = c and B64_CHARS:sub(c4 + 1, c4 + 1) or "="
    end
    return table.concat(out)
end

--- Percent-encode everything except RFC 3986 unreserved characters.
function BrowseHelpers.urlEncode(str)
    return (str:gsub("[^%w%-%._~]", function(ch)
        return string.format("%%%02X", ch:byte())
    end))
end

--- Build an Audiobookshelf items filter value, e.g. ("series", id) -> "series.<base64, url-encoded>".
--- The server base64-decodes the part after the dot.
function BrowseHelpers.makeFilter(group, value)
    return group .. "." .. BrowseHelpers.urlEncode(BrowseHelpers.base64(value))
end

--- True when a library item (minified or expanded) has a main ebook file.
--- Matches the plugin's existing "ebooks only" rule (ABS filter ebooks.ebook).
function BrowseHelpers.hasEbook(item)
    local media = type(item) == "table" and item.media
    if type(media) ~= "table" then return false end
    if type(media.ebookFormat) == "string" and media.ebookFormat ~= "" then return true end
    if type(media.ebookFile) == "table" then return true end
    return false
end

--- True when a library item has audio but no main ebook file ("audio-only").
--- Minified items carry numAudioFiles / numTracks; expanded items carry audioFiles.
function BrowseHelpers.isAudioOnly(item)
    if BrowseHelpers.hasEbook(item) then return false end
    local media = type(item) == "table" and item.media
    if type(media) ~= "table" then return false end
    if (tonumber(media.numAudioFiles) or 0) > 0 then return true end
    if (tonumber(media.numTracks) or 0) > 0 then return true end
    if type(media.audioFiles) == "table" and #media.audioFiles > 0 then return true end
    return false
end

--- True when an item is shown in the browser: it has an ebook, or it is an audiobook
--- (shown browse-only).
function BrowseHelpers.isBrowsable(item)
    return BrowseHelpers.hasEbook(item) or BrowseHelpers.isAudioOnly(item)
end

--- Keep only items the browser shows (ebooks and audiobooks), preserving order.
function BrowseHelpers.browsableOnly(items)
    local out = {}
    for _, item in ipairs(items or {}) do
        if BrowseHelpers.isBrowsable(item) then
            out[#out + 1] = item
        end
    end
    return out
end

--- Human-readable size in binary units, e.g. 412 MB or 1.4 GB. nil when unknown.
function BrowseHelpers.friendlySize(bytes)
    bytes = tonumber(bytes)
    if not bytes or bytes <= 0 then return nil end
    local kb, mb, gb = 1024, 1024 * 1024, 1024 * 1024 * 1024
    if bytes >= gb then
        return string.format("%.1f GB", bytes / gb)
    elseif bytes >= mb then
        return string.format("%d MB", math.floor(bytes / mb + 0.5))
    elseif bytes >= kb then
        return string.format("%d KB", math.floor(bytes / kb + 0.5))
    end
    return string.format("%d B", bytes)
end

--- Size of a library item in bytes (media.size, or the item's own size), or nil.
function BrowseHelpers.itemSize(item)
    if type(item) ~= "table" then return nil end
    local media = type(item.media) == "table" and item.media or {}
    return tonumber(media.size) or tonumber(item.size)
end

--- Index the /api/me/progress list by library item id and by book (media) id.
function BrowseHelpers.indexProgress(progress_list)
    local index = {}
    for _, entry in ipairs(progress_list or {}) do
        if type(entry) == "table" then
            if entry.libraryItemId then index["li:" .. entry.libraryItemId] = entry end
            if entry.mediaItemId then index["mi:" .. entry.mediaItemId] = entry end
        end
    end
    return index
end

--- Find the progress entry for a library item, or nil.
function BrowseHelpers.findProgress(index, item)
    if not index or type(item) ~= "table" then return nil end
    local found = item.id and index["li:" .. item.id]
    if not found and type(item.media) == "table" and item.media.id then
        found = index["mi:" .. item.media.id]
    end
    return found
end

--- Read marker for a progress entry: the checkmark when finished, "NN%" while
--- reading or listening, or nil when not started / unknown.
--- Ebooks use reading progress (ebookProgress); audiobooks use listening
--- progress (progress) when `audio` is true.
function BrowseHelpers.progressMarker(entry, audio)
    if type(entry) ~= "table" then return nil end
    if entry.isFinished then return BrowseHelpers.FINISHED_MARK end
    local p = tonumber(audio and entry.progress or entry.ebookProgress)
    if p and p > 0 then
        local pct = math.floor(p * 100)
        if pct < 1 then pct = 1 end
        if pct > 99 then pct = 99 end
        return pct .. "%"
    end
    return nil
end

--- Title of a library item, with a fallback so a row is never blank.
function BrowseHelpers.itemTitle(item)
    local meta = type(item) == "table" and type(item.media) == "table" and item.media.metadata
    local title = type(meta) == "table" and meta.title
    if type(title) ~= "string" or title == "" then return "?" end
    return title
end

--- Build one book row (ebook or browse-only audiobook).
--- opts.in_series : true inside a series view; then opts.sequence is shown as "[3] Title"
--- otherwise the item's seriesName ("Discworld #3, City Watch #1") is shown as "[...] Title"
--- opts.progress  : progress index from indexProgress()
--- opts.audio_label: translated word for "audio" (defaults to "audio")
function BrowseHelpers.bookRow(item, opts)
    opts = opts or {}
    local meta = (type(item.media) == "table" and type(item.media.metadata) == "table") and item.media.metadata or {}
    local title = BrowseHelpers.itemTitle(item)

    local prefix
    if opts.in_series then
        local seq = opts.sequence
        if seq ~= nil and tostring(seq) ~= "" then
            prefix = tostring(seq)
        end
    else
        local series_name = meta.seriesName
        if type(series_name) == "string" and series_name ~= "" then
            prefix = series_name
        end
    end
    local text = prefix and ("[" .. prefix .. "] " .. title) or title

    -- audiobooks are shown browse-only, marked "(audio, 412 MB)"
    local audio = BrowseHelpers.isAudioOnly(item)
    if audio then
        local size = BrowseHelpers.friendlySize(BrowseHelpers.itemSize(item))
        text = text .. " (" .. (opts.audio_label or "audio") .. (size and (", " .. size) or "") .. ")"
    end

    local author = type(meta.authorName) == "string" and meta.authorName or ""
    local marker = BrowseHelpers.progressMarker(BrowseHelpers.findProgress(opts.progress, item), audio)
    local right = author
    if marker then
        right = (author ~= "" and (author .. " ") or "") .. "(" .. marker .. ")"
    end

    return {
        id = item.id,
        text = text,
        mandatory = right ~= "" and right or nil,
        type = audio and "audiobook" or "book",
    }
end

--- Series number of an item inside a series view. With a series filter the server
--- adds media.metadata.series = { id, name, sequence }.
function BrowseHelpers.seriesSequence(item)
    local meta = type(item) == "table" and type(item.media) == "table" and item.media.metadata
    local series = type(meta) == "table" and meta.series
    if type(series) == "table" then
        if series.sequence ~= nil then return series.sequence end
        -- defensive: some responses use an array of series
        if type(series[1]) == "table" then return series[1].sequence end
    end
    return nil
end

--- Split an authorName string ("A, B") into a set of names.
local function author_name_set(author_name)
    local set = {}
    if type(author_name) ~= "string" then return set end
    for name in (author_name .. ", "):gmatch("(.-), ") do
        if name ~= "" then set[name] = true end
    end
    return set
end

--- Count books per author, using the library item list (authorName is "A, B").
--- Returns a table author_id -> count. Author names that themselves contain ", "
--- fall back to a plain substring match.
function BrowseHelpers.countBooksPerAuthor(authors, items)
    local name_sets = {}
    for i, item in ipairs(items or {}) do
        local meta = type(item.media) == "table" and item.media.metadata or {}
        name_sets[i] = { set = author_name_set(meta.authorName), raw = meta.authorName or "" }
    end
    local counts = {}
    for _, author in ipairs(authors or {}) do
        local n = 0
        local name = author.name
        if type(name) == "string" and name ~= "" then
            local has_comma = name:find(", ", 1, true) ~= nil
            for _, entry in ipairs(name_sets) do
                if entry.set[name] or (has_comma and entry.raw:find(name, 1, true)) then
                    n = n + 1
                end
            end
        end
        counts[author.id] = n
    end
    return counts
end

--- Case-insensitive sort by a string field, in place. Returns the list.
function BrowseHelpers.sortByName(list, field)
    field = field or "name"
    table.sort(list, function(a, b)
        local x = type(a[field]) == "string" and a[field]:lower() or ""
        local y = type(b[field]) == "string" and b[field]:lower() or ""
        if x == y then
            return tostring(a.id or "") < tostring(b.id or "")
        end
        return x < y
    end)
    return list
end

return BrowseHelpers
