local T = require("framework")
local H = require("helpers")

local ctx = H.Boot({ login = false })
local Comm = ctx:Module("Comm")

local function state(overrides)
    local values = {
        station = 1796000000,
        rev = 3,
        track = 12,
        startAt = 1796000100,
        duration = 187,
        next = 4,
        nextStartAt = 1796000288,
        nextDuration = 95,
        flags = 1,
        version = "0.1.0",
    }
    for key, value in pairs(overrides or {}) do
        values[key] = value
    end
    return values
end

T.describe("Protocol: encoding", function()
    T.it("writes a programme as one line of text", function()
        -- After the offset: the station's name, then crossfade, vote to skip
        -- and votes, which a later phase fills in and which are 0 until then,
        -- and how many listen, as the host counts them.
        T.equal(Comm.Encode("S", state()), "2;S;1796000000;3;12;1796000100;187;4;1796000288;95;1;0.1.0;0;;0;0;0;0")
        T.equal(
            Comm.Encode("S", state({ name = "Raid Night", listeners = 14 })),
            "2;S;1796000000;3;12;1796000100;187;4;1796000288;95;1;0.1.0;0;Raid Night;0;0;0;14"
        )
    end)

    T.it("round-trips every message type", function()
        local programme = assert(Comm.Decode(Comm.Encode("S", state())))
        T.equal(programme.type, "S")
        for key, value in pairs(state()) do
            T.equal(programme[key], value, key)
        end
        T.same(
            Comm.Decode(Comm.Encode("E", { station = 1796000000, rev = 9 })),
            { type = "E", station = 1796000000, rev = 9, reason = "off" }
        )
        T.same(
            Comm.Decode(Comm.Encode("E", { station = 1796000000, rev = 9, reason = "closed" })),
            { type = "E", station = 1796000000, rev = 9, reason = "closed" }
        )
        T.same(
            Comm.Decode(Comm.Encode("K", { station = 1796000000, host = "Mo-Member" })),
            { type = "K", station = 1796000000, host = "Mo-Member" }
        )
        T.same(Comm.Decode(Comm.Encode("Q", { version = "1.2.3-beta" })), { type = "Q", version = "1.2.3-beta" })
        T.same(
            Comm.Decode(Comm.Encode("O", { on = true, at = 1796000000, by = "Olive-Officer" })),
            { type = "O", on = true, at = 1796000000, by = "Olive-Officer" }
        )
        T.equal(Comm.Decode(Comm.Encode("O", { on = false, at = 5, by = "X-Y" })).on, false)
    end)

    T.it("keeps names with accented letters intact", function()
        local decoded = assert(Comm.Decode(Comm.Encode("O", { on = true, at = 10, by = "Zoë-Çelik" })))
        T.equal(decoded.by, "Zoë-Çelik")
    end)

    T.it("always fits in one addon message", function()
        local longest = Comm.Encode(
            "S",
            state({
                station = 4102444800,
                rev = 9999999,
                track = 999999,
                startAt = 4102444800,
                duration = 7200,
                next = 999999,
                nextStartAt = 4102444800,
                nextDuration = 7200,
                flags = 9999999,
                version = "999.999.999-alpha.999",
                -- The longest name: 32 characters of three bytes each.
                name = string.rep("\226\153\170", 32),
                crossfade = 12,
                skip = 2,
                votes = 999,
                listeners = 9999,
            })
        )
        T.truthy(longest and #longest <= 255, "longest programme is " .. tostring(longest and #longest))
        local policy = Comm.Encode("O", { on = true, at = 4102444800, by = string.rep("x", 64) })
        T.truthy(policy and #policy <= 255)
    end)

    T.it("refuses to build a message from values that do not fit", function()
        T.isNil(Comm.Encode("S", state({ track = -1 })))
        T.isNil(Comm.Encode("S", state({ track = 1.5 })))
        T.isNil(Comm.Encode("S", state({ startAt = "soon" })))
        T.isNil(Comm.Encode("S", state({ version = "has space" })))
        local incomplete = state()
        incomplete.version = nil
        T.isNil(Comm.Encode("S", incomplete))
        T.isNil(Comm.Encode("O", { on = 1, at = 5, by = "X" }))
        T.isNil(Comm.Encode("O", { on = true, at = 5, by = "" }))
        T.isNil(Comm.Encode("O", { on = true, at = 5, by = "semi;colon" .. string.rep("x", 70) }))
        T.isNil(Comm.Encode("Z", {}))
    end)
end)

T.describe("Protocol: decoding", function()
    local function reason(text)
        local message, why = Comm.Decode(text)
        T.isNil(message, tostring(text))
        return why
    end

    T.it("rejects text that is not a message", function()
        T.equal(reason(""), "malformed")
        T.equal(reason(nil), "malformed")
        T.equal(reason(42), "malformed")
        T.equal(reason("hello"), "malformed")
        T.equal(reason("x;S;1"), "malformed")
        T.equal(reason("2;S;1\n;2"), "malformed")
        T.equal(reason(string.rep("1", 300)), "oversized")
    end)

    T.it("rejects other protocol versions and unknown types", function()
        T.equal(reason("3;S;1;1;0;0;0;0;0;0;0;0.1.0"), "newer_protocol")
        T.equal(reason("1;S;1796000000;1;0;0;0;0;0;0;0;0.3.1;0"), "older_protocol")
        T.equal(reason("0;S;1;1;0;0;0;0;0;0;0;0.1.0"), "older_protocol")
        T.equal(reason("2;X;1"), "unknown_type")
        T.equal(reason("2;s;1;1"), "unknown_type")
    end)

    T.it("rejects missing fields", function()
        T.equal(reason("2;S;1796000000;3;12"), "bad_schema")
        T.equal(reason("2;E;1796000000"), "bad_schema")
        T.equal(reason("2;Q"), "bad_schema")
        T.equal(reason("2;O;1;5"), "bad_schema")
    end)

    T.it("rejects numbers that are not plain non-negative integers", function()
        local bad = { "-1", "1.5", "1e3", "0x10", "nan", "inf", "", " 1", "12345678901", "one" }
        for _, value in ipairs(bad) do
            T.equal(reason("2;E;" .. value .. ";1"), "bad_value", value)
        end
        T.equal(reason("2;E;4102444801;1"), "bad_value", "beyond the year 2100")
        T.equal(reason("2;E;0;1"), "bad_value", "a set needs a number")
    end)

    T.it("rejects out-of-range songs and lengths", function()
        T.equal(reason(Comm.Encode("S", state()):gsub(";12;", ";1000000;", 1)), "bad_value")
        T.equal(reason("2;S;1796000000;1;12;1796000100;43201;0;0;0;0;0.1.0"), "bad_value")
        -- Between the shipped songs and the SoundCloud tracks nothing is a song.
        T.equal(reason(Comm.Encode("S", state()):gsub(";12;", ";1000000000000;", 1)), "bad_value")
        T.equal(reason(Comm.Encode("S", state()):gsub(";12;", ";2000000000000;", 1)), "bad_value")
        T.equal(reason(Comm.Encode("S", state()):gsub(";12;", ";10000000000001;", 1)), "bad_value")
    end)

    T.it("accepts a SoundCloud track as a song, and a mix of many hours", function()
        local message = assert(Comm.Decode((Comm.Encode("S", state()):gsub(";12;", ";1002012345678;", 1))))
        T.equal(message.track, 1002012345678)
        T.truthy(Comm.Decode("2;S;1796000000;1;1000000000293;1796000100;43200;0;0;0;0;0.2.0"))
    end)

    T.it("rejects programmes that contradict themselves", function()
        -- no song, yet a start time
        T.equal(reason("2;S;1796000000;1;0;1796000100;0;0;0;0;0;0.1.0"), "bad_value")
        -- no song, yet a next song
        T.equal(reason("2;S;1796000000;1;0;0;0;4;1796000288;95;0;0.1.0"), "bad_value")
        -- a song without a start or a length
        T.equal(reason("2;S;1796000000;1;12;0;187;0;0;0;0;0.1.0"), "bad_value")
        T.equal(reason("2;S;1796000000;1;12;1796000100;0;0;0;0;0;0.1.0"), "bad_value")
        -- a next song that starts before the current one is over
        T.equal(reason("2;S;1796000000;1;12;1796000100;187;4;1796000200;95;0;0.1.0"), "bad_value")
        -- a next song without a length, or a next start without a song
        T.equal(reason("2;S;1796000000;1;12;1796000100;187;4;1796000288;0;0;0.1.0"), "bad_value")
        T.equal(reason("2;S;1796000000;1;12;1796000100;187;0;1796000288;0;0;0.1.0"), "bad_value")
        -- a set without a number
        T.equal(reason("2;S;0;1;0;0;0;0;0;0;0;0.1.0"), "bad_value")
    end)

    T.it("rejects bad versions, names and switches", function()
        T.equal(reason("2;Q;"), "bad_value")
        T.equal(reason("2;Q;1.0 beta"), "bad_value")
        T.equal(reason("2;Q;" .. string.rep("1", 25)), "bad_value")
        T.equal(reason("2;O;2;5;X"), "bad_value")
        T.equal(reason("2;O;true;5;X"), "bad_value")
        T.equal(reason("2;O;1;5;"), "bad_value")
        T.equal(reason("2;O;1;5;a|cffb"), "bad_value")
        T.equal(reason("2;O;1;5;" .. string.rep("x", 65)), "bad_value")
    end)

    T.it("checks a station's name, the reason it ended, and the fields kept for later", function()
        local idle = "2;S;1796000000;1;0;0;0;0;0;0;0;0.4.0;0;"
        T.equal(assert(Comm.Decode(idle .. "Raid Night;0;0;0")).name, "Raid Night")
        T.equal(assert(Comm.Decode(idle .. "Zoë's Station;0;0;0")).name, "Zoë's Station")
        T.equal(assert(Comm.Decode(idle .. string.rep("é", 32))).name, string.rep("é", 32))
        T.equal(reason(idle .. string.rep("x", 33)), "bad_value", "33 characters")
        T.equal(reason(idle .. "|cffff0000Red|r"), "bad_value", "a UI escape")
        T.equal(reason(idle .. "Fine;13;0;0"), "bad_value", "crossfade beyond 12 s")
        T.equal(reason(idle .. "Fine;0;3;0"), "bad_value", "no such vote to skip setting")
        T.equal(reason(idle .. "Fine;0;0;1000"), "bad_value")
        T.equal(assert(Comm.Decode(idle .. "Fine;0;0;0;37")).listeners, 37)
        T.equal(reason(idle .. "Fine;0;0;0;10000"), "bad_value")
        T.equal(reason(idle .. "Fine;0;0;0;-1"), "bad_value")
        -- A copy that leaves them off (an earlier build of protocol 2): 0.
        local defaults = assert(Comm.Decode("2;S;1796000000;1;0;0;0;0;0;0;0;0.4.0"))
        T.same(
            { defaults.name, defaults.crossfade, defaults.skip, defaults.votes, defaults.listeners },
            { "", 0, 0, 0, 0 }
        )
        T.equal(assert(Comm.Decode(idle .. "Fine;0;0;0")).listeners, 0)
        T.equal(assert(Comm.Decode("2;E;1796000000;4;closed")).reason, "closed")
        T.equal(assert(Comm.Decode("2;E;1796000000;4")).reason, "off")
        T.equal(assert(Comm.Decode("2;E;1796000000;4;somethingnew")).reason, "off", "a later reason")
        T.equal(reason("2;E;1796000000;4;Closed!"), "bad_value")
        T.equal(reason("2;K;0;Mo-Member"), "bad_value", "no station has number 0")
        T.equal(reason("2;K;1796000000"), "bad_schema")
        T.equal(reason("2;K;1796000000;"), "bad_value")
    end)

    T.it("checks song requests and the DJ's answers", function()
        local request = assert(Comm.Decode("2;R;1796000000;7;1000000000293;213;Flickermood;Forss"))
        T.same({
            request.type,
            request.station,
            request.req,
            request.track,
            request.duration,
            request.title,
            request.artist,
        }, { "R", 1796000000, 7, 1000000000293, 213, "Flickermood", "Forss" })
        T.truthy(Comm.Decode("2;R;1796000000;7;1000000000293;213;Untitled;"), "an artist may be missing")
        -- A built-in song can be sent (a co-DJ queueing it); a listener's
        -- request for one is refused by the DJ's copy, not on the wire.
        T.equal(assert(Comm.Decode("2;R;1796000000;7;12;213;A shipped song;x")).track, 12)
        T.equal(assert(Comm.Decode("2;R;1796000000;7;12;213;A shipped song;x;1")).playNext, true)
        T.equal(assert(Comm.Decode("2;R;1796000000;7;12;213;A shipped song;x")).playNext, false)
        T.equal(reason("2;R;1796000000;7;0;213;No song;x"), "bad_value")
        T.equal(reason("2;R;1796000000;7;1000000000293;0;No length;x"), "bad_value")
        T.equal(reason("2;R;1796000000;7;1000000000293;213;;x"), "bad_value", "no title")
        T.equal(reason("2;R;1796000000;7;1000000000293;213;|cffff0000Red|r;x"), "bad_value")
        T.equal(reason("2;R;0;7;1000000000293;213;T;x"), "bad_value")
        T.equal(reason("2;R;1796000000;7;1000000000293;213"), "bad_schema")
        local decision = assert(Comm.Decode("2;D;1796000000;7;Mo-Member;queued"))
        T.same({ decision.requester, decision.outcome }, { "Mo-Member", "queued" })
        T.equal(assert(Comm.Decode("2;D;1796000000;7;Mo-Member;somethingnew")).outcome, "somethingnew")
        T.equal(reason("2;D;1796000000;7;Mo-Member;Queued"), "bad_value")
        T.equal(reason("2;D;1796000000;7;;queued"), "bad_value")
        T.equal(reason("2;D;1796000000;7;Mo-Member"), "bad_schema")
        local longest = Comm.Encode("R", {
            station = 4102444800,
            req = 9999999,
            track = 1999999999999,
            duration = 43200,
            title = string.rep("t", 80),
            artist = string.rep("a", 40),
        })
        T.truthy(longest and #longest <= 255)
    end)

    T.it("checks the crew and the queue a host tells its co-DJs", function()
        local crew = assert(Comm.Decode("2;C;1796000000;3;Mo-Member,Pat-Plain,Gil-Master"))
        T.same({ crew.type, crew.rev, crew.codjs }, { "C", 3, "Mo-Member,Pat-Plain,Gil-Master" })
        T.equal(assert(Comm.Decode("2;C;1796000000;4;")).codjs, "", "no co-DJs")
        T.equal(crew.ahead, 0, "none ahead of the host unless said")
        T.equal(assert(Comm.Decode("2;C;1796000000;4;Mo-Member,Gil-Master;1")).ahead, 1)
        T.equal(reason("2;C;1796000000;4;Mo-Member;4"), "bad_value", "at most three")
        T.equal(reason("2;C;1796000000;4;A-B,C-D,E-F,G-H"), "bad_value", "at most three")
        T.equal(reason("2;C;1796000000;4;A-B,,C-D"), "bad_value")
        T.equal(reason("2;C;1796000000;4;A|cff-B"), "bad_value")
        T.equal(reason("2;C;1796000000"), "bad_schema")
        local up = assert(Comm.Decode("2;U;1796000000;7;12:187,1000000000293:213"))
        T.same({ up.type, up.rev, up.tracks }, { "U", 7, "12:187,1000000000293:213" })
        T.equal(assert(Comm.Decode("2;U;1796000000;7;")).tracks, "")
        T.equal(reason("2;U;1796000000;7;12"), "bad_value", "a song without its length")
        T.equal(reason("2;U;1796000000;7;12:0"), "bad_value")
        T.equal(reason("2;U;1796000000;7;0:10"), "bad_value")
        T.equal(reason("2;U;1796000000;7;1000000:10"), "bad_value", "not a song")
        T.equal(reason("2;U;1796000000;7;12:5,"), "bad_value")
        T.equal(reason("2;U;1796000000;7;" .. string.rep("1:5,", 8) .. "1:5"), "bad_value", "at most eight")
        local longest = Comm.Encode("U", {
            station = 4102444800,
            rev = 9999999,
            tracks = string.rep("1999999999999:43200,", 7) .. "1999999999999:43200",
        })
        T.truthy(longest and #longest <= 255, "the longest queue fits")
        local crew64 = Comm.Encode("C", {
            station = 4102444800,
            rev = 9999999,
            codjs = table.concat({ string.rep("x", 64), string.rep("y", 64), string.rep("z", 64) }, ","),
        })
        T.truthy(crew64 and #crew64 <= 255, "the longest crew fits")
        T.equal(assert(Comm.Decode("2;E;1796000000;4;handover")).reason, "handover")
    end)

    T.it("checks a station's fight music", function()
        local fight = assert(Comm.Decode("2;F;1796000000;1;12:187,1000000000293:213"))
        T.same(
            { fight.type, fight.station, fight.mode, fight.tracks },
            { "F", 1796000000, 1, "12:187,1000000000293:213" }
        )
        T.equal(assert(Comm.Decode("2;F;1796000000;0;")).mode, 0, "none")
        T.equal(assert(Comm.Decode("2;F;1796000000;2;5:31")).mode, 2)
        T.equal(reason("2;F;1796000000;3;5:31"), "bad_value", "no such mode")
        T.equal(reason("2;F;1796000000;1;5"), "bad_value", "a song without its length")
        T.equal(reason("2;F;1796000000;1;" .. string.rep("1:5,", 8) .. "1:5"), "bad_value", "at most eight")
        T.equal(reason("2;F;1796000000"), "bad_schema")
        local longest = Comm.Encode("F", {
            station = 4102444800,
            mode = 2,
            tracks = string.rep("1999999999999:43200,", 7) .. "1999999999999:43200",
        })
        T.truthy(longest and #longest <= 255, "the longest list fits")
    end)

    T.it("checks votes to skip", function()
        local vote = assert(Comm.Decode("2;V;1796000000;1000000000293:1796000100"))
        T.same({ vote.type, vote.station, vote.slot }, { "V", 1796000000, "1000000000293:1796000100" })
        T.equal(reason("2;V;1796000000;12"), "bad_value", "not a song's key")
        T.equal(reason("2;V;1796000000;12:abc"), "bad_value")
        T.equal(reason("2;V;1796000000;" .. string.rep("1", 20) .. ":" .. string.rep("2", 12)), "bad_value", "too long")
        T.equal(reason("2;V;0;12:1796000100"), "bad_value")
        T.equal(reason("2;V;1796000000"), "bad_schema")
        T.equal(Comm.Encode("V", { station = 1796000000, slot = "12:1796000100" }), "2;V;1796000000;12:1796000100")
    end)

    T.it("finds the sender's version in a message of the old protocol, and nothing else", function()
        T.equal(Comm.LegacyVersion("1;Q;0.3.1"), "0.3.1")
        T.equal(Comm.LegacyVersion("1;S;1796000000;3;12;1796000100;187;0;0;0;1;0.3.0;0"), "0.3.0")
        T.equal(Comm.LegacyVersion("1;L;1796000000;1;0.2.0"), "0.2.0")
        T.isNil(Comm.LegacyVersion("1;E;1796000000;2"), "an END carries none")
        T.isNil(Comm.LegacyVersion("2;Q;0.4.0"), "not the old protocol")
        T.isNil(Comm.LegacyVersion("1;Q;not a version"))
        T.isNil(Comm.LegacyVersion("1;L;1796000000"))
        T.isNil(Comm.LegacyVersion(nil))
    end)

    T.it("accepts an idle programme and a programme without a next song", function()
        T.truthy(Comm.Decode("2;S;1796000000;1;0;0;0;0;0;0;0;0.1.0"))
        T.truthy(Comm.Decode("2;S;1796000000;2;12;1796000100;187;0;0;0;0;0.1.0"))
    end)

    T.it("ignores extra fields a later version may append", function()
        local message = assert(Comm.Decode("2;E;1796000000;4;future;stuff"))
        T.equal(message.rev, 4)
    end)

    T.it("never evaluates what it receives", function()
        ctx.env.pwned = nil
        Comm.Decode("2;Q;pwned=true")
        Comm.Decode("2;O;1;5;]] pwned = true --[[")
        T.isNil(ctx.env.pwned)
    end)
end)
