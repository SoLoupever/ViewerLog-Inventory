local addonName, ns = ...

-- Index infobulle (lazy rebuild).
-- Les scanners marquent les sources invalidées ; le rebuild n'a lieu qu'au
-- moment où l'infobulle le demande (GetTooltipEntry). O(1) par scan.
-- Sources propres : chars (sacs, banque, courrier, enchères), warband.
-- Un scan du perso courant n'invalide que ce perso (InvalidateIndexChar).
-- Autres modules : ns.RegisterIndexSource(name, rebuild).
--
-- ns.tooltipIndex[itemID] = {
--   chars        = { ["Nom@Realm"] = { char, realm, class, faction, bagCount, bankCount, mailCount, auctionCount } },
--   warbandCount = N,
--   sources      = { [name] = { total = N, labels = { [label] = N } } },
-- }

ns.tooltipIndex = {}

-- ── Drapeaux d'invalidation ───────────────────────────────────────
-- Sale au chargement : le premier accès construit l'index.
local pending    = { chars = true, warband = true }
local anyPending = true
local builders   = {}   -- [name] = function(idx)

-- Rebuild partiel par personnage : seuls les persos sales sont réindexés.
local dirtyChars = {}   -- [key] = true
local charItems  = {}   -- [key] = { [itemID] = true } (ids indexés pour ce perso)
local touched    = {}   -- ids à re-tester pour le nettoyage

-- Invalide une ou plusieurs sources ({ chars = true, ... }).
function ns.InvalidateIndex(sources)
    for name in pairs(sources) do
        if pending[name] ~= nil then
            pending[name] = true
            anyPending = true
        end
    end
end

function ns.InvalidateIndexAll()
    for name in pairs(pending) do pending[name] = true end
    anyPending = true
end

-- Invalide un seul personnage ("Nom@Realm"), le perso courant par défaut.
function ns.InvalidateIndexChar(key)
    key = key or ns.vl.GetCurrentCharacterKey()
    if not key or pending.chars then return end
    dirtyChars[key] = true
    anyPending = true
end

-- ── Entrées ───────────────────────────────────────────────────────

local function GetEntry(idx, id)
    local entry = idx[id]
    if not entry then
        entry = { chars = {}, warbandCount = 0 }
        idx[id] = entry
    end
    return entry
end

local function GetCharEntry(idx, id, key, charName, realmName, data)
    local entry = GetEntry(idx, id)
    local ce = entry.chars[key]
    if not ce then
        charItems[key][id] = true
        ce = {
            char         = charName,
            realm        = realmName,
            class        = data.class,
            faction      = data.faction,
            bagCount     = 0,
            bankCount    = 0,
            mailCount    = 0,
            auctionCount = 0,
        }
        entry.chars[key] = ce
    end
    return ce
end

-- Parcourt les objets d'un conteneur (slots[bag][slot] = item | id).
local function ForEachItem(slots, fn)
    for _, slotData in pairs(slots) do
        if type(slotData) == "table" then
            for _, item in pairs(slotData) do
                local id    = type(item) == "table" and item.id    or item
                local count = type(item) == "table" and item.count or 1
                if id then fn(id, count) end
            end
        end
    end
end

-- Indexe un conteneur (sacs ou banque) d'un perso.
local function IndexContainer(idx, slots, field, key, charName, realmName, data)
    if not slots then return end
    ForEachItem(slots, function(id, count)
        local ce = GetCharEntry(idx, id, key, charName, realmName, data)
        ce[field] = ce[field] + count
    end)
end

-- Durée de conservation d'un invendu renvoyé par courrier.
local RETURNED_MAIL_SECONDS = 30 * 86400

-- Courrier : liste plate { { id, count, expiresAt? }, ... }.
local function IndexMail(idx, mail, key, charName, realmName, data)
    if not mail then return end
    for _, item in ipairs(mail) do
        local id = item.id
        if id and not (item.expiresAt and item.expiresAt < time()) then
            local ce = GetCharEntry(idx, id, key, charName, realmName, data)
            ce.mailCount = ce.mailCount + (item.count or 1)
        end
    end
end

-- Enchère terminée (vendue ou renvoyée) : ne plus la compter si la boîte a été
-- relue depuis (l'invendu est alors compté dans le courrier) ou après 30 jours.
-- La donnée reste dans la sauvegarde.
local function IsAuctionStale(data, id)
    local expireAt = data.auctionExpireAt and data.auctionExpireAt[id]
    if not expireAt then return false end
    local now = time()
    if expireAt > now then return false end
    return (data.mailScannedAt or 0) > expireAt
        or now > expireAt + RETURNED_MAIL_SECONDS
end

-- Enchères : { [itemID] = quantité }.
local function IndexAuctions(idx, auctions, key, charName, realmName, data)
    if not auctions then return end
    for id, count in pairs(auctions) do
        if not IsAuctionStale(data, id) then
            local ce = GetCharEntry(idx, id, key, charName, realmName, data)
            ce.auctionCount = ce.auctionCount + count
        end
    end
end

-- ── Rebuilds partiels ─────────────────────────────────────────────

-- Indexe un perso ; les refs précédentes de entry.chars doivent être retirées.
local function IndexChar(idx, key, charName, realmName, data)
    local seen = charItems[key]
    if seen then wipe(seen) else charItems[key] = {}; seen = charItems[key] end
    IndexContainer(idx, data.bags, "bagCount",  key, charName, realmName, data)
    IndexContainer(idx, data.bank, "bankCount", key, charName, realmName, data)
    IndexMail(idx, data.mail, key, charName, realmName, data)
    IndexAuctions(idx, data.auctions, key, charName, realmName, data)
end

local function RebuildChars(idx)
    -- Efface les entrées chars sans remplacer les tables (moins de GC).
    for _, entry in pairs(idx) do
        wipe(entry.chars)
    end
    ns.vl.ForEachCharacter(function(charName, realmName, data)
        IndexChar(idx, charName .. "@" .. realmName, charName, realmName, data)
    end)
    wipe(dirtyChars)
end

local function RebuildDirtyChars(idx)
    for key in pairs(dirtyChars) do
        local seen = charItems[key]
        if seen then
            for id in pairs(seen) do
                local entry = idx[id]
                if entry then entry.chars[key] = nil end
                touched[id] = true
            end
        end
        local charName, realmName = key:match("^(.+)@(.+)$")
        local data = charName and ns.vl.GetCharacter(charName, realmName)
        if data then
            IndexChar(idx, key, charName, realmName, data)
            for id in pairs(charItems[key]) do touched[id] = true end
        else
            charItems[key] = nil
        end
    end
    wipe(dirtyChars)
end

local function RebuildWarband(idx)
    for _, entry in pairs(idx) do
        entry.warbandCount = 0
    end

    local warband = ns.GetStore().warbandBank
    if warband then
        ForEachItem(warband, function(id, count)
            local entry = GetEntry(idx, id)
            entry.warbandCount = entry.warbandCount + count
        end)
    end
end

builders.chars   = RebuildChars
builders.warband = RebuildWarband

-- ── Sources externes ──────────────────────────────────────────────

-- rebuild(add) : add(itemID, count, label) pour chaque objet possédé.
-- Un échec de la source n'affecte pas l'index des autres.
function ns.RegisterIndexSource(name, rebuild)
    if type(name) ~= "string" or type(rebuild) ~= "function" then return false end
    builders[name] = function(idx)
        for _, entry in pairs(idx) do
            local s = entry.sources and entry.sources[name]
            if s then
                s.total = 0
                if s.labels then wipe(s.labels) end
            end
        end
        local ok, err = pcall(rebuild, function(id, count, label)
            local entry = GetEntry(idx, id)
            local sources = entry.sources
            if not sources then
                sources = {}
                entry.sources = sources
            end
            local s = sources[name]
            if not s then
                s = { total = 0 }
                sources[name] = s
            end
            s.total = s.total + count
            if label then
                s.labels = s.labels or {}
                s.labels[label] = (s.labels[label] or 0) + count
            end
        end)
        if not ok then geterrorhandler()(err) end
    end
    pending[name] = true
    anyPending = true
    return true
end

-- ── Nettoyage ──────────────────────────────────────────────────────
-- Retire les entrées devenues vides (borne la taille de l'index).
local function IsEmpty(entry)
    if next(entry.chars) ~= nil or entry.warbandCount > 0 then return false end
    if entry.sources then
        for _, s in pairs(entry.sources) do
            if s.total > 0 then return false end
        end
    end
    return true
end

local function PruneEmptyEntries(idx)
    for id, entry in pairs(idx) do
        if IsEmpty(entry) then idx[id] = nil end
    end
end

local function ApplyPending()
    local idx = ns.tooltipIndex
    anyPending = false

    local full = false
    for name, flag in pairs(pending) do
        if flag then
            pending[name] = false
            builders[name](idx)
            full = true
        end
    end
    if next(dirtyChars) then RebuildDirtyChars(idx) end

    if full then
        PruneEmptyEntries(idx)
        wipe(touched)
    else
        for id in pairs(touched) do
            local entry = idx[id]
            if entry and IsEmpty(entry) then idx[id] = nil end
            touched[id] = nil
        end
    end
end

-- ── Rebuild complet ────────────────────────────────────────────────
function ns.BuildTooltipIndex()
    local idx = ns.tooltipIndex
    for k in pairs(idx) do idx[k] = nil end
    wipe(dirtyChars)
    ns.InvalidateIndexAll()
    ApplyPending()
end

-- ── Accès lazy (appelé par ViewerLog_Tooltip) ─────────────────────
-- Coût nul si rien n'a changé depuis le dernier appel.
function ns.GetTooltipEntry(itemID)
    if anyPending then ApplyPending() end
    return ns.tooltipIndex[itemID]
end
