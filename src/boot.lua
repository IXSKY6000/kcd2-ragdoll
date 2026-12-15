-- Fallback for installs which discover Systems scripts before the mod entry point.
if not FedhoriaKCD and Script and Script.ReloadScript then
    Script.ReloadScript("Scripts/Mods/fedhoria_kcd.lua")
end
