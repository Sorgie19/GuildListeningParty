# In-game checklist

The automated tests (`scripts\check.ps1`) run against a mocked client. They
cannot tell whether the real game plays a three-minute file, what a loading
screen does to it, or how close two computers' clocks are. This list covers
exactly those things. Work down it; stop at the first step that fails and
keep the output of `/glp status copy`, which is made for reporting.

Install with `scripts\install-dev.ps1`, then **restart the game completely**.

## 1. Alone (two minutes)

| # | Do | Expect | If not |
| --- | --- | --- | --- |
| 1 | Log in | A chat line: "Listening Party: Loaded. Type /glp ..." and no error window | The addon did not load: check it is ticked in the AddOns list |
| 2 | `/glp test` | "Playing ten seconds of ..." and you **hear music** for ten seconds, then "The game reports the song as playing" | Silence with "refused": restart the game; check the Dialog sound channel is on. Silence without it: raise the Dialog volume slider, or pick another slider under `/glp`, Settings |
| 3 | `/glp` | The station window opens, the songs listed | - |
| 4 | Click **Start my station**, wait until the button says "End my station" (about four seconds), click a song | "You are on air: <name>'s Station", then the song starts about three seconds after the click; the bar and clock run | No button: you are in no guild and in no party. With the testing switch off (`EVERYONE_MAY_DJ` in `Data\Owners.lua`; it is on in this copy), a member who is not guild master, an officer or a listed owner has no button either, unless they are in a party: that is the rule working |
| 5 | Let the song end | The next song starts by itself about a second later | - |
| 5a | In the booth, pick a playlist under **Playing from** | On the Music tab, the playlist (left column) lists its songs in order; when a song ends the next one comes from it | No playlists: make one with `node scripts/library.mjs playlist new "Name" 1 2 3`, install, restart |
| 5b | Settings, "When you DJ": set "A song I pick starts" to **At once** and "Pause between songs" to **None**. Click a short song and let it end | The song starts within about a second of the click; the next one follows with no silence to speak of | - |
| 5d | Play the longest song. While it plays, **click the progress bar** about halfway along | Chat says "Jumping to ... for everyone"; the hint under the bar says "Starts at ... in 3 s"; the old spot keeps sounding until then, and then the song is at the new spot and the clock shows it | Nothing happens on a click: `/glp status copy` and look at the song's "join pieces" line |
| 5e | **Listen for a minute after the jump, paying attention every ten seconds** | The song runs on smoothly. From a jump onward it plays as ten-second pieces: report a click, a gap, a stutter or an echo at the handovers, and how often | - |
| 5f | Click a song, and before it starts click the bar at three quarters | The song begins there; its opening is never heard | - |
| 5g | `/glp seek 0:00` | The song starts over from its beginning, as one file | - |
| 5c | Put both back (three seconds, one second), or leave them as you like them | - | - |
| 6 | Click **Next song**, then **Stop music**, then **End my station** | Each does what it says; the music fades rather than cuts | - |
| 7 | While a song plays, stand in a zone with music | The zone music is silent; a few seconds after the song stops it may return | Settings: "Switch the game's own music off while a song plays" |
| 7a | While a song plays, switch to another window for ten seconds and back | The song keeps playing throughout. In the game's Options, Audio, "Sound in Background" is ticked while the station is on air and back as you had it a few seconds after | If the song dies: `/glp status copy` and look at "play in the background" |
| 7b | Untick "Keep playing while the game is in the background" in Settings, play a song, switch away and back | The song is gone on return (that is the game); within about twenty seconds it is back, at the spot it has reached meanwhile | If it never restarts, `/glp status copy` will say `usable: no`: this client cannot tell the addon the song died |
| 7c | While a song plays, talk to a few NPCs that greet you out loud, and fight something | The song carries on underneath | If NPC speech or combat sounds cut the song off, pick another slider under Settings ("Play songs through"): Master volume is the one other addons use most |
| 8 | `/glp status copy` | A window of text. Note these lines: `roster: ready ... name layout: ...`, `ranks from: flags` (or `fallback`), `precise: yes`, `still-playing check: ... (usable: yes)` | `ranks from: fallback` means the game would not show rank permissions; the top two ranks count as officers. `usable: no` means the addon cannot notice a song cut off by a loading screen |
| 9 | Go on air, play a long song, walk through a loading screen (an instance portal or a boat) | Either the song carries on, or it comes back at the right spot shortly after the screen | If it goes silent until the next song: that is step 8's `usable: no` |
| 10 | `/reload` while on air | You are off air afterwards, the game's music setting is as it was before | - |
| 11 | Log out during a song, log back in; Options, Audio | "Music" is still ticked if it was ticked before | Report it: the addon must never leave the game's music off |

## 2. With one guild member (ten minutes)

Both need the same version installed and the game restarted since.

| # | Do | Expect |
| --- | --- | --- |
| 12 | One starts a station | The other sees "<name> is on air (<name>'s Station)" in chat, and the station in the window |
| 12a | Both open `/glp` and click the **Stations** tab | Within about ten seconds both see the station's row (name, DJ, song, "1 listening") and the listener under "Listening to <station> (1)"; the tab reads "Stations (1)". The DJ's row says "(yours)"; the listener sees "(you)" after their own name |
| 12b | The listener clicks **Tune out**, then **Tune in** | They vanish from both lists within a second or two, and are back within about ten |
| 12c | The listener unticks "Show me in the list of listeners" in Settings | They vanish from the DJ's list but still hear the station; their own Stations page says why they are not on it |
| 12d | The listener logs out | They vanish from the DJ's list at once |
| 13 | The DJ plays a song. Both be on voice, or stand at one screen | Both hear it start at the same moment. Note how far apart they are: under a second is expected, well under is hoped for |
| 14 | Let two songs change by themselves | Both change together |
| 15 | The listener clicks **Tune out**, then **Tune in** mid-song | "Jumping in at the current spot in N s" for at most ten seconds, then the song **at the same spot as the DJ hears it** |
| 15a | The listener keeps listening for a minute after step 15, **paying attention every ten seconds** | The song runs on smoothly. This is the one thing no test can hear: the song is now playing as ten-second pieces, and each handover should be inaudible. Report a click, a gap, a stutter or an echo, and how often |
| 15b | Let that song end | The next song starts on time for both, and plays as one file again |
| 15c | The listener sets "When I join mid-song" to **Play it from the top**, tunes out and in | The song from its beginning ("You joined late and run behind"), then in step again from the next song |
| 15d | The DJ clicks the progress bar during a long song | **Both** jump to the new spot at the same moment, and stay in step. Listen across a few ten-second marks here too |
| 16 | The listener sets "When I join mid-song" to wait, tunes out and in | Silence with a countdown, then the next song on time |
| 17 | The listener types `/reload` mid-song | Now Playing says "Finding the busiest station..." for a few seconds, then the station is back, about ten seconds after the reload |
| 18 | The DJ clicks **End my station** | Both go quiet; the listener is told |
| 19 | An ordinary member (not an officer, not an owner) opens `/glp` | No DJ controls, and an explanation instead |
| 20 | An officer ticks **Open decks** in Settings | Everybody online is told; the ordinary member now has a **Start my station** button and can DJ |
| 21 | While the member is on air, the officer clicks **End** on the member's row on the Stations tab and confirms | The member is off air and told "<officer> closed your station"; listeners are told "An officer closed ..." and hear another station, if there is one |
| 22 | The officer unticks **Open decks** while a member is on air | The member is taken off the air and told why |
| 23 | The listener enters a dungeon mid-set | The songs already announced still play; after leaving, the station catches up within seconds |
| 24 | The DJ pulls the network cable or kills the game | About 75 seconds later the listener's window says contact was lost; the current song is not cut |

## 2c. Several stations (fifteen minutes)

Three or four characters in one guild, all on 0.4.0 or later and all
restarted since. Two of them DJ (A and B), the others listen (L1, L2). An
officer among them helps with ST8. Keep `/glp status copy` from each at the
end.

| # | Do | Expect | If not |
| --- | --- | --- | --- |
| ST1 | A types a name in the booth's **Station name** box, presses Enter, and clicks **Start my station** | A is on air under that name. Everybody's Stations tab lists it; L1 and L2 hear it and see "On air: <name> (A)" on Now Playing, in the mini player and the minimap tooltip | - |
| ST2 | B starts a station too, a minute later | B is on air beside A; nobody is taken off. Everybody's Stations tab lists both ("Stations (2)"); L1 and L2 stay with A's (no hop) and get the chat line "B started a station: ..." | - |
| ST3 | A and B click **Start my station** in the same second (count down on voice) | Both are on air, both listed everywhere, with two numbers in `/glp status` ("stations known: 2") | Only one listed on some copy: report both status copies |
| ST4 | L2 clicks **Tune in** on B's row | Within ten seconds L2 hears B's song at the right spot; L2's row marker moves to B; within about ten seconds every copy shows "1 listening" on each row | - |
| ST5 | B renames the station in the box while on air | Every copy shows the new name within a second or two | - |
| ST6 | L1 types `/reload` | "Finding the busiest station..." for a few seconds; about ten seconds after the reload L1 hears the station with more listeners (or, with as many, the one that started first). L1's Stations tab shows the counts at once | L1 hears the other one: `/glp stations` on L1 just after, compare the listener counts with another copy's |
| ST7 | B ends the station | L2 (who picked it) hears A's at once and is told B went off air | Silence on L2: `/glp status copy` on L2 |
| ST8 | An officer clicks **End** on A's row and confirms | A is off air and told "<officer> closed your station"; L1 is told "An officer closed ..." and A's row is gone everywhere | A plays on, on A's copy only: A is on an old version, or A's copy did not take the officer for one (A's status: "my standing") |
| ST9 | `/glp stations`, `/glp tune 2`, `/glp tune <part of a name>`, `/glp station name Late Show` | The list in chat; the station picked; the name set | - |
| ST10 | With eight stations on air (or `EVERYONE_MAY_DJ` and eight characters), a ninth clicks **Start my station** | The button is greyed out, the booth says the guild has as many as it may; `/glp dj` says "already has 8 stations" | - |
| ST11 | A player still on 0.3 logs in while a 0.4 copy is online, or the other way round | The 0.3 player gets "A guild member runs version 0.4.0 ... Update". The 0.4 copy's `/glp stations` names the 0.3 player under "On an old version", and `/glp status` counts them | No notice on 0.3: the 0.4 copy's status should show "sent: ... Q1=1" |
| ST12 | With four or more stations on air for five minutes, `/glp status copy` on a listener | "rejected:" shows no `flood`; "sent:" is a few L and Q only | - |

## 2d. Song requests (ten minutes)

A DJ and a listener, both with the companion app running.

| # | Do | Expect | If not |
| --- | --- | --- | --- |
| R1 | The listener opens the **Music** tab | **Request** where Play and Queue were; the line under the box says "... click Request to ask <DJ> for it" | Request greyed out: the DJ's "Take requests" is unticked, or the app is not connected |
| R2 | The listener pastes a SoundCloud track link and clicks **Request** | "Request sent: <title>. <DJ> will answer it." The DJ gets "Song request from <listener>: <title>" and a row under **Requests** on Now Playing | Nothing at the DJ: both `/glp status copy`, "requests:" line and "[Messages]" (R sent, received) |
| R3 | The DJ clicks **Queue** on the row | The listener is told "... added your request to the queue"; the DJ's queue shows "requested by <listener>", and the song plays in its turn for everyone | - |
| R4 | The listener requests two more, one after the other | Only the second waits at the DJ (one per listener) | - |
| R5 | The DJ clicks **Next** on one, **Decline** on another | Next: it is the next song; Decline: the listener is told it was declined | - |
| R6 | The listener pastes a playlist link and clicks Request | "Only a track can be requested ..." | - |
| R7 | The DJ unticks **Take requests** | The listener's Request button greys out within a second or two; what waited is gone | - |
| R8 | A listener without the app tries `/glp request <link>` | "The companion app is not running." | - |

## 2e. Vote to skip (ten minutes)

A DJ and three or four listeners, all on the list of listeners.

| # | Do | Expect | If not |
| --- | --- | --- | --- |
| V1 | The DJ sets **Vote to skip** to **More than half** in the booth | Within a second or two every listener has **Vote to skip (0 of N)** next to Tune out, and "Skip? 0/N" in the mini player | No button: the listener is tuned out, or no song is on |
| V2 | One listener votes | Their button reads "Voted (1 of N)" and greys out; the others see 1 of N within a second or two; the DJ's booth says "Votes to skip this song: 1 of N" | - |
| V3 | Enough listeners vote (3 of 4, or 2 of 3) | The song changes for everyone within a few seconds; the DJ is told "Your listeners voted to skip the song" | Not skipped: compare N with the DJ's Stations tab count; hidden listeners do not count |
| V4 | With 2 of 4 votes, a listener who did not vote tunes out | 2 of 3: the song is skipped | - |
| V5 | **Two-thirds**, four listening: two vote | Nothing; a third vote skips | - |
| V6 | `/glp vote` twice on one song; the DJ types `/glp vote` | "You already voted"; the DJ is told to use Next song | - |

## 2f. Crossfade (ten minutes)

A DJ and a listener, both with the companion app 0.4 or later.

| # | Do | Expect | If not |
| --- | --- | --- | --- |
| X1 | The DJ sets "Crossfade SoundCloud tracks" to **8 s**, plays a SoundCloud track and queues another, then clicks the bar to near the end of the first | About eight seconds before the first ends, the second comes in quietly and grows while the first fades away; at the middle both are about as loud. Both hear it at the same moment | A hard cut: the listener's app is older than 0.4; or one of the two is a built-in song (those keep the pause) |
| X2 | The listener moves their SoundCloud volume during a fade, then mutes | Both tracks follow at once; mute silences both | - |
| X3 | The listener `/reload`s, or tunes in, during a fade | Both tracks come in at their spots and at their fade levels within a couple of seconds | - |
| X4 | Queue a built-in song after a SoundCloud track | The pause between songs, no overlap | - |
| X5 | During a fade, the DJ clicks **Next song** | The track fading in is the one skipped: the one after it plays | - |

## 2g. Co-DJs (fifteen minutes)

A DJ (Olive), two listeners who may DJ (Mo, Pat) and one more listener.

| # | Do | Expect | If not |
| --- | --- | --- | --- |
| C1 | Olive clicks **Co-DJ** next to Mo on the Stations tab, then types `/glp codj pat` | Mo and Pat are told they are co-DJs; their Stations tab marks the station "(co-DJ)"; Olive's list shows "co-DJ 1", "co-DJ 2"; `/glp codj` lists them in that order | "Nobody listening matches": they are tuned out or hidden from the list |
| C2 | Mo opens Now Playing | "You are a co-DJ here", the station's queue (without the arrows), the requests, and **Skip (co-DJ)** | - |
| C3 | Mo clicks **Queue** on a song on their Music tab, then **Play** on another | Olive's queue gets the first at the end and the second at the head, "requested by Mo"; Mo is told in chat | "declined": Olive's copy lacks that built-in song |
| C4 | Mo clicks **Skip (co-DJ)** | The song changes for everyone within a few seconds; Olive is told Mo skipped it | - |
| C5 | The other listener requests a SoundCloud track; Mo answers **Next** | It is next on Olive's queue; the listener is told Olive plays it next; it leaves Olive's and Mo's lists | - |
| C6 | Olive clicks **End my station** while a SoundCloud song plays | Olive is told the co-DJs carry it on; within a few seconds Mo is on air with the same station name, the song plays on without a gap (also in the companion app), then Olive's queue; everyone sees "Mo took over"; Pat is now co-DJ 1 | The station ended: Mo was tuned out or may no longer DJ |
| C7 | Mo logs out | Pat takes over the same way | - |
| C8 | Pat makes the listener a co-DJ, then loses the connection for two minutes (unplug the network; a `/reload` counts as logging out) | After about 75 to 90 s the co-DJ takes over; when Pat comes back, Pat's copy steps down and hears the new host | - |
| C9 | In a party, the leader makes a member co-DJ and ends the set | The member takes over the party's station; the leader can still take it back with **Go on air** | - |

## 2h. Fight music (twenty minutes, in a dungeon)

A DJ and two listeners in one party, outside a dungeon at first; one
listener with the companion app.

| # | Do | Expect | If not |
| --- | --- | --- | --- |
| F1 | The DJ sets "Fight music" to **Boss fights** and "Fight playlist" to a shipped playlist | Nothing changes for anyone yet | - |
| F2 | The party goes into a dungeon and pulls a boss | Within about a second of the pull everyone in the fight (the DJ too) hears the fight playlist's first song, at the same moment; Now Playing and the mini player say "Fight music" | Nothing: `ENCOUNTER_START` may not fire in Forever's dungeons. `/glp status` shows "encounter=no" during the fight |
| F3 | The boss dies (or the party wipes) | Back to the station within a few seconds, where it has got to | Stuck on fight music: `ENCOUNTER_END` did not fire; tune out and in |
| F4 | The DJ sets **Any combat**; a listener fights trash for more than five seconds, then a short fight | The long fight brings fight music after five seconds, ten seconds after the fight it goes back; the short one changes nothing | - |
| F5 | The DJ's fight playlist is a saved SoundCloud playlist; the listener with the app pulls a boss | The SoundCloud fight song plays through the app; afterwards the station again | Silence until the fight ends: the app's bridge does not work during an encounter (note it) |
| F6 | The listener without the app pulls a boss with that playlist | The station plays on | - |
| F7 | A listener unticks "Play the station's fight music when I fight" and pulls | The station plays on | - |

## 2i. Global stations (fifteen minutes)

Two players in different guilds (or one in no guild), both with the
companion app 0.6.0 running; the DJ signed in to SoundCloud. Before the
first test the website's storage must be set up (docs/GLOBAL.md, "Running
it").

| # | Do | Expect | If not |
| --- | --- | --- | --- |
| G1 | Both open the **Stations** page and click **Global** | "No global station is on air right now" within a few seconds | "Your companion app is too old" or "come through the companion app": the app is not 0.6.0 or not running. "The website did not answer": the storage is not set up |
| G2 | The DJ picks **Play for: Global** and clicks **Start global station**, then plays a SoundCloud track | Chat: "Your global station is on air: <SoundCloud name>'s Station"; the booth says it is on the global list | "sign in to SoundCloud": sign in under Settings |
| G3 | The listener clicks **Refresh**, then **Tune in** | The station is listed with its DJ's SoundCloud name and the song; within about 5 s the song plays through the app, in step with the DJ (compare by ear) | Listed but silent: `/glp status`, "[Global room]", shows "following" and messages received |
| G4 | The DJ skips to another song | The listener changes song within about 5 s of the DJ, at the same moment as the DJ when the next song was already announced | - |
| G5 | The DJ's booth after a minute | "Your station is on the global list: 1 listening" | 0: the listener's app could not reach the website |
| G6 | The DJ renames the station, then ends it | The listener sees the new name within a few seconds; after the end the song stops and the Stations page no longer lists it | - |
| G7 | The DJ exits the game without ending the station | The station leaves the list within about 30 s (the app ends it) | It stays about 90 s: the app closed too |
| G8 | The listener clicks **Report** on a station and confirms | "Thanks: the station was reported"; it shows in the admin route's `reports` | - |

## 2a. In a party (ten minutes)

Two characters in one party, both with the addon and both outside any
dungeon. It works whether or not they share a guild; the first three steps
are best done with a character that is in no guild, or has no rank to DJ.

| # | Do | Expect | If not |
| --- | --- | --- | --- |
| P1 | Both: `/glp status copy` | "in a party or raid: party, others listed: 1" and "I lead it: yes" for exactly one of them | "no": the game's group functions are not what the addon expects. Report the line |
| P2 | The one who is **not** the party leader opens `/glp` and clicks **Go on air** | The hint above says "... play it for your party". Four seconds later: "You are on air for your party" | "You need to be in a guild or in a party": as P1 |
| P3 | That DJ clicks a song | Both hear it start together. The listener's window says "On air for your party: <name>" and `/glp now` adds "That set is played for your party" | The listener hears nothing: `/glp status copy` on both, and compare "[Messages]": the DJ should have sent S, the listener received it. "rejected: no_group" on the listener means the addon did not know about the party |
| P4 | A third guild member **outside** the party looks at `/glp` | Off air: a party's set is not theirs to hear | - |
| P5 | The party leader clicks **Go on air** and confirms | The leader has the air; the first DJ is told and is off air | - |
| P6 | The listener leaves the party mid-song | Their song stops within a second or two: "You left the party, so you no longer hear ..." | - |
| P7 | The DJ leaves the party mid-song | The DJ is off air. The other's song stops within a second or two | It plays on and "Lost contact" appears over a minute later: the group roster names people differently from chat. Report the status |
| P8 | Somebody joins the party mid-song | Within about fifteen seconds they hear the song at the right spot | - |
| P9 | A character that may DJ for the guild **and** is in a party opens `/glp` | The booth has a row **Play for: My guild**. Clicking it gives **My party**; it is greyed out while on air | - |
| P10 | The guild has a DJ on air; in a party with a member of that guild, somebody starts a set for the party | The party member hears the party's song, and next to the Tune out button: "Your guild is on air too: <name>". `/glp prefer guild` brings the guild's song back within about fifteen seconds | - |
| P12 | While the party has a DJ, another member who is not the leader clicks **Go on air** | "<DJ> is already on air": a party keeps one station, whatever the guild has | - |
| P11 | In a raid group, repeat P2 and P3 | Everybody in the raid with the addon hears it, in every subgroup | Only the DJ's subgroup hears it: the game did not report a raid. Report the status |

## 1b. The window (five minutes)

| # | Do | Expect |
| --- | --- | --- |
| W1 | `/glp`, then each of the four pages in the sidebar | Nothing overlaps or is cut off; text fits its boxes; every section heading (DJ booth, Up next) shows |
| W2 | Click a drop-down in the booth or Settings, then click elsewhere | The list opens under it and closes again; a choice in it takes effect |
| W3 | Go on air, queue three songs on Music, reorder them with the up and down arrows on Now Playing | The order changes and "Up next" follows it |
| W4 | Type in Music's filter box | The list narrows as you type |
| W5 | While on air, close the window | The mini player shows the song; drag it, `/reload`, it is where you left it; its x hides it until the next set |
| W6 | Settings, **Show advanced settings** | The built-in songs' choices appear; scroll with the wheel |
| W7 | First login with this version (or `/glp setup`) | The guide opens after a few seconds; Next, Back and Skip work; step 2 shows the app's state; it does not open again at the next login |
| W9 | With the app connected, drag the volume slider on Now Playing, click along it, turn the mouse wheel over it | The number beside it follows every value from 0 to 100; the SoundCloud track gets quieter and louder within a second or two; the mini player's slider shows the same value |
| W8 | `/glp app` (or **Get the app** in the guide, Music or Settings) | A box with the website's address, already selected: Ctrl+C, paste into a browser, the setup page opens. Typing in the box does not change the address |
| W10 | After updating to the new look, exit the game completely, start it, `/glp` | The text is Inter (a clean modern sans), sharp, not the game's own font; a song's cover tile has a colour; a SoundCloud track's tile says SOUNDCLOUD. Only a `/reload` after the update: the game's fonts until the next restart, and nothing blank |
| W11 | On air with two songs played, close the window: in the mini player click the back arrow once, then twice quickly, then the forward arrow | Once: the song starts again for everyone. Twice: the song before plays, and the one you left is next. Forward: the next song. A listener's mini player shows no arrows, only the vote to skip when the station takes votes |

## 2a'. The companion app's setup and updates (ten minutes)

Run the installer on a PC without the addon (or move `AddOns\GuildListeningParty`
aside first).

| # | Do | Expect | If not |
| --- | --- | --- | --- |
| A1 | Run `GuildListeningParty-Setup.exe` | SmartScreen may warn (More info, Run anyway); the app opens on "Welcome", step 1 of 4 | - |
| A2 | Get started | "Game and addon": the game folder is found, the addon and the helper addons turn to ticks within seconds; Next becomes clickable | Choose folder; the error shown on the addon line |
| A3 | Next, Next, Finish | The overview: "Ready. Start WoW and type /glp." | - |
| A4 | Start WoW, log in | The addon loads (no "out of date" warning); the app's "In the game" line says Connected | Restart the game once more |
| A5 | Close WoW, change the addon's TOC to `## Version: 0.0.1`, reopen the app from the tray (or restart it) | It updates the addon again and asks for a full game restart | - |
| A6 | Restart Windows | The app is in the tray without opening its window (untick "Start with Windows" to stop that) | - |
| A7 | After the next release: leave the app running (WoW open or not, music playing or not) | Within 5 minutes (or "Check now") it downloads the new version and a few seconds later restarts as it by itself, updates the addon, and music it was playing carries on at the live position | The app line's message |

## 2b. SoundCloud with the companion app (fifteen minutes)

Run the companion app once (it installs the addon and the helper addons and
says so in its window), then **restart the game completely**.

| # | Do | Expect | If not |
| --- | --- | --- | --- |
| S1 | Log in; `/glp`, **Settings** tab, SoundCloud | Within about five seconds: "Companion app 0.1.0 connected." The app's window says "Connected to <character>" | "needs the companion app": the helper addons are not installed or the game was not restarted. "Waiting": the app is not running. `/glp status copy`, "[Companion app]" |
| S2 | Watch the frame rate for a minute while idle, then while a list loads | No hitch you can feel | Report it with `/glp status copy` ("saves=") |
| S3 | Paste a track link, **Save** | "Saved: <title>", and it appears in the station's list marked SC | `/glp status copy` |
| S4 | Go on air, click the saved track | You hear it (from your speakers, not the game), and the bar runs | The app's window, "Show player": is SoundCloud's player playing? |
| S5 | Click the bar at two thirds | The song jumps there within a second or two | - |
| S6 | Volume **-**, **+**, **Mute** | Only the SoundCloud track changes; the game's sounds do not | - |
| S7 | Alt-tab away for a minute, and walk through a loading screen | The music never stops | - |
| S8 | A second player with the addon and the app tunes in mid-song | They hear the same second as you, at once; compare on voice | Note how far apart |
| S9 | A third player with the addon but no app | They see the title, a **Get the app** button on Now Playing, and once a chat line pointing to `/glp app` | - |
| S10 | Enter a dungeon while a song plays, and stay through a boss | The music plays on | Report whether the app's window still says "Connected" |
| S11 | As a listener, `/reload` mid-song | The music keeps playing through the reload. (A DJ who reloads goes off air, as with the game's own songs.) | - |
| S12 | (With sign-in set up) **Sign in**, finish in the browser, then **Likes** | Your likes are listed; a click plays or saves one | - |
| S13 | Paste a playlist link, **Play** | Its first track plays, the rest are queued; tracks that only preview are left out and you are told how many | - |
| S14 | Quit the app mid-song | The music stops; within about a minute and a half the addon says the app is missing | - |

## 3. Before giving it to the guild

- `GuildListeningParty/Data/Owners.lua`: `EVERYONE_MAY_DJ` is `false`, unless
  the guild is meant to let every member DJ. `scripts/check.ps1` prints a
  note while it is on.

- `scripts\check.ps1` passes.
- `node scripts/library.mjs list` shows a licence for every song.
- The characters in `GuildListeningParty\Data\Owners.lua` are the ones meant.
- `scripts\build.ps1` wrote `dist\GuildListeningParty-<version>.zip`; unpacking
  it into `Interface\AddOns` gives one folder, `GuildListeningParty`.
