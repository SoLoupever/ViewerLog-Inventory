local addonName, ns = ...

-- Utilitaires communs aux scanners d'objets.

-- Exécute chaque fn une seule fois à la frame suivante (rafales d'événements).
local queue, running = {}, {}
local armed, frame = false, nil

local function Flush(self)
    armed = false
    self:SetScript("OnUpdate", nil)
    queue, running = running, queue
    for fn in pairs(running) do
        running[fn] = nil
        local ok, err = pcall(fn)
        if not ok then geterrorhandler()(err) end
    end
end

function ns.RunNextFrame(fn)
    queue[fn] = true
    if armed then return end
    armed = true
    frame = frame or CreateFrame("Frame", "ViewerLog_ItemsDeferFrame")
    frame:SetScript("OnUpdate", Flush)
end

-- Reconstruit l'infobulle d'objet affichée avec l'index à jour.
function ns.RefreshItemTooltip()
    -- RefreshData garde la source (sac, banque…) et relance les ajouts.
    if GameTooltip:IsShown() and GameTooltip.RefreshData then
        local _, link = GameTooltip:GetItem()
        if link then GameTooltip:RefreshData() end
    end
end
