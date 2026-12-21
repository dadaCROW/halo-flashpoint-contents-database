

--== 📋 LIST BUILDER HOOKS (HF LIST BUILDER — TEST BUILD) ==--
-- Called by the Global List Builder. Each hook reuses the tray's normal
-- spawn path, so a pasted list behaves exactly like picking from the menus:
-- the ModelCard lands on the tray and spawns its model, Special Orders go to
-- the colour's Special Order slots, and Clear Contents removes everything.

function hfLBIsFree()
    return not loadoutActive
end

function hfLBSpawnModel(params)
    if loadoutActive then return false end
    activePlayerColour = resolveColour(params and params.color)
    local sp = pd(activePlayerColour).spawnPositions
    spawnFromDB("ModelCards", params.nickname, sp.character, 1, params.points)
    loadoutActive   = true
    currentStage    = nil
    selectedFaction = nil
    self.clearButtons()
    showMainMenu()
    return true
end

function hfLBSpawnSpecialOrder(params)
    activePlayerColour = resolveColour(params and params.color)
    onAltCardSelected(4, params.nickname, params.nickname)
    self.clearButtons()
    showMainMenu()
    return true
end

function hfLBClear(params)
    returnContents(nil, resolveColour(params and params.color), false)
end

-- Fireteam (Det) Upgrades: same as picking them in the Det Upgrades menu and
-- pressing Done - they land in this colour's Det Upgrade zones.
function hfLBSpawnDetUpgrades(params)
    activePlayerColour = resolveColour(params and params.color)
    altDetSelected = {}
    for _, n in ipairs(params.nicknames or {}) do altDetSelected[n] = true end
    pcall(function() hfDetZones(true) end)
    onAltDetDone(nil, activePlayerColour, false)
    return true
end

-- Command Upgrades: same as the Command menu + Done (taken from the Command bag).
function hfLBSpawnCommandUpgrades(params)
    activePlayerColour = resolveColour(params and params.color)
    altCommandSelected = {}
    for _, n in ipairs(params.nicknames or {}) do altCommandSelected[n] = true end
    onAltCommandDone(nil, activePlayerColour, false)
    return true
end

-- Extra Weapons / Extra Items: spawned loose at a world position (just above
-- the trays) for the player to drag onto the right model. Tracked by this
-- tray, so Clear Contents / Clear My Trays removes them too.
function hfLBSpawnLoose(params)
    activePlayerColour = resolveColour(params and params.color)
    local p = params.position
    spawnFromDBWorld(params.category, params.nickname,
        { position = { x = p[1], y = p[2], z = p[3] }, rotation = params.rotation }, params.bagIndex or 3)
    return true
end

-- Weapon add-ons listed under a model (e.g. M11 Combat Knife, Energy Dagger):
-- same as the tray's weapon menus - melee/secondary weapons go to the
-- secondary weapon slot, anything else to the primary slot.
function hfLBSpawnWeapon(params)
    activePlayerColour = resolveColour(params and params.color)
    local sp = pd(activePlayerColour).spawnPositions
    local nick = params.nickname
    if secondaryWeapons[nick] then
        spawnFromDB("WeaponUpgrades", nick, sp.weaponAlt1, 2)
        slotActive.secondaryWeaponActive = true
    else
        spawnFromDB("WeaponUpgrades", nick, sp.weapon, 2)
        slotActive.primaryWeaponActive = true
    end
    self.clearButtons()
    showMainMenu()
    return true
end
