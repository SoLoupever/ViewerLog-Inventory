local addonName, ns = ...

-- ViewerLog_Tooltip : infobulle d'objet.
-- Addon séparé dépendant de ViewerLog : le désactiver (section Dépendances
-- du panneau, ou liste d'addons) coupe entièrement le hook, sans /reload
-- côté cœur. Lit l'index de possession via l'API publique _G.ViewerLogAPI
-- (pas d'accès au ns interne de ViewerLog), y compris pour les options
-- d'affichage (icônes / guilde / bataillon / royaume) via GetSetting.

local VL = _G.ViewerLogAPI
if not VL then return end   -- ViewerLog absent : rien à injecter.

local L = VL.L

-- ── Icônes ───────────────────────────────────────────────────────

local ICON = {
    HORDE    = "|TInterface\\Icons\\PVPCurrency-Honor-Horde:14:14:0:0|t",
    ALLIANCE = "|TInterface\\Icons\\PVPCurrency-Honor-Alliance:14:14:0:0|t",
    WARBAND  = "|T6124644:14:14:0:0|t",
    GUILD    = "|TInterface\\Icons\\Achievement_GuildPerk_MobileBanking:14:14:0:0|t",
}

-- ── Cache couleurs de classe ──────────────────────────────────────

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

-- ── Icône du personnage (faction) ─────────────────────────────────

local function FactionIcon(faction)
    if     faction == "Horde"    then return ICON.HORDE
    elseif faction == "Alliance" then return ICON.ALLIANCE
    end
end

-- ── Tri des personnages (tables réutilisées entre appels) ─────────

local list, totals = {}, {}

local function ByTotal(a, b)
    local ta, tb = totals[a], totals[b]
    if ta ~= tb then return ta > tb end
    if a.char ~= b.char then return (a.char or "") < (b.char or "") end
    return (a.realm or "") < (b.realm or "")
end

-- ── Injection dans l'infobulle ────────────────────────────────────

local function AppendInfo(tooltip, itemID)
    if not itemID then return end

    -- Désactivation "douce" via la case du menu ViewerLog (addon reste chargé).
    if VL.GetSetting("disableTooltip") then return end
    if VL.GetSetting("tooltipOnShift") and not IsShiftKeyDown() then return end

    local entry = VL.GetTooltipEntry(itemID)
    if not entry then return end

    local showIcons  = not VL.GetSetting("hideTooltipIcons")
    local showGuild  = not VL.GetSetting("hideGuildTooltip")
    local showRealm  = not VL.GetSetting("hideRealmTooltip")
    local showWarband = not VL.GetSetting("hideWarbandTooltip")

    local hasChars   = next(entry.chars)       ~= nil
    local hasWarband = (entry.warbandCount     or 0) > 0 and showWarband
    local guildInfo  = entry.sources and entry.sources.guild
    local guildTotal = guildInfo and guildInfo.total or 0
    local hasGuild   = guildTotal > 0 and showGuild
    if not hasChars and not hasWarband and not hasGuild then return end

    -- Total par personnage (une seule passe) + total général de l'en-tête.
    wipe(list); wipe(totals)
    local n, preTotal = 0, 0
    for _, ce in pairs(entry.chars) do
        local total = (ce.bagCount or 0) + (ce.bankCount or 0) + (ce.mailCount or 0) + (ce.auctionCount or 0)
        if total > 0 then
            n = n + 1
            list[n] = ce
            totals[ce] = total
            preTotal = preTotal + total
        end
    end
    if hasWarband then preTotal = preTotal + entry.warbandCount end
    if hasGuild   then preTotal = preTotal + guildTotal end

    tooltip:AddLine(" ")
    tooltip:AddDoubleLine(
        L("TT_OWNED_BY"),
        string.format("|cffb266ff%s :|r  |cffffffff%d|r", L("TT_TOTAL"), preTotal),
        1, 0.80, 0, 1, 1, 1)

    -- ── Personnages ───────────────────────────────────────────
    if n > 1 then table.sort(list, ByTotal) end
    local shown = math.min(n, VL.GetSetting("tooltipCharLimit"))

    for i = 1, shown do
        local ce  = list[i]
        local hex = GetClassHex(ce.class or "WARRIOR")

        local icon = showIcons and FactionIcon(ce.faction)
        local prefix = icon and (icon .. " ") or ""

        local left
        if showRealm then
            left = string.format("%s|c%s%s|r |c%s(%s)|r",
                prefix, hex, ce.char, hex, ce.realm)
        else
            left = string.format("%s|c%s%s|r", prefix, hex, ce.char)
        end

        local parts = {}
        if (ce.bagCount  or 0) > 0 then
            parts[#parts+1] = string.format("|cffffffff%d :|r |cffa335ee%s|r", ce.bagCount,  L("TT_BAG"))
        end
        if (ce.bankCount or 0) > 0 then
            parts[#parts+1] = string.format("|cffffffff%d :|r |cffa335ee%s|r", ce.bankCount, L("TT_BANK"))
        end
        if (ce.mailCount or 0) > 0 then
            parts[#parts+1] = string.format("|cffffffff%d :|r |cffa335ee%s|r", ce.mailCount, L("TT_MAIL"))
        end
        if (ce.auctionCount or 0) > 0 then
            parts[#parts+1] = string.format("|cffffffff%d :|r |cffa335ee%s|r", ce.auctionCount, L("TT_AUCTION"))
        end

        tooltip:AddDoubleLine(left, table.concat(parts, "  |cff444444·|r  "),
            1, 1, 1, 1, 1, 1)
    end

    if n > shown then
        tooltip:AddLine(string.format("|cff888888%s|r", string.format(L("TT_MORE"), n - shown)))
    end

    -- ── Bataillon ─────────────────────────────────────────────
    if hasWarband then
        local left  = (showIcons and ICON.WARBAND .. " " or "") ..
                      "|cffd4af37" .. L("TT_WARBAND") .. "|r"
        local right = string.format("|cffffffff%d|r", entry.warbandCount)
        tooltip:AddDoubleLine(left, right, 1, 1, 1, 1, 1, 1)
    end

    -- ── Guildes ───────────────────────────────────────────────
    if hasGuild then
        if guildInfo.labels then
            for gName, gCount in pairs(guildInfo.labels) do
                local left  = (showIcons and ICON.GUILD .. " " or "") ..
                              "|cff40c0ff" .. L("TT_GUILD") .. " " .. gName .. "|r"
                local right = string.format("|cffffffff%d|r", gCount)
                tooltip:AddDoubleLine(left, right, 1, 1, 1, 1, 1, 1)
            end
        end
    end
end

-- Midnight : les données d'infobulle peuvent être « secrètes » (illisibles
-- pour un addon) ; on les ignore.
local function IsSecret(value)
    return issecretvalue ~= nil and issecretvalue(value)
end

-- ── Enregistrement du hook ────────────────────────────────────────
-- Toujours enregistré tant que l'addon est chargé. Deux niveaux d'arrêt :
-- masquage doux via le réglage disableTooltip (testé dans AppendInfo),
-- ou déchargement complet en désactivant l'addon (section Dépendances).

if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item,
        function(tooltip, data)
            if not data or IsSecret(data) then return end
            local id = data.id
            if IsSecret(id) or not id then return end
            AppendInfo(tooltip, id)
        end)
else
    -- Compatibilité versions antérieures.
    GameTooltip:HookScript("OnTooltipSetItem", function(tooltip)
        local _, link = tooltip:GetItem()
        if not IsSecret(link) and link then
            AppendInfo(tooltip, tonumber(link:match("item:(%d+)")))
        end
    end)
end
