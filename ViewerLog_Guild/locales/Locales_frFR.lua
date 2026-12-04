local addonName, ns = ...

-- Localisation ViewerLog_Guild. Table et ns.L propres à la dépendance.

ns.locales = {}

ns.locales["frFR"] = {
    -- scanner/Guild.lua — nom de fallback pour un onglet sans nom
    GUILD_TAB_FALLBACK = "Onglet ",
}


ns.L = _G.ViewerLogAPI.NewTranslator("VLG", ns.locales)
