local addonName, ns = ...

-- Scanner courrier (boîte aux lettres).
-- Le contenu du courrier n'est lisible que boîte ouverte : Init.lua
-- tient l'état _mailOpen et n'appelle ScanMail que dans ce cas. On réécrit
-- alors charData.mail EN ENTIER (même vide) pour refléter les retraits — un
-- courrier vidé ne laisse donc pas de résidu dans l'index.
-- Debounce via ns.RunNextFrame (MAIL_INBOX_UPDATE arrive en rafale). Format : charData.mail = { { id, count }, ... }.
-- charData.mailExpiresAt : timestamp epoch d'expiration du message le
-- plus proche (précision jour seulement, cf. GetInboxHeaderInfo), nil si
-- boîte vide. Consommé par la dépendance ViewerLog_Reminder.

local ATTACH_MAX = _G.ATTACHMENTS_MAX_RECEIVE or 16
local DAY_SECONDS = 86400

local function ExecuteMailScan()
    -- Boîte refermée avant la frame suivante : plus rien de lisible.
    if not ns.IsMailOpen() then return end

    local charData = ns.GetCurrentCharData()
    if not charData then return end

    -- Réécriture complète, indexée à plat (le courrier n'a pas de slots stables).
    local mail = {}
    local nearestDaysLeft = nil
    local numItems = GetInboxNumItems() or 0
    for index = 1, numItems do
        -- Un seul appel : daysLeft (7e retour) + itemCount (8e) ; 0 = argent seul → on saute les pièces jointes.
        local daysLeft, itemCount = select(7, GetInboxHeaderInfo(index))
        if itemCount and itemCount > 0 then
            for attach = 1, ATTACH_MAX do
                local _, itemID, _, count = GetInboxItem(index, attach)
                if itemID then
                    -- expiresAt : permet à l'index d'ignorer un courrier expiré.
                    mail[#mail + 1] = { id = itemID, count = count or 1,
                        expiresAt = daysLeft and math.floor(time() + daysLeft * DAY_SECONDS) or nil }
                end
            end
        end
        -- Expiration : la plus proche, message avec ou sans pièce jointe (l'argent seul expire aussi).
        if daysLeft and (not nearestDaysLeft or daysLeft < nearestDaysLeft) then
            nearestDaysLeft = daysLeft
        end
    end

    charData.mail = (#mail > 0) and mail or nil
    charData.mailScannedAt = time()
    charData.mailExpiresAt = nearestDaysLeft and (time() + nearestDaysLeft * DAY_SECONDS) or nil

    ns.InvalidateIndexChar()
    ns.RefreshItemTooltip()
end

-- Appelé par Init.lua uniquement quand la boîte aux lettres est ouverte.
function ns.ScanMail()
    ns.RunNextFrame(ExecuteMailScan)
end
