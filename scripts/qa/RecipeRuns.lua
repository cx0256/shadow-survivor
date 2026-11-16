-- Same shopping economy and movement policy, choose recipe evolution or spend
-- the voucher on a free weapon instead. This compares routes, not a pure buff.
require "qa/Engagement"
---@type fun()
local compare=DungeonApp.onReady
DungeonApp.onReady=function()
    for starter=1,3 do
        for _,enabled in ipairs({false,true}) do
            rawset(_G,"DungeonEngagementConfig",{starter=starter,seeds={20261025},strategies={"adaptive"},recipes=enabled})
            compare()
        end
    end
    for _,route in ipairs({"cleave","breaker"}) do
        rawset(_G,"DungeonEngagementConfig",{starter=1,seeds={20261023,20261024,20261025,20261104},
            strategies={"circle","adaptive"},swordRoute=route})
        compare()
    end
    -- Same seeds, economy and visible-objective policy across both maps.
    -- Include the new heavy route as well as all three original recipes.
    for arena=1,2 do
        for _,build in ipairs({{1,"cleave"},{1,"breaker"},{2,"cleave"},{3,"cleave"}}) do
            rawset(_G,"DungeonEngagementConfig",{starter=build[1],swordRoute=build[2],arena=arena,
                seeds={20261023,20261024,20261025,20261104},strategies={"raider"},guardChallenges=true})
            compare()
        end
    end
    for contract=1,4 do
        for arena=1,2 do
            for _,build in ipairs({{1,"cleave"},{1,"breaker"},{2,"cleave"},{3,"cleave"}}) do
                rawset(_G,"DungeonEngagementConfig",{starter=build[1],swordRoute=build[2],arena=arena,contract=contract,
                    seeds={20261023,20261024},strategies={"raider"}})
                compare()
            end
        end
    end
    for contract=1,4 do
        for _,build in ipairs({{1,"cleave"},{1,"breaker"},{2,"cleave"},{3,"cleave"}}) do
            rawset(_G,"DungeonEngagementConfig",{starter=build[1],swordRoute=build[2],arena=2,theme=2,contract=contract,
                seeds={20261023,20261024},strategies={"raider"}})
            compare()
        end
    end
    rawset(_G,"DungeonEngagementConfig",nil)
    print("[RecipeRunChecks] one-hundred-eighteen baseline and thirty-two theme runs completed")
end
