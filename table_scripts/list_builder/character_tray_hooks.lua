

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
