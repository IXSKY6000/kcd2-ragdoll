-- KCD II Libs/Tables/item/item.xml. A hand WUID resolves to a class GUID.
-- These lookups only back up missing or generic game events.
local rangedClasses={
    ["527027ff-a48d-4b81-9ebc-29d8176eca8f"]="carreau", -- archery_bloodTrail_kafkaCrossbow
    ["5c23394a-3300-4570-a8b7-ef1c11519047"]="fleche", -- bow_a
    ["5e7bca7b-844f-4d95-a122-1ce537d7e8be"]="fleche", -- bow_a_empty
    ["0fffb172-2183-4545-bbdb-01e04a3ff32f"]="fleche", -- bow_b
    ["db354284-2cf9-40a4-bcfc-e78d020204af"]="fleche", -- bow_b_a
    ["41f61fe6-c890-4b56-ab59-54492f6b62ec"]="fleche", -- bow_b_b
    ["ab49c45d-1012-4400-90ab-bd57aa10a72f"]="fleche", -- bow_b_b_empty
    ["9f79ce5e-ed24-4b21-97ae-7c921544f240"]="fleche", -- bow_b_empty
    ["d2011311-2315-43a1-a953-76432df04329"]="fleche", -- bow_c
    ["f54e6116-6c6c-4712-99a9-8a11e3416e2b"]="fleche", -- bow_c_b
    ["c6367565-6518-4b7c-8ca1-2dfb0c7a2055"]="fleche", -- bow_c_c
    ["b4a0b9c9-bf92-4cce-ad43-f20f57c892b9"]="fleche", -- bow_d
    ["77262956-daee-4a0e-9035-517569f18ef4"]="fleche", -- bow_d_a
    ["ae873e17-3e99-4dac-830b-3b484b9f887f"]="fleche", -- bow_e
    ["cd1fe169-bc3b-4c46-96d1-49d9109fbe5e"]="fleche", -- bow_e_a
    ["588c12c6-f0fb-4b3e-847d-ce1df2739e73"]="carreau", -- crossbowHeavyCheap01
    ["f0fb0494-6ebd-4c6a-bb9e-ef396db3c5d4"]="carreau", -- crossbowHeavyNormal01
    ["7673efc2-0566-4dde-9e18-f96c7790ce2e"]="carreau", -- crossbowLightCheap01
    ["a6fc95eb-9cf2-4554-ad72-9a9c09aae177"]="carreau", -- crossbowLightFancy01
    ["cb6ee20b-6eee-434c-af4c-8031502e2bec"]="carreau", -- crossbowLightNormal01
    ["b77f912a-042b-47ca-8f42-5fddbcad3763"]="carreau", -- crossbowMediumCheap01
    ["56287624-0cbb-48ff-bf0a-d61144f1a3a8"]="carreau", -- crossbowMediumFancy01
    ["48f25a62-e787-490e-83e9-9335bf303ef9"]="carreau", -- crossbowMediumNormal01
    ["0077dfa2-b9be-4ae3-ae59-2803ba49dfcb"]="fleche", -- cuman_bow_a
    ["feea3905-8f49-4098-83b5-7f5a572a45a8"]="fleche", -- cuman_bow_a_a
    ["ddf6c62b-75b6-47c7-b287-38269670815e"]="fleche", -- cuman_bow_a_b
    ["7b77a0e9-91cd-403f-be3e-6be6bac8e589"]="fleche", -- cuman_bow_b
    ["ea78735d-b371-46d4-a039-bef0ebbb088e"]="balle", -- handgonneNormal01
    ["2694bfef-be40-4fb2-901b-e010eaede3ec"]="balle", -- handgunFancy01
    ["2ba148d1-d33b-4e88-837c-5cc1e12c32ff"]="carreau", -- havirskyTurnajMediumCrossbow
    ["842c178a-54b8-4c2b-8255-77d430165320"]="balle", -- hookgunFancy01
    ["d9ccf323-7ca7-4d05-b8fb-213c748bb23e"]="balle", -- hookgunNormal01
    ["94de53e1-8874-4a64-9837-ae758cb62e8b"]="carreau", -- magickySip_pechCrossbow
    ["dbe25684-b1e2-4310-8156-e2da9bb60c0d"]="fleche", -- poi_skrysStarehoPytlaka_poachersBow
    ["1c7c82d9-ba66-4702-8988-e018df1d6200"]="fleche", -- prepadeni_banditBow
    ["e3d153b7-352d-4e0d-a998-6577d7aa6389"]="fleche", -- sedmStatecnych2_raneksBow
    ["71eb8e1d-86a9-47a4-8d75-9f4a2d76e813"]="fleche", -- zachranaPtacka_caponRewardBow
    ["808f9b56-d847-4e04-ba12-5a434012c6ff"]="carreau", -- zbranePanaSemina_sukCrossbow
}
local ammoClasses={
    fleche={
        "dfea5d01-b25c-414a-9ab4-6911a5f82118", -- arrow_crude
        "c49aa63a-07a6-4417-9f9b-97f2712a4cd0", -- arrow_cutting
        "13ba7468-11a2-483d-8cb9-25ce36a2d228", -- arrow_enh_cutting
        "802507e9-d620-47b5-ae66-08fcc314e26a", -- arrow_enh_hunting
        "a5b31bbc-1e11-4831-835b-c06d5b13a7da", -- arrow_enh_piercing
        "7db6b854-e307-4a47-ba39-943190b2469e", -- arrow_enh_precise
        "710e3706-8974-404b-b23a-6f51670ef1ed", -- arrow_hunting
        "ad6f0f01-aec4-44d1-982c-1210eb01b74a", -- arrow_normal
        "e5b3f681-3714-4623-97be-4015fa454797", -- arrow_piercing
        "d5e6764d-18ba-44cb-8dd0-6640a17785a8", -- arrow_precise
        "c20b2a42-8d5c-48bc-ad24-a4a529207ca9", -- arrow_tournament
        "d2a18521-696e-42be-adf3-0b82ad84d8bc", -- battle_arrow
        "1abe5629-ffc4-4693-9cd7-700ea75e3386", -- poi_strelnice_blackArrow
    },
    carreau={
        "ec38d11f-63ca-4dac-b9f5-ce4ff648b59c", -- battle_bolt
        "bcdd6887-8c80-4bae-8aa6-567574a75867", -- bolt_crude
        "7b0531bd-cbd8-4f35-a626-a872467e4fd4", -- bolt_cutting
        "e6652736-4cb4-42e9-b012-050064405f37", -- bolt_enh_cutting
        "b738d184-4ae1-4d74-8fac-b8db1943b1d4", -- bolt_enh_hunting
        "c82f1a8d-3617-42b7-98a9-36e96ff71294", -- bolt_enh_piercing
        "081fc4a1-25e9-4492-8dc8-2d9d6668c07a", -- bolt_enh_precise
        "67c11981-a636-42d8-8bb2-84f5170825eb", -- bolt_fine
        "40337bef-e965-4a60-abee-695e9a784fa4", -- bolt_hunting
        "8460003f-637f-4713-92c9-4954037c4b9c", -- bolt_normal
        "166b4c7b-5e17-48db-bf0d-02f24eacdcbf", -- bolt_piercing
        "1ed55cb8-80bd-4190-981b-146dc916d434", -- bolt_precise
        "a431da4e-3472-4bc8-9817-f5357ebf853b", -- bolt_tournament
        "55e0731f-4658-485e-96cd-74bda87edcd0", -- magickySip_magickaSipka
        "ad5bcf05-c082-4ead-be9c-2f16c6d3dde7", -- posledniPomazani_bohutaOpBolt
    },
    balle={
        "fb30c64e-2360-4ed7-b805-531b3424fe4d", -- battle_shot
        "f10ded12-a41c-40bf-a8ae-883d4e845059", -- shot_ball
        "b302ee9d-d64c-4dc2-b045-05cd7d238eb4", -- shot_scatter
    },
}

local function heldRanged(hero)
    if not ItemManager or not ItemManager.GetItem then return end
    for hand=0,1 do
        local id=handItem(hero,hand)
        if id then
            local ok,item=pcall(ItemManager.GetItem,id)
            if ok and type(item)=="table" and type(item.class)=="string" then
                local kind=rangedClasses[item.class:lower()]
                if kind then return kind end
            end
        end
    end
end

local function ammoCount(inv,kind)
    local total=0
    for _,class in ipairs(ammoClasses[kind]) do
        local n=optional(inv,"GetCountOfClass",class)
        if type(n)~="number" or n<0 or n~=math.floor(n) then return end
        total=total+n
    end
    return total
end
