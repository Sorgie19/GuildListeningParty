local T = require("framework")
local H = require("helpers")

T.describe("Song library", function()
    T.it("loads the song list in order", function()
        local ctx = H.Boot({ login = false })
        local Library = ctx:Module("Library")
        T.equal(Library:Count(), 3)
        T.equal(Library:GetRevision(), 7)
        T.equal(Library:Get(5).title, "Song Five")
        T.equal(Library:Get(1).seconds, 101, "whole seconds, rounded up")
        T.equal(Library:Get(2).seconds, 60)
        T.isNil(Library:Get(3))
        T.equal(Library:Path(Library:Get(1)), "Interface\\AddOns\\GuildListeningParty\\Music\\001-one.ogg")
    end)

    T.it("skips entries it cannot use", function()
        local ctx = H.Boot({
            login = false,
            library = {
                revision = 2,
                tracks = {
                    { id = 1, file = "a.ogg", title = "Good", artist = "X", duration = 10 },
                    { id = 1, file = "b.ogg", title = "Same number", artist = "X", duration = 10 },
                    { id = 0, file = "c.ogg", title = "Zero", duration = 10 },
                    { id = 2.5, file = "d.ogg", title = "Fraction", duration = 10 },
                    { id = 3, file = "", title = "No file", duration = 10 },
                    { id = 4, file = "e.ogg", title = "No length", duration = 0 },
                    { id = 5, file = "f.ogg", title = "Endless", duration = 999999 },
                    { id = 6, file = "g.ogg", duration = 10 },
                    "junk",
                    { id = 7, file = "h.ogg", title = "No artist", duration = 12.5 },
                },
            },
        })
        local Library = ctx:Module("Library")
        T.equal(Library:Count(), 2)
        T.equal(Library.skipped, 8)
        T.equal(Library:Get(7).artist, "")
        ctx:AssertNoErrors()
    end)

    T.it("works with no song list at all", function()
        local ctx = H.Boot({ library = { tracks = {} } })
        local Library = ctx:Module("Library")
        T.equal(Library:Count(), 0)
        T.isNil(Library:NextAfter(1))
        T.truthy(ctx.ns.Bootstrap.ready)
        ctx:AssertNoErrors()
        local broken = H.Boot({ library = "nonsense" })
        T.equal(broken:Module("Library"):Count(), 0)
        broken:AssertNoErrors()
    end)

    T.it("steps through the list and wraps around", function()
        local ctx = H.Boot({ login = false })
        local Library = ctx:Module("Library")
        T.equal(Library:NextAfter(1).id, 2)
        T.equal(Library:NextAfter(2).id, 5)
        T.equal(Library:NextAfter(5).id, 1)
        T.equal(Library:NextAfter(nil).id, 1)
        T.equal(Library:NextAfter(999).id, 1)
    end)

    T.it("finds a song by its place in the list or by its name", function()
        local ctx = H.Boot({ login = false })
        local Library = ctx:Module("Library")
        T.equal(Library:Find("3").id, 5, "the third song in the list")
        T.equal(Library:Find("song two").id, 2)
        T.equal(Library:Find("  FIVE ").id, 5)
        T.equal(Library:Find("second band").id, 2)
        local none, why = Library:Find("opera")
        T.isNil(none)
        T.equal(why, "none")
        local several, reason = Library:Find("song")
        T.isNil(several)
        T.equal(reason, "several")
        T.isNil(Library:Find("9"))
        T.isNil(Library:Find(""))
        T.isNil(Library:Find(nil))
    end)

    T.it("prefers an exact title over a partial match", function()
        local ctx = H.Boot({
            login = false,
            library = {
                tracks = {
                    { id = 1, file = "a.ogg", title = "Rain Song", duration = 10 },
                    { id = 2, file = "b.ogg", title = "Rain", duration = 10 },
                },
            },
        })
        T.equal(ctx:Module("Library"):Find("rain").id, 2)
    end)
end)
