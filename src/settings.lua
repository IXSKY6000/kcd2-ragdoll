-- One registry for defaults, validation, help and shareable exports.
local parameters={
    {"actif",1,0,1,"Controleur 0 non, 1 oui",true},
    {"force",1,0.5,1.25,"Intensite generale"},
    {"reveil",1,0,1,"Maintenir le corps actif au sol",true},
    {"roulis",1,0,1.5,"Intensite du roulis, 0 pour couper"},
    {"bras",1,0,1.5,"Impulsions des avant-bras, 0 pour couper"},
    {"sol",1.1,0.5,4,"Secondes de mouvement au sol"}
}
local cfg={}
local function defaults()
    for _,p in ipairs(parameters) do cfg[p[1]]=p[2] end
end
defaults()
