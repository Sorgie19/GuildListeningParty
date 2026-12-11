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
| 4 | On **My station**, click **Start my station**, wait until the button says "End my station" (about four seconds), then click a song on **Music**, and a second one while it plays | "You are on air: <name>'s Station". With nothing playing, the first click starts the song about three seconds later and its row says "on now"; on Now Playing the bar and clock run. The second click does not cut it off: that song waits in the queue, and its row says "queued" | No button: you are in no guild and in no party. With the testing switch off (`EVERYONE_MAY_DJ` in `Data\Owners.lua`; it is on in this copy), a member who is not guild master, an officer or a listed owner has no button either, unless they are in a party: that is the rule working |
| 5 | Let the song end | The next song starts by itself about a second later | - |
| 5a | On **My station**, pick a playlist under **Playlist** | On the Music tab, the playlist (left column) lists its songs in order; when a song ends the next one comes from it | No playlists: make one with `node scripts/library.mjs playlist new "Name" 1 2 3`, install, restart |
| 5b | Settings, **DJ**: set "A song I pick starts" to **At once** and "Pause between songs" to **None**. Click **Play** on a short song's row and let it end | The song starts within about a second of the click; the next one follows with no silence to speak of | - |
| 5d | Play the longest song. While it plays, **click the progress bar** about halfway along | Chat says "Jumping to ... for everyone"; the hint under the bar says "Starts at ... in 3 s"; the old spot keeps sounding until then, and then the song is at the new spot and the clock shows it | Nothing happens on a click: `/glp status copy` and look at the song's "join pieces" line |
| 5e | **Listen for a minute after the jump, paying attention every ten seconds** | The song runs on smoothly. From a jump onward it plays as ten-second pieces: report a click, a gap, a stutter or an echo at the handovers, and how often | - |
| 5f | Click **Play** on a song's row, and before it starts click the bar at three quarters | The song begins there; its opening is never heard | - |
| 5g | `/glp seek 0:00` | The song starts over from its beginning, as one file | - |
| 5c | Put both back (three seconds, one second), or leave them as you like them | - | - |
| 6 | On **My station**, click **Next song**, then **Stop music**, then **End my station** | Each does what it says; the music fades rather than cuts | - |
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
| 12a | Both open `/glp`, click the **Stations** tab, then go back to **Now Playing** | On Stations, within about ten seconds both see the station's row (name, DJ, song, "1 listening"); the tab reads "Stations (1)", and the DJ's row says "(yours)". On Now Playing both see the listener under "Listening to <station> (1)"; the listener sees "(you)" after their own name |
| 12b | The listener clicks **Tune out**, then **Tune in** | They vanish from both lists within a second or two, and are back within about ten |
| 12c | The listener unticks "Show me in the list of listeners" in Settings, **Listening** | They vanish from the DJ's list but still hear the station; their own Now Playing page says why they are not on it |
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
| 19 | An ordinary member (not an officer, not an owner) opens `/glp` and clicks **My station** | No DJ controls, and an explanation instead |
| 20 | An officer ticks **Open decks** in Settings, **DJ** | Everybody online is told; the ordinary member now has a **Start my station** button on My station and can DJ |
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
| ST1 | On **My station**, A types a name in the **Station name** box, presses Enter, and clicks **Start my station** | A is on air under that name. Everybody's Stations tab lists it; L1 and L2 hear it and see "On air: <name> (A)" on Now Playing, in the mini player and the minimap tooltip | - |
| ST2 | B starts a station too, a minute later | B is on air beside A; nobody is taken off. Everybody's Stations tab lists both ("Stations (2)"); L1 and L2 stay with A's (no hop) and get the chat line "B started a station: ..." | - |
| ST3 | A and B click **Start my station** in the same second (count down on voice) | Both are on air, both listed everywhere, with two numbers in `/glp status` ("stations known: 2") | Only one listed on some copy: report both status copies |
| ST4 | L2 clicks **Tune in** on B's row | Within ten seconds L2 hears B's song at the right spot; L2's row marker moves to B; within about ten seconds every copy shows "1 listening" on each row | - |
| ST5 | B renames the station in the box while on air | Every copy shows the new name within a second or two | - |
| ST6 | L1 types `/reload` | "Finding the busiest station..." for a few seconds; about ten seconds after the reload L1 hears the station with more listeners (or, with as many, the one that started first). L1's Stations tab shows the counts at once | L1 hears the other one: `/glp stations` on L1 just after, compare the listener counts with another copy's |
| ST7 | B ends the station | L2 (who picked it) hears A's at once and is told B went off air | Silence on L2: `/glp status copy` on L2 |
| ST8 | An officer clicks **End** on A's row and confirms | A is off air and told "<officer> closed your station"; L1 is told "An officer closed ..." and A's row is gone everywhere | A plays on, on A's copy only: A is on an old version, or A's copy did not take the officer for one (A's status: "my standing") |
| ST9 | `/glp stations`, `/glp tune 2`, `/glp tune <part of a name>`, `/glp station name Late Show` | The list in chat; the station picked; the name set | - |
| ST10 | With eight stations on air (or `EVERYONE_MAY_DJ` and eight characters), a ninth clicks **Start my station** | The button is greyed out, and the line beside it on My station says the guild has as many as it may; `/glp dj` says "already has 8 stations" | - |
| ST11 | A player still on 0.3 logs in while a 0.4 copy is online, or the other way round | The 0.3 player gets "A guild member runs version 0.4.0 ... Update". The 0.4 copy's `/glp stations` names the 0.3 player under "On an old version", and `/glp status` counts them | No notice on 0.3: the 0.4 copy's status should show "sent: ... Q1=1" |
| ST12 | With four or more stations on air for five minutes, `/glp status copy` on a listener | "rejected:" shows no `flood`; "sent:" is a few L and Q only | - |

## 2d. Song requests (ten minutes)

A DJ and a listener, both with the companion app running.

| # | Do | Expect | If not |
| --- | --- | --- | --- |
| R1 | The listener opens the **Music** tab | Every SoundCloud track's row has a **Request** button, where a DJ has Queue and Play; the strip along the bottom says "Listening to <DJ>: Request asks them for a SoundCloud track, from a list here or a pasted link." | No Request buttons: the DJ's "Take requests" is unticked, or the listener is tuned out |
| R2 | The listener pastes a SoundCloud track link in the box along the top and clicks **Request**, which stands beside the box with **Save** | "Request sent: <title>. <DJ> will answer it." The DJ gets "Song request from <listener>: <title>" and a row under **Requests** on My station | Nothing at the DJ: both `/glp status copy`, "requests:" line and "[Messages]" (R sent, received) |
| R3 | The DJ clicks **Queue** on the row | The listener is told "... added your request to the queue"; the DJ's queue shows "requested by <listener>", and the song plays in its turn for everyone | - |
| R4 | The listener requests two more, one after the other | Only the second waits at the DJ (one per listener) | - |
| R5 | The DJ clicks **Next** on one, **Decline** on another | Next: it is the next song; Decline: the listener is told it was declined | - |
| R6 | The listener pastes a playlist link and clicks Request | "Only a track can be requested ..." | - |
| R7 | The DJ unticks **Take requests** on My station | The listener's Request buttons go within a second or two; what waited is gone | - |
| R8 | A listener without the app tries `/glp request <link>` | "The companion app is not running." | - |

## 2e. Vote to skip (ten minutes)

A DJ and three or four listeners, all on the list of listeners.

| # | Do | Expect | If not |
| --- | --- | --- | --- |
| V1 | The DJ sets **Vote to skip** to **More than half** on My station | Within a second or two every listener has **Vote to skip (0 of N)** next to Tune out, and "Skip? 0/N" in the mini player | No button: the listener is tuned out, or no song is on |
| V2 | One listener votes | Their button reads "Voted (1 of N)" and greys out; the others see 1 of N within a second or two; the line beside the buttons on the DJ's My station page says "Votes to skip this song: 1 of N listening" | - |
| V3 | Enough listeners vote (3 of 4, or 2 of 3) | The song changes for everyone within a few seconds; the DJ is told "Your listeners voted to skip the song" | Not skipped: compare N with the "N listening" at the top of the DJ's My station page; hidden listeners do not count |
| V4 | With 2 of 4 votes, a listener who did not vote tunes out | 2 of 3: the song is skipped | - |
| V5 | **Two-thirds**, four listening: two vote | Nothing; a third vote skips | - |
| V6 | `/glp vote` twice on one song; the DJ types `/glp vote` | "You already voted"; the DJ is told to use Next song | - |

## 2f. Crossfade (ten minutes)

A DJ and a listener, both with the companion app 0.4 or later.

| # | Do | Expect | If not |
| --- | --- | --- | --- |
| X1 | The DJ sets "Crossfade SoundCloud tracks" to **8 s**, plays a SoundCloud track and queues another, then clicks the bar to near the end of the first | About eight seconds before the first ends, the second comes in quietly and grows while the first fades away; at the middle both are about as loud. Both hear it at the same moment | A hard cut: the listener's app is older than 0.4; or one of the two is a built-in song (those keep the pause) |
| X2 | The listener moves their app volume during a fade, then mutes | Both tracks follow at once; mute silences both | - |
| X3 | The listener `/reload`s, or tunes in, during a fade | Both tracks come in at their spots and at their fade levels within a couple of seconds | - |
| X4 | Queue a built-in song after a SoundCloud track | The pause between songs, no overlap | - |
| X5 | During a fade, the DJ clicks **Next song** | The track fading in is the one skipped: the one after it plays | - |

## 2g. Co-DJs (fifteen minutes)

A DJ (Olive), two listeners who may DJ (Mo, Pat) and one more listener.

| # | Do | Expect | If not |
| --- | --- | --- | --- |
| C1 | Olive clicks **Co-DJ** next to Mo in the list of listeners on Now Playing, then types `/glp codj pat` | Mo and Pat are told they are co-DJs; their Stations tab marks the station "(co-DJ)"; Olive's list of listeners shows "co-DJ 1", "co-DJ 2", each with a **Remove** button; `/glp codj` lists them in that order | "Nobody listening matches": they are tuned out or hidden from the list |
| C2 | Mo opens Now Playing, then **My station** | Now Playing: "You are a co-DJ here", **Skip (co-DJ)**, and a **My station** button on the Up next line. My station: "You are a co-DJ of <station>", the station's requests and its queue (without the arrows) | - |
| C3 | Mo clicks **Queue** on a song on their Music tab, then **Play** on another | Olive's queue gets the first at the end and the second at the head, "requested by Mo"; Mo is told in chat | "declined": Olive's copy lacks that built-in song |
| C4 | Mo clicks **Skip (co-DJ)** | The song changes for everyone within a few seconds; Olive is told Mo skipped it | - |
| C5 | The other listener requests a SoundCloud track; Mo answers **Next** | It is next on Olive's queue; the listener is told Olive plays it next; it leaves Olive's and Mo's lists | - |
| C6 | Olive clicks **End my station** while a SoundCloud song plays | Olive is told the co-DJs carry it on; within a few seconds Mo is on air with the same station name, the song plays on without a gap (also in the companion app), then Olive's queue; everyone sees "Mo took over"; Pat is now co-DJ 1 | The station ended: Mo was tuned out or may no longer DJ |
| C7 | Mo logs out | Pat takes over the same way | - |
| C8 | Pat makes the listener a co-DJ, then loses the connection for two minutes (unplug the network; a `/reload` counts as logging out) | After about 75 to 90 s the co-DJ takes over; when Pat comes back, Pat's copy steps down and hears the new host | - |
| C9 | In a party, the leader makes a member co-DJ and ends the set | The member takes over the party's station; the leader can still take it back with **Start my station** | - |

## 2h. Fight music (twenty minutes, in a dungeon)

A DJ and two listeners in one party, outside a dungeon at first; one
listener with the companion app.

| # | Do | Expect | If not |
| --- | --- | --- | --- |
| F1 | On **My station**, under "Fight music", the DJ sets "Plays during" to **Boss fights** and "Fight playlist" to a shipped playlist | Nothing changes for anyone yet | - |
| F2 | The party goes into a dungeon and pulls a boss | Within about a second of the pull everyone in the fight (the DJ too) hears the same song of the fight playlist, at the same moment (a random one: pull again a minute later and it is usually another); Now Playing and the mini player say "Fight music" | Nothing: `ENCOUNTER_START` may not fire in Forever's dungeons. `/glp status` shows "encounter=no" during the fight |
| F3 | The boss dies (or the party wipes) | Back to the station within a few seconds, where it has got to | Stuck on fight music: `ENCOUNTER_END` did not fire; tune out and in |
| F4 | The DJ sets **Any combat**; a listener fights trash for more than five seconds, then a short fight | The long fight brings fight music after five seconds, ten seconds after the fight it goes back; the short one changes nothing | - |
| F5 | The DJ's fight playlist is a saved SoundCloud playlist; the listener with the app pulls a boss | The SoundCloud fight song plays through the app; afterwards the station again | Silence until the fight ends: the app's bridge does not work during an encounter (note it) |
| F6 | The listener without the app pulls a boss with that playlist | The station plays on | - |
| F7 | A listener unticks "Play the station's fight music when I fight" and pulls | The station plays on | - |
| F8 | With a fight playlist of several songs, pull the same boss three or four times, a minute or more apart | The fights begin with different songs of the playlist, not always its first (two pulls can still land on the same one by chance); in each pull everyone in the fight hears the same song, at the same moment | Every fight begins with the playlist's first song: that copy is older than this version (the first line of `/glp status` gives it). Two players in one pull hear different songs: note both versions and the time of the pull |

| F9 | The DJ, on air with a fight playlist picked, clicks **Start times** beside "Fight music" on **My station** | The Music page opens on that playlist. Its heading says "Fight playlist", the strip along the bottom explains the boxes, and every row has a small box reading "0:00" between the song's length and its buttons; hovering a box explains it. No other list has the boxes | No **Start times** button: is a fight playlist picked, and is the station on air? |
| F10 | In a SoundCloud or YouTube song's box the DJ types `1:12` and presses Enter; in a built-in song's box `0:42`; then `later` and a time past a song's end | "In a fight, <title> now begins at 1:12." and the box shows 1:12. The built-in song: "... now begins at 0:40: the nearest spot ..." and the box shows 0:40. `later`: "Type a time like 42:10 or 1:02:30."; past the end: "That is past the end of the song, which is ... long.", and the box goes back to what it said. Escape while typing brings back what it said; emptying a box and pressing Enter: "... now begins at its start." | Typing moves your character: click in the box first |
| F11 | The party pulls a boss (as F2), until a song with a time comes up | That song begins **at its time** for everyone in the fight, at the same moment; Now Playing's clock starts there. A song without a time begins at its start. When a song ends the next begins about a second later, at its own time | It begins at 0:00 on one PC: that copy is older than this version (F12), or was told the fight music before the time was typed and has not heard it again yet (wait two minutes and pull again) |
| F12 | A listener on the **released version before this one** is in the same pull | That listener hears the fight songs from their start, as before, so they are not on the same spot as the others in the fight; back on the station afterwards they are in step again | They lose the station, or hear no fight music at all: note their version and `/glp status copy` from their PC |

## 2i. Global stations (fifteen minutes)

Two players in different guilds (or one in no guild), both with the
companion app 0.6.0 running; the DJ signed in to SoundCloud. Before the
first test the website's storage must be set up (docs/GLOBAL.md, "Running
it").

| # | Do | Expect | If not |
| --- | --- | --- | --- |
| G1 | Both open the **Stations** page and click **Global** | "No global station is on air right now" within a few seconds | "Your companion app is too old" or "come through the companion app": the app is not 0.6.0 or not running. "The website did not answer": the storage is not set up |
| G2 | On **My station**, the DJ picks **Who can listen: Everyone (global)** and clicks **Start my station**, then plays a SoundCloud track | Chat: "Your global station is on air: <SoundCloud name>'s Station"; My station says "Your station is on the global list" | "sign in to SoundCloud": click **Sign in to SoundCloud** on My station (or sign in under Settings, **SoundCloud**) |
| G3 | The listener unticks **Pick the busiest global station for me** under Settings, Listening, clicks **Global** again, then **Tune in** | The station is listed with its DJ's SoundCloud name and the song; within about 5 s the song plays through the app, in step with the DJ (compare by ear) | Listed but silent: `/glp status`, "[Global room]", shows "following" and messages received |
| G4 | The DJ skips to another song | The listener changes song within about 5 s of the DJ, at the same moment as the DJ when the next song was already announced | - |
| G5 | The DJ's **My station** page after a minute | At the top: "On air: <station name>, 1 listening" | 0: the listener's app could not reach the website |
| G6 | The DJ renames the station, then ends it | The listener sees the new name within a few seconds; after the end the song stops and the Stations page no longer lists it | - |
| G7 | The DJ exits the game without ending the station | The station leaves the list within about 30 s (the app ends it) | It stays about 90 s: the app closed too |
| G8 | The listener clicks **Report** on a station and confirms | "Thanks: the station was reported"; it shows in the admin route's `reports` | - |
| G9 | The listener ticks **Pick the busiest global station for me** again and tunes out and in (nobody in their guild or party is on air; the DJ's global station is) | Within about a minute, without a click: chat says the DJ is on air and the song plays. The Stations page marks that station as the one heard | Nothing after two minutes: `/glp status`, "[Global room]", shows whether lists arrive and what is followed |
| G10 | While the listener hears the global station that was picked for them, a guild mate starts a guild station | The listener goes over to the guild station by itself. When it ends, the global station comes back within about a minute | They stay on the global station: did they click **Tune in** on it? A station you pick stays until it ends |

## 2j. YouTube videos (twenty minutes)

A DJ and a listener on two PCs, both with the addon and the companion app
of the same version, the app running on both. Y11 needs a party at a
dungeon, Y12 a listener who may DJ. Have these links ready: three ordinary
videos, a playlist of thirty or more videos, and a video whose owner does
not let it play on other websites (many official music videos).

| # | Do | Expect | If not |
| --- | --- | --- | --- |
| Y1 | The DJ clicks **Start my station**, pastes a YouTube video's link (Ctrl+V) in the box along the top of **Music**, and clicks **Play** | With the link in the box, **Play**, **Queue** and **Save** stand beside it, as for a SoundCloud link. The strip says "Looking that link up...", and a few seconds later the video plays: the DJ hears it, the bar and clock run on Now Playing, the cover tile says YOUTUBE, and the line under the bar reads "Playing in the companion app's video window, which may be behind the game." **YouTube** on Now Playing opens the video's page in the browser | "Your companion app is too old to play YouTube videos ...": the app is older than the addon; restart it so that it updates. "That is not a SoundCloud or YouTube link." or "That link is not a track, a video or a playlist.": the link is not a video's or a playlist's (a channel, a search). "The companion app is not running.": start it. Silence while the bar runs: look for the video window (Y3), and keep `/glp status copy`, "[Companion app]" |
| Y2 | A listener on a second PC is tuned in to that station, with the app running. Be on voice, or stand at one screen. Then the listener clicks **Tune out** and **Tune in** mid-video | The listener's video window opens and they hear the video at the same moment as the DJ: under a second apart. Their Now Playing shows the title, the YOUTUBE tile and the same line under the bar. After tuning in again they land at the spot the DJ hears | "A YouTube video, but the DJ's copy has not said which one: it may be on an older version.": the DJ's addon is older than the listener's. "Your companion app is too old ...": the listener's app has not updated itself yet. "A YouTube video: start the companion app to hear it." after a **Get the app** button: the app is not running. More than a second apart after ten seconds: note how far, and whether an ad played (Y9) |
| Y3 | With the game in fullscreen, start typing a chat line while the DJ starts a video. Then click on the game, so that the video window is behind it | The video window ("Guild Listening Party: video") opens by itself when the video is on or about to start, and the game keeps the keyboard: what you type still goes into the chat line, and the game stays in fullscreen. With the game in front of the window the video plays on | Typing stops, or the game drops out of fullscreen: the window took the keyboard. Report it with the game's display mode (Options, Graphics). The video stops when the game covers the window: report it, a window behind the game must play on |
| Y4 | Minimise the video window while a video plays, and stay for the next video | The video plays on, in step, and the window stays minimised: the app does not bring it back. The next video plays with the window still minimised | Silence after minimising, or the window comes back by itself: report it with `/glp status copy` |
| Y5 | Restore the window, then close it with its x while a video plays. Stay for the next video | The video stops, for you only. The line under the bar says "The video window was closed, so the video stopped. It opens again for the next video." When the next video is about to start the window opens again, shown, and that video plays in step. The DJ and every other listener hear both videos throughout | The window does not come back for the next video: report it; restarting the companion app brings it back. Somebody else lost the video too: report it, closing the window must stop the video for you alone |
| Y6 | While a video plays, the DJ pastes a second video's link and clicks **Queue**; then pastes a third and clicks **Save** | Queue: "Queued: <title>". The first video plays on, and the second follows it after the pause between songs, for the DJ and the listener at the same moment, with no crossfade whatever the crossfade setting. Save: "Saved: <title>", and the video is listed under **Saved tracks** marked **YT** (the SoundCloud tracks there are marked **SC**), with **Queue** and **Play** on its row like any other song | The saved video is not under Saved tracks, or is marked SC: `/glp status copy`. The queued video never starts for the listener: the line under their progress bar says why (as Y2) |
| Y7 | The DJ pastes a playlist's link (`youtube.com/playlist?list=...`) and clicks **Save**. Then the DJ picks that playlist on the left of Music and clicks **Play all** | While the app looks the videos up, the strip counts: "Looking that link up: 12 found so far...". Then "Saved N track(s) as the playlist <name>." (the first 100 videos at most), and the playlist stands on the left of Music with its videos in order. When some videos cannot be played, "N track(s) were left out: ..." says how many. **Play all** puts the first video on and the station plays through the playlist | "The companion app did not answer in time.": the count stood still for 15 seconds; try again, and keep `/glp status copy`. "Nothing can be played at that link ...": the playlist is private or empty. A `youtube.com/watch` link with a `list` in it gives one video, not the playlist: that is as meant |
| Y8 | The DJ pastes the link of the video that may not play on other websites and clicks **Play** | "YouTube does not let this video play outside YouTube." Nothing is saved or queued, and the song that is on plays on | The video is taken and then stays silent: YouTube refused it only when it played. The line under the bar then says "YouTube will not play this video here." Report the link |
| Y9 | Play a video that YouTube shows an ad before (a long, popular video is the likeliest). Watch the video window on both PCs | The ad plays in the video window, with YouTube's own controls; the app does nothing to it. When the ad is over the video starts late, and within a few seconds it jumps to where the station is: both PCs are in step again | The video stays behind the station for more than a few seconds after the ad: note how far, on both PCs. The line under the bar says the video failed while the ad plays: report it, an ad must not count as a failure |
| Y10 | The DJ's **Take requests** is ticked. The listener pastes a YouTube video's link in the box on **Music** and clicks **Request**, which stands beside the box with **Save**. The DJ clicks **Queue** on its row under **Requests** on My station | The listener: "Request sent: <title>. <DJ> will answer it." The DJ: "Song request from <listener>: <title>. Answer it on My station." and a row under **Requests**. After **Queue** the listener is told "... added your request to the queue", the DJ's queue says "requested by <listener>", and the video plays in its turn for both | No **Request** button: the DJ's "Take requests" is unticked, or the listener is tuned out. A playlist's link: "Only a track can be requested, not a playlist or a profile." The request arrives but the video never plays: the DJ's addon or app is older than the listener's |
| Y11 | Outside a dungeon, the DJ sets "Plays during" to **Boss fights** and "Fight playlist" to the saved playlist of videos (Y7). The party goes in, and a listener with the app pulls a boss | Within a second or two of the pull everyone in the fight hears the same video of the playlist at the same moment, in their video windows; Now Playing says "Fight music". When the fight is over the station is back, where it has got to | The station plays on through the fight: that listener's copy was never told which videos the playlist holds (they tuned in inside the dungeon), or their app does not play videos. Silence until the fight ends: the app's bridge does not work during an encounter (as F5: note it) |
| Y12 | The DJ makes a listener who may DJ a co-DJ (C1) and plays a video. While it plays, the co-DJ clicks **Queue** on a saved video on their own Music page, the DJ queues another video, and then the DJ clicks **End my station** | The co-DJ's video arrives on the DJ's queue, "requested by <co-DJ>". After **End my station** the co-DJ is on air within a few seconds with the same station name; the video that is on plays on, and the queued videos play after it, in step for everyone | A queued video is skipped after the takeover: the co-DJ's copy was never told which video it is (they were made co-DJ after it was queued); note the order of your steps. The station ended: the co-DJ was tuned out or may no longer DJ |

## 2k. Links that start at a time, and the box to jump to one (fifteen minutes)

A DJ and a listener on two PCs, both with the addon and the companion app
of the same version, the app running on both; be on voice, or stand at one
screen. Have ready a long YouTube video and a long SoundCloud track (a set
of an hour or more is best), each as a link with a time in it: on YouTube,
right-click the video and pick "Copy video URL at current time"
(`...&t=2530`); on SoundCloud, tick "at" in the share box (`...#t=42:10`).
T7 needs a third player on the released version before this one.

| # | Do | Expect | If not |
| --- | --- | --- | --- |
| T1 | The DJ, on air, pastes the YouTube link with its time in the box on **Music** | Before any click, the strip along the bottom says "This link starts at 42:10: that is where it will begin." (with the link's own time). A link without a time says nothing of one | The strip says nothing: copy the link as pasted into your report; its time may be written a way the addon does not read |
| T2 | The DJ clicks **Play** | Chat says "Playing <title> from 42:10 for everyone." The video starts **at that time** for the DJ and the listener at the same moment; the clock on Now Playing starts there | It starts at 0:00: `/glp status copy` on the DJ's PC. It starts there for the DJ only: note what the listener's line under the bar says |
| T3 | While that plays, the DJ pastes the SoundCloud link with its time and clicks **Queue**. Wait for the video to end, or click **Next song** after ten seconds | "Queued: <title> (starts at 42:10)". **My station** shows "starts at 42:10" beside it in Up next (and in the queue when it is not first), and so does Up next on Now Playing, for the listener too. When its turn comes the track begins **at that time** on both PCs at once, with **no blip of its opening** first | A moment of the track's beginning before it jumps, on a PC with this version: report it, with `/glp status copy` from that PC. That blip is expected only on an older version (T7) |
| T4 | Two songs with times in the queue: the DJ moves one up and down with the arrows, removes one, and queues it again without a time (from **Saved tracks**) | "starts at" moves with its song and goes with it; the song queued from the list has none and plays from its start | - |
| T5 | The DJ ticks **Take requests**. The listener pastes a link with a time and clicks **Request**; the DJ clicks **Queue** on it | The listener: "Request sent: <title> (starts at 42:10). ..." The DJ: "Song request from <listener>: <title> (starts at 42:10)", and the row under **Requests** says "starts at 42:10". After **Queue** it stands in the queue with "starts at 42:10" and "requested by", and begins there when its turn comes | The request arrives without a time: the listener's addon is older than this version |
| T6 | A long song is on. On **Now Playing** the DJ types `42:10` in the box at the foot of the song (it reads "mm:ss" while empty) and presses Enter; then types `1:02:30` and clicks **Jump**; then types `later`, and a time past the song's end | The box stands right of **Tune out**, with a **Jump** button; hovering either explains it. Each good time: "Jumping to 42:10 for everyone.", the box empties, and both PCs are at that spot within a few seconds, in step. `later`: "Type a time like 42:10 or 1:02:30." Past the end: "That is past the end of the song, which is ... long." Neither changes the song. The listener has **no** such box | The box is missing for the DJ: is a song on? It shows only while your own station plays one. Typing moves your character: click in the box first; Escape leaves it |
| T7 | A third player on the **released version before this one** listens. The DJ queues a link with a time (T3) | For that player the queued song starts **at its beginning** when its turn comes, and a second or two later jumps to where everybody else is; from then on they are in step. Nothing else is different for them, and the station does not drop | They stay at the song's beginning for more than a few seconds, or lose the station: note their version, and `/glp status copy` from their PC |
| T8 | The DJ makes the listener a co-DJ, queues two links with times, and clicks **End my station** | The co-DJ's My station shows the station's queue with "starts at" on those songs. After the takeover the queued songs still begin at their times | A song starts at 0:00 after the takeover: `/glp status copy` from the co-DJ's PC |

## 2l. Your SoundCloud likes as the playlist (ten minutes)

One PC with the companion app, signed in to a SoundCloud account that has
liked a few tracks (at least one of them playable in full).

| # | Do | Expect | If not |
| --- | --- | --- | --- |
| K1 | Start your station and open the **Playlist** drop-down on **My station** | Its last choice is **My SoundCloud likes** | It is missing: is the app running and signed in? The Music page shows "Likes" on the left when it is |
| K2 | Pick **My SoundCloud likes** | Chat: "Getting your SoundCloud likes...", and within a few seconds "Your station now plays from your SoundCloud likes: N track(s)." (and how many were left out, when some are previews). The drop-down reads My SoundCloud likes; the Music page lists a playlist "My Likes" on the left. With nothing playing, one of your likes goes on by itself; with a song on, it plays on and a like follows it | "SoundCloud did not give your likes": try again in a minute; the app asks SoundCloud at most 40 times a day |
| K3 | Like another track on SoundCloud's website. Wait half an hour (the app keeps the list that long), end your station and start it again | Nothing is said, and a few seconds after the start the new track is in "My Likes" on the Music page | It is not there: `/glp playlist likes` asks at once and says what happened |
| K4 | Sign out in the app, and open the drop-down again | The choice is now called **My Likes**, and the station plays the tracks kept | - |

## 2a. In a party (ten minutes)

Two characters in one party, both with the addon and both outside any
dungeon. It works whether or not they share a guild; the first three steps
are best done with a character that is in no guild, or has no rank to DJ.

| # | Do | Expect | If not |
| --- | --- | --- | --- |
| P1 | Both: `/glp status copy` | "in a party or raid: party, others listed: 1" and "I lead it: yes" for exactly one of them | "no": the game's group functions are not what the addon expects. Report the line |
| P2 | The one who is **not** the party leader opens `/glp`, **My station**, and clicks **Start my station** | The line beside the button says "... to play them for your party". Four seconds later: "You are on air for your party" | "You need to be in a guild or in a party": as P1 |
| P3 | That DJ clicks a song | Both hear it start together. The listener's window says "On air for your party: <name>" and `/glp now` adds "That set is played for your party" | The listener hears nothing: `/glp status copy` on both, and compare "[Messages]": the DJ should have sent S, the listener received it. "rejected: no_group" on the listener means the addon did not know about the party |
| P4 | A third guild member **outside** the party looks at `/glp` | Off air: a party's set is not theirs to hear | - |
| P5 | The party leader clicks **Start my station** and confirms | The leader has the air; the first DJ is told and is off air | - |
| P6 | The listener leaves the party mid-song | Their song stops within a second or two: "You left the party, so you no longer hear ..." | - |
| P7 | The DJ leaves the party mid-song | The DJ is off air. The other's song stops within a second or two | It plays on and "Lost contact" appears over a minute later: the group roster names people differently from chat. Report the status |
| P8 | Somebody joins the party mid-song | Within about fifteen seconds they hear the song at the right spot | - |
| P9 | A character that may DJ for the guild **and** is in a party opens `/glp`, **My station** | The page has a row **Who can listen: My guild**. Clicking it offers **My party** (and **Everyone (global)** when the companion app carries global stations); it is greyed out while on air | - |
| P10 | The guild has a DJ on air; in a party with a member of that guild, somebody starts a set for the party | The party member hears the party's song, and next to the Tune out button: "Your guild is on air too: <name>". `/glp prefer guild` brings the guild's song back within about fifteen seconds | - |
| P12 | While the party has a DJ, another member who is not the leader clicks **Start my station** | "<DJ> is already on air": a party keeps one station, whatever the guild has | - |
| P11 | In a raid group, repeat P2 and P3 | Everybody in the raid with the addon hears it, in every subgroup | Only the DJ's subgroup hears it: the game did not report a raid. Report the status |

## 1b. The window (five minutes)

| # | Do | Expect |
| --- | --- | --- |
| W1 | `/glp`, then each of the five pages in the sidebar | Nothing overlaps or is cut off; text fits its boxes; every section heading (Up next, Music, Fight music) shows |
| W2 | Click a drop-down on My station or in Settings, then click elsewhere | The list opens under it and closes again; a choice in it takes effect |
| W3 | Go on air and click four songs on Music, then reorder the queue with the up and down arrows on My station | The first song plays and the other three wait in the queue; the order changes and "Up next" follows it, on My station and on Now Playing |
| W4 | Type in the box along the top of Music | The list below narrows as you type (M1 has the rest) |
| W5 | While on air, close the window | The mini player shows the song; drag it, `/reload`, it is where you left it; its x hides it until the next set |
| W6 | Settings, **Built-in songs** | The built-in songs' choices show (sound channel, playing in the background, joining mid-song); nothing scrolls. "Switch the game's own music off while a song plays" is under **Listening**: it is for SoundCloud tracks too |
| W7 | First login with this version (or `/glp setup`) | The guide opens after a few seconds; Next, Back and Skip work; step 2 shows the app's state; it does not open again at the next login |
| W9 | With the app connected, drag the volume slider on Now Playing, click along it, turn the mouse wheel over it | The number beside it follows every value from 0 to 100; the SoundCloud track gets quieter and louder within a second or two; the mini player's slider shows the same value |
| W8 | `/glp app` (or **Get the app** in the guide, Music or Settings) | A box with the website's address, already selected: Ctrl+C, paste into a browser, the setup page opens. Typing in the box does not change the address |
| W10 | After updating to the new look, exit the game completely, start it, `/glp` | The text is Inter (a clean modern sans), sharp, not the game's own font; a song's cover tile has a colour; a SoundCloud track's tile says SOUNDCLOUD. Only a `/reload` after the update: the game's fonts until the next restart, and nothing blank |
| W11 | On air with two songs played, close the window: in the mini player click the back arrow once, then twice quickly, then the forward arrow | Once: the song starts again for everyone. Twice: the song before plays, and the one you left is next. Forward: the next song. A listener's mini player shows no arrows, only the vote to skip when the station takes votes |

## 1c. The pages, the hints and the invitation (fifteen minutes)

UX3 to UX5 need the companion app on one copy and not on another; UX10 to
UX14 need a guild and a party. Posting a chat line from an addon has not
been tried in the live game yet (API_NOTES.md): UX10 is its first check.

| # | Do | Expect | If not |
| --- | --- | --- | --- |
| UX1 | `/glp`; hover each link in the sidebar | Five pages, in this order: Now Playing, Stations, My station, Music, Settings. Each link has a tooltip saying what the page is for | - |
| UX2 | Start your station on **My station**, look at the sidebar, then end it | The words "on air" stand beside My station while the station is on air, whichever page is open, and go when it ends | - |
| UX3 | A listener with the app, while a SoundCloud track plays: click **Mute** on Now Playing; unmute, then drag the volume to 0 | Under the progress bar, in the warning colour: "You muted the companion app's sound, so you hear nothing" after an **Unmute** button; then "Your app volume is at 0, so you hear nothing" after **Turn it up**. Each button brings the sound back, and the line goes | - |
| UX4 | A listener without the companion app, while a SoundCloud track is on | The line says "A SoundCloud track: start the companion app to hear it" after a **Get the app** button, which shows the website's address to copy | - |
| UX5 | With nobody on air, open Now Playing: once with the companion app (0.6.0 or later) connected, once without it | With the app: **Find a station**, which opens Stations. Without it, for somebody who may DJ: **Start a station**, which opens My station | No button without the app: the player may not DJ (no rank in the guild, and no party) |
| UX6 | While a station is on air, click **Tune out** | "You are tuned out: click Tune in to hear this station", and the **Tune in** button right below the line is filled, as the main button | - |
| UX7 | With no station on air, open **Stations** and click **Guild**, **Party** and **Global** in turn | Each says why the list is empty. Where you could go on air there is a **Start a station** button: it opens My station with "Who can listen" already set to that room. Under Global: **Get the app** without the companion app, **Try again** when the website did not answer | - |
| UX8 | On **My station**, set "Plays during" to **Boss fights** and leave "Fight playlist" at **None** | In the warning colour: "Pick a fight playlist: there is nothing to play yet" under the two rows, and "Fight music is on but has no playlist ..." beside the buttons at the top. Picking a playlist clears both | - |
| UX9 | **Settings**: click **Listening**, **DJ**, **SoundCloud**, **Tools** and **Built-in songs** in turn; then click **Timing** on My station | One section shows at a time and fits the page: nothing scrolls. DJ has the three timing choices, a **My station** button and **Open decks**; each tool has a line beside it saying what it does. **Timing** opens Settings at DJ | - |
| UX10 | In a guild, on **My station**: hover **Invite guild**, then click it | The tooltip shows the exact line. After the click that same line stands in guild chat, said by you (on air for the guild: "Come jam out with me! I am on air for the guild on <station>. Get the Guild Listening Party addon to listen along: guildlisteningparty.com"), and you are told "Invitation posted in guild chat." A guild member without the addon sees the line too | "The game would not post the invitation", or no line in guild chat although you were told it was posted: the game does not let an addon post there. Keep `/glp status copy`, "[Invitation]" |
| UX11 | Click **Invite guild** again within a minute | Nothing is posted: "You posted an invitation there a moment ago. The next one in N s." The tooltip gives the same wait | A second line in guild chat: report it, the addon must never post twice in a minute |
| UX12 | In a party, click **Invite party** (in a raid the button reads **Invite raid**); then look at the button with no party | The line stands in party (or raid) chat, said by you, and you are told "Invitation posted in your group's chat." The minute you wait in guild chat does not hold it back: each chat has its own. With no party the button is greyed out | As UX10 |
| UX13 | `/glp invite`, `/glp invite guild`, `/glp invite party` | The same as the buttons. Plain `/glp invite` posts in the chat of the room your station plays for, else in guild chat, else in your group's | - |
| UX14 | Inside a dungeon, click **Invite party** | Nothing is posted: "The game blocks addons from chat here (dungeons, raids, encounters). Invite them once you are outside." | - |
| UX15 | Signed out of SoundCloud, with the companion app connected: on **My station** pick **Who can listen: Everyone (global)**; then open **Stations** and click **Global** | My station: no Start my station button, but a **Sign in to SoundCloud** button with the reason beside it; a click opens SoundCloud's sign-in page in your browser. Stations: a **Sign in to SoundCloud** button at the foot of the page | - |
| UX16 | On **My station**, open "Who can listen" when it offers two choices (say My guild and Everyone (global)); then open "After each song" | Every choice shows at once, with no scroll bar: two rows for two choices, three for three | One row and a scroll bar: the menu is a row short (report the UI scale under Options, Graphics) |
| UX17 | A listener tunes in to a **global** station and opens **Now Playing** | Under "Listening to <station> (n)": "The listeners of a global station are counted, not named", and no name drawn over it | - |

## 1d. The Music page (fifteen minutes)

M1 and M4 to M8 work with the built-in songs alone, for somebody who may DJ.
M2 and M3 need the companion app (M2 signed in to SoundCloud too). M9 needs
a DJ whose station takes requests and a listener with the app.

| # | Do | Expect | If not |
| --- | --- | --- | --- |
| M1 | On **Music**, with **All songs** picked on the left, type part of a title or an artist in the box along the top; then click the small x in the box | The list narrows as you type, and the count in its heading follows. Words that match nothing: "None of these match: <words>". The x empties the box and the whole list is back. With the app, the same box narrows a list of your SoundCloud, such as **Likes** | - |
| M2 | Type a few words in the box and press Enter (or click **Search SoundCloud** beside it). Then click **All songs** on the left, and **Search results** again | "Loading...", then "Search results (N)" with SoundCloud's tracks. **Search results** stands on the left under Your SoundCloud, above Likes. Coming back to it shows the same tracks, with your words in the box again | The button reads **Sign in to search** or **Get the app**: click it (it signs you in, or shows the website's address), then search again |
| M3 | Paste a SoundCloud track link in the box (Ctrl+V), then empty the box with its x | With the link in the box, **Search SoundCloud** gives way to **Play**, **Queue** and **Save**. A listener of a station that takes requests gets **Request** and **Save**; somebody who may not DJ gets **Save** alone. With the box empty the search button is back | The buttons are greyed out and the strip says "SoundCloud needs the companion app.": the app is not connected (the strip's **Get the app** shows where to get it) |
| M4 | On air, with a song playing: click another song's row, then click **Play** on a third | The click adds the song to the queue: the song that is on plays on, and the clicked row says "queued". **Play** puts the third song on about three seconds later, in place of the one that was on, and its row says "on now" | The click cut the song off: the game still runs an older copy. Run `scripts\install-dev.ps1` and restart the game |
| M5 | Watch the strip along the bottom of Music while you repeat M4 | Between clicks: "On air. Now: <song>   Next: <song>   N in the queue". For about six seconds after a click it shows what the click did, the same line the addon prints in chat ("Queued: <title>"; "Saved: <title>" after **Save** on a SoundCloud track). Its button reads **My station** and opens that page | - |
| M6 | End your station. Off air, click three songs on Music, look at **My station**, then come back and click **Start my station** on Music's strip | The strip starts as "Off air. Click songs to line them up, then start your station." Each click says "Lined up: <title>. It plays when you start your station." and the row says "queued"; the strip then reads "3 lined up, first: <title>". My station lists the three under "Lined up". After **Start my station** you are on air and the three play in the order you clicked them. `/glp queue <song>` lines a song up too | Rows have **Request**, or no buttons at all: you are tuned in to a station that takes requests (tune out), or you may not DJ (no rank and no party) |
| M7 | Off air, click **Play** on a song's row; answer **No**, then do it again and answer **Yes** | A box asks "You are off air. Start your station (My guild) and play <title>?" (it names My party or Everyone (global) when that is who can listen). No changes nothing. Yes starts your station with that song, before anything you lined up | - |
| M8 | On air, pick a playlist on the left of Music and click **Play all** in the list's heading. Then pick **Built-in songs** (or type a word in the box) and click **Play all** again | A playlist: its first song goes on, chat says "Playing from the playlist <name>.", "Playlist" on My station now shows it, and nothing is added to the queue. Another list: the first song shown goes on and the rest are queued ("Queued N track(s)."). **Queue all** beside it adds every song shown to the queue | No playlists on the left: make one as in 5a |
| M9 | A listener of a station that takes requests opens Music, picks **Likes** or **Saved tracks**, and clicks a track (or its **Request** button) | "Request sent: <title>. <DJ> will answer it."; the row says "requested" and the strip reads "Your request is with <DJ>: <title>". The DJ gets it under **Requests** on My station, as in R2 | No Request buttons: as R1. A click on a built-in song says "Only a SoundCloud track or a YouTube video can be requested." |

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
| S12 | (With sign-in set up) **Sign in**, finish in the browser, then **Likes** | Your likes are listed, each with its buttons; on air a click queues one, and **Save** keeps it | - |
| S13 | Paste a playlist link, **Play** | Its first track plays and the playlist becomes the one your station plays from ("Playing from the playlist <name>."); tracks that only preview are left out and you are told how many | - |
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
