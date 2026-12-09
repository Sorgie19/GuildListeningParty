# Game functions used, and how sure we are of each

Checked on 4 December 2026 against World of Warcraft: Forever 1.60.1
(interface `16001`, build `1.60.1.71139`).

> Almost everything below comes from reading Blizzard's published interface
> code, and from the addons installed in a live Forever client. Rows marked
> **Live check: yes** have to be confirmed in the game with
> [TESTING.md](TESTING.md) before they are relied on. Two things have been
> seen in the live game so far (4 December 2026) and are marked **LIVE**.

## Sources

| Key | Source |
| --- | --- |
| UI | Blizzard's interface code and generated API documentation for Forever: <https://github.com/Gethe/wow-ui-source>, branch `forever`, commit `d9c22e3`. `tests/fixtures/forever_api.lua` (5,147 functions, 1,816 events, 76 widget script objects) is generated from it, and the tests fail if the addon calls anything that is in neither that file nor `tests/fixtures/verified_globals.lua`. |
| ADDONS | Addons installed in a Forever client and working there: EnhanceQoL (which has Forever-specific `*_Camelot.lua` files), Plater, Details, Pawn. Call sites inspected; no code copied. |
| KB | The author's Kissing Boys addon, in live use on Forever, and its `docs/API_RESEARCH.md`. |

Confidence: **High** = read directly in UI. **Medium** = not in UI, but
called by addons that work on Forever. **Low** = neither.

## Sound

| Function | Used for | Notes | Source | Confidence | Live check |
| --- | --- | --- | --- | --- | --- |
| `PlaySoundFile(path, channel)` returning `willPlay, soundHandle` | Playing a song | Undocumented; Blizzard's own UI on this branch never calls it. ADDONS call it with `.ogg` files under `Interface\AddOns` and a channel name, always for short effects. **LIVE: a song of over a minute plays** on the Dialog channel. | ADDONS; LIVE | High | Done |
| Losing window focus | (a hazard, not a function) | **LIVE: with the game's "Sound in Background" option off, a playing song stops when the game window loses focus and does not resume when it returns.** No event or function reports focus (none exists in the API list), so the addon cannot see it happen. It switches `Sound_EnableSoundWhenGameIsInBG` on while the station is on air, and separately looks every five seconds whether the song still sounds (see `C_Sound.IsPlaying` below). | LIVE | High | Yes: that the option, once on, keeps the song alive |
| Channel names `Dialog`, `Master`, `SFX`, `Ambience`, `Music` | Choosing the volume slider a song follows | ADDONS pass `"Master"` and `"DIALOG"`. | ADDONS | Medium | **Yes** |
| `StopSound(handle, fadeMs)` | Stopping and fading a song | Blizzard calls it as `StopSound(self.voHandle, 2000)`. | UI `Blizzard_FrameXML/TalkingHeadUI.lua:226` | High | Yes (on a song) |
| `C_Sound.IsPlaying(handle)` | Noticing that the client cut a song off (window focus, loading screen) | Documented, but whether it answers for a `PlaySoundFile` handle is not stated. The addon only trusts it after it has once answered "yes" for one of its own songs, and gives a song up only after two "no" answers five seconds apart, so a client where it never says "yes" simply gets no rescue. | UI `SoundDocumentation.lua` | High (exists) / Low (for file handles) | **Yes**: `/glp status` shows "usable" |
| A start position for a sound | (wanted, does not exist) | Neither `C_Sound.PlaySound`, `C_Sound.PlaySoundWithOptions` nor any known signature of `PlaySoundFile` takes one. A song can only be played from its beginning. | UI | High | No |
| Playing a song in pieces | Letting a late listener jump in at the spot a song has reached, and letting the DJ begin a song partway (then every listener plays pieces from that spot to the song's end) | Because of the row above, every song also ships as ten-second pieces (`Music/parts/`), each a separate `PlaySoundFile` call started by a timer at `song start + K x 10 s`. Pieces overlap by 0.1 s with a fade, so a timer that fires a frame late blurs rather than gaps. On-time listeners never use pieces. | Tests (`tests/test_parts.lua`); pieces checked sample-aligned against the whole file | High (logic) / **unknown (how the handover sounds in the client)** | **Yes: listen across several ten-second marks after joining mid-song** |
| `PlayMusic`, `StopMusic` | Not used | They appear nowhere in the Forever UI code and no installed addon calls them, so their existence on this client is unknown. Songs therefore play as sounds, and the game's own music is switched off around them instead. | - | - | - |
| `C_CVar.GetCVar`, `C_CVar.SetCVar` | Reading sound settings for `/glp status`; switching `Sound_EnableMusic` off while a song plays, and `Sound_EnableSoundWhenGameIsInBG` on while the station is on air | Blizzard's own options write both. Each is only changed when it is at its usual value, the addon checks the value after writing instead of trusting the return, and it keeps a note in its saved data so the setting is put back afterwards, at logout, or at the next login after a crash. They are the only two settings the addon writes. | UI `CVarDocumentation.lua`, `Blizzard_SharedXML/Mainline/Sound.lua:10`, `Blizzard_SettingsDefinitions_Shared/Audio.lua:607` | High | Yes |
| `PlaySound(soundKitID)` + `SOUNDKIT` | Interface clicks | - | UI | High | No |

Unknown until tried: whether a song survives a loading screen, whether
switching "Sound in Background" on takes effect for a window that is already
in the background, and whether new audio files need a full client restart or
only `/reload`. The addon tells players to restart.

## Addon states: the bridge to the companion app

The companion app and the addon talk through the character's `AddOns.txt`
([BRIDGE.md](BRIDGE.md)). Every call below is in Blizzard's generated
documentation for Forever (`tests/fixtures/forever_api.lua`).

| Function | Used for | Source | Confidence | Live check |
| --- | --- | --- | --- | --- |
| `C_AddOns.DoesAddOnExist` | Whether the helper addons are installed | UI | High | Yes |
| `C_AddOns.GetAddOnEnableState(name, guid)` | Reading a bit of the app's lane (2 = enabled) | UI | High | Yes |
| `C_AddOns.EnableAddOn`, `DisableAddOn(name, guid)` | Setting a bit of the addon's lane | UI | High | Yes |
| `C_AddOns.SaveAddOns()` | Writing the lane to disk at once | UI | High (exists) / **unknown: how long it takes, whether it hitches** | **Yes** |
| `C_AddOns.ResetAddOns()` | Reading the file from disk again | UI | High (exists) / **unknown: whether it re-reads the file every time** | **Yes** |
| `C_AddOns.LoadAddOn` | Running `Inbox.lua` through a slot helper | UI | High | Yes |
| `UnitGUID("player")` | The character the states are kept under | UI | High | No |
| `AddonList:IsShown()` | Leaving the player's addon list alone while it is open | Wisp AI's Forever addon reads it | Medium | No |

The same mechanism runs on this client in another addon: on 7 December 2026
the Wisp AI addon and its desktop app were running against the author's
game, with 1,142 of its helper lines in one character's `AddOns.txt`. That
shows the client allows it; it does not test this addon's code.

Unknown until tried: whether the bridge keeps working in combat and inside
dungeons (addon messages stop there, but this is not an addon message), how
quickly a save reaches the disk, and Blizzard's view of a live side channel.

## Time

| Function | Used for | Source | Confidence | Live check |
| --- | --- | --- | --- | --- |
| `GetServerTime()` | The shared clock: whole realm seconds, the same on every client | UI `SystemTimeDocumentation.lua` | High | Yes (two computers) |
| `GetTime()` | Local sub-second clock | UI | High | No |
| `C_Timer.After`, `C_Timer.NewTicker` | Every delayed and repeating action | UI `UITimerDocumentation.lua` | High | No |

How closely `GetServerTime()` agrees between two computers decides how
closely songs start together. That has not been measured.

## Guild

| Function | Used for | Notes | Source | Confidence | Live check |
| --- | --- | --- | --- | --- | --- |
| `IsInGuild`, `GetGuildInfo("player")` | Which guild | `GetGuildInfo` returns nil until guild data arrives. | UI; KB | High | No |
| `C_GuildInfo.GuildRoster`, `GetNumGuildMembers`, `GetGuildRosterInfo(i)` | Members and their rank index (third return, 0 = guild master) | `GetGuildRosterInfo` is undocumented and unused by Blizzard on this branch; it works in KB. KB does not use the rank index, so that return is unconfirmed. How roster names are written (`First Surname` or `First-Surname`) is unknown; both, and first names alone, are handled. | KB; ADDONS | Medium | **Yes**: `/glp status` shows the roster's name layout and where ranks came from |
| `C_GuildInfo.GuildControlGetRankFlags(rankOrder)` | Whether a rank is an officer rank | Takes the rank order counted from 1 and returns a list of true/false. Position 4 is "Officerchat Speak" (the order of `GUILDCONTROL_OPTION<n>`); position 22 is the "has officer privileges" checkbox. Whether an ordinary member may read another rank's flags is not documented. If nothing readable comes back, the guild master and the rank below count as leadership. | UI `GuildInfoDocumentation.lua`, `Blizzard_GuildControlUI` | High (exists) / Medium (readable by members) | **Yes** |
| `IsGuildLeader()`, `C_GuildInfo.IsGuildOfficer()` | The player's own standing while the roster has not arrived | - | UI | High | No |

## Party and raid

| Function | Used for | Notes | Source | Confidence | Live check |
| --- | --- | --- | --- | --- | --- |
| `IsInGroup()`, `IsInRaid()` | Whether the player is in a party or a raid group | Not in Blizzard's generated documentation. Without `IsInGroup` the addon looks at `UnitExists("party1")`; without `IsInRaid` a raid is treated as a party and a set reaches the DJ's subgroup only. | Forever-specific code of other addons installed in the live client (see `tests/fixtures/verified_globals.lua`) | Medium | **Yes** (checklist P1, P11) |
| `UnitExists`, `UnitFullName`, `UnitIsGroupLeader` on `party1`..`party4`, `raid1`..`raid40` and `player` | Who is in the group and who leads it | The names must come out as the same key as the sender name of a party message (`First-Surname`), or a DJ who leaves the party is not noticed. They are secret in restricted places; the addon then knows only that it is in a group. | UI | High (exist) / Medium (names agree) | **Yes** (P5, P7) |
| events `GROUP_ROSTER_UPDATE`, `GROUP_JOINED`, `GROUP_LEFT`, `PARTY_LEADER_CHANGED` | Reading the group again | Read half a second after the last of a burst. | UI | High | Yes |
| `SendAddonMessage(prefix, text, "PARTY")` and `"RAID"`; result `NotInGroup` | A party's set | `PARTY` inside a raid reaches the subgroup only, hence `RAID` there. Blocked in dungeons and raids like every addon message. | UI | High | **Yes** (P3) |

## Messages and restrictions

| Function | Used for | Source | Confidence | Live check |
| --- | --- | --- | --- | --- |
| `C_ChatInfo.RegisterAddonMessagePrefix`, `SendAddonMessage(prefix, text, "GUILD")`, event `CHAT_MSG_ADDON` | All communication | UI; in live use by KB | High | Yes (two computers) |
| `C_ChatInfo.InChatMessagingLockdown`, `C_RestrictedActions.IsAddOnRestrictionActive`, event `ADDON_RESTRICTION_STATE_CHANGED` | Knowing when messages are blocked | UI | High | Yes |
| `C_ChatInfo.SendChatMessage(text, "GUILD")`, and `"PARTY"`, `"RAID"` | The invitation: one line in guild chat or in the group's chat, as the player, on their click or `/glp invite` (see [Things the addon never does](#things-the-addon-never-does)) | UI: documented for this client, in `tests/fixtures/forever_api.lua` | High (exists) / **unknown: posting in guild, party or raid chat from an addon has not been tried in the live game yet** | **Yes** (checklist UX10 to UX14) |
| `issecretvalue`, `canaccessvalue` | Never touching a restricted value | UI | High | Yes |
| event `LOADING_SCREEN_DISABLED` | Checking on the song after a loading screen | UI `LoadingScreenDocumentation.lua` | High | Yes |

## Player names

Forever gives every character a first name and a surname
(`RegionalUniqueNamesEnabled()`); there are no realms in names.
`UnitFullName("player")` returns the two parts, and `CHAT_MSG_ADDON` writes a
sender as `First Surname` (both observed live by KB). Every form is turned
into one key, `First-Surname`. On clients with realms the same code keys
players as `Name-Realm`.

## Things the addon never does

Checked by `tests/test_api_usage.lua`: it never targets or inspects players,
never reads positions, never hooks or replaces game functions, never
evaluates text as code, contains no web address, and sends addon messages
only to the guild.

It writes to a chat channel in exactly one place: the invitation
(`Modules/Invite.lua`), one line asking people to come and listen. The line
goes through `Compat.SendChat` in `Core/Compatibility.lua`, which uses
`C_ChatInfo.SendChatMessage` and refuses anything but `GUILD`, `PARTY` and
`RAID`: never a public channel, never a whisper. It is posted only when the
player clicks Invite or types `/glp invite`, never by itself, and at most
once a minute per chat. `tests/test_api_usage.lua` checks that this is the
only place.

`C_ChatInfo.SendChatMessage` is documented for this client (it is in the
generated manifest, `tests/fixtures/forever_api.lua`), but posting in guild,
party or raid chat from an addon has **not been tried in the live game
yet**.
