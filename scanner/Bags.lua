local addonName, ns = ...

-- Scanner sacs.
-- BAG_UPDATE arrive en rafale : sacs dirty marqués, un seul scan à la frame suivante.

local wipe = wipe

local pendingBags = {}

local function ExecuteScan()
    local charData = ns.GetCurrentCharData()
    if not charData then return end

    charData.bags = charData.bags or {}

    -- File vide → scan complet (login/logout/entering).
    if not next(pendingBags) then
        for bag = 0, 5 do pendingBags[bag] = true end
    end

    for bag in pairs(pendingBags) do
        if bag >= 0 and bag <= 5 then
            ns.ScanContainerInto(bag, charData.bags)
        end
    end
    wipe(pendingBags)

    ns.InvalidateIndexChar()
    ns.RefreshItemTooltip()
end

-- Point d'entrée appelé par Init.lua.
function ns.ScanBags(reason, bagID)
    if reason == "BAG_UPDATE" then
        if ns._isLoggingOut then return end
        if bagID then pendingBags[bagID] = true end
    else
        -- Scan complet (ENTERING_WORLD, LOGOUT, MANUAL).
        wipe(pendingBags)
    end
    ns.RunNextFrame(ExecuteScan)
end
