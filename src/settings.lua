-- One registry for defaults, validation, help and shareable exports.
local parameters={
    {"actif",1,0,1,"Controleur 0 non, 1 oui",true},
    {"contact",1,0,1,"Contacts physiques avec les corps",true},
    {"pnj",1,0,1,"Inclure les objets tenus par les PNJ",true},
    {"force",1,0.5,1.25,"Reactivite du suivi de la forme"},
    {"longueur",0.85,0.2,1.6,"Longueur estimee en metres si les dimensions manquent"},
    {"visible",1,0,1,"Montrer les formes de test",true},
    {"axe",3,1,3,"Axe local estime 1 X, 2 Y, 3 Z",true},
    {"inverse",0,0,1,"Inverser le sens de l'axe estime",true},
    {"mort",1,0,1,"Interrompre la reaction de mort une fois",true},
    {"tout",0,0,1,"Test des contacts avec tous les solides (fed_tout)",true},
    {"passage",1,0,1,"Reduire temporairement le recul visuel sur les corps",true}
}
local cfg={}
local function defaults()
    for _,p in ipairs(parameters) do cfg[p[1]]=p[2] end
end
defaults()
