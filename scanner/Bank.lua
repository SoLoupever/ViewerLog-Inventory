local addonName, ns = ...

-- Scanner banque personnelle.
-- Conteneurs : -1 (legacy direct), 6–11 (legacy bags), -3 (réactifs),
-- CharacterBankTab_1…6 (onglets TWW, ajoutés dynamiquement si l'enum existe).
-- Module isolé : ne connaît pas l'état "banque ouverte" (géré par Init.lua),
-- mais reste auto-protégé par la garde anySlots ci-dessous.

local wipe = wipe

-- ── Construction dynamique de la liste de conteneurs ──────────────
local BANK_CONTAINERS = { -1, 6, 7, 8, 9, 10, 11, -3 }
do
    local tabNames = {
        "CharacterBankTab_1", "CharacterBankTab_2", "CharacterBankTab_3",
        "CharacterBankTab_4", "CharacterBankTab_5", "CharacterBankTab_6",
    }
    for _, name in ipairs(tabNames) do
        local val = Enum and Enum.BagIndex and Enum.BagIndex[name]
        if val then
            BANK_CONTAINERS[#BANK_CONTAINERS + 1] = val
        end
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
        return
    end

    local charData = ns.GetCurrentCharData()
    if not charData then return end

    charData.bank = charData.bank or {}

    -- Bags dirty uniquement ; file vide (appel bare) → scan complet.
    local scanAll = not next(_pendingBankBags)
    if scanAll then
        for _, bag in ipairs(BANK_CONTAINERS) do _pendingBankBags[bag] = true end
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
        wipe(_pendingBankBags)
    end
    ns.RunNextFrame(ExecuteBankScan)
end
