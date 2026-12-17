
-- ============================================================
-- LIST BUILDER  (HF LIST BUILDER)  -- TEST BUILD
-- Paste an export from the official Halo Flashpoint list builder and the
-- mod loads the team onto the player's Character Trays.
--   Phase 1: models (one per Character Tray) + Special Orders.
--   Weapons, Extra Weapons and Extra Items are read but not spawned yet;
--   weapon lines are used to pick the right model card variant.
-- ============================================================

local HF_LB_DB_GUID = "7de691"

-- Character Trays per seat colour, in fill order (first model -> first tray).
-- Near row first (closest to the player), then left to right from the
-- player's seat. Reorder here if you'd like a different fill order.
local HF_LB_TRAYS = {
    Blue  = { "764d3b", "632754", "2dc3cf", "a6edc7" },
    Red   = { "8c862e", "ba8e87", "097c27", "b743c9" },
    Green = {},
    Pink  = {},
}
local HF_LB_COLOURS   = { "Blue", "Red", "Green", "Pink" }
local HF_LB_MAX_SO    = 3      -- matches the 3 Special Order slots per player
local HF_LB_SPAWN_GAP = 0.6    -- seconds between tray spawns (keeps loading smooth)

-- Name aliases: list-builder name (normalised, see hfLBNorm) -> database name.
-- Only needed when the official builder uses a different name than the mod.
-- Example:  ["spartan mark vii"] = "spartan mk vii",
local HF_LB_MODEL_ALIASES = {
}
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

local function hfLBCatalogue()
    local dbObj = getObjectFromGUID(HF_LB_DB_GUID)
    if not dbObj then return nil, "Contents Database object not found." end
    local ready = dbObj.call("isReady")
    local db = dbObj.call("getDatabase")
    if not ready or type(db) ~= "table" then
        return nil, "Contents Database is still loading - try again in a moment."
    end
    local cat = { models = {}, orders = {} }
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
            table.insert(cat.models, {
                raw = raw, display = flat, base = hfLBNorm(base), full = hfLBNorm(flat),
                variant = variant, points = hfLBPoints(desc), faction = hfLBFaction(desc),
            })
        end
    end
    for _, jsonStr in pairs(db["SpecialOrders"] or {}) do
        local raw = hfLBJsonField(jsonStr, "Nickname")
        if raw then
            local nick = hfLBUnescape(raw)
            local desc = hfLBUnescape(hfLBJsonField(jsonStr, "Description"))
            table.insert(cat.orders, { raw = raw, display = nick, full = hfLBNorm(nick), points = hfLBPoints(desc) })
        end
    end
    return cat
end

-- ---------- list parsing ----------

local HF_LB_SKIPPED_KEYS = {
    ["extra weapon"] = "Extra Weapon", ["extra weapons"] = "Extra Weapon",
    ["extra item"] = "Extra Item",     ["extra items"]   = "Extra Item",
}

function hfLBParse(text)
    local list = { name = nil, points = nil, models = {}, orders = {}, skipped = {}, unknown = {} }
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
                    local k = hfLBNorm(key)
                    local name = hfLBTrim(string.gsub(rest, "%[%s*%+?%d+%s*%]", ""))
                    if k == "special order" or k == "special orders" then
                        table.insert(list.orders, { name = name, points = pts, line = line })
                    elseif HF_LB_SKIPPED_KEYS[k] then
                        table.insert(list.skipped, line)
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

local function hfLBPickModel(cands, entry, faction)
    local best, bestScore, tie = nil, -1e9, false
    for _, m in ipairs(cands) do
        local s = 0
        if m.variant then
            s = s + (hfLBVariantMatches(m.variant, entry.weapons) and 10 or -5)
        end
        if faction and m.faction == faction then s = s + 3 end
        if entry.points and m.points == entry.points then s = s + 1 end
        if s > bestScore then best, bestScore, tie = m, s, false
        elseif s == bestScore then tie = true end
    end
    return best, tie
end

local function hfLBFindOrder(cat, name)
    local n = hfLBNorm(name)
    n = HF_LB_ORDER_ALIASES[n] or n
    for _, o in ipairs(cat.orders) do if o.full == n then return o end end
    -- drop a trailing "(Any Spartan)" style restriction note and retry
    local short = hfLBNorm(string.gsub(name, "%s*%b()%s*$", ""))
    short = HF_LB_ORDER_ALIASES[short] or short
    for _, o in ipairs(cat.orders) do if o.full == short then return o end end
    if #short < 4 then return nil end
    for _, o in ipairs(cat.orders) do
        if string.sub(o.full, 1, #short) == short or string.sub(short, 1, #o.full) == o.full then return o end
    end
    return nil
end

-- Resolve a parsed list against the catalogue. Pure function (testable offline).
function hfLBResolve(cat, list)
    local res = { models = {}, orders = {}, missing = {}, guessed = {}, faction = nil }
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

    for _, e in ipairs(list.models) do
        local cands = hfLBModelCandidates(cat, e.name)
        if #cands == 0 then
            table.insert(res.missing, e.line)
        else
            local m, tie = hfLBPickModel(cands, e, res.faction)
            table.insert(res.models, { entry = e, card = m })
            if tie and #cands > 1 then table.insert(res.guessed, e.name .. " -> " .. m.display) end
        end
    end
    for _, o in ipairs(list.orders) do
        local hit = hfLBFindOrder(cat, o.name)
        if hit then table.insert(res.orders, { entry = o, card = hit })
        else table.insert(res.missing, o.line) end
    end
    return res
end

-- ---------- UI ----------

function hfLBPanelsXml()
    local parts = {}
    table.insert(parts, [[
    <Button id="hfLBOpen" text="LIST BUILDER" onClick="hfLBToggle"
        rectAlignment="UpperLeft" offsetXY="]] .. (TOPBAR_X + 10) .. [[ ]] .. (TOPBAR_Y - 45) .. [["
        width="150" height="34" fontSize="16" fontStyle="Bold"
        color="#001A1ECC" textColor="#AEEBFF" />
]])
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
    if c and HF_LB_TRAYS[c] then return c end
    return nil
end

function hfLBToggle(player, value, id)
    local c = hfLBSeat(player)
    if not c then
        printToColor("List Builder: take a Blue, Red, Green or Pink seat first.", player.color, {1, 0.6, 0})
        return
    end
    hfLBOpenState[c] = not hfLBOpenState[c]
    UI.setAttribute("hfLB_" .. c, "active", hfLBOpenState[c] and "true" or "false")
end

function hfLBClose(player, value, id)
    local c = hfLBSeat(player)
    if c then
        hfLBOpenState[c] = false
        UI.setAttribute("hfLB_" .. c, "active", "false")
    end
end

function hfLBOnText(player, value, id)
    local c = hfLBSeat(player)
    if c then hfLBText[c] = value end
end

local function hfLBTrayObjects(c)
    local out = {}
    for _, g in ipairs(HF_LB_TRAYS[c] or {}) do
        local t = getObjectFromGUID(g)
        if t then table.insert(out, t) end
    end
    return out
end

function hfLBClearTrays(player, value, id)
    local c = hfLBSeat(player)
    if not c then return end
    for _, t in ipairs(hfLBTrayObjects(c)) do t.call("hfLBClear", { color = c }) end
    printToColor("List Builder: cleared your Character Trays.", c, {0.6, 0.9, 1})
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
        if #(HF_LB_TRAYS[c] or {}) > 0 then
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

    local list = hfLBParse(text)
    if #list.models == 0 and #list.orders == 0 then
        broadcastToColor("List Builder: no models or Special Orders found in that text.", c, {1, 0.3, 0.3})
        return
    end
    local res = hfLBResolve(cat, list)

    -- free trays for this colour
    local free = {}
    for _, t in ipairs(hfLBTrayObjects(c)) do
        if t.call("hfLBIsFree") then table.insert(free, t) end
    end
    if #hfLBTrayObjects(c) == 0 then
        broadcastToColor("List Builder: no Character Trays are set up for " .. c .. " yet.", c, {1, 0.3, 0.3})
        return
    end
    if #res.models > #free then
        broadcastToColor("List Builder: this list has " .. #res.models .. " models but only " .. #free ..
            " of your Character Trays are empty. Press Clear My Trays, then Build Team again.", c, {1, 0.3, 0.3})
        return
    end

    -- spawn: one model per tray, staggered
    local delay = 0
    local dbPts = 0
    for i, r in ipairs(res.models) do
        local tray = free[i]
        local nick = r.card.raw
        dbPts = dbPts + r.card.points
        Wait.time(function() tray.call("hfLBSpawnModel", { color = c, nickname = nick }) end, delay)
        delay = delay + HF_LB_SPAWN_GAP
    end
    local soTray = free[1] or hfLBTrayObjects(c)[1]
    local soCount = 0
    for _, r in ipairs(res.orders) do
        if soCount < HF_LB_MAX_SO then
            soCount = soCount + 1
            local nick = r.card.raw
            dbPts = dbPts + r.card.points
            Wait.time(function() soTray.call("hfLBSpawnSpecialOrder", { color = c, nickname = nick }) end, delay)
            delay = delay + 0.3
        end
    end

    -- report
    local title = list.name or "List"
    broadcastToColor("List Builder: building \"" .. title .. "\" - " .. #res.models .. " models, " .. soCount .. " Special Orders.", c, {0.4, 1, 0.4})
    for _, r in ipairs(res.models) do
        printToColor("  + " .. r.card.display .. "  [" .. r.card.points .. "]", c, {0.8, 1, 0.8})
    end
    for i, r in ipairs(res.orders) do
        if i <= HF_LB_MAX_SO then
            printToColor("  + Special Order: " .. r.card.display .. "  [" .. r.card.points .. "]", c, {0.8, 1, 0.8})
        end
    end
    if #res.orders > HF_LB_MAX_SO then
        printToColor("  ! Only " .. HF_LB_MAX_SO .. " Special Orders fit; the rest were skipped.", c, {1, 0.6, 0})
    end
    for _, g in ipairs(res.guessed) do
        printToColor("  ? Best guess: " .. g .. " (check this one)", c, {1, 0.85, 0.3})
    end
    for _, m in ipairs(res.missing) do
        printToColor("  x Couldn't find: " .. m, c, {1, 0.4, 0.4})
    end
    if #list.skipped > 0 then
        printToColor("  - Not imported yet (coming in the next step): " .. #list.skipped .. " extra weapon/item lines.", c, {0.7, 0.7, 0.7})
    end
    for _, u in ipairs(list.unknown) do
        printToColor("  - Ignored: " .. u, c, {0.7, 0.7, 0.7})
    end
    if list.points then
        printToColor("  List total " .. list.points.used .. " / " .. list.points.total ..
            " pts  |  mod card total " .. dbPts .. " pts (models + Special Orders, no weapons/items)", c, {0.6, 0.9, 1})
    end
end
