# Station protocol

Copies of Guild Listening Party in the same guild, or in the same party or
raid group, talk to each other through the game's addon-message channels.
There is no server, no web request and no telemetry, and no audio is ever
sent. The reference implementation is
`GuildListeningParty/Services/Comm.lua`; who is believed is decided in
`Modules/Station.lua` and `Modules/Policy.lua`.

Protocol version: **1**

## Transport

| Property | Value |
| --- | --- |
| API | `C_ChatInfo.SendAddonMessage` / `CHAT_MSG_ADDON` |
| Prefix | `GLParty` |
| Distribution | `GUILD`, and `PARTY` or `RAID` for the group the player is in (see [Rooms](#rooms)). Messages on any other channel are rejected. |
| Size | At most 255 bytes. Every message fits; nothing is split. |

A message is one line of printable text, fields separated by `;`:

```
<protocol>;<type>;<field>;<field>;...
```

Numbers are non-negative base-10 digits only. Signs, decimals, exponents and
anything else are rejected. Extra trailing fields are ignored, so a later
revision can append data. **Nothing received is ever evaluated as code.**

## Rooms

A set is played for one **room**: the DJ's guild, or the party or raid group
the DJ is in. The room is not a field of any message. It is the channel the
message travels on, which the game itself restricts to the members of that
guild or that group:

| Room | Channel | Who may DJ |
| --- | --- | --- |
| guild | `GUILD` | Leadership and owners; every member while the decks are open (see [Who is on air](#who-is-on-air)) |
| party | `PARTY`; `RAID` when the group is a raid, so that the whole raid hears it | Everybody in the group; its leader may take the air from anyone |

- Every message of a set (STATE, END, LISTEN, and the QUERY that asks for
  them) stays in the set's room. A QUERY asked in the guild is not answered
  by the DJ of a party's set, and the list of listeners is that of the room.
- POLICY (open decks) belongs to a guild and is refused on any other channel.
- The two rooms are independent: each can have one DJ on air, and neither
  set takes the other's air.
- A player in both rooms hears one set at a time: their own when they DJ,
  otherwise the set of the room they prefer (setting "preferRoom", party by
  default). The other set is only remembered. When the set that plays ends,
  the copy asks the other room what is on and follows that.
- On joining a group a copy asks it what is on, 2 s later. A DJ whose group
  changes repeats the programme, for whoever has just joined.
- A player who leaves the group stops following its set. A DJ who leaves it
  is off air; they can no longer tell the group, so listeners end the set
  when their own group roster stops showing a DJ it has shown before. A
  roster that cannot name the DJ (names are secret in restricted places)
  ends nothing; the set then runs out the way a lost DJ's does.

## Messages

| Type | Name | Fields | Sent by |
| --- | --- | --- | --- |
| `S` | STATE | `session`, `rev`, `track`, `startAt`, `duration`, `next`, `nextStartAt`, `nextDuration`, `flags`, `version`, `offset` | The DJ: on every change, every 30 s, and when asked |
| `E` | END | `session`, `rev` | The DJ, going off air |
| `Q` | QUERY | `version` | Anyone: 8 s after login, 2 s after joining a group, on tuning in to silence, before going on air, when a set that was followed ends while the other room has one, and after having been cut off by a restricted area |
| `L` | LISTEN | `session`, `on`, `version` | A listener: a few seconds after tuning in to a set, every 60 s after that, when somebody asks what is on, and on tuning out or logging out |
| `T` | TRACK | `session`, `track`, `title`, `artist` | The DJ, with every STATE whose current song is a SoundCloud track |
| `O` | POLICY | `on`, `at`, `by` | An officer changing the open decks setting; anyone passing it on |

### STATE: the whole programme

A STATE message is not a command. It is the DJ's complete programme, so any
one of them brings a listener fully up to date and a lost one does no harm.

| Field | Meaning |
| --- | --- |
| `session` | The set's number: the realm time (epoch seconds) it began. One more than 300 s in the future is refused |
| `rev` | Counts changes within the set. A lower one than already seen is ignored |
| `track` | Number of the song playing, `0` for none |
| `startAt` | Realm time of the song's first second, always a whole second. When the song is begun partway (`offset`), that moment lies in the past and nothing sounded then |
| `duration` | Its length in whole seconds (rounded up) |
| `next`, `nextStartAt`, `nextDuration` | The song after it, when known; `0` otherwise |
| `flags` | Bit 1: the sender's own client says it is guild leadership |
| `version` | The sender's addon version, for the update notice |
| `offset` | Where in the song the DJ began it, in whole seconds; `0` for its start. The sound begins at `startAt + offset`. May be left off the end of the message, which means `0` |

Example, song 12 playing and song 4 announced:

```
1;S;1796000000;3;12;1796000100;187;4;1796000288;95;1;0.1.0;0
```

A programme that contradicts itself (a start time without a song, a next
song that starts before the current one ends, a beginning that is not
inside the song) is rejected whole.

### Song numbers

A song is a number, and there are two kinds:

| Numbers | Song |
| --- | --- |
| 1 to 999,999 | A song shipped in the addon (its number in the song list) |
| 1,000,000,000,001 to 1,999,999,999,999 | A SoundCloud track: 1,000,000,000,000 plus SoundCloud's own number for it |

Anything in between is refused. A copy plays a shipped song from its own
files, and a SoundCloud track through the companion app
([BRIDGE.md](BRIDGE.md)), which streams it from the spot the programme has
reached. A SoundCloud track can therefore begin at any second (`offset` is
not limited to join points), and a late listener joins at once. A song may
be up to twelve hours long.

Copies of version 0.1.0 refuse a programme whose song is a SoundCloud track
(`bad_value`): they hear nothing until the next shipped song.

### TRACK: what a SoundCloud track is called

A listener's copy cannot look a SoundCloud number up, so the DJ says it:
`title` (1 to 80 bytes) and `artist` (0 to 40), text without control
characters, `;` or `|`. Only the DJ being followed is believed, and only
about the set being followed. A copy that has heard nothing shows "SoundCloud
track".

### Timing

- Every client reports the same realm time, in whole seconds
  (`GetServerTime`). Each client works out where inside the second it is by
  watching for the instant that value changes (`Services/Clock.lua`), so it
  can start a song on the second to within a frame.
- A song the DJ picks starts **3 s** later, at a whole second, so the message
  arrives before the song begins. The DJ can set this wait from 0 to 5 s
  (`leadTime`). With a short one, a listener who hears of the song after its
  start simply starts it then (see "Joining late": up to 2 s counts as on
  time).
- The next song is announced ahead of time, starting **1 s** after the
  current one's turn ends. The DJ can set this pause from 0 to 10 s
  (`songGap`). Listeners change songs from their own clock; the DJ's
  confirmation afterwards changes nothing.
- An announced next song is not changed in the last **4 s** before it starts.
  Before that, the DJ may announce a different next song or a different start
  for it (the queue, the playlist or the pause changed), but never a start
  less than 4 s away.
- Neither wait is sent anywhere: each shows only in the start times of the
  programme. Playlists are likewise the DJ's own business; the programme
  names songs, not playlists.
- The DJ repeats the programme every **30 s**. A DJ not heard for **75 s** has
  lost the air: what was announced still plays out, then the station is off.

### Beginning a song partway

The DJ can begin a song at one of its join points (see below), or jump to
another spot while it plays. Either way the programme is announced afresh
with a new `startAt` and the spot as `offset`:

- `startAt = begin - offset`, where `begin` is the moment the sound starts
  for everyone (now plus the DJ's wait). Every other time follows from
  `startAt` as always: the song is over at `startAt + duration`, and a
  listener's position in it is `now - startAt`.
- A listener who is in time for `begin` plays the piece that starts at
  `offset`, whatever they chose for joining late, and carries on piece after
  piece. Up to 2 s after `begin` still counts as in time.
- A listener who is later than that joins by their own setting, exactly as
  for any song. "From the top" then means from `offset`: the spot at which
  the song began for everyone.
- A copy with no piece starting at `offset` (none for the song, or cut at
  another length) joins at its own next join point, or waits for the next
  song.
- A copy that does not know the field ignores it and sees a song that
  started long ago, which it joins like a latecomer.
- A jump to the spot the song has reached anyway announces the same
  `startAt`. Listeners already playing the song are not interrupted.

### Joining late

The client can only play a sound file from its beginning. A listener whose
song is at most 2 s in plays it as if on time. Later than that, their own
setting decides:

- **Jump in** (the default). Every song is also shipped in pieces
  (`Music/parts/NNN-KKKK.ogg`): piece K holds the song from K x 10 s on, for
  10 s plus a 0.1 s tail that fades out under the next piece's 0.1 s fade
  in. The listener waits for the next piece's moment (10 s at most), plays
  it, and starts each following piece at `song start + K x 10 s` on its own
  clock, so timer delays do not add up. A piece that began no more than
  0.15 s ago is still taken. The next song is played as one file again. A
  song with no piece left to wait for (its last seconds), or a copy of the
  addon without pieces for it, waits for the next song.
- **From the top.** The whole file from its beginning, running behind the
  others until the next song. A song with less than 20 s left is not
  started.
- **Wait** for the next song.

Nothing about this is on the wire: pieces are cut by `scripts/library.mjs`
and the song list says how many each song has.

## Who is listening

A LISTEN message says "I am listening to set `session`" (`on` = 1) or "I
have stopped" (`on` = 0). Every copy keeps what it has heard, and shows as
listeners of the set it follows those who said so within the last 150 s.

- A copy says it 1 to 6 s (at random) after it starts following a set while
  tuned in, so that a guild does not answer all at once when a DJ goes on
  air. It repeats it every 60 s. It says it in the room the set is played
  for, and nowhere else.
- It says it again 1 to 6 s after any QUERY, but not within 15 s of its last
  one. That is how a member who has just logged in gets the list.
- It says goodbye at once on tuning out, on logging out, when the player
  chooses not to be listed, and on going over to a set in the other room. It
  does not when the set ends: every copy drops its list then anyway.
- The DJ never sends it and is never listed, whatever a message claims.
- A player may switch it off (setting "Show me in the list of listeners").
  Their copy then sends nothing and they hear the station unlisted.
- The list is what copies said about themselves. It is not checked, and a
  listener who cannot send (a dungeon or raid) drops off it after 150 s
  while still hearing the songs already announced.

Cost: one short message per listener per minute.

## Who is on air

One DJ at a time in each room. Each copy decides for itself whom to follow,
from the same rules, so they agree without talking about it.

A sender's **tier**, in the guild:

| Tier | Who |
| --- | --- |
| 2 | Guild master, a rank with officer rights, or a character in `Data/Owners.lua` |
| 1 | Any other guild member, while the decks are open |
| 0 | Any other guild member, while the decks are closed: ignored |

In a party or raid group nobody is tier 0: the group's leader is tier 2 and
everybody else in it is tier 1. A guild rank and an owner's pass mean
nothing there.

The decks count as open for every copy that ships with the testing switch
`EVERYONE_MAY_DJ` on (`Data/Owners.lua`), whatever the guild's own setting
says. Copies with the switch off keep to the setting, and do not follow a
member whom only the switch lets DJ.

Between two live sets, the winner is, in order:

1. the higher tier;
2. the later `session` (a takeover is a newer set);
3. the name that sorts first.

A DJ whose copy sees a set that beats its own steps down silently. A DJ who
sees one that does not, repeats its programme so the other copy steps down.

Before going on air, a copy asks the room (QUERY) and waits 4 s, so that
somebody who simply had not heard yet does not start a second set. A DJ
answers a QUERY within 1.5 s, however many arrive, which with the send limit
and the time on the wire stays inside those 4 s. Members are refused while
anyone is on air in that room; whoever is tier 2 there is asked to confirm a
takeover. A set in the other room is no obstacle.

A sender the roster does not know yet is held while the roster is fetched,
for up to 8 s, and then treated as an ordinary member.

## Open decks

The setting is one record per guild, `{ on, at, by }`: open or closed, the
realm time it was chosen, and who chose it. Every copy keeps the newest one
it has heard. With equal stamps, closed wins.

- Only guild leadership may change it. A station owner's pass does not cover
  it. A member who states a change of their own, stamped within the last
  five minutes, must be leadership according to the receiver's roster, or it
  is refused.
- A record that is older, or passed on by somebody else, is history and is
  taken as it is: its author may have been demoted or have left since, and
  refusing it would leave the guild with two settings for good.
- A change is broadcast at once. Later, when somebody logs in and asks what
  is on, copies that hold a setting repeat it after a random 1 to 6 s, unless
  another copy said it first. A copy that hears an older setting corrects the
  sender the same way.
- A copy that hears a member DJ while it believes the decks are closed also
  repeats the setting, so whichever of the two is out of date finds out.

## Trust

- The game supplies the sender's name, and delivers `GUILD` messages only
  between members of one guild. A message cannot be made to look as if
  somebody else sent it.
- A sender's rank is looked up in **the receiver's own** guild roster. The
  `flags` field is believed only on a client that has no roster at all.
- The game delivers `PARTY` and `RAID` messages only between members of one
  group, so being heard there is proof of being in it. Who leads the group
  is read from **the receiver's own** group roster; the `flags` field is
  believed only when that roster does not name the sender.
- A fresh open decks change by somebody the roster knows is **not**
  leadership is refused.
- This is **not tamper-proof.** A modified copy can pass on an open decks
  record that names anybody, with any past date, and so open the decks for
  itself. The worst that achieves is playing songs from the shipped
  library to people who can tune out, and any officer can take over. It is a
  guild radio, not an access control system.

## Rate limits

| Limit | Value |
| --- | --- |
| Outgoing | 5 messages at once, then one per 1.25 s (the client allows 10, then 1 per second) |
| Waiting messages | One per type and room; a newer programme replaces an older one. What waits for a room the player has left is dropped |
| DJ's answer to QUERY | At most one per 1.5 s, and never later than that |
| Open decks reminders | At most one per 20 s per copy |
| Incoming | More than 20 messages from one member in 10 s are dropped |

During chat lockdown (encounters, and dungeon and raid maps) the client
blocks addon messages. Waiting messages are kept and retried, at first after
5 s and then at doubling intervals up to a minute, and at once when the
restriction ends. A copy that was cut off (it could not send, or received a
payload it may not read) asks what is on when the restriction ends; other
restriction changes, such as entering combat, send nothing.

## Compatibility

The protocol number is the first field. A message with a different number is
ignored and counted in `/glp status`. Changes that only append fields keep
the number; anything else increments it.
