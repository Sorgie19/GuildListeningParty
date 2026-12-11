-- Guild Listening Party: pure helper functions. Nothing in this file touches
-- the WoW API, so all of it is exercised directly by the offline test suite.

local _, ns = ...

local Util = {}
ns.Util = Util

local floor = math.floor
local format = string.format

function Util.Clamp(value, low, high)
    if value < low then
        return low
    elseif value > high then
        return high
    end
    return value
end

--- True for finite, non-NaN numbers.
function Util.IsFiniteNumber(value)
    return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

--- True for finite integers >= 0.
function Util.IsCount(value)
    return Util.IsFiniteNumber(value) and value >= 0 and value == floor(value)
end

function Util.Trim(text)
    return (text:gsub("^%s+", ""):gsub("%s+$", ""))
end

--- Index of `value` in the array `list`, or nil.
function Util.IndexOf(list, value)
    for index = 1, #list do
        if list[index] == value then
            return index
        end
    end
    return nil
end

--- Appends to a bounded array, dropping the oldest entries beyond `limit`.
function Util.PushBounded(list, value, limit)
    list[#list + 1] = value
    while #list > limit do
        table.remove(list, 1)
    end
end

-------------------------------------------------------------------------------
-- Versions
-------------------------------------------------------------------------------

-- Pre-release stages in the order they are superseded. A version without a
-- suffix is a full release and ranks above all of them.
local VERSION_STAGES = { alpha = 1, beta = 2, rc = 3 }
local VERSION_RELEASE = 4

--- Parses an addon version such as "1.2.3", "0.1.2-beta" or "1.0.0-rc.2".
--- Returns { major, minor, patch, stage, stageNumber }, or nil for anything
--- else. Version strings also arrive from other players, so the accepted
--- shape is deliberately narrow.
function Util.ParseVersion(text)
    if type(text) ~= "string" or #text > ns.Constants.VERSION_MAX_LENGTH then
        return nil
    end
    local major, minor, patch, rest = text:match("^(%d%d?%d?)%.(%d%d?%d?)%.(%d%d?%d?)(.*)$")
    if not major then
        return nil
    end
    local stage, stageNumber = VERSION_RELEASE, 0
    if rest ~= "" then
        local name, number = rest:match("^%-(%a+)%.?(%d?%d?%d?)$")
        stage = name and VERSION_STAGES[name:lower()]
        if not stage then
            return nil
        end
        stageNumber = tonumber(number) or 0
    end
    return { tonumber(major), tonumber(minor), tonumber(patch), stage, stageNumber }
end

--- Compares two version strings. Returns -1, 0 or 1 when `a` is older than,
--- the same as or newer than `b`, and nil when either one cannot be parsed.
function Util.CompareVersions(a, b)
    local left, right = Util.ParseVersion(a), Util.ParseVersion(b)
    if not left or not right then
        return nil
    end
    for index = 1, #left do
        if left[index] ~= right[index] then
            return left[index] < right[index] and -1 or 1
        end
    end
    return 0
end

-------------------------------------------------------------------------------
-- Player names
--
-- The game writes one character several ways. On clients with per-realm
-- names: "Name" or "Name-Realm". On clients with surnames (World of
-- Warcraft: Forever): "First Surname" in chat senders, "First-Surname" in
-- links, and two separate values from the unit functions. All of them
-- become one identity key, "Name-Suffix".
-------------------------------------------------------------------------------

--- Splits a full player name into its first name and its suffix (nil when
--- absent). A first name contains neither "-" nor a space, so the first one
--- found is the separator.
function Util.SplitName(fullName)
    if type(fullName) ~= "string" or fullName == "" then
        return nil, nil
    end
    local name, suffix = fullName:match("^([^%-%s]+)[%-%s](.+)$")
    if name then
        return name, suffix
    end
    return fullName, nil
end

--- Normalises a realm or surname for use in identity keys: the client
--- reports realms both with and without spaces depending on the API.
function Util.NormalizeSuffix(suffix)
    if type(suffix) ~= "string" then
        return nil
    end
    suffix = suffix:gsub("[%s%-']", "")
    if suffix == "" then
        return nil
    end
    return suffix
end

--- Builds the identity key for a player: "Name-Suffix" when a realm or
--- surname is known (falling back to `homeRealm`), otherwise just "Name".
function Util.PlayerKey(name, suffix, homeRealm)
    if type(name) ~= "string" or name == "" then
        return nil
    end
    local baseName, embedded = Util.SplitName(name)
    suffix = Util.NormalizeSuffix(embedded or suffix) or Util.NormalizeSuffix(homeRealm)
    if suffix then
        return baseName .. "-" .. suffix
    end
    return baseName
end

--- Display name for a key. With `surnames` the suffix is a surname and is
--- always shown ("First Surname"); otherwise it is a realm, hidden when it is
--- the home realm.
function Util.DisplayName(key, homeRealm, surnames)
    local name, suffix = Util.SplitName(key)
    if not name then
        return "?"
    end
    if surnames then
        return suffix and (name .. " " .. suffix) or name
    end
    if suffix and suffix ~= Util.NormalizeSuffix(homeRealm) then
        return name .. "-" .. suffix
    end
    return name
end

--- Case-folded form of a key, for comparing names a person typed.
function Util.FoldKey(key)
    if type(key) ~= "string" then
        return nil
    end
    return key:lower()
end

--- Describes how a name is laid out without revealing it: every run of name
--- characters becomes "w", so "Jaina Proudmoore" is "w w". Diagnostics only.
function Util.NameShape(name)
    if type(name) ~= "string" then
        return type(name)
    end
    if name == "" then
        return "empty"
    end
    return (name:gsub("[^%s%-]+", "w"))
end

-------------------------------------------------------------------------------
-- Text
-------------------------------------------------------------------------------

--- "3:07" for 187 seconds; "1:02:05" from one hour up.
function Util.FormatDuration(seconds)
    if not Util.IsFiniteNumber(seconds) or seconds < 0 then
        seconds = 0
    end
    seconds = floor(seconds)
    local hours = floor(seconds / 3600)
    local minutes = floor(seconds % 3600 / 60)
    local rest = seconds % 60
    if hours > 0 then
        return format("%d:%02d:%02d", hours, minutes, rest)
    end
    return format("%d:%02d", minutes, rest)
end

--- Seconds from "187", "3:07" or "1:02:05"; nil for anything else.
function Util.ParseDuration(text)
    if type(text) ~= "string" then
        return nil
    end
    text = Util.Trim(text)
    if #text > 9 then
        return nil
    end
    if text:match("^%d+$") then
        return tonumber(text)
    end
    local hours, minutes, seconds = text:match("^(%d+):(%d%d):(%d%d)$")
    if not hours then
        hours, minutes, seconds = "0", text:match("^(%d+):(%d%d)$")
    end
    if not minutes then
        return nil
    end
    hours, minutes, seconds = tonumber(hours), tonumber(minutes), tonumber(seconds)
    if seconds >= 60 or (hours > 0 and minutes >= 60) then
        return nil
    end
    return hours * 3600 + minutes * 60 + seconds
end

--- Seconds from a time as a link writes it with letters: "1h2m3s", "12m34s",
--- "90s", "2m"; nil for anything else.
local function parseUnits(text)
    local rest, total, any = text:lower(), 0, false
    for _, unit in ipairs({ { "h", 3600 }, { "m", 60 }, { "s", 1 } }) do
        local digits, after = rest:match("^(%d+)" .. unit[1] .. "(.*)$")
        if digits then
            total = total + tonumber(digits) * unit[2]
            rest, any = after, true
        end
    end
    if not any or rest ~= "" then
        return nil
    end
    return total
end

--- Where a pasted link says to begin, in whole seconds, or nil when it names
--- no time (or the very start, or one no song is long enough for). YouTube
--- writes "?t=754", "&t=12m34s" or "start=754"; SoundCloud "#t=12:34".
--- Only the text is read: nothing is looked up.
function Util.LinkStart(text)
    if type(text) ~= "string" then
        return nil
    end
    local value
    for _, name in ipairs({ "t", "start", "time_continue" }) do
        value = text:match("[?&#]" .. name .. "=([%w:%.]+)")
        if value then
            break
        end
    end
    if not value or #value > 12 then
        return nil
    end
    -- "754", "12:34", "1:02:03", a fraction of a second ("754.5"), or units.
    local seconds = Util.ParseDuration(value) or tonumber(value:match("^(%d+)%.%d+$")) or parseUnits(value)
    if not seconds or seconds < 1 or seconds >= ns.Constants.MAX_DURATION then
        return nil
    end
    return floor(seconds)
end

--- Removes characters that could break chat output or the wire format from
--- text that originated outside the addon.
function Util.SanitizeText(text, maxLength)
    if type(text) ~= "string" then
        return ""
    end
    text = text:gsub("[%c|;]", "")
    if maxLength and #text > maxLength then
        text = text:sub(1, maxLength)
    end
    return text
end

--- How many characters a UTF-8 text has (continuation bytes are not
--- counted).
function Util.CountChars(text)
    local _, continuation = text:gsub("[\128-\191]", "")
    return #text - continuation
end

--- A station name as it may be sent and shown: no control characters, no
--- field separator, no UI escapes, no space at either end, and cut to
--- `maxChars` characters and `maxBytes` bytes without splitting one. Returns
--- "" for anything that leaves nothing.
function Util.CleanName(text, maxChars, maxBytes)
    if type(text) ~= "string" then
        return ""
    end
    text = Util.Trim((text:gsub("[%c|;]", "")))
    local out, chars, position = {}, 0, 1
    while position <= #text and chars < maxChars do
        local lead = text:byte(position)
        local size = lead >= 240 and 4 or lead >= 224 and 3 or lead >= 192 and 2 or 1
        if position - 1 + size > maxBytes then
            break
        end
        out[#out + 1] = text:sub(position, position + size - 1)
        chars = chars + 1
        position = position + size
    end
    return Util.Trim(table.concat(out))
end

local BASE64 = {}
do
    local alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
    for index = 1, #alphabet do
        BASE64[alphabet:byte(index)] = index - 1
    end
end
local PAD = 61 -- "="

--- The bytes a standard, padded base64 text stands for, or nil when the
--- text is not base64. Plain arithmetic: the result is data, never code.
function Util.DecodeBase64(text)
    if type(text) ~= "string" or #text % 4 ~= 0 then
        return nil
    end
    local out = {}
    local length = #text
    for position = 1, length, 4 do
        local a, b, c, d = text:byte(position, position + 3)
        local first, second, third, fourth = BASE64[a], BASE64[b], BASE64[c], BASE64[d]
        local lastGroup = position + 3 == length
        if not first or not second then
            return nil
        end
        if c == PAD then
            if not lastGroup or d ~= PAD then
                return nil
            end
            out[#out + 1] = string.char(first * 4 + floor(second / 16))
        elseif d == PAD then
            if not lastGroup or not third then
                return nil
            end
            local value = first * 4096 + second * 64 + third
            out[#out + 1] = string.char(floor(value / 1024), floor(value / 4) % 256)
        else
            if not third or not fourth then
                return nil
            end
            local value = ((first * 64 + second) * 64 + third) * 64 + fourth
            out[#out + 1] = string.char(floor(value / 65536), floor(value / 256) % 256, value % 256)
        end
    end
    return table.concat(out)
end

--- True when `text` holds only digits (and at least one, at most `maxDigits`).
function Util.IsDigits(text, maxDigits)
    return type(text) == "string" and #text >= 1 and #text <= (maxDigits or 10) and text:find("^%d+$") ~= nil
end

-------------------------------------------------------------------------------
-- YouTube videos (docs/YOUTUBE.md, section 2)
-------------------------------------------------------------------------------

-- Each character of a video's id is worth its place in this line.
local VIDEO_ALPHABET = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_"

--- True for a YouTube video's id: eleven characters of its alphabet.
function Util.IsVideoId(text)
    return type(text) == "string" and #text == 11 and text:find("[^A-Za-z0-9_%-]") == nil
end

--- The song number of the YouTube video `video`: the same on every copy
--- and in the companion app. Nil for what is no video's id.
function Util.YouTubeNumber(video)
    if not Util.IsVideoId(video) then
        return nil
    end
    local prime = ns.Constants.YOUTUBE_PRIME
    local h = 0
    for index = 1, #video do
        local value = VIDEO_ALPHABET:find(video:sub(index, index), 1, true) - 1
        h = (h * 64 + value) % prime
    end
    return ns.Constants.YOUTUBE_BASE + h
end
