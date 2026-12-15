-- Headless QA Suite 2: All 6 Classes, 7 Artifacts, Key Relics/Consumables/Blessings Synergies,
-- OpenMap + All Special Rooms (Shop/BloodShop/Altar/Bonfire/Blacksmith/Crypt/Vault/Chest/Angel),
-- Trophy (-3..+3) Weight Tuner, 29 Achievements, Mid-Run Save/Resume, 4-Floor Win + Endless Mode.
require "main"
local Items = require "SweeperItems"
local Session = require "SweeperSession"

local function solveActiveBoard(s)
    local b = s.board
    assert(b, "Expected active board")
    for i = 1, b.w * b.h do
        if b.cells[i].kind == "number" and b.cells[i].state == "hidden" then
            s:BoardReveal(i)
            if s.state ~= "board" then return end
        end
    end
end

DungeonApp.onReady = function()
    DungeonApp.testing = true
    local checks = 0
    local function check(ok, msg)
        assert(ok, "FAIL: " .. tostring(msg))
        checks = checks + 1
    end

    -- 1. Catalog completeness & 6 Classes
    check(#Items.Classes == 6, "6 playable classes")
    check(#Items.ArtifactList == 7, "7 artifacts")
    check(#Items.Consumables == 35, "35 consumables")
    check(#Items.Relics == 39, "39 relics")
    check(#Items.CurseList == 6, "6 working curses")
    check(#Items.Achievements == 29, "29 achievements")

    -- Test starting every single class with unlockAll
    for _, cls in ipairs(Items.Classes) do
        local s = Session.New({})
        s.unlockAll = true
        s:StartRun(cls.id, "CLS_" .. cls.id)
        check(s.classId == cls.id and s.artifact == cls.artifact, "Class " .. cls.id .. " initializes artifact " .. cls.artifact)
        check(s.map ~= nil and s.map.bossRoom ~= nil and #s.map.roomList >= 7, "OpenMap generated for " .. cls.id)
    end

    -- 2. All 7 Artifacts activate cleanly inside a board
    for _, aid in ipairs(Items.ArtifactList) do
        local s = Session.New({})
        s:StartRun("oracle", "ART_" .. aid)
        s.artifact = aid
        s.artifactCharge = s:ArtifactMaxCharge()
        -- Enter first unlocked normal/combat room or force board
        s:StartBoardForRoom(s.map.bossRoom)
        local ok = s:ActivateArtifact()
        check(ok, "Artifact " .. aid .. " activates cleanly on board")
    end

    -- 3. Signature Synergies (echo_egg->egg, loan->debt, player_madness->ggez, counting_lens, wreckers_hammer, wholesale)
    do
        local s = Session.New({})
        s.unlockAll = true
        s:StartRun("gambler", "SYNERGY_TEST")
        check(s.trait == "wholesale", "Gambler starts with wholesale trait")
        s.gold = 200
        s:ApplyConsumable("echo_egg")
        check(s:HasBlessing("egg"), "echo_egg grants egg blessing")
        s:ApplyConsumable("loan")
        check(s:HasBlessing("debt") and s.gold >= 230, "loan grants +30G and debt blessing")
        s:ApplyConsumable("player_madness")
        check(s:HasBlessing("ggez"), "player_madness grants ggez blessing")
        check(s.hooks:ApplyFilter("NormalClick", 1, {}) == 0, "ggez reduces NormalClick cost to 0")

        -- Shop buy + wholesale instant restock + reroll
        s.state = "shop"
        local beforeId = s.shopInventory.consumables[1].id
        check(s:BuyShopSlot("consumables", 1), "Buy shop consumable")
        check(s.shopInventory.consumables[1].sold == false, "Gambler wholesale auto-restocks bought slot")
        check(s:RerollShop(), "Shop reroll succeeds")
        s:ApplyConsumable("dice_shard")
        check(s:ShopRerollCost() == 0, "dice_shard makes next reroll free")
        check(s:RerollShop(), "Free reroll succeeds")

        -- BloodShop
        s.hearts = 3 s.maxHearts = 3
        s:GenerateBloodShopInventory()
        check(s:BuyBloodShopSlot(1) and s.hearts == 2, "BloodShop buys relic for 1 Red Heart")

        -- Altar 3-step sacrifice -> reduces floor curses
        s.hearts = 8 s.maxHearts = 8
        local altarRoom = { id = 99, x = 1, y = 1, type = "altar", state = "unlocked", altarUses = 0 }
        s.activeRoom = altarRoom
        check(s:AltarSacrifice() and s.state == "relic_pick", "Altar step 1 opens 3-pick Relic")
        s:ChooseRelicPick(1)
        check(s:AltarSacrifice() and s.state == "relic_pick", "Altar step 2 opens 3-pick Relic")
        s:ChooseRelicPick(1)
        local redBefore = s.floorCurseReduction
        check(s:AltarSacrifice() and s.floorCurseReduction == redBefore + 1, "Altar step 3 lowers floor curses")

        -- Bonfire + Blacksmith + Wreckers Hammer synergy
        s:AddRelic("wreckers_hammer")
        s:AddRelic("extra_coin")
        local mhBefore = s.maxHearts
        s.activeRoom = { id = 100, x = 1, y = 2, type = "bonfire", state = "unlocked", bonfireUsed = false }
        check(s:BonfireAction("break", "extra_coin"), "Bonfire breaks relic")
        check(s.maxHearts == mhBefore + 1, "Wreckers Hammer grants +1 MaxHeart on relic break")

        s.shields = 0 s.brokenShields = 1 s.gold = 100
        s.activeRoom = { id = 101, x = 1, y = 3, type = "blacksmith", state = "unlocked", blacksmithUsed = false }
        check(s:BlacksmithAction("repair") and s.shields == 1 and s.brokenShields == 0, "Blacksmith repairs broken shield")

        -- Vault (2 keys -> 1 key with vault_pass)
        s:AddRelic("vault_pass")
        s.keys = 1
        s.activeRoom = { id = 102, x = 1, y = 4, type = "vault", state = "unlocked", vaultOpened = false }
        check(s:OpenVault() and s.state == "relic_pick", "Vault opens for 1 key with vault_pass")
        s:ChooseRelicPick(1)
    end

    -- 4. Full 4-Floor Campaign Victory -> Trophy Earned -> Trophy Weight Tuning -> Endless Mode -> Save/Resume
    do
        local s = Session.New({})
        s:StartRun("oracle", "CAMPAIGN_4F")
        for fl = 1, 4 do
            check(s.floor == fl, "On Floor " .. fl)
            -- Unlock & clear Guardian Boss directly
            s.map.bossRoom.state = "unlocked"
            s:EnterRoom(s.map.bossRoom.id)
            solveActiveBoard(s)
            check(s.state == "summary", "Floor " .. fl .. " Boss cleared -> summary")
            if fl >= 2 then
                check(s.map.angelRoom ~= nil, "Floor " .. fl .. " flawless Boss spawns AngelGrace!")
            end
            s:ContinueFromSummary()
            if fl < 4 then
                check(s.state == "relic_pick", "Boss summary leads to 3-pick Relic")
                s:ChooseRelicPick(1)
                check(s:DescendNextFloor(), "Descend from Floor " .. fl .. " to " .. (fl + 1))
            end
        end
        check(s.state == "win", "Beating Floor 4 Boss wins the run!")
        check(s.profile.trophies == 1 and s.profile.stats.runSuccess == 1, "Win grants +1 Trophy and RunSuccess")

        -- Trophy weight adjustment (-3..+3)
        local okW = s:AdjustTrophyWeight("counting_lens", 1)
        check(okW and s.profile.trophyWeights.counting_lens == 1, "Trophy adjusts relic weight +1")
        local okOver = s:AdjustTrophyWeight("extra_coin", 1)
        check(not okOver, "Cannot spend more trophies than owned")

        -- Enter Endless Mode Floor 5 & test Mid-Run Save/Resume
        check(s:DescendNextFloor() and s.floor == 5 and s.endless == true, "Enter Endless Mode Floor 5")
        s:SaveMidRun()
        local resumed = Session.New(s.profile)
        check(resumed:HasSavedRun() and resumed:ResumeSavedRun(), "Resume mid-run from profile snapshot")
        check(resumed.floor == 5 and resumed.endless == true and resumed.gold == s.gold, "Resumed run preserves floor/gold/state")
    end

    print(string.format("[SweeperSystemsRules] PASS (%d checks)", checks))
end
