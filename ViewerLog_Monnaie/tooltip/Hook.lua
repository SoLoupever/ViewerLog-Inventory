local addonName, ns = ...

-- Infobulle monnaies : hook sur Enum.TooltipDataType.Currency (indépendant
-- du hook Item du core, aucune collision). Réutilise les réglages partagés
-- réglages ViewerLogAPI.GetSetting (pas de préférences parallèles). Style calqué sur
-- core/tooltip/Hook.lua pour rester cohérent.

local ICON = {
    HORDE    = "|TInterface\\Icons\\PVPCurrency-Honor-Horde:14:14:0:0|t",
    ALLIANCE = "|TInterface\\Icons\\PVPCurrency-Honor-Alliance:14:14:0:0|t",
}

-- ── Cache couleurs de classe ──────────────────────────────────────
-- Duplication volontaire de core/tooltip/Hook.lua (ns du core inaccessible).
local classHex = {}
local function GetClassHex(class)
    if not classHex[class] then
        local c = (RAID_CLASS_COLORS and RAID_CLASS_COLORS[class])
               or { r = 0.8, g = 0.8, b = 0.8 }
        classHex[class] = string.format("FF%02x%02x%02x",
            math.floor(c.r * 255 + 0.5),
            math.floor(c.g * 255 + 0.5),
            math.floor(c.b * 255 + 0.5))
    end
    return classHex[class]
end

local WARBAND_ICON = "|T6124644:14:14:0:0|t"

-- ── Monnaies de bataillon ─────────────────────────────────────────
-- Même solde pour tous les personnages : on ne les additionne pas.
-- Retourne la quantité partagée, ou nil si la monnaie est par personnage.
local function GetAccountWideQuantity(vlAPI, currencyID)
    local info = C_CurrencyInfo and C_CurrencyInfo.GetCurrencyInfo
        and C_CurrencyInfo.GetCurrencyInfo(currencyID)
    local accountWide = info and info.isAccountWide

    local latest, latestAt = 0, -1
    for _, key in ipairs(vlAPI.GetAllCharacters()) do
        local d = vlAPI.GetCharacterByKey(key)
        local entry = d and d.currencies and d.currencies[currencyID]
        if entry then
            if entry.isAccountWide then accountWide = true end
            if (entry.updatedAt or 0) > latestAt then
                latest, latestAt = entry.quantity or 0, entry.updatedAt or 0
            end
        end
    end

    if not accountWide then return nil end
    -- Valeur en direct si disponible, sinon le scan le plus récent.
    return info and info.quantity or latest
end

local function AddHeader(tooltip, total)
    tooltip:AddLine(" ")
    tooltip:AddDoubleLine(
        ns.L("TT_OWNED_BY"),
        string.format("|cffb266ff%s :|r  |cffffffff%d|r", ns.L("TT_TOTAL"), total),
        1, 0.80, 0, 1, 1, 1)
end

-- ── Injection dans l'infobulle ────────────────────────────────────

local function AppendCurrencyInfo(tooltip, currencyID)
    local vlAPI = _G.ViewerLogAPI
    if not vlAPI or not vlAPI.GetSetting or not vlAPI.GetAllCharacters or not vlAPI.GetCharacterByKey then return end

    if vlAPI.GetSetting("hideTooltip") or vlAPI.GetSetting("disableTooltip") then return end
    if vlAPI.GetSetting("tooltipOnShift") and not IsShiftKeyDown() then return end

    local showIcons = not vlAPI.GetSetting("hideTooltipIcons")
    local showRealm = not vlAPI.GetSetting("hideRealmTooltip")

    local shared = GetAccountWideQuantity(vlAPI, currencyID)
    if shared then
        if shared > 0 and not vlAPI.GetSetting("hideWarbandTooltip") then
            AddHeader(tooltip, shared)
            local left = (showIcons and WARBAND_ICON .. " " or "")
                .. "|cffd4af37" .. ns.L("TT_WARBAND") .. "|r"
            tooltip:AddDoubleLine(left, string.format("|cffffffff%d|r", shared), 1, 1, 1, 1, 1, 1)
        end
        return
    end

    local rows, total = {}, 0

    for _, key in ipairs(vlAPI.GetAllCharacters()) do
        local d = vlAPI.GetCharacterByKey(key)
        local entry = d and d.currencies and d.currencies[currencyID]
        local qty = entry and entry.quantity or 0
        if qty > 0 then
            local charName, realmName = key:match("^(.+)@(.+)$")
            rows[#rows + 1] = { char = charName, realm = realmName, class = d.class, faction = d.faction, qty = qty }
            total = total + qty
        end
    end

    if #rows == 0 then return end

    table.sort(rows, function(a, b) return a.qty > b.qty end)

    AddHeader(tooltip, total)

    for _, r in ipairs(rows) do
        local hex = GetClassHex(r.class or "WARRIOR")

        local factionIcon = ""
        if showIcons then
            if     r.faction == "Horde"    then factionIcon = ICON.HORDE    .. " "
            elseif r.faction == "Alliance" then factionIcon = ICON.ALLIANCE .. " "
            end
        end

        local left
        if showRealm then
            left = string.format("%s|c%s%s|r |c%s(%s)|r", factionIcon, hex, r.char, hex, r.realm)
        else
            left = string.format("%s|c%s%s|r", factionIcon, hex, r.char)
        end

        tooltip:AddDoubleLine(left, string.format("|cffffffff%d|r", r.qty), 1, 1, 1, 1, 1, 1)
    end
end

-- ── Enregistrement du hook ──────────────────────────────────────────
-- Toujours enregistré : disableTooltip est testé à chaque affichage
-- (AppendCurrencyInfo), donc réactivable sans /reload.

-- Midnight : les données d'infobulle peuvent être « secrètes » (illisibles
-- pour un addon) ; on les ignore.
local function IsSecret(value)
    return issecretvalue ~= nil and issecretvalue(value)
end

if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum.TooltipDataType and Enum.TooltipDataType.Currency then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Currency, function(tooltip, data)
        if not data or IsSecret(data) then return end
        local id = data.id
        if not IsSecret(id) and not id then id = data.currencyID end
        if IsSecret(id) or not id then return end
        AppendCurrencyInfo(tooltip, id)
    end)
end
