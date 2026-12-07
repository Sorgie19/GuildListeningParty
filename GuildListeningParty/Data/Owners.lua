-- Guild Listening Party: station owners.
--
-- A character listed here may DJ in its guild whatever its guild rank is.
-- It is the addon author's personal pass; everyone else needs to be the
-- guild master or an officer, or the guild has to switch open decks on.
--
-- Write each character the way a link shows it: "First-Surname" on World of
-- Warcraft: Forever ("Name-Realm" on clients with realms). Upper and lower
-- case do not matter. A new character needs a new line here and a new
-- release, because every listener's copy checks this list for itself.
--
-- An owner pass covers DJing only. Switching open decks on or off still
-- takes the guild rank.

local _, ns = ...

ns.STATION_OWNERS = {
    "Adannim-Lifebane",
}

-- Testing switch. While this is true, every guild member may DJ whatever
-- their rank, exactly as if an officer had opened the decks, and nobody has
-- to open them. Officers and owners can still take the air from anyone.
--
-- Every listener's copy decides for itself whom it follows, so this only
-- works between copies that have the same value here. Set it to false before
-- the addon goes to a guild that should keep to its ranks: scripts/check.ps1
-- points out when it is on.
ns.EVERYONE_MAY_DJ = true
