local T = require("framework")
local H = require("helpers")

T.describe("Saved data", function()
    T.it("creates defaults on a first run", function()
        local ctx = H.Boot({ login = false })
        local db = ctx:DB()
        T.equal(db.schema, 2)
        T.equal(db.settings.tunedIn, true)
        T.equal(db.settings.channel, "Dialog")
        T.equal(db.settings.muteGameMusic, true)
        T.equal(db.settings.playInBackground, true)
        T.equal(db.restoreBackground, false)
        T.equal(db.settings.joinPolicy, "jump")
        T.equal(db.settings.autoplay, "order")
        T.equal(db.settings.chatNotices, true)
        T.equal(db.restoreMusic, false)
        T.truthy(ctx.ns.Bootstrap.loadReport.created)
        ctx:AssertNoErrors()
    end)

    T.it("keeps valid saved choices", function()
        local ctx = H.Boot({
            login = false,
            saved = { settings = { tunedIn = false, channel = "Music", joinPolicy = "wait", minimapAngle = 90 } },
        })
        local Settings = ctx.ns.Settings
        T.equal(Settings:Get("tunedIn"), false)
        T.equal(Settings:Get("channel"), "Music")
        T.equal(Settings:Get("joinPolicy"), "wait")
        T.equal(Settings:Get("minimapAngle"), 90)
        T.equal(ctx.ns.Bootstrap.loadReport.repairs, 0)
    end)

    T.it("moves the old default for joining mid-song on to the new one, once", function()
        -- Format 1 wrote "restart" into everybody's saved choices.
        local old = H.Boot({ login = false, saved = { schema = 1, settings = { joinPolicy = "restart" } } })
        T.equal(old.ns.Settings:Get("joinPolicy"), "jump")
        T.equal(old:DB().schema, 2)
        -- Chosen again afterwards, it is a choice and stays.
        local chosen = H.Boot({ login = false, saved = { schema = 2, settings = { joinPolicy = "restart" } } })
        T.equal(chosen.ns.Settings:Get("joinPolicy"), "restart")
        local waiting = H.Boot({ login = false, saved = { schema = 1, settings = { joinPolicy = "wait" } } })
        T.equal(waiting.ns.Settings:Get("joinPolicy"), "wait")
    end)

    T.it("replaces damaged values with defaults and drops unknown ones", function()
        local ctx = H.Boot({
            login = false,
            saved = {
                settings = { tunedIn = "yes", channel = "Loudspeaker", minimapAngle = 9000, bogus = 1, autoplay = 7 },
                windows = "nope",
                guilds = { ["guild:X"] = { policy = { on = "maybe", at = -4 } }, [7] = "junk", ["guild:Y"] = 3 },
                restoreMusic = "true",
            },
        })
        local db = ctx:DB()
        T.equal(db.settings.tunedIn, true)
        T.equal(db.settings.channel, "Dialog")
        T.equal(db.settings.minimapAngle, 215)
        T.equal(db.settings.autoplay, "order")
        T.isNil(db.settings.bogus)
        T.same(db.windows, {})
        T.same(db.guilds["guild:X"].policy, { on = false, at = 0, by = "" })
        T.isNil(db.guilds[7])
        T.isNil(db.guilds["guild:Y"])
        T.equal(db.restoreMusic, false)
        T.truthy(ctx.ns.Bootstrap.loadReport.repairs >= 4)
        ctx:AssertNoErrors()
    end)

    T.it("survives saved data that is not a table at all", function()
        local ctx = H.Boot({ saved = "corrupt" })
        T.equal(ctx:DB().settings.tunedIn, true)
        ctx:AssertNoErrors()
    end)

    T.it("refuses a value a setting does not allow", function()
        local ctx = H.Boot()
        local Settings = ctx.ns.Settings
        T.falsy(Settings:Set("channel", "Loudspeaker"))
        T.equal(Settings:Get("channel"), "Dialog")
        T.falsy(Settings:Set("tunedIn", 1))
        T.truthy(Settings:Set("channel", "SFX"))
        T.equal(Settings:Get("channel"), "SFX")
        T.raises(function()
            Settings:Get("noSuchSetting")
        end)
    end)

    T.it("announces a change once, and not when nothing changed", function()
        local ctx = H.Boot()
        local seen = {}
        ctx.ns.Events:Subscribe("SETTINGS_CHANGED", function(key, value)
            seen[#seen + 1] = key .. "=" .. tostring(value)
        end)
        ctx.ns.Settings:Set("joinPolicy", "wait")
        ctx.ns.Settings:Set("joinPolicy", "wait")
        ctx.ns.Settings:Toggle("chatNotices")
        T.same(seen, { "joinPolicy=wait", "chatNotices=false" })
    end)

    T.it("remembers window positions and forgets damaged ones", function()
        local ctx = H.Boot()
        local Database = ctx.ns.Database
        Database:SetWindowLayout("W", { point = "CENTER", relativePoint = "CENTER", x = 10, y = -20 })
        T.equal(Database:GetWindowLayout("W").x, 10)
        Database:SetWindowLayout("W", { point = "CENTER", x = "left" })
        T.isNil(Database:GetWindowLayout("W"))
        Database:ResetWindowLayouts()
        T.isNil(Database:GetWindowLayout("W"))
    end)

    T.it("says hello once", function()
        local ctx = H.Boot({ settle = false })
        T.truthy(ctx:Said("Type /glp to open the station"))
        local again = H.Boot({ settle = false, saved = ctx:DB() })
        T.falsy(again:Said("Type /glp to open the station"))
    end)
end)
