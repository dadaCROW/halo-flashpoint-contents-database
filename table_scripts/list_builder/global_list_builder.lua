
-- ============================================================
-- LIST BUILDER  (HF LIST BUILDER)  -- TEST BUILD
-- Paste an export from the official Halo Flashpoint list builder and the
-- mod loads the team onto the player's Character Trays.
--   Phase 1: models (one per Character Tray) + Special Orders.
--   Weapons, Extra Weapons and Extra Items are read but not spawned yet;
--   weapon lines are used to pick the right model card variant.
-- ============================================================

local HF_LB_DB_GUID = "7de691"

-- Tray slots per seat colour, in fill order (first model -> first slot).
-- Near row first (closest to the player), then left to right from the
-- player's seat. Each slot holds either a Cortana (CTI) chip or a
-- Character Tray. Building a list turns the chips it needs into trays;
-- Clear My Trays turns them back into chips. {x, z, tray rotation Y}
local HF_LB_SLOTS = {
    Blue  = { {-41.37, -20.06, 180}, {-30.36, -20.05, 180}, {-41.37, -14.26, 180}, {-30.36, -14.27, 180} },
    Red   = { {-30.33,  20.05,   0}, {-41.35,  20.04,   0}, {-30.33,  14.25,   0}, {-41.35,  14.26,   0} },
    Green = { { 41.39,  19.93,   0}, { 30.37,  19.93,   0}, { 41.39,  14.13,   0}, { 30.37,  14.14,   0} },
    Pink  = { { 30.31, -20.06, 180}, { 41.32, -20.05, 180}, { 30.31, -14.27, 180}, { 41.32, -14.27, 180} },
}
local HF_LB_SLOT_RADIUS = 1.5       -- how close (table units) an object must be to count as "in" a slot
local HF_LB_CHIP_BAG    = "623776"  -- infinite bag of CTI chips (used to put chips back)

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

local function hfLBIsChip(o) return string.find(o.getName() or "", "Cortana Tactical Imprint", 1, true) ~= nil end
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
                    if isTray then out[i].tray = o elseif not out[i].tray then out[i].chip = o end
                end
            end
        end
    end
    return out
end

-- Swap a CTI chip for the Character Tray it carries; cb(tray) once the tray has loaded.
local function hfLBChipToTray(chip, slot, cb)
    local ok, json = pcall(function() return chip.call("hfLBGetTrayJSON") end)
    if not ok or type(json) ~= "string" or json == "" then return false end
    local p = chip.getPosition()
    chip.destruct()
    spawnObjectJSON({
        json = json,
        position = { slot[1], p.y + 0.05, slot[2] },
        rotation = { 0, slot[3], 0 },
        callback_function = function(tray)
            tray.setLock(true)
            Wait.frames(function() if cb then cb(tray) end end, 20)
        end,
    })
    return true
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

function hfLBClearTrays(player, value, id)
    local c = hfLBSeat(player)
    if not c then return end
    local n, noBag = 0, false
    for _, e in ipairs(hfLBScanSlots(c)) do
        local tray = e.tray
        if tray then
            n = n + 1
            pcall(function() tray.call("hfLBClear", { color = c }) end)
            local y = tray.getPosition().y
            Wait.frames(function()
                if not tray.isDestroyed() then tray.destruct() end
                if not hfLBChipToSlot(e.slot, y) then noBag = true end
            end, 15)
        end
    end
    Wait.frames(function()
        if noBag then
            printToColor("List Builder: cleared your trays, but the CTI chip bag (" .. HF_LB_CHIP_BAG .. ") is missing, so no chips were put back.", c, {1, 0.6, 0})
        else
            printToColor("List Builder: cleared " .. n .. " Character Tray(s) back to CTI chips.", c, {0.6, 0.9, 1})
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

    -- usable slots for this colour: empty trays first-come, chips get converted
    local slots = hfLBScanSlots(c)
    local usable, occupied = {}, 0
    for _, e in ipairs(slots) do
        if e.tray then
            local ok, free = pcall(function() return e.tray.call("hfLBIsFree") end)
            if ok and free then table.insert(usable, e) else occupied = occupied + 1 end
        elseif e.chip then
            table.insert(usable, e)
        end
    end
    if #res.models > #usable then
        local msg = "List Builder: this list has " .. #res.models .. " models but only " .. #usable ..
            " of your " .. #slots .. " tray slots are free"
        if occupied > 0 then msg = msg .. ". Press Clear My Trays, then Build Team again." else msg = msg .. "." end
        broadcastToColor(msg, c, {1, 0.3, 0.3})
        return
    end

    -- spawn: one model per slot, staggered. Chips become trays first.
    local delay = 0
    local dbPts = 0
    local soHolder = {}   -- the tray that will receive the Special Orders
    for i, r in ipairs(res.models) do
        local e = usable[i]
        local nick = r.card.raw
        dbPts = dbPts + r.card.points
        local spawnOn = function(tray)
            if i == 1 then soHolder.tray = tray end
            tray.call("hfLBSpawnModel", { color = c, nickname = nick })
        end
        if e.tray then
            if i == 1 then soHolder.tray = e.tray end
            Wait.time(function() spawnOn(e.tray) end, delay)
        else
            Wait.time(function()
                if not hfLBChipToTray(e.chip, e.slot, spawnOn) then
                    printToColor("  x Couldn't open the CTI chip for " .. r.card.display .. " (old chip script?)", c, {1, 0.4, 0.4})
                end
            end, delay)
        end
        delay = delay + HF_LB_SPAWN_GAP
    end
    if #res.models == 0 then
        -- Special Orders only: use any tray we already have, or open the first chip
        for _, e in ipairs(slots) do if e.tray then soHolder.tray = e.tray break end end
        if not soHolder.tray and usable[1] and usable[1].chip then
            hfLBChipToTray(usable[1].chip, usable[1].slot, function(t) soHolder.tray = t end)
        end
    end
    local soCount = 0
    local soDelay = delay + 1.0
    for _, r in ipairs(res.orders) do
        if soCount < HF_LB_MAX_SO then
            soCount = soCount + 1
            local nick = r.card.raw
            dbPts = dbPts + r.card.points
            Wait.time(function()
                Wait.condition(
                    function() soHolder.tray.call("hfLBSpawnSpecialOrder", { color = c, nickname = nick }) end,
                    function() return soHolder.tray ~= nil and not soHolder.tray.isDestroyed() end,
                    15,
                    function() printToColor("  x Special Order " .. nick .. " timed out (no tray ready).", c, {1, 0.4, 0.4}) end)
            end, soDelay)
            soDelay = soDelay + 0.3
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
