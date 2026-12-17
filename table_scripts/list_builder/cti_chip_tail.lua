-- CTI chip script after the embedded Character Tray JSON (newObjectJSON).
-- The embedded tray JSON is the standard Character Tray with character_tray_hooks.lua appended.

function onLoad()
    self.createButton({
        label="",
        click_function="replaceSelf",
        function_owner=self,
        position={0, 0.1, 0},
        rotation={0,0,0},
        width=625,
        height=625,
        color={1,0,0,0},
        tooltip="Press to launch Character Tray"
    })
end

-- Used by the Global List Builder to turn this chip into a Character Tray.
function hfLBGetTrayJSON()
    return newObjectJSON
end

function replaceSelf(obj, player_color, alt_click)
    local pos = self.getPosition()
    local rot = self.getRotation()

    spawnObjectJSON({
        json = newObjectJSON,
        position = pos,
        rotation = {0, rot.y, 0},   -- face the same way as the chip (fixes Green/Red sides)
        callback_function = function(spawned)
            spawned.setLock(false)
        end
    })

    self.destruct()
end
