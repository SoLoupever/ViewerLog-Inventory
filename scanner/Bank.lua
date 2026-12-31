local addonName, ns = ...

-- Scanner banque personnelle.
-- Conteneurs : onglets CharacterBankTab_N via Enum.BagIndex (seuls ceux
-- présents sur ce client sont retenus).
-- Module isolé : ne connaît pas l'état "banque ouverte" (géré par Init.lua),
-- mais reste auto-protégé par la garde anySlots ci-dessous.

local wipe = wipe

-- ── Construction dynamique de la liste de conteneurs ──────────────
local BANK_CONTAINERS = {}
for i = 1, 9 do
    local val = Enum and Enum.BagIndex and Enum.BagIndex["CharacterBankTab_" .. i]
    if val then
        BANK_CONTAINERS[#BANK_CONTAINERS + 1] = val
    end
end

-- ── Table de lookup ────────────────────────────────────────────────
-- ns.IsBankBag(bagID)  → routage BAG_UPDATE dans Init.lua
-- ns.BANK_BAG_SET[bag] → vérité migration PLAYER_ENTERING_WORLD
local BANK_BAG_SET = {}
for _, bag in ipairs(BANK_CONTAINERS) do
    BANK_BAG_SET[bag] = true
end
ns.BANK_BAG_SET = BANK_BAG_SET

function ns.IsBankBag(bagID)
    return BANK_BAG_SET[bagID] == true
end

-- ── Scan (debounce via ns.RunNextFrame) ───────────────────────────
local _pendingBankBags = {}
local _bankFull = false -- un scan complet demandé ne doit pas devenir partiel

local function ExecuteBankScan()
    -- Garde : aucun slot lisible = banque fermée / données pas reçues.
    -- On préserve l'existant et on sort (protège même si l'appelant oublie
    -- de vérifier l'état "banque ouverte").
    local anySlots = false
    for _, bag in ipairs(BANK_CONTAINERS) do
        if (C_Container.GetContainerNumSlots(bag) or 0) > 0 then
            anySlots = true
            break
        end
    end
    if not anySlots then
        wipe(_pendingBankBags)
        _bankFull = false
        return
    end

    local charData = ns.GetCurrentCharData()
    if not charData then return end

    charData.bank = charData.bank or {}

    -- Bags dirty uniquement ; scan complet demandé (ou file vide) → tout.
    if _bankFull or not next(_pendingBankBags) then
        for _, bag in ipairs(BANK_CONTAINERS) do _pendingBankBags[bag] = true end
        _bankFull = false
    end

    for bag in pairs(_pendingBankBags) do
        ns.ScanContainerInto(bag, charData.bank)
    end
    wipe(_pendingBankBags)

    ns.InvalidateIndexChar()
    ns.RefreshItemTooltip()
end

-- ns.ScanBank()      → scan complet
-- ns.ScanBank(bagID) → scan partiel du bag modifié (BAG_UPDATE)
function ns.ScanBank(bagID)
    if bagID then
        _pendingBankBags[bagID] = true
    else
        _bankFull = true
    end
    ns.RunNextFrame(ExecuteBankScan)
end
