local addonName, ns = ...

-- Scanner sacs.
-- BAG_UPDATE arrive en rafale : sacs dirty marqués, un seul scan à la frame suivante.

local wipe = wipe

local pendingBags = {}
local fullPending = false -- un scan complet demandé ne doit pas devenir partiel

local function ExecuteScan()
    local charData = ns.GetCurrentCharData()
    if not charData then return end

    charData.bags = charData.bags or {}

    -- Scan complet demandé (login/logout/entering) ou file vide.
    if fullPending or not next(pendingBags) then
        for bag = 0, 5 do pendingBags[bag] = true end
        fullPending = false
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
        fullPending = true
    end
    ns.RunNextFrame(ExecuteScan)
end
