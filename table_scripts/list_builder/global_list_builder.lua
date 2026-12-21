
-- ============================================================
-- LIST BUILDER  (HF LIST BUILDER)  -- TEST BUILD
-- Paste an export from the official Halo Flashpoint list builder and the
-- mod loads the team onto the player's Character Trays.
--   Phase 1: models (one per Character Tray) + Special Orders.
--   Weapons, Extra Weapons and Extra Items are read but not spawned yet;
--   weapon lines are used to pick the right model card variant.
-- ============================================================

local HF_LB_DB_GUID = "7de691"

-- Tray grid per seat colour. cols = column X positions (column 1, 2, 3),
-- rows = row Z positions (row 1 = top row as the player sees it, row 2,
-- row 3 = the new row under the original four). rot = tray rotation Y.
-- Column 3 always goes on the side toward the middle of the table (for Red
-- and Pink the player's right side holds the dice tray).
-- Spacing matches the original four trays: 11.01 between columns, 5.8 between rows.
local HF_LB_GRID = {
    Blue  = { cols = { -41.37, -30.36, -19.35 }, rows = { -14.26, -20.06, -25.86 }, rot = 180 },
    Red   = { cols = { -30.33, -41.35, -19.32 }, rows = {  14.25,  20.05,  25.85 }, rot =   0 },
    Green = { cols = {  41.39,  30.37,  19.36 }, rows = {  14.13,  19.93,  25.73 }, rot =   0 },
    Pink  = { cols = {  30.31,  41.32,  19.30 }, rows = { -14.27, -20.06, -25.86 }, rot = 180 },
}
-- Fill order as {column, row}. 1-4 = the original four (CTI chips live here),
-- 5-6 = the row under them, 7-9 = column 3, top to bottom.
local HF_LB_FILL = { {1,2}, {2,2}, {1,1}, {2,1}, {1,3}, {2,3}, {3,1}, {3,2}, {3,3} }
local HF_LB_CORE_SLOTS  = 4         -- slots that hold a CTI chip when empty
local HF_LB_SLOT_RADIUS = 1.5       -- how close (table units) an object must be to count as "in" a slot
local HF_LB_CHIP_BAG    = "623776"  -- infinite bag of CTI chips (used to put chips back)
local HF_LB_TRAY_SIZE   = { 9.6, 5.2 }  -- footprint checked for clutter before an extra tray spawns (x, z)

-- Extra Weapons / Extra Items spawn in a row just above the top row of trays.
local HF_LB_LOOSE_GAP   = 4.2       -- distance from the top row's centre
local HF_LB_LOOSE_STEP  = 2.6       -- spacing between the loose cards/tokens

-- Command Upgrade bag per colour (same bags the Character Tray menu uses).
local HF_LB_COMMAND_BAGS = { Blue = "c90091", Red = "d537c3", Green = "fd2e23", Pink = "121525" }
local HF_LB_MAX_DET = 3

local HF_LB_SLOTS = {}
for colour, g in pairs(HF_LB_GRID) do
    local list = {}
    for i, f in ipairs(HF_LB_FILL) do list[i] = { g.cols[f[1]], g.rows[f[2]], g.rot } end
    HF_LB_SLOTS[colour] = list
end

-- Corner LIST BUILDER buttons sit on the invisible "Point Team" display
-- objects, just below the points text. out = which way is "below" (toward
-- the player's edge), face = button text rotation so it reads upright.
local HF_LB_CORNERS = {
    Blue  = { guid = "64a0f8", out = -1, face = 180 },
    Red   = { guid = "b1c8bd", out =  1, face =   0 },
    Green = { guid = "691fbb", out =  1, face =   0 },
    Pink  = { guid = "cae9f3", out = -1, face = 180 },
}
local HF_LB_BTN_OFFSET = 3.0        -- distance below the points text (table units)
local HF_LB_COLOURS   = { "Blue", "Red", "Green", "Pink" }
local HF_LB_MAX_SO    = 3      -- matches the 3 Special Order slots per player
local HF_LB_SPAWN_GAP = 0.6    -- seconds between tray spawns (keeps loading smooth)

-- Name aliases: list-builder name (normalised, see hfLBNorm) -> database name.
-- Only needed when the official builder uses a different name than the mod.
-- Example:  ["spartan mark vii"] = "spartan mk vii",
local HF_LB_MODEL_ALIASES = {
    -- Phoenix Fireteam sculpts use the matching Spartan cards
    ["phoenix brawler"] = "spartan brawler",
    ["phoenix deadeye"] = "spartan deadeye",
    ["phoenix mk vii"]  = "spartan mk vii",
    ["phoenix zvezda"]  = "spartan zvezda",
}
-- UK spellings used by the official app -> the mod's spelling (whole words)
local HF_LB_SPELLING = { honour = "honor", armour = "armor", colour = "color", ungoy = "unggoy" }
local HF_LB_ORDER_ALIASES = {
}

local hfLBText = {}       -- colour -> last pasted text
local hfLBOpenState = {}  -- colour -> panel open?

-- ---------- text helpers (plain finds only; long strings are safe) ----------

-- Trim without patterns: TTS's Lua hits "pattern too complex" on lazy
-- captures over long strings (a whole pasted list), so scan bytes instead.
local function hfLBIsSpace(b)
    return b == 32 or b == 9 or b == 10 or b == 13 or b == 11 or b == 12 or b == 160
end
local function hfLBTrim(s)
    s = s or ""
    local i, j = 1, #s
    while i <= j and hfLBIsSpace(string.byte(s, i)) do i = i + 1 end
    while j >= i and hfLBIsSpace(string.byte(s, j)) do j = j - 1 end
    return string.sub(s, i, j)
end

-- Split into lines with plain finds (no pattern recursion on long text).
local function hfLBLines(text)
    local out, pos, len = {}, 1, #text
    while pos <= len do
        local nl = string.find(text, "\n", pos, true)
        if not nl then table.insert(out, string.sub(text, pos)); break end
        table.insert(out, string.sub(text, pos, nl - 1))
        pos = nl + 1
    end
    return out
end

-- lower-case, real/escaped newlines -> space, apostrophes dropped,
-- every other non-alphanumeric -> space, spaces collapsed.
local function hfLBNorm(s)
    s = s or ""
    s = string.gsub(s, "\\n", " ")
    s = string.gsub(s, "[\r\n]", " ")
    s = string.gsub(s, "%b[]", " ")        -- BBCode / [+pts]
    s = string.lower(s)
    s = string.gsub(s, "['\226\128\153`]", "")  -- ' and the curly ’ bytes
    s = string.gsub(s, "[^%w]+", " ")
    s = string.gsub(s, "%w+", function(w) return HF_LB_SPELLING[w] end)
    return hfLBTrim(string.gsub(s, "%s+", " "))
end

local function hfLBWords(s)
    local t = {}
    for w in string.gmatch(hfLBNorm(s), "%S+") do table.insert(t, w) end
    return t
end

local function hfLBJsonField(jsonStr, fieldName)
    if type(jsonStr) ~= "string" then return nil end
    local ks, ke = string.find(jsonStr, '"' .. fieldName .. '"', 1, true)
    if not ks then return nil end
    local colon = string.find(jsonStr, ":", ke + 1, true)
    if not colon then return nil end
    local q = string.find(jsonStr, '"', colon + 1, true)
    if not q then return nil end
    local i, len = q + 1, #jsonStr
    while i <= len do
        local c = string.sub(jsonStr, i, i)
        if c == "\\" then i = i + 2
        elseif c == '"' then return string.sub(jsonStr, q + 1, i - 1)
        else i = i + 1 end
    end
    return nil
end

local function hfLBUnescape(s)
    if not s then return "" end
    s = string.gsub(s, "\\r\\n", "\n")
    s = string.gsub(s, "\\n", "\n")
    s = string.gsub(s, "\\r", "")
    s = string.gsub(s, "\\t", " ")
    s = string.gsub(s, '\\"', '"')
    s = string.gsub(s, "\\\\", "\\")
    return s
end

local function hfLBPoints(desc)
    local clean = string.gsub(desc or "", "%b[]", "")
    return tonumber(string.match(clean, "Points:%s*(%d+)")) or 0
end

local function hfLBFaction(desc)
    local clean = string.lower(string.gsub(desc or "", "%b[]", ""))
    local f = string.match(clean, "faction:%s*(%a+)")
    if f == "unsc" then return "UNSC" end
    if f == "banished" then return "Banished" end
    if f == "covenant" then return "Covenant" end
    return nil
end

-- ---------- catalogue from the Contents Database ----------

local function hfLBTag(gm, key)
    if type(gm) ~= "string" then return nil end
    local v = string.match("|" .. gm .. "|", "|" .. key .. "=([^|]*)|")
    if v then v = hfLBTrim(v) end
    if v == "" then return nil end
    return v
end

local function hfLBSimple(jsonStr, catName)
    local raw = hfLBJsonField(jsonStr, "Nickname")
    if not raw then return nil end
    local flat = string.gsub(hfLBUnescape(raw), "\n", " ")
    local desc = hfLBUnescape(hfLBJsonField(jsonStr, "Description"))
    local gm = hfLBUnescape(hfLBJsonField(jsonStr, "GMNotes"))
    return { raw = raw, display = flat, full = hfLBNorm(flat), points = hfLBPoints(desc),
             det = hfLBTag(gm, "det"), cat = catName }
end

local function hfLBCatalogue()
    local dbObj = getObjectFromGUID(HF_LB_DB_GUID)
    if not dbObj then return nil, "Contents Database object not found." end
    local ready = dbObj.call("isReady")
    local db = dbObj.call("getDatabase")
    if not ready or type(db) ~= "table" then
        return nil, "Contents Database is still loading - try again in a moment."
    end
    local cat = { models = {}, orders = {}, dets = {}, weapons = {}, items = {}, commands = {} }
    for _, jsonStr in pairs(db["ModelCards"] or {}) do
        local raw = hfLBJsonField(jsonStr, "Nickname")
        if raw then
            local nick = hfLBUnescape(raw)
            local flat = string.gsub(nick, "\n", " ")
            local base, variant = flat, nil
            local p = string.find(flat, "(", 1, true)
            if p then
                base = string.sub(flat, 1, p - 1)
                local q = string.find(flat, ")", p + 1, true)
                variant = string.sub(flat, p + 1, (q or (#flat + 1)) - 1)
            end
            local desc = hfLBUnescape(hfLBJsonField(jsonStr, "Description"))
            local gm = hfLBUnescape(hfLBJsonField(jsonStr, "GMNotes"))
            local loadout = {}   -- weapons printed on the card ("Weapon: X")
            for w in string.gmatch(desc or "", "Weapon:%s*([^\r\n]+)") do table.insert(loadout, w) end
            table.insert(cat.models, {
                loadout = loadout,
                raw = raw, display = flat, base = hfLBNorm(base), full = hfLBNorm(flat),
                variant = variant, points = hfLBPoints(desc), faction = hfLBFaction(desc),
                det = hfLBTag(gm, "det"), detpts = tonumber(hfLBTag(gm, "detpts") or ""),
            })
        end
    end
    local function add(dst, catName)
        for _, jsonStr in pairs(db[catName] or {}) do
            local e = hfLBSimple(jsonStr, catName)
            if e then table.insert(dst, e) end
        end
    end
    add(cat.orders, "SpecialOrders")
    add(cat.dets, "DetUpgrades")
    add(cat.weapons, "WeaponUpgrades")
    add(cat.items, "Items")
    add(cat.items, "Items_Equipment")
    return cat
end

-- Command Upgrades come from the colour's Command bag (that's what the tray spawns).
local function hfLBCommandCatalogue(c)
    local out = {}
    local bag = getObjectFromGUID(HF_LB_COMMAND_BAGS[c] or "")
    if not bag then return out end
    for _, e in ipairs(bag.getObjects() or {}) do
        local nick = e.nickname or e.name or ""
        local base = string.gsub(nick, "%s*%b()%s*$", "")
        table.insert(out, { raw = nick, display = nick, full = hfLBNorm(nick), base = hfLBNorm(base),
            desc = hfLBNorm(e.description or ""), points = hfLBPoints(e.description or "") })
    end
    return out
end

-- ---------- list parsing ----------

local HF_LB_KEYS = {
    ["special order"] = "orders",     ["special orders"] = "orders",
    ["fireteam upgrade"] = "dets",    ["fireteam upgrades"] = "dets",
    ["det upgrade"] = "dets",         ["det upgrades"] = "dets",
    ["detachment upgrade"] = "dets",  ["detachment upgrades"] = "dets",
    ["command upgrade"] = "commands", ["command upgrades"] = "commands",
    ["extra weapon"] = "weapons",     ["extra weapons"] = "weapons",
    ["extra item"] = "items",         ["extra items"] = "items",
}

-- "Threat Sensor x 2" -> "Threat Sensor", 2
local function hfLBCount(name)
    if #name > 200 then return name, 1 end
    local n, cnt = string.match(name, "^(.-)%s*[xX]%s*(%d+)$")
    if n then return hfLBTrim(n), tonumber(cnt) end
    return name, 1
end

function hfLBParse(text)
    local list = { name = nil, points = nil, models = {}, orders = {}, dets = {}, commands = {},
                   weapons = {}, items = {}, unknown = {} }
    local current = nil
    text = string.gsub(text or "", "\r", "")
    for _, rawLine in ipairs(hfLBLines(text)) do
        local line = hfLBTrim(rawLine)
        if line ~= "" and string.sub(line, 1, 1) ~= "~" then
            local used, total = string.match(line, "%[%s*(%d+)%s*/%s*(%d+)%s*%]")
            if used and not list.name then
                list.name = hfLBTrim(string.gsub(line, "%[%s*%d+%s*/%s*%d+%s*%]", ""))
                list.points = { used = tonumber(used), total = tonumber(total) }
            elseif string.sub(line, 1, 1) == "-" then
                -- weapon / loadout line under the current model
                local w = hfLBTrim(string.gsub(line, "^[%-%s]+", ""))
                w = hfLBTrim(string.gsub(w, "%[%s*%+?%d+%s*%]", ""))
                if current and w ~= "" then table.insert(current.weapons, w) end
            else
                local key, rest = string.match(line, "^([^:%[]+):%s*(.+)$")
                local pts = tonumber(string.match(line, "%[%s*%+?(%d+)%s*%]"))
                if key then
                    current = nil
                    local bucket = HF_LB_KEYS[hfLBNorm(key)]
                    local name = hfLBTrim(string.gsub(rest, "%[%s*%+?%d+%s*%]", ""))
                    if bucket == "weapons" or bucket == "items" then
                        -- "Frag Grenade, Threat Sensor x 2" -> one entry per name
                        local parts = {}
                        for piece in string.gmatch(name, "[^,]+") do table.insert(parts, hfLBTrim(piece)) end
                        for _, piece in ipairs(parts) do
                            local n, cnt = hfLBCount(piece)
                            if n ~= "" then
                                table.insert(list[bucket], { name = n, count = cnt, points = (#parts == 1) and pts or nil, line = line })
                            end
                        end
                    elseif bucket then
                        table.insert(list[bucket], { name = name, points = pts, line = line })
                    else
                        table.insert(list.unknown, line)
                    end
                else
                    local name = hfLBTrim(string.gsub(line, "%[%s*%+?%d+%s*%]", ""))
                    current = { name = name, points = pts, weapons = {}, line = line }
                    table.insert(list.models, current)
                end
            end
        end
    end
    return list
end

-- ---------- matching ----------

-- every word of the variant piece is the start of some word in the weapon:
-- "BR" ~ "BR55 Battle Rifle", "Pulse Carb" ~ "Pulse Carbine", "SPNKr" ~ "M41 SPNKr"
local function hfLBPieceMatches(piece, weapon)
    local pw, ww = hfLBWords(piece), hfLBWords(weapon)
    if #pw == 0 then return false end
    for _, a in ipairs(pw) do
        local hit = false
        for _, b in ipairs(ww) do
            if string.sub(b, 1, #a) == a then hit = true; break end
        end
        if not hit then return false end
    end
    return true
end

local function hfLBVariantMatches(variant, weapons)
    if not variant then return false end
    for piece in string.gmatch(variant, "[^/]+") do
        for _, w in ipairs(weapons) do
            if hfLBPieceMatches(piece, w) then return true end
        end
    end
    return false
end

local function hfLBModelCandidates(cat, name)
    local n = hfLBNorm(name)
    n = HF_LB_MODEL_ALIASES[n] or n
    local out = {}
    for _, m in ipairs(cat.models) do
        if m.base == n or m.full == n then table.insert(out, m) end
    end
    if #out == 0 then
        -- looser: whole-word containment either way ("spartan mk vii" ~ "spartan mk vii")
        local pn = " " .. n .. " "
        for _, m in ipairs(cat.models) do
            local pb = " " .. m.base .. " "
            if string.find(pb, pn, 1, true) or string.find(pn, pb, 1, true) then
                table.insert(out, m)
            end
        end
    end
    return out
end

local function hfLBPickModel(cands, entry, faction, detName)
    local best, bestScore, tie = nil, -1e9, false
    for _, m in ipairs(cands) do
        local s = 0
        if m.variant then
            s = s + (hfLBVariantMatches(m.variant, entry.weapons) and 10 or -5)
        end
        if faction and m.faction == faction then s = s + 3 end
        if detName and m.det == detName then s = s + 2 end
        local pts = (detName and m.det == detName and m.detpts) or m.points
        if entry.points and pts == entry.points then s = s + 1 end
        if s > bestScore then best, bestScore, tie = m, s, false
        elseif s == bestScore then tie = true end
    end
    return best, tie
end

-- Name lookup for Special Orders, Fireteam Upgrades, weapons and items:
-- exact, then without a trailing "(Any Spartan)" note, then a prefix match.
local function hfLBFindNamed(entries, name, aliases)
    aliases = aliases or {}
    local n = hfLBNorm(name)
    n = aliases[n] or n
    for _, o in ipairs(entries) do if o.full == n then return o end end
    local short = hfLBNorm(string.gsub(name, "%s*%b()%s*$", ""))
    short = aliases[short] or short
    for _, o in ipairs(entries) do if o.full == short then return o end end
    if #short < 4 then return nil end
    for _, o in ipairs(entries) do
        if string.sub(o.full, 1, #short) == short or string.sub(short, 1, #o.full) == o.full then return o end
    end
    return nil
end

local function hfLBFindOrder(cat, name) return hfLBFindNamed(cat.orders, name, HF_LB_ORDER_ALIASES) end

-- Command Upgrades: the app writes "Extra Command Die (a single round, declare
-- before rolling command)"; the bag has "Extra Command Die (1-time Use)" whose
-- description holds that note. Match the base name, then score the note words
-- against each candidate's description, then the points.
local function hfLBFindCommand(cmds, entry)
    local name = entry.name
    local n = hfLBNorm(name)
    for _, c in ipairs(cmds) do if c.full == n then return c end end
    local base = hfLBNorm(string.gsub(name, "%s*%b()%s*$", ""))
    local note = string.match(name, "%((.*)%)%s*$")
    local noteWords = hfLBWords(note or "")
    local best, bestScore = nil, -1e9
    for _, c in ipairs(cmds) do
        if c.base == base or c.full == base then
            local s = 0
            local d = " " .. c.desc .. " "
            for _, w in ipairs(noteWords) do
                if string.find(d, " " .. w .. " ", 1, true) then s = s + 1 end
            end
            if entry.points and c.points == entry.points then s = s + 2 end
            if s > bestScore then best, bestScore = c, s end
        end
    end
    return best
end

-- Weapon lines under a model that are NOT printed on its card (M11 Combat
-- Knife, Energy Dagger, ...) are paid add-ons: spawn their weapon cards too.
-- If the list's model price is no higher than the card's, the weapon is
-- already included, so nothing extra is spawned.
local function hfLBOnCard(m, w)
    for _, l in ipairs(m.loadout or {}) do
        if hfLBNorm(l) == hfLBNorm(w) or hfLBPieceMatches(w, l) or hfLBPieceMatches(l, w) then return true end
    end
    if m.variant and hfLBVariantMatches(m.variant, { w }) then return true end
    return false
end

-- exact name (or name without a trailing "(Any Unggoy)" note) only
local function hfLBExact(entries, name)
    local n = hfLBNorm(name)
    local short = hfLBNorm(string.gsub(name, "%s*%b()%s*$", ""))
    for _, o in ipairs(entries) do if o.full == n or o.full == short then return o end end
    return nil
end

local function hfLBWeaponExtras(cat, e, m, pts, res)
    local out, cost = {}, 0
    for _, w in ipairs(e.weapons or {}) do
        if not hfLBOnCard(m, w) then
            local hit = hfLBExact(cat.weapons, w)
            local so = (not hit) and hfLBExact(cat.orders, w) or nil
            local it = (not hit and not so) and hfLBExact(cat.items, w) or nil
            if not hit and not so and not it then hit = hfLBFindNamed(cat.weapons, w) end
            if hit then table.insert(out, hit); cost = cost + (hit.points or 0)
            elseif so then table.insert(res.orders, { entry = { name = w, line = w }, card = so, points = so.points })
            elseif it then table.insert(res.loose, { entry = { name = w, line = w }, card = it, points = it.points, kind = "items" })
            end
        end
    end
    if #out > 0 and e.points and pts and e.points <= pts then
        local names = {}
        for _, o in ipairs(out) do table.insert(names, o.display) end
        table.insert(res.notes, m.display .. ": " .. table.concat(names, ", ") ..
            " looks included in its " .. e.points .. " pts - no extra card spawned")
        return {}
    end
    if #out > 0 and e.points and pts and e.points ~= pts + cost then
        table.insert(res.notes, m.display .. ": list says " .. e.points .. " pts, card + add-ons = " .. (pts + cost))
    end
    return out
end

-- Resolve a parsed list against the catalogue. Pure function (testable offline).
function hfLBResolve(cat, list)
    local res = { models = {}, orders = {}, dets = {}, commands = {}, loose = {},
                  missing = {}, guessed = {}, notes = {}, faction = nil, det = nil }
    -- faction hint: most common faction among models with exactly one candidate
    local votes = {}
    for _, e in ipairs(list.models) do
        local c = hfLBModelCandidates(cat, e.name)
        local fs = {}
        for _, m in ipairs(c) do if m.faction then fs[m.faction] = true end end
        local only, count = nil, 0
        for f in pairs(fs) do only = f; count = count + 1 end
        if count == 1 then votes[only] = (votes[only] or 0) + 1 end
    end
    local top = 0
    for f, v in pairs(votes) do if v > top then res.faction, top = f, v end end

    -- Fireteam Upgrades decide the detachment (ODST Corps, Hunting Party, ...)
    local detVotes = {}
    for _, e in ipairs(list.dets) do
        local hit = hfLBFindNamed(cat.dets, e.name)
        if hit then
            table.insert(res.dets, { entry = e, card = hit, points = hit.points })
            if hit.det then detVotes[hit.det] = (detVotes[hit.det] or 0) + 1 end
        else
            table.insert(res.missing, e.line)
        end
    end
    top = 0
    for d, v in pairs(detVotes) do if v > top then res.det, top = d, v end end

    for _, e in ipairs(list.models) do
        local cands = hfLBModelCandidates(cat, e.name)
        if #cands == 0 then
            table.insert(res.missing, e.line)
        else
            local m, tie = hfLBPickModel(cands, e, res.faction, res.det)
            local pts, detApplied = m.points, false
            if res.det then
                if m.det == res.det and m.detpts then
                    pts, detApplied = m.detpts, true
                else
                    table.insert(res.notes, m.display .. " has no " .. res.det .. " points; using its normal " .. m.points)
                end
            end
            local extras = hfLBWeaponExtras(cat, e, m, pts, res)
            table.insert(res.models, { entry = e, card = m, points = pts, detApplied = detApplied, extras = extras })
            if tie and #cands > 1 then table.insert(res.guessed, e.name .. " -> " .. m.display) end
        end
    end
    for _, o in ipairs(list.orders) do
        local hit = hfLBFindOrder(cat, o.name)
        if hit then table.insert(res.orders, { entry = o, card = hit, points = hit.points })
        else table.insert(res.missing, o.line) end
    end
    for _, o in ipairs(list.commands) do
        local hit = hfLBFindCommand(cat.commands or {}, o)
        if hit then table.insert(res.commands, { entry = o, card = hit, points = hit.points })
        else table.insert(res.missing, o.line) end
    end
    for _, bucket in ipairs({ "weapons", "items" }) do
        for _, o in ipairs(list[bucket]) do
            local hit = hfLBFindNamed(cat[bucket], o.name)
            if hit then
                for _ = 1, (o.count or 1) do
                    table.insert(res.loose, { entry = o, card = hit, points = hit.points, kind = bucket })
                end
            else
                table.insert(res.missing, o.line)
            end
        end
    end
    return res
end

-- ---------- UI ----------

function hfLBPanelsXml()
    local parts = {}
    for _, c in ipairs(HF_LB_COLOURS) do
        table.insert(parts, [[
    <Panel id="hfLB_]] .. c .. [[" visibility="]] .. c .. [[" active="false"
        width="560" height="640" rectAlignment="MiddleCenter" color="#001A1EF2">
        <VerticalLayout padding="14" spacing="8" childForceExpandHeight="false">
            <Text text="LIST BUILDER  (]] .. c .. [[)" fontSize="22" color="#7FDBFF" preferredHeight="30" raycastTarget="false" />
            <Text text="Click the box below and paste (Ctrl+V), then press Build Team. If the box won't take text, paste into the Notebook tab 'List Builder ]] .. c .. [[' instead and press Build Team."
                fontSize="13" color="#CFEFFF" preferredHeight="40" horizontalOverflow="Wrap" raycastTarget="false" />
            <InputField id="hfLBInput_]] .. c .. [[" onValueChanged="hfLBOnText" onEndEdit="hfLBOnText"
                lineType="MultiLineNewline" interactable="true" readOnly="false"
                fontSize="14" preferredHeight="470" placeholder="Paste your list here..." />
            <HorizontalLayout spacing="8" preferredHeight="44" childForceExpandWidth="true">
                <Button text="Build Team" onClick="hfLBBuild" fontSize="16" fontStyle="Bold" color="#1F6B3A" textColor="#FFFFFF" />
                <Button text="Clear My Trays" onClick="hfLBClearTrays" fontSize="16" color="#6B3A1F" textColor="#FFFFFF" />
                <Button text="Close" onClick="hfLBClose" fontSize="16" color="#333333" textColor="#FFFFFF" />
            </HorizontalLayout>
        </VerticalLayout>
    </Panel>
]])
    end
    return table.concat(parts)
end

local function hfLBSeat(player)
    local c = player and player.color
    if c and HF_LB_SLOTS[c] then return c end
    return nil
end

local function hfLBSetPanel(c, open)
    hfLBOpenState[c] = open
    UI.setAttribute("hfLB_" .. c, "active", open and "true" or "false")
end

function hfLBToggle(player, value, id)
    local c = hfLBSeat(player)
    if not c then
        printToColor("List Builder: take a Blue, Red, Green or Pink seat first.", player.color, {1, 0.6, 0})
        return
    end
    hfLBSetPanel(c, not hfLBOpenState[c])
end

function hfLBClose(player, value, id)
    local c = hfLBSeat(player)
    if c then hfLBSetPanel(c, false) end
end

function hfLBOnText(player, value, id)
    local c = hfLBSeat(player)
    if c then hfLBText[c] = value end
end

-- ---------- corner buttons ----------

local function hfLBCornerClick(corner, playerColor)
    if playerColor ~= corner then
        printToColor("List Builder: this is " .. corner .. "'s List Builder. Sit at " .. corner ..
            " to use it, or use the button at your own corner.", playerColor, {1, 0.6, 0})
        return
    end
    hfLBSetPanel(corner, not hfLBOpenState[corner])
end
function hfLBCornerBlue(obj, playerColor)  hfLBCornerClick("Blue",  playerColor) end
function hfLBCornerRed(obj, playerColor)   hfLBCornerClick("Red",   playerColor) end
function hfLBCornerGreen(obj, playerColor) hfLBCornerClick("Green", playerColor) end
function hfLBCornerPink(obj, playerColor)  hfLBCornerClick("Pink",  playerColor) end

function hfLBCreateCornerButtons()
    for _, c in ipairs(HF_LB_COLOURS) do
        local k = HF_LB_CORNERS[c]
        local o = k and getObjectFromGUID(k.guid)
        if o then
            local p  = o.getPosition()
            local lp = o.positionToLocal({ p.x, p.y + 0.15, p.z + k.out * HF_LB_BTN_OFFSET })
            o.createButton({
                click_function = "hfLBCorner" .. c,
                function_owner = Global,
                label          = "LIST BUILDER",
                tooltip        = "Paste your army list to build your team",
                position       = { lp.x, lp.y, lp.z },
                rotation       = { 0, k.face - o.getRotation().y, 0 },
                width          = 1500,
                height         = 300,
                font_size      = 200,
                color          = { 0.0, 0.10, 0.12, 0.95 },
                hover_color    = { 0.0, 0.22, 0.26, 1 },
                press_color    = { 0.0, 0.35, 0.40, 1 },
                font_color     = { 0.68, 0.92, 1, 1 },
            })
        end
    end
end

-- ---------- slots: CTI chip <-> Character Tray ----------

local function hfLBIsChip(o)
    -- skip the infinite CTI bag (and any bag): only chips carry hfLBGetTrayJSON
    local t = o.type or o.tag or ""
    if t == "Infinite" or t == "Bag" or o.getGUID() == HF_LB_CHIP_BAG then return false end
    return string.find(o.getName() or "", "Cortana Tactical Imprint", 1, true) ~= nil
end
local function hfLBIsTray(o) return (o.getName() or "") == "Character Tray" end

-- What sits in each of a colour's slots: { slot = {x,z,rot}, tray = obj|nil, chip = obj|nil }
local function hfLBScanSlots(c)
    local out = {}
    for i, s in ipairs(HF_LB_SLOTS[c] or {}) do out[i] = { slot = s } end
    for _, o in ipairs(getObjects()) do
        local isTray, isChip = hfLBIsTray(o), hfLBIsChip(o)
        if (isTray or isChip) and not o.isDestroyed() then
            local p = o.getPosition()
            for i, s in ipairs(HF_LB_SLOTS[c] or {}) do
                local dx, dz = p.x - s[1], p.z - s[2]
                if dx * dx + dz * dz <= HF_LB_SLOT_RADIUS * HF_LB_SLOT_RADIUS then
                    if isTray then out[i].tray = o
                    elseif i <= HF_LB_CORE_SLOTS and not out[i].tray then out[i].chip = o end
                end
            end
        end
    end
    return out
end

-- Character Tray JSON, taken from a CTI chip (every chip carries one).
local hfLBTrayTemplate = nil

function hfLBCacheTemplate()
    if hfLBTrayTemplate then return true end
    for _, o in ipairs(getObjects()) do
        if hfLBIsChip(o) and not o.isDestroyed() then
            local ok, json = pcall(function() return o.call("hfLBGetTrayJSON") end)
            if ok and type(json) == "string" and json ~= "" then hfLBTrayTemplate = json return true end
        end
    end
    return false
end

-- No chips left on the table: borrow one from the CTI bag, read it, remove it.
local function hfLBTemplateFromBag(cb)
    local bag = getObjectFromGUID(HF_LB_CHIP_BAG)
    if not bag then cb(false) return end
    bag.takeObject({
        position = { 0, -20, 0 }, smooth = false,
        callback_function = function(o)
            local ok, json = pcall(function() return o.call("hfLBGetTrayJSON") end)
            if ok and type(json) == "string" and json ~= "" then hfLBTrayTemplate = json end
            o.destruct()
            cb(hfLBTrayTemplate ~= nil)
        end,
    })
end

local function hfLBSpawnTray(json, slot, y, cb)
    spawnObjectJSON({
        json = json,
        position = { slot[1], y or 0.85, slot[2] },
        rotation = { 0, slot[3], 0 },
        callback_function = function(tray)
            tray.setLock(true)
            Wait.frames(function() if cb then cb(tray) end end, 20)
        end,
    })
end

-- Swap a CTI chip for the Character Tray it carries; cb(tray) once the tray has loaded.
local function hfLBChipToTray(chip, slot, cb)
    local ok, json = pcall(function() return chip.call("hfLBGetTrayJSON") end)
    if not ok or type(json) ~= "string" or json == "" then return false end
    hfLBTrayTemplate = hfLBTrayTemplate or json
    local p = chip.getPosition()
    chip.destruct()
    hfLBSpawnTray(json, slot, p.y + 0.05, cb)
    return true
end

-- Is anything already sitting where an extra tray would go? Ignores zones,
-- hand areas, the table and anything huge (boards/mats), plus objects
-- hidden under the table. Returns the name of the first blocker, or nil.
local function hfLBSlotBlocked(slot)
    local hits = Physics.cast({
        origin = { slot[1], 10, slot[2] }, direction = { 0, -1, 0 }, type = 3,
        size = { HF_LB_TRAY_SIZE[1], 19.6, HF_LB_TRAY_SIZE[2] }, max_distance = 0.1,
    })
    for _, h in ipairs(hits or {}) do
        local o = h.hit_object
        if o and not o.isDestroyed() then
            local t = o.type or o.tag or ""
            local ignore = (t == "Scripting" or t == "Hand" or t == "Fog" or t == "Surface" or t == "Table"
                or t == "ScriptingTrigger" or t == "HandTrigger" or t == "FogOfWarTrigger")
            if not ignore then
                local ok, b = pcall(function() return o.getBounds() end)
                if ok and b and b.size and (b.size.x > 25 or b.size.z > 25) then ignore = true end
                if o.getPosition().y < 0.3 then ignore = true end
                if hfLBIsTray(o) or hfLBIsChip(o) then ignore = true end
            end
            if not ignore then
                local n = o.getName() or ""
                if n == "" then n = t end
                return hfLBTrim(string.gsub(string.gsub(n, "%b[]", ""), "\n", " "))
            end
        end
    end
    return nil
end

-- Put a fresh CTI chip back in a slot (from the infinite CTI bag).
local function hfLBChipToSlot(slot, y)
    local bag = getObjectFromGUID(HF_LB_CHIP_BAG)
    if not bag then return false end
    bag.takeObject({
        position = { slot[1], (y or 0.8) + 0.1, slot[2] },
        rotation = { 0, slot[3], 0 },
        smooth = false,
    })
    return true
end

-- Clear My Trays: original four go back to CTI chips, extra trays (5-9) are removed.
function hfLBClearTrays(player, value, id)
    local c = hfLBSeat(player)
    if not c then return end
    -- empty the paste box too, ready for the next list
    hfLBText[c] = ""
    UI.setAttribute("hfLBInput_" .. c, "text", "")
    local n, noBag = 0, false
    for i, e in ipairs(hfLBScanSlots(c)) do
        local tray = e.tray
        if tray then
            n = n + 1
            pcall(function() tray.call("hfLBClear", { color = c }) end)
            local y = tray.getPosition().y
            Wait.frames(function()
                if not tray.isDestroyed() then tray.destruct() end
                if i <= HF_LB_CORE_SLOTS and not e.chip then
                    if not hfLBChipToSlot(e.slot, y) then noBag = true end
                end
            end, 15)
        end
    end
    Wait.frames(function()
        if noBag then
            printToColor("List Builder: cleared your trays, but the CTI chip bag (" .. HF_LB_CHIP_BAG .. ") is missing, so no chips were put back.", c, {1, 0.6, 0})
        else
            printToColor("List Builder: cleared " .. n .. " Character Tray(s). Your 4 CTI chips are back.", c, {0.6, 0.9, 1})
        end
    end, 20)
end

-- Notebook fallback: a tab titled "List Builder <Colour>" (or just "List Builder").
local function hfLBNotebookText(c)
    local ok, tabs = pcall(function() return Notes.getNotebookTabs() end)
    if not ok or type(tabs) ~= "table" then return "" end
    local mine, shared = nil, nil
    for _, t in ipairs(tabs) do
        local title = hfLBNorm(t.title)
        if title == hfLBNorm("List Builder " .. c) then mine = t.body
        elseif title == "list builder" then shared = t.body end
    end
    return mine or shared or ""
end

function hfLBEnsureNotebookTabs()
    local ok, tabs = pcall(function() return Notes.getNotebookTabs() end)
    if not ok or type(tabs) ~= "table" then return end
    for _, c in ipairs(HF_LB_COLOURS) do
        do
            local found = false
            for _, t in ipairs(tabs) do
                if hfLBNorm(t.title) == hfLBNorm("List Builder " .. c) then found = true end
            end
            if not found then
                pcall(function() Notes.addNotebookTab({ title = "List Builder " .. c, body = "", color = c }) end)
            end
        end
    end
end

-- Where the Extra Weapons / Items go: a row just above the top row of trays,
-- centred over columns 1 and 2.
local function hfLBLoosePositions(c, n)
    local g = HF_LB_GRID[c]
    local up = (g.rows[1] - g.rows[2]) > 0 and 1 or -1
    local z  = g.rows[1] + up * HF_LB_LOOSE_GAP
    local mid = (g.cols[1] + g.cols[2]) / 2
    local dir = (g.cols[2] - g.cols[1]) > 0 and 1 or -1
    local out = {}
    for k = 1, n do
        out[k] = { mid + dir * (k - (n + 1) / 2) * HF_LB_LOOSE_STEP, 1.5, z }
    end
    return out
end

function hfLBBuild(player, value, id)
    local c = hfLBSeat(player)
    if not c then return end
    local text = hfLBText[c] or ""
    if hfLBTrim(text) == "" then text = hfLBNotebookText(c) end
    if hfLBTrim(text) == "" then
        broadcastToColor("List Builder: paste a list into the box (or the Notebook tab 'List Builder " .. c .. "') first.", c, {1, 0.6, 0})
        return
    end
    local cat, err = hfLBCatalogue()
    if not cat then broadcastToColor("List Builder: " .. err, c, {1, 0.6, 0}) return end
    cat.commands = hfLBCommandCatalogue(c)

    local list = hfLBParse(text)
    if #list.models == 0 and #list.orders == 0 and #list.dets == 0 and #list.commands == 0
        and #list.weapons == 0 and #list.items == 0 then
        broadcastToColor("List Builder: nothing to build was found in that text.", c, {1, 0.3, 0.3})
        return
    end
    local res = hfLBResolve(cat, list)
    -- more models than tray spots: build the first ones, the rest are added by hand
    local overflow = {}
    while #res.models > #HF_LB_SLOTS[c] do
        table.insert(overflow, 1, table.remove(res.models))
    end

    -- pick slots in fill order: free trays, CTI chips (core), or clear empty spots (extra)
    local slots = hfLBScanSlots(c)
    local usable, occupied, blocked = {}, 0, {}
    for i, e in ipairs(slots) do
        if #usable >= #res.models then break end
        if e.tray then
            local ok, free = pcall(function() return e.tray.call("hfLBIsFree") end)
            if ok and free then table.insert(usable, e) else occupied = occupied + 1 end
        elseif e.chip then
            table.insert(usable, e)
        elseif i > HF_LB_CORE_SLOTS then
            local b = hfLBSlotBlocked(e.slot)
            if b then table.insert(blocked, "tray spot " .. i .. " (" .. b .. ")")
            else e.new = true; table.insert(usable, e) end
        end
    end
    if #usable < #res.models then
        local msg = "List Builder: this list has " .. #res.models .. " models but only " .. #usable .. " tray spots are free."
        if occupied > 0 then msg = msg .. " Press Clear My Trays first." end
        if #blocked > 0 then msg = msg .. " Move what's in the way: " .. table.concat(blocked, ", ") .. "." end
        broadcastToColor(msg, c, {1, 0.3, 0.3})
        return
    end
    local needNew = false
    for _, e in ipairs(usable) do if e.new then needNew = true end end
    if needNew and not hfLBTrayTemplate and not hfLBCacheTemplate() then
        -- every chip is already a tray: read the tray from the CTI bag, then retry
        hfLBTemplateFromBag(function(ok)
            if ok then hfLBBuild(player, value, id)
            else broadcastToColor("List Builder: couldn't find a CTI chip to copy the Character Tray from.", c, {1, 0.3, 0.3}) end
        end)
        return
    end

    -- spawn: one model per slot, staggered. Chips/empty spots become trays first.
    local delay = 0
    local dbPts = 0
    local first = {}   -- the tray that receives Special Orders, upgrades and loose cards
    for i, r in ipairs(res.models) do
        local e = usable[i]
        local nick, pts = r.card.raw, r.points
        dbPts = dbPts + pts
        for _, w in ipairs(r.extras or {}) do dbPts = dbPts + (w.points or 0) end
        local spawnOn = function(tray)
            if i == 1 then first.tray = tray end
            tray.call("hfLBSpawnModel", { color = c, nickname = nick, points = r.detApplied and pts or nil })
            for k, w in ipairs(r.extras or {}) do
                local wn = w.raw
                Wait.time(function()
                    if not tray.isDestroyed() then tray.call("hfLBSpawnWeapon", { color = c, nickname = wn }) end
                end, 0.3 * k)
            end
        end
        if e.tray then
            if i == 1 then first.tray = e.tray end
            Wait.time(function() spawnOn(e.tray) end, delay)
        elseif e.chip then
            Wait.time(function()
                if not hfLBChipToTray(e.chip, e.slot, spawnOn) then
                    printToColor("  x Couldn't open the CTI chip for " .. r.card.display .. " (old chip script?)", c, {1, 0.4, 0.4})
                end
            end, delay)
        else
            Wait.time(function() hfLBSpawnTray(hfLBTrayTemplate, e.slot, 0.85, spawnOn) end, delay)
        end
        delay = delay + HF_LB_SPAWN_GAP
    end
    if #res.models == 0 then
        -- no models: use any tray we already have, or open the first chip
        for _, e in ipairs(slots) do if e.tray then first.tray = e.tray break end end
        if not first.tray then
            for _, e in ipairs(slots) do
                if e.chip then hfLBChipToTray(e.chip, e.slot, function(t) first.tray = t end) break end
            end
        end
    end

    -- everything else goes through the first tray, one step at a time
    local step = delay + 1.0
    local function later(fn)
        local at = step
        step = step + 0.35
        Wait.time(function()
            Wait.condition(function() fn(first.tray) end,
                function() return first.tray ~= nil and not first.tray.isDestroyed() end,
                15,
                function() printToColor("  x List Builder timed out waiting for a Character Tray.", c, {1, 0.4, 0.4}) end)
        end, at)
    end

    local soCount = 0
    for _, r in ipairs(res.orders) do
        if soCount < HF_LB_MAX_SO then
            soCount = soCount + 1
            dbPts = dbPts + r.points
            local nick = r.card.raw
            later(function(t) t.call("hfLBSpawnSpecialOrder", { color = c, nickname = nick }) end)
        end
    end
    local dets = {}
    for i, r in ipairs(res.dets) do
        if i <= HF_LB_MAX_DET then table.insert(dets, r.card.raw); dbPts = dbPts + r.points end
    end
    if #dets > 0 then later(function(t) t.call("hfLBSpawnDetUpgrades", { color = c, nicknames = dets }) end) end
    local cmds = {}
    for _, r in ipairs(res.commands) do table.insert(cmds, r.card.raw); dbPts = dbPts + r.points end
    if #cmds > 0 then later(function(t) t.call("hfLBSpawnCommandUpgrades", { color = c, nicknames = cmds }) end) end
    local spots = hfLBLoosePositions(c, #res.loose)
    for k, r in ipairs(res.loose) do
        dbPts = dbPts + r.points
        local args = { color = c, category = r.card.cat, nickname = r.card.raw,
                       position = spots[k], rotation = { 0, HF_LB_GRID[c].rot, 0 },
                       bagIndex = (r.kind == "weapons") and 2 or 3 }
        later(function(t) t.call("hfLBSpawnLoose", args) end)
    end

    -- report
    local title = list.name or "List"
    local summary = #res.models .. " models, " .. soCount .. " Special Orders"
    if #dets > 0 then summary = summary .. ", " .. #dets .. " Fireteam Upgrades" end
    if #cmds > 0 then summary = summary .. ", " .. #cmds .. " Command Upgrades" end
    if #res.loose > 0 then summary = summary .. ", " .. #res.loose .. " extra weapons/items" end
    broadcastToColor("List Builder: building \"" .. title .. "\" - " .. summary .. ".", c, {0.4, 1, 0.4})
    if #overflow > 0 then
        local names = {}
        for _, r in ipairs(overflow) do table.insert(names, r.card.display) end
        broadcastToColor("List Builder WARNING: this list has " .. (#res.models + #overflow) .. " models, but only " ..
            #HF_LB_SLOTS[c] .. " trays fit. Take a CTI chip from the Cortana Tactical Imprint Dispenser for each extra model, " ..
            "place it in a clear spot, and add these by hand: " .. table.concat(names, ", ") .. ".", c, {1, 0.6, 0})
    end
    if res.det then
        printToColor("  Fireteam: " .. res.det .. " (model points use the " .. res.det .. " values)", c, {0.6, 0.9, 1})
    end
    for _, r in ipairs(res.models) do
        printToColor("  + " .. r.card.display .. "  [" .. r.points .. "]", c, {0.8, 1, 0.8})
        for _, w in ipairs(r.extras or {}) do
            printToColor("      + Weapon: " .. w.display .. "  [" .. (w.points or 0) .. "]  (on its tray)", c, {0.8, 1, 0.8})
        end
    end
    for i, r in ipairs(res.orders) do
        if i <= HF_LB_MAX_SO then
            printToColor("  + Special Order: " .. r.card.display .. "  [" .. r.points .. "]", c, {0.8, 1, 0.8})
        end
    end
    for i, r in ipairs(res.dets) do
        if i <= HF_LB_MAX_DET then
            printToColor("  + Fireteam Upgrade: " .. r.card.display .. "  [" .. r.points .. "]", c, {0.8, 1, 0.8})
        end
    end
    for _, r in ipairs(res.commands) do
        printToColor("  + Command Upgrade: " .. r.card.display .. "  [" .. r.points .. "]", c, {0.8, 1, 0.8})
    end
    for _, r in ipairs(res.loose) do
        printToColor("  + " .. ((r.kind == "weapons") and "Extra Weapon: " or "Extra Item: ") .. r.card.display ..
            "  [" .. r.points .. "]  (above your trays - move it onto a model)", c, {0.8, 1, 0.8})
    end
    if #res.orders > HF_LB_MAX_SO then
        printToColor("  ! Only " .. HF_LB_MAX_SO .. " Special Orders fit; the rest were skipped.", c, {1, 0.6, 0})
    end
    if #res.dets > HF_LB_MAX_DET then
        printToColor("  ! Only " .. HF_LB_MAX_DET .. " Fireteam Upgrades fit; the rest were skipped.", c, {1, 0.6, 0})
    end
    for _, n in ipairs(res.notes) do printToColor("  ! " .. n, c, {1, 0.85, 0.3}) end
    for _, g in ipairs(res.guessed) do
        printToColor("  ? Best guess: " .. g .. " (check this one)", c, {1, 0.85, 0.3})
    end
    for _, m in ipairs(res.missing) do
        printToColor("  x Couldn't find: " .. m, c, {1, 0.4, 0.4})
    end
    for _, u in ipairs(list.unknown) do
        printToColor("  - Ignored: " .. u, c, {0.7, 0.7, 0.7})
    end
    if list.points then
        printToColor("  List total " .. list.points.used .. " / " .. list.points.total ..
            " pts  |  mod card total " .. dbPts .. " pts" ..
            ((#overflow > 0) and (" (not counting the " .. #overflow .. " model(s) to add by hand)") or ""), c, {0.6, 0.9, 1})
    end
end
