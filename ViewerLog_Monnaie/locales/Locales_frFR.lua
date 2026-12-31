local addonName, ns = ...

-- Localisation ViewerLog_Monnaie. Table et ns.L propres à la dépendance.

ns.locales = ns.locales or {}

ns.locales["frFR"] = {
    TT_OWNED_BY   = "Possédé par",
    TT_TOTAL      = "Total",
    TT_WARBAND = "Bataillon",
}

ns.L = _G.ViewerLogAPI.NewTranslator("VLM", ns.locales)
