-- Normal movement, skills and economy; the policy pursues visible map goals.
require "qa/Engagement"
---@type fun()
local compare=DungeonApp.onReady
DungeonApp.onReady=function()
    for starter=1,3 do
        DungeonEngagementConfig={starter=starter,seeds={20261023,20261024,20261025,20261104},strategies={"raider","stay"}}
        compare()
        for _,enabled in ipairs({false,true}) do
            DungeonEngagementConfig={starter=starter,seeds={20261023,20261024,20261025,20261104},
                strategies={"stay"},arena=2,guardChallenges=enabled}
            compare()
        end
    end
    for _,enabled in ipairs({false,true}) do
        DungeonEngagementConfig={starter=1,swordRoute="breaker",arena=2,seeds={20261023,20261024},
            strategies={"stay"},guardChallenges=enabled}
        compare()
    end
    DungeonEngagementConfig=nil
    print("[ObjectiveRuns] 24 original-arena exit/stay and 28 gallery guard-choice comparisons completed")
end
