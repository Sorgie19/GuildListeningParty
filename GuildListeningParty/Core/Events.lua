-- Guild Listening Party: internal event bus. Modules tell each other that
-- something changed through named events instead of calling each other's
-- views directly.

local _, ns = ...

local Events = {}
ns.Events = Events

-- Names of every internal event. Publishing or subscribing to a name that is
-- not listed here is a programming error and raises immediately.
Events.Names = {
    ADDON_READY = "ADDON_READY",
    GUILD_CHANGED = "GUILD_CHANGED", -- (guildKey or nil)
    ROSTER_UPDATED = "ROSTER_UPDATED", -- (memberCount)
    GROUP_CHANGED = "GROUP_CHANGED", -- (inGroup, wasInGroup) the party, its members or its leader changed
    STATION_CHANGED = "STATION_CHANGED", -- the programme, the DJ or what is heard changed
    BOOTH_CHANGED = "BOOTH_CHANGED", -- the local DJ booth changed (on air, queue, autoplay)
    POLICY_CHANGED = "POLICY_CHANGED", -- (isOpen) the guild's open decks setting
    AUDIENCE_CHANGED = "AUDIENCE_CHANGED", -- who is listening changed
    REQUESTS_CHANGED = "REQUESTS_CHANGED", -- a song request came, was answered or went
    SETTINGS_CHANGED = "SETTINGS_CHANGED", -- (key, value)
    COMM_STATE_CHANGED = "COMM_STATE_CHANGED", -- (state)
    UPDATE_AVAILABLE = "UPDATE_AVAILABLE", -- (version)
    LIBRARY_CHANGED = "LIBRARY_CHANGED", -- a track was saved, removed or named; a fight start was set
    -- (readyChanged) the companion app came, went, or reported something
    COMPANION_CHANGED = "COMPANION_CHANGED",
    -- the global room: its list, the station on its way, how ours is listed
    GLOBAL_CHANGED = "GLOBAL_CHANGED",
}

local subscribers = {}

local function assertKnown(event)
    if not Events.Names[event] then
        error("unknown internal event: " .. tostring(event), 3)
    end
end

--- Subscribes `callback` to `event`. `owner` is an optional token (usually the
--- subscribing module) that can later be passed to UnsubscribeAll.
function Events:Subscribe(event, callback, owner)
    assertKnown(event)
    assert(type(callback) == "function", "callback must be a function")
    local list = subscribers[event]
    if not list then
        list = {}
        subscribers[event] = list
    end
    list[#list + 1] = { callback = callback, owner = owner }
end

function Events:UnsubscribeAll(owner)
    for _, list in pairs(subscribers) do
        for i = #list, 1, -1 do
            if list[i].owner == owner then
                table.remove(list, i)
            end
        end
    end
end

--- Publishes `event` to every subscriber. A failing subscriber is logged and
--- does not stop delivery to the others.
function Events:Publish(event, ...)
    assertKnown(event)
    local list = subscribers[event]
    if not list then
        return
    end
    -- Iterate over a snapshot so subscribers may subscribe during delivery.
    local count = #list
    local snapshot = {}
    for i = 1, count do
        snapshot[i] = list[i]
    end
    for i = 1, count do
        local ok, err = pcall(snapshot[i].callback, ...)
        if not ok then
            ns.Logger:Error("event %s handler failed: %s", event, tostring(err))
        end
    end
end
