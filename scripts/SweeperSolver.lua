-- Exact Minesweeper Logical Solver (constraint propagation + subset reduction + bounded component search)
-- plus 3BV calculator and zero-guess board optimizer (EliminateGuesses).
local Solver = {}

local MAX_COMPONENT_VARS = 16
local MAX_SOLUTIONS = 16000

-- Precompute 8-direction neighbors for a board of width w, height h (1-based flat indices)
function Solver.BuildNeighbors(w, h)
    local neigh = {}
    for y = 1, h do
        for x = 1, w do
            local idx = (y - 1) * w + x
            local list = {}
            for dy = -1, 1 do
                local ny = y + dy
                if ny >= 1 and ny <= h then
                    for dx = -1, 1 do
                        if dx ~= 0 or dy ~= 0 then
                            local nx = x + dx
                            if nx >= 1 and nx <= w then
                                list[#list + 1] = (ny - 1) * w + nx
                            end
                        end
                    end
                end
            end
            neigh[idx] = list
        end
    end
    return neigh
end

-- Compute 3BV (Bechtel's Board Benchmark Value): minimum clicks to clear without flags.
function Solver.Compute3BV(board)
    local cells = board.cells
    local neigh = board.neighbors
    local n = board.w * board.h
    local visited = {}
    local openings = 0
    local singles = 0

    -- Step 1: flood-fill zero openings and mark all border numbers touched by openings
    for i = 1, n do
        local c = cells[i]
        if c.kind == "number" and c.number == 0 and not visited[i] then
            openings = openings + 1
            local q = { i }
            visited[i] = true
            local head = 1
            while head <= #q do
                local cur = q[head]
                head = head + 1
                for _, nb in ipairs(neigh[cur]) do
                    local nc = cells[nb]
                    if nc.kind == "number" and not visited[nb] then
                        visited[nb] = true
                        if nc.number == 0 then
                            q[#q + 1] = nb
                        end
                    end
                end
            end
        end
    end

    -- Step 2: count remaining unvisited non-zero number cells
    for i = 1, n do
        local c = cells[i]
        if c.kind == "number" and not visited[i] then
            singles = singles + 1
        end
    end
    return math.max(1, openings + singles), openings, singles
end

-- Check if two sorted integer arrays have A subset of B; returns difference array B \ A or nil.
local function subsetDiff(a, b)
    local na, nb = #a, #b
    if na >= nb then return nil end
    local i, j = 1, 1
    local diff = {}
    while i <= na and j <= nb do
        if a[i] == b[j] then
            i = i + 1
            j = j + 1
        elseif a[i] > b[j] then
            diff[#diff + 1] = b[j]
            j = j + 1
        else
            return nil
        end
    end
    if i <= na then return nil end
    while j <= nb do
        diff[#diff + 1] = b[j]
        j = j + 1
    end
    return diff
end

-- Solve a board logically starting from startIdx (and optional safeRadius = 0 or 1).
-- Assumes standard weight-1 mines for exact subset/component enumeration; if heavy mines exist,
-- still resolves trivial constraints cleanly.
function Solver.Solve(board, startIdx, safeRadius)
    local cells = board.cells
    local neigh = board.neighbors
    local n = board.w * board.h

    local safeTotal = 0
    local totalMines = 0
    local hasHeavy = false
    for i = 1, n do
        local c = cells[i]
        if c.kind == "number" then
            safeTotal = safeTotal + 1
        elseif c.kind == "mine" then
            totalMines = totalMines + (c.weight or 1)
            if (c.weight or 1) > 1 then hasHeavy = true end
        end
    end

    -- State: 0 = unknown, 1 = revealed safe, 2 = deduced mine
    local state = {}
    for i = 1, n do
        local c = cells[i]
        if c.kind == "void" or c.kind == "pit" then
            state[i] = 3 -- non-playable/inert
        else
            state[i] = 0
        end
    end

    local revealedCount = 0
    local knownMinesWeight = 0

    local function revealCell(idx)
        if state[idx] ~= 0 then return false end
        local c = cells[idx]
        if c.kind ~= "number" then return false end
        local q = { idx }
        state[idx] = 1
        revealedCount = revealedCount + 1
        local head = 1
        while head <= #q do
            local cur = q[head]
            head = head + 1
            if cells[cur].number == 0 then
                for _, nb in ipairs(neigh[cur]) do
                    if state[nb] == 0 and cells[nb].kind == "number" then
                        state[nb] = 1
                        revealedCount = revealedCount + 1
                        q[#q + 1] = nb
                    end
                end
            end
        end
        return true
    end

    local function markMine(idx)
        if state[idx] ~= 0 then return false end
        state[idx] = 2
        knownMinesWeight = knownMinesWeight + (cells[idx].weight or 1)
        return true
    end

    -- Initial opening
    if startIdx and cells[startIdx] and cells[startIdx].kind == "number" then
        revealCell(startIdx)
        if (safeRadius or 0) >= 1 then
            for _, nb in ipairs(neigh[startIdx]) do
                if cells[nb].kind == "number" then
                    revealCell(nb)
                end
            end
        end
    end

    local progress = true
    while progress and revealedCount < safeTotal do
        progress = false

        -- Build frontier equations: { vars = sorted unknown indices, rem = remaining mine weight }
        local eqs = {}
        for i = 1, n do
            if state[i] == 1 and cells[i].number > 0 then
                local vars = {}
                local knownW = 0
                for _, nb in ipairs(neigh[i]) do
                    local st = state[nb]
                    if st == 0 then
                        vars[#vars + 1] = nb
                    elseif st == 2 then
                        knownW = knownW + (cells[nb].weight or 1)
                    end
                end
                if #vars > 0 then
                    local rem = cells[i].number - knownW
                    if rem <= 0 then
                        for _, v in ipairs(vars) do
                            if revealCell(v) then progress = true end
                        end
                    elseif (not hasHeavy) and rem == #vars then
                        for _, v in ipairs(vars) do
                            if markMine(v) then progress = true end
                        end
                    else
                        table.sort(vars)
                        eqs[#eqs + 1] = { vars = vars, rem = rem }
                    end
                end
            end
        end

        if progress or revealedCount >= safeTotal then goto continue_loop end

        -- Pass 2: Subset / superset reduction (unit-weight mines)
        if not hasHeavy and #eqs >= 2 then
            for a = 1, #eqs do
                local ea = eqs[a]
                for b = 1, #eqs do
                    if a ~= b then
                        local eb = eqs[b]
                        if #ea.vars < #eb.vars then
                            local diff = subsetDiff(ea.vars, eb.vars)
                            if diff and #diff > 0 then
                                local rd = eb.rem - ea.rem
                                if rd == 0 then
                                    for _, v in ipairs(diff) do
                                        if revealCell(v) then progress = true end
                                    end
                                elseif rd == #diff then
                                    for _, v in ipairs(diff) do
                                        if markMine(v) then progress = true end
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end

        if progress or revealedCount >= safeTotal then goto continue_loop end

        -- Pass 3: Bounded connected-component backtracking
        if not hasHeavy and #eqs > 0 then
            local varToEqs = {}
            local varList = {}
            for ei = 1, #eqs do
                for _, v in ipairs(eqs[ei].vars) do
                    if not varToEqs[v] then
                        varToEqs[v] = {}
                        varList[#varList + 1] = v
                    end
                    varToEqs[v][#varToEqs[v] + 1] = ei
                end
            end

            local seenVar = {}
            for _, startVar in ipairs(varList) do
                if not seenVar[startVar] then
                    local compVars = { startVar }
                    seenVar[startVar] = true
                    local compEqSet = {}
                    local head = 1
                    while head <= #compVars do
                        local cv = compVars[head]
                        head = head + 1
                        for _, ei in ipairs(varToEqs[cv]) do
                            if not compEqSet[ei] then
                                compEqSet[ei] = true
                                for _, nv in ipairs(eqs[ei].vars) do
                                    if not seenVar[nv] then
                                        seenVar[nv] = true
                                        compVars[#compVars + 1] = nv
                                    end
                                end
                            end
                        end
                    end

                    if #compVars <= MAX_COMPONENT_VARS then
                        local vPos = {}
                        for k, v in ipairs(compVars) do vPos[v] = k end
                        local compEqs = {}
                        local varAdjEqs = {}
                        for k = 1, #compVars do varAdjEqs[k] = {} end
                        for ei in pairs(compEqSet) do
                            local localVars = {}
                            for _, v in ipairs(eqs[ei].vars) do
                                local lp = vPos[v]
                                localVars[#localVars + 1] = lp
                            end
                            local ceIdx = #compEqs + 1
                            compEqs[ceIdx] = { vars = localVars, rem = eqs[ei].rem, assigned = 0, mines = 0 }
                            for _, lp in ipairs(localVars) do
                                varAdjEqs[lp][#varAdjEqs[lp] + 1] = ceIdx
                            end
                        end

                        local assign = {}
                        local mineHits = {}
                        for k = 1, #compVars do mineHits[k] = 0 end
                        local solutions = 0
                        local aborted = false
                        local minesLeftGlobal = totalMines - knownMinesWeight

                        local function dfs(pos, usedMines)
                            if aborted then return end
                            if usedMines > minesLeftGlobal then return end
                            if pos > #compVars then
                                solutions = solutions + 1
                                for k = 1, #compVars do
                                    if assign[k] == 1 then mineHits[k] = mineHits[k] + 1 end
                                end
                                if solutions >= MAX_SOLUTIONS then aborted = true end
                                return
                            end

                            for val = 0, 1 do
                                assign[pos] = val
                                local ok = true
                                local adj = varAdjEqs[pos]
                                for ai = 1, #adj do
                                    local eq = compEqs[adj[ai]]
                                    eq.assigned = eq.assigned + 1
                                    eq.mines = eq.mines + val
                                    local remSlots = #eq.vars - eq.assigned
                                    if eq.mines > eq.rem or eq.mines + remSlots < eq.rem then
                                        ok = false
                                    end
                                end
                                if ok then
                                    dfs(pos + 1, usedMines + val)
                                end
                                for ai = 1, #adj do
                                    local eq = compEqs[adj[ai]]
                                    eq.assigned = eq.assigned - 1
                                    eq.mines = eq.mines - val
                                end
                                if aborted then return end
                            end
                        end

                        dfs(1, 0)
                        if (not aborted) and solutions > 0 then
                            for k = 1, #compVars do
                                local idx = compVars[k]
                                if mineHits[k] == 0 then
                                    if revealCell(idx) then progress = true end
                                elseif mineHits[k] == solutions then
                                    if markMine(idx) then progress = true end
                                end
                            end
                        end
                    end
                end
            end
        end

        -- Pass 4: Global mine count closure (all remaining mines found, or all unknowns are mines)
        if not progress and revealedCount < safeTotal then
            local remUnknown = {}
            for i = 1, n do
                if state[i] == 0 then remUnknown[#remUnknown + 1] = i end
            end
            local minesLeft = totalMines - knownMinesWeight
            if minesLeft <= 0 then
                for _, idx in ipairs(remUnknown) do
                    if revealCell(idx) then progress = true end
                end
            elseif (not hasHeavy) and minesLeft == #remUnknown then
                for _, idx in ipairs(remUnknown) do
                    if markMine(idx) then progress = true end
                end
            end
        end

        ::continue_loop::
    end

    -- Collect frontier unknowns if stuck
    local frontier = {}
    if revealedCount < safeTotal then
        local seen = {}
        for i = 1, n do
            if state[i] == 1 and cells[i].number > 0 then
                for _, nb in ipairs(neigh[i]) do
                    if state[nb] == 0 and not seen[nb] then
                        seen[nb] = true
                        frontier[#frontier + 1] = nb
                    end
                end
            end
        end
    end

    return {
        solved = (revealedCount >= safeTotal),
        revealedCount = revealedCount,
        safeTotal = safeTotal,
        frontier = frontier,
        state = state,
    }
end

-- Swap ambiguous frontier mines with non-frontier safe cells to eliminate 50/50 guesses.
function Solver.EliminateGuesses(board, rng, startIdx, safeRadius, maxRounds)
    maxRounds = maxRounds or 20
    local n = board.w * board.h
    local safeZone = { [startIdx] = true }
    if (safeRadius or 0) >= 1 then
        for _, nb in ipairs(board.neighbors[startIdx]) do
            safeZone[nb] = true
        end
    end

    local res = Solver.Solve(board, startIdx, safeRadius)
    local round = 0
    while (not res.solved) and round < maxRounds do
        round = round + 1
        local frontierSet = {}
        local fMines, fSafes = {}, {}
        for _, idx in ipairs(res.frontier) do
            frontierSet[idx] = true
            if board.cells[idx].kind == "mine" then
                fMines[#fMines + 1] = idx
            elseif board.cells[idx].kind == "number" then
                fSafes[#fSafes + 1] = idx
            end
        end

        -- Find non-frontier unknown safe cells and mines
        local outSafes, outMines = {}, {}
        for i = 1, n do
            if res.state[i] == 0 and (not frontierSet[i]) and (not safeZone[i]) then
                if board.cells[i].kind == "number" then
                    outSafes[#outSafes + 1] = i
                elseif board.cells[i].kind == "mine" then
                    outMines[#outMines + 1] = i
                end
            end
        end

        local swapped = false
        if #fMines > 0 and #outSafes > 0 then
            local mIdx = rng:Pick(fMines)
            local sIdx = rng:Pick(outSafes)
            local w = board.cells[mIdx].weight or 1
            board.cells[mIdx].kind = "number"
            board.cells[mIdx].weight = 0
            board.cells[sIdx].kind = "mine"
            board.cells[sIdx].weight = w
            swapped = true
        elseif #fSafes > 0 and #outMines > 0 then
            local sIdx = rng:Pick(fSafes)
            local mIdx = rng:Pick(outMines)
            local w = board.cells[mIdx].weight or 1
            board.cells[mIdx].kind = "number"
            board.cells[mIdx].weight = 0
            board.cells[sIdx].kind = "mine"
            board.cells[sIdx].weight = w
            swapped = true
        elseif #fMines > 0 and #fSafes > 0 then
            local mIdx = rng:Pick(fMines)
            local sIdx = rng:Pick(fSafes)
            if not safeZone[sIdx] then
                local w = board.cells[mIdx].weight or 1
                board.cells[mIdx].kind = "number"
                board.cells[mIdx].weight = 0
                board.cells[sIdx].kind = "mine"
                board.cells[sIdx].weight = w
                swapped = true
            end
        end

        if not swapped then break end
        board:RecomputeNumbers()
        res = Solver.Solve(board, startIdx, safeRadius)
    end
    return res.solved, round, res
end

return Solver
