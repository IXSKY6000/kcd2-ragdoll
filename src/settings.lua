-- One registry for defaults, validation, help and shareable exports.
local parameters={
    {"actif",1,0,1,"Controleur 0 non, 1 oui",true},
    {"contact",1,0,1,"Suivi des capteurs et impulsions",true},
    {"pnj",1,0,1,"Inclure les objets tenus par les PNJ",true},
    {"force",5,0,10,"Armes de melee | 0 arret, 1-2 local, au-dessus de 2 projection, 10 vecteur 3D"},
    {"force_poing",5,0,10,"Poings | 0 arret, 1-2 local, au-dessus de 2 projection, 10 vecteur 3D"},
    {"longueur",0.85,0.2,1.6,"Longueur estimee en metres si les dimensions manquent"},
    {"visible",1,0,1,"Montrer les formes de test",true},
    {"axe",3,1,3,"Axe local estime 1 X, 2 Y, 3 Z",true},
    {"inverse",0,0,1,"Inverser le sens de l'axe estime",true},
    {"mort",2,0,2,"0 jeu, 1 interruption COCO, 2 ragdoll direct",true},
    {"tout",0,0,1,"Etendre le test aux objets mobiles (fed_tout)",true},
    {"delai",150,0,500,"Delai de projection en millisecondes, 0 des que possible",true},
    {"levee",3,0,3,"Armes de melee | levee au coup fatal en m/s, 0 desactive"},
    {"levee_poing",3,0,3,"Poings | levee au coup fatal en m/s, 0 desactive"},
    {"levee_projectile",0,0,3,"Tirs du joueur | levee au coup fatal en m/s, 0 desactive"},
    {"projectile",4,0,20,"Tirs du joueur | 0 arret, 4 par defaut, 10 test, 20 maximum"}
}
local cfg={}
local function defaults()
    for _,p in ipairs(parameters) do cfg[p[1]]=p[2] end
end
defaults()

local function meleeForce(fist)
    return fist and cfg.force_poing or cfg.force
end
local function meleeLift(fist)
    return fist and cfg.levee_poing or cfg.levee
end
local function projectsMelee()
    return cfg.force>2 or cfg.force_poing>2
end
