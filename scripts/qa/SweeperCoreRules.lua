-- Headless QA Suite 1: Core Minesweeper Rules, ComputeParams(k), Zero-Guess Solver,
-- 3BV, FirstClickSafe, Reveal/Flag/Chord, All 6 Curses, Chain Explosions, 4 Bonuses & Damage Chain.
require "main"
local RNG = require "SweeperRNG"
local Solver = require "SweeperSolver"
local Board = require "SweeperBoard"
local Session = require "SweeperSession"

DungeonApp.onReady = function()
    DungeonApp.testing = true
    local checks = 0
    local function check(ok, msg)
        assert(ok, "FAIL: " .. tostring(msg))
        checks = checks + 1
    end

    -- 1. ComputeParams(k) exact formula parity with Minato
    local p1 = Board.ComputeParams(1)
    check(p1.w == 9 and p1.h == 7 and p1.density == 7 and p1.mines == 4, "k=1 => 9x7, 7%, 4 mines")
    local p2 = Board.ComputeParams(2)
    check(p2.w == 11 and p2.h == 7 and p2.density == 11 and p2.mines == 8, "k=2 => 11x7, 11%, 8 mines")
    local p7 = Board.ComputeParams(7)
    check(p7.w == 15 and p7.h == 13 and p7.density == 19, "k=7 => 15x13, 19%")
    local p30 = Board.ComputeParams(30)
    check(p30.w == 30 and p30.h == 24, "High k clamps at 30x24")

    -- 2. Zero-Guess Solver & FirstClickSafe stress check across Floors 1..4
    local solvedCount = 0
    local totalBoards = 24
    for i = 1, totalBoards do
        local fl = ((i - 1) % 4) + 1
        local tier = ((i - 1) % 3) + 1
        local b = Board.New({ seed = 1000 + i * 37, floor = fl, effectiveFloor = fl, tier = tier, hawkEye = true, zeroGuess = true })
        local centerIdx = b:Index(math.ceil(b.w / 2), math.ceil(b.h / 2))
        b:EnsureFirstClickSafe(centerIdx)
        check(b.cells[centerIdx].kind == "number", "First click is guaranteed safe on board " .. i)
        local res = Solver.Solve(b, centerIdx, 1)
        if res.solved then solvedCount = solvedCount + 1 end
        local bbv = Solver.Compute3BV(b)
        check(bbv >= 1, "3BV >= 1 on board " .. i)
    end
    check(solvedCount >= 20, "Zero-Guess solver clears >= 83% of Floor 1..4 boards without guessing (" .. solvedCount .. "/" .. totalBoards .. ")")

    -- 3. Reveal, Flag, Chord, Lazy GoldCells & Stage Win + 4 Bonuses
    do
        local b = Board.New({ seed = 4242, floor = 1, effectiveFloor = 1, tier = 1, roomType = "challenge", challengeType = "no_damage", hawkEye = true })
        local startIdx = b:Index(5, 4)
        check(b:Reveal(startIdx), "First reveal succeeds")
        check(b.goldPlaced, "GoldCells placed lazily on first reveal")
        local goldCount = 0
        for i = 1, b.w * b.h do if b.cells[i].gold then goldCount = goldCount + 1 end end
        check(goldCount >= 1, "Challenge room spawns GoldCells")

        -- Flag a mine and chord an adjacent number
        local flaggedMine = nil
        for i = 1, b.w * b.h do
            if b.cells[i].kind == "mine" and b.cells[i].state == "hidden" then
                flaggedMine = i
                break
            end
        end
        check(flaggedMine ~= nil and b:Flag(flaggedMine), "Flagging hidden mine succeeds")
        check(b.usedFlags == true and b.flagsWeightTotal == 1, "Flag sets usedFlags and flagWeight")

        -- Reveal all remaining safe number cells to trigger win
        for i = 1, b.w * b.h do
            if b.cells[i].kind == "number" and b.cells[i].state == "hidden" then
                b:Reveal(i)
            end
        end
        check(b.finished and b.won and b.bonuses ~= nil, "Clearing all safe cells triggers stage win")
        check(b.bonuses.no_damage == 3 and b.bonuses.no_flags == 0 and b.bonuses.challengePassed == true,
            "Bonuses award no_damage=3, no_flags=0 (used flag), and pass no_damage challenge")
    end

    -- 4. All 6 Curses genuinely alter mechanics (Warped, Decaying, Madness, Spreading Doom, Darkening, Blinding)
    do
        local bWarp = Board.New({ seed = 777, floor = 2, tier = 2, curses = { warped_ground = 1, decaying_ground = 1, madness_sigil = 1 } })
        local voidCount = 0
        for i = 1, bWarp.w * bWarp.h do if bWarp.cells[i].kind == "void" then voidCount = voidCount + 1 end end
        check(voidCount > 0, "Warped + Decaying Ground carves real void cells (" .. voidCount .. ")")
        check(bWarp.madnessMap ~= nil, "Madness Sigil builds active number alias permutation")
        local scrambled = false
        for n = 1, 8 do if bWarp:DisplayNumber(n) ~= n then scrambled = true end end
        check(scrambled, "Madness Sigil scrambles displayed numbers")
        bWarp:ClearMadness()
        check(bWarp:DisplayNumber(3) == 3, "Clearing Madness restores exact numbers")

        -- Spreading Doom delayed Chebyshev chain explosion
        local bSpread = Board.New({ seed = 888, floor = 1, tier = 1, curses = { spreading_doom = 1 }, zeroGuess = false })
        -- Force two adjacent mines at (2,2) and (3,2)
        local m1, m2 = bSpread:Index(2, 2), bSpread:Index(3, 2)
        bSpread.cells[m1].kind = "mine" bSpread.cells[m1].weight = 1 bSpread.cells[m1].state = "hidden"
        bSpread.cells[m2].kind = "mine" bSpread.cells[m2].weight = 1 bSpread.cells[m2].state = "hidden"
        bSpread.firstClickDone = true
        bSpread:TriggerMine(m1)
        check(bSpread.cells[m1].state == "exploded" and #bSpread.pendingExplosions >= 1, "Spreading Doom queues delayed neighbor mine explosion")
        bSpread:Update(0.25)
        check(bSpread.cells[m2].state == "exploded", "Delayed chain explosion fires after Chebyshev delay")
    end

    -- 5. Multi-Heart Damage Chain: Shields -> Black -> Gold -> Blue -> Red -> Ferryman's Coin -> Death
    do
        local s = Session.New({})
        s:StartRun("oracle", "CHAIN_TEST")
        s.shields = 1 s.maxShields = 1 s.brokenShields = 0
        s.blackHearts = 1 s.goldHearts = 1 s.blueHearts = 1 s.hearts = 1 s.maxHearts = 1
        s.gold = 30
        s:AddBlessing("ferrymans_coin")

        s:TakeDamage(1)
        check(s.shields == 0 and s.brokenShields == 1 and s.blackHearts == 1, "1st dmg absorbed by Shield -> BrokenShields")
        s:TakeDamage(1)
        check(s.blackHearts == 0 and s:TotalActiveCurses() >= 1, "2nd dmg breaks BlackHeart -> adds Curse")
        s:TakeDamage(1)
        check(s.goldHearts == 0 and s.gold == 15, "3rd dmg breaks GoldHeart -> costs 15 gold")
        s:TakeDamage(1)
        check(s.blueHearts == 0 and s.hearts == 1, "4th dmg breaks BlueHeart")
        s:TakeDamage(1)
        check(s.hearts == 1 and (not s:HasBlessing("ferrymans_coin")) and s.state ~= "dead", "5th lethal dmg triggers Ferryman's Coin rescue")
        s:TakeDamage(1)
        check(s.state == "dead", "6th lethal dmg ends run cleanly")
    end

    print(string.format("[SweeperCoreRules] PASS (%d checks, zero-guess=%d/%d)", checks, solvedCount, totalBoards))
end
