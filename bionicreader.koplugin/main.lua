local DataStorage = require("datastorage")
local DocSettings = require("docsettings")
local Event = require("ui/event")
local InfoMessage = require("ui/widget/infomessage")
local ReaderUI = require("apps/reader/readerui")
local UIManager = require("ui/uimanager")
local WidgetContainer = require("ui/widget/container/widgetcontainer")
local bit = require("bit")
local lfs = require("libs/libkoreader-lfs")
local util = require("util")
local _ = require("gettext")

local BionicReader = WidgetContainer:extend{
    name = "bionicreader",
    is_doc_only = true,
}

function BionicReader:init()
    self.ui.menu:registerToMainMenu(self)
end

local function bionicizeWord(word)
    local chars = {}
    for uchar in word:gmatch("([%z\1-\127\194-\244][\128-\191]*)") do
        chars[#chars + 1] = uchar
    end
    local len = #chars
    if len == 0 then
        return word
    end
    local split = math.max(1, math.ceil(len * 0.45))
    return "<b>" .. table.concat(chars, "", 1, split) .. "</b>" .. table.concat(chars, "", split + 1)
end

local function bionicizeTextNode(text)
    local out = {}
    local pos = 1
    while pos <= #text do
        local ent_start, ent_end = text:find("&[#%a%d]+;", pos)
        local chunk = ent_start and text:sub(pos, ent_start - 1) or text:sub(pos)
        chunk = chunk:gsub("([%a\194-\244][\128-\191%a]*)", bionicizeWord)
        out[#out + 1] = chunk
        if ent_start then
            out[#out + 1] = text:sub(ent_start, ent_end)
            pos = ent_end + 1
        else
            break
        end
    end
    return table.concat(out)
end

local function bionicizeHtml(html)
    local body_start, body_open_end = html:find("<body[^>]*>")
    local body_close_start = html:find("</body>")
    if not body_start or not body_close_start then
        return html
    end

    local head_part = html:sub(1, body_open_end)
    local body_content = html:sub(body_open_end + 1, body_close_start - 1)
    local tail_part = html:sub(body_close_start)

    local processed = {}
    local pos = 1
    local in_skip_tag = false

    while pos <= #body_content do
        local tag_start, tag_end = body_content:find("<[^>]+>", pos)
        local text_segment = tag_start and body_content:sub(pos, tag_start - 1) or body_content:sub(pos)

        if #text_segment > 0 then
            if in_skip_tag then
                processed[#processed + 1] = text_segment
            else
                processed[#processed + 1] = bionicizeTextNode(text_segment)
            end
        end

        if tag_start then
            local tag = body_content:sub(tag_start, tag_end)
            local lower_tag = tag:lower()
            if lower_tag:match("^<script") or lower_tag:match("^<style") or lower_tag:match("^<pre") or lower_tag:match("^<code") then
                in_skip_tag = true
            elseif lower_tag:match("^</script") or lower_tag:match("^</style") or lower_tag:match("^</pre") or lower_tag:match("^</code") then
                in_skip_tag = false
            end
            processed[#processed + 1] = tag
            pos = tag_end + 1
        else
            break
        end
    end

    return head_part .. table.concat(processed) .. tail_part
end

local function u16(n)
    return string.char(n % 256, math.floor(n / 256) % 256)
end

local function u32(n)
    return string.char(
        n % 256,
        math.floor(n / 256) % 256,
        math.floor(n / 65536) % 256,
        math.floor(n / 16777216) % 256
    )
end

local crc_table = {}
for i = 0, 255 do
    local c = i
    for _ = 1, 8 do
        if bit.band(c, 1) ~= 0 then
            c = bit.bxor(bit.rshift(c, 1), 0xEDB88320)
        else
            c = bit.rshift(c, 1)
        end
    end
    crc_table[i] = c
end

local function crc32(data)
    local c = 0xFFFFFFFF
    for i = 1, #data do
        local idx = bit.band(bit.bxor(c, data:byte(i)), 0xFF)
        c = bit.bxor(bit.rshift(c, 8), crc_table[idx])
    end
    c = bit.bnot(c)
    if c < 0 then
        c = c + 4294967296
    end
    return c
end

local function collectFiles(dir, prefix, list)
    for entry in lfs.dir(dir) do
        if entry ~= "." and entry ~= ".." then
            local full_path = dir .. "/" .. entry
            local rel_path = prefix ~= "" and (prefix .. "/" .. entry) or entry
            local attr = lfs.attributes(full_path)
            if attr then
                if attr.mode == "directory" then
                    collectFiles(full_path, rel_path, list)
                elseif attr.mode == "file" and rel_path ~= "mimetype" then
                    list[#list + 1] = { full = full_path, rel = rel_path }
                end
            end
        end
    end
end

local function packEpubPureLua(work_dir, out_epub)
    local out = io.open(out_epub, "wb")
    if not out then
        return false
    end

    local central_dir = {}
    local offset = 0

    local function writeEntry(name, raw_data)
        local crc = crc32(raw_data)
        local len = #raw_data

        local local_header = "PK\003\004"
            .. u16(20)
            .. u16(0)
            .. u16(0)
            .. u16(0) .. u16(0)
            .. u32(crc)
            .. u32(len)
            .. u32(len)
            .. u16(#name)
            .. u16(0)
            .. name

        out:write(local_header)
        out:write(raw_data)

        central_dir[#central_dir + 1] = "PK\001\002"
            .. u16(20) .. u16(20)
            .. u16(0)
            .. u16(0)
            .. u16(0) .. u16(0)
            .. u32(crc)
            .. u32(len)
            .. u32(len)
            .. u16(#name)
            .. u16(0) .. u16(0) .. u16(0) .. u16(0)
            .. u32(0)
            .. u32(offset)
            .. name

        offset = offset + #local_header + len
    end

    local mimetype_path = work_dir .. "/mimetype"
    if util.fileExists(mimetype_path) then
        writeEntry("mimetype", "application/epub+zip")
    end

    local files = {}
    collectFiles(work_dir, "", files)
    for _, item in ipairs(files) do
        local f = io.open(item.full, "rb")
        if f then
            local data = f:read("*a")
            f:close()
            writeEntry(item.rel, data)
        end
    end

    local cd_blob = table.concat(central_dir)
    out:write(cd_blob)
    out:write(
        "PK\005\006"
        .. u16(0) .. u16(0)
        .. u16(#central_dir) .. u16(#central_dir)
        .. u32(#cd_blob)
        .. u32(offset)
        .. u16(0)
    )
    out:close()
    return util.fileExists(out_epub)
end

function BionicReader:capturePosition()
    local state = {}
    pcall(function()
        self.ui:saveSettings()
        if self.ui.doc_settings then
            state.percent = self.ui.doc_settings:readSetting("percent_finished")
            local xp = self.ui.doc_settings:readSetting("last_xpointer")
            if type(xp) == "string" then
                state.xpointer = xp:gsub("%.[^./]+$", "")
            end
        end
    end)
    return state
end

function BionicReader:syncPosition(out_epub, state)
    if not state then
        return
    end
    pcall(function()
        local doc_settings = DocSettings:open(out_epub)
        if state.percent then
            doc_settings:saveSetting("percent_finished", state.percent)
        end
        if state.xpointer then
            doc_settings:saveSetting("last_xpointer", state.xpointer)
        end
        doc_settings:flush()
    end)
end

function BionicReader:convertAndOpen()
    local src_path = self.ui.document and self.ui.document.file
    if not src_path then
        return
    end

    local pos_state = self:capturePosition()

    local cache_dir = DataStorage:getDataDir() .. "/cache/bionicreader"
    util.makePath(cache_dir)

    local filename = src_path:match("([^/\\]+)$") or "book"
    local basename = filename:gsub("%.kepub%.epub$", ""):gsub("%.epub$", "")
    if basename:match("_bionic$") then
        UIManager:show(InfoMessage:new{
            text = _("This book is already in Bionic format."),
            timeout = 2,
        })
        return
    end

    local out_epub = string.format("%s/%s_bionic.epub", cache_dir, basename)
    local work_dir = string.format("%s/tmp_%d", cache_dir, os.time())

    UIManager:show(InfoMessage:new{
        text = _("Generating Bionic EPUB…"),
        timeout = 1,
    })

    UIManager:scheduleIn(0.1, function()
        local ok, err = pcall(function()
            os.execute(string.format('rm -rf "%s" && mkdir -p "%s"', work_dir, work_dir))
            local unzip_ok = os.execute(string.format('unzip -qq "%s" -d "%s"', src_path, work_dir))
            if not unzip_ok or unzip_ok == false or (type(unzip_ok) == "number" and unzip_ok ~= 0) then
                error("Failed to extract EPUB archive.")
            end

            local find_cmd = string.format('find "%s" -type f \\( -iname "*.xhtml" -o -iname "*.html" -o -iname "*.htm" \\)', work_dir)
            local p = io.popen(find_cmd)
            if p then
                for filepath in p:lines() do
                    local f = io.open(filepath, "rb")
                    if f then
                        local content = f:read("*a")
                        f:close()
                        local updated = bionicizeHtml(content)
                        local wf = io.open(filepath, "wb")
                        if wf then
                            wf:write(updated)
                            wf:close()
                        end
                    end
                end
                p:close()
            end

            os.remove(out_epub)
            if not packEpubPureLua(work_dir, out_epub) then
                error("Failed to repack Bionic EPUB.")
            end
        end)

        os.execute(string.format('rm -rf "%s"', work_dir))

        if ok and util.fileExists(out_epub) then
            self:syncPosition(out_epub, pos_state)
            ReaderUI:showReader(out_epub)
            if pos_state.percent and pos_state.percent > 0 then
                UIManager:scheduleIn(0.4, function()
                    pcall(function()
                        if ReaderUI.instance then
                            ReaderUI.instance:handleEvent(Event:new("GotoPercent", pos_state.percent * 100))
                        end
                    end)
                end)
            end
        else
            UIManager:show(InfoMessage:new{
                text = _("Bionic Reader error: ") .. tostring(err or "unknown error"),
                timeout = 5,
            })
        end
    end)
end

function BionicReader:addToMainMenu(menu_items)
    menu_items.bionic_reader = {
        text = _("Convert & Open Bionic EPUB"),
        sorting_hint = "typeset",
        callback = function()
            self:convertAndOpen()
        end,
    }
end

return BionicReader
