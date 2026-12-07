local T = require("framework")
local H = require("helpers")

T.describe("Timers", function()
    T.it("runs a callback once, after its delay", function()
        local ctx = H.Boot()
        local Scheduler = ctx:Module("Scheduler")
        local runs = 0
        Scheduler:After(2, function()
            runs = runs + 1
        end)
        ctx.wow:Advance(1.9)
        T.equal(runs, 0)
        ctx.wow:Advance(0.2)
        T.equal(runs, 1)
        ctx.wow:Advance(10)
        T.equal(runs, 1)
    end)

    T.it("cancels a callback", function()
        local ctx = H.Boot()
        local Scheduler = ctx:Module("Scheduler")
        local ran = false
        local handle = Scheduler:After(1, function()
            ran = true
        end)
        Scheduler:Cancel(handle)
        Scheduler:Cancel(nil)
        ctx.wow:Advance(5)
        T.falsy(ran)
    end)

    T.it("treats a negative delay as now", function()
        local ctx = H.Boot()
        local ran = false
        ctx:Module("Scheduler"):After(-3, function()
            ran = true
        end)
        ctx.wow:Advance(0.01)
        T.truthy(ran)
    end)

    T.it("debounces: only the last call within the delay runs", function()
        local ctx = H.Boot()
        local Scheduler = ctx:Module("Scheduler")
        local seen = {}
        for index = 1, 3 do
            Scheduler:Debounce("k", 1, function()
                seen[#seen + 1] = index
            end)
            ctx.wow:Advance(0.5)
        end
        T.truthy(Scheduler:IsPending("k"))
        ctx.wow:Advance(2)
        T.same(seen, { 3 })
        T.falsy(Scheduler:IsPending("k"))
    end)

    T.it("forgets a cancelled debounce completely", function()
        local ctx = H.Boot()
        local Scheduler = ctx:Module("Scheduler")
        local runs = 0
        Scheduler:Debounce("k", 1, function()
            runs = runs + 1
        end)
        Scheduler:CancelDebounce("k")
        T.falsy(Scheduler:IsPending("k"), "nothing is pending after a cancel")
        ctx.wow:Advance(5)
        T.equal(runs, 0)
        Scheduler:CancelDebounce("never-set") -- harmless
        Scheduler:Debounce("k", 1, function()
            runs = runs + 1
        end)
        T.truthy(Scheduler:IsPending("k"))
        ctx.wow:Advance(2)
        T.equal(runs, 1, "and the key works again afterwards")
    end)

    T.it("repeats a ticker until it is stopped", function()
        local ctx = H.Boot()
        local Scheduler = ctx:Module("Scheduler")
        local ticks = 0
        Scheduler:StartTicker("t", 2, function()
            ticks = ticks + 1
        end)
        T.truthy(Scheduler:HasTicker("t"))
        ctx.wow:Advance(7)
        T.equal(ticks, 3)
        Scheduler:StopTicker("t")
        T.falsy(Scheduler:HasTicker("t"))
        ctx.wow:Advance(10)
        T.equal(ticks, 3)
    end)

    T.it("keeps running when a callback fails, and records the failure", function()
        local ctx = H.Boot()
        local Scheduler = ctx:Module("Scheduler")
        local after = false
        Scheduler:After(1, function()
            error("boom")
        end)
        Scheduler:After(2, function()
            after = true
        end)
        ctx.wow:Advance(3)
        T.truthy(after)
        T.equal(#ctx:Errors(), 1)
        T.contains(ctx:Errors()[1], "boom")
    end)

    T.it("runs nothing after logout", function()
        local ctx = H.Boot()
        local ran = false
        ctx:Module("Scheduler"):After(1, function()
            ran = true
        end)
        ctx.wow:Fire("PLAYER_LOGOUT")
        ctx.wow:Advance(5)
        T.falsy(ran)
    end)
end)
