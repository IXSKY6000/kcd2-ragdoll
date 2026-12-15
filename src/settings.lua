-- One registry for defaults, validation, help and shareable exports.
local parameters={
    {"actif",1,0,1,"Controleur 0 non, 1 oui",true},
    {"force",1,0.5,1.25,"Intensite generale"},
    {"mains",2,0,2,"Nombre de mains au sol",true},
    {"guide",1,0,1,"Guidage physique temporaire des mains au sol",true},
    {"prise",1,0.2,1.6,"Force des bras"},
    {"ventre",0,0,1,"0 impact ou ventre, 1 toujours ventre",true},
    {"reveil",1,0,1,"Maintenir le corps actif au sol",true},
    {"roulis",1,0,1.5,"Intensite du roulis, 0 pour couper"},
    {"sol",3.2,1,4,"Secondes de mouvement au sol"},
    {"appuis",1,0,1.3,"Duree relative des pas, 0 pour couper"}
}
local cfg={}
local function defaults()
    for _,p in ipairs(parameters) do cfg[p[1]]=p[2] end
end
defaults()
