# Songs waiting to be added

Put audio files here (mp3, ogg, wav, flac, m4a ...), then run from the
repository root:

```
node scripts/library.mjs inbox
```

Each file is converted, given a permanent number and added to the addon's
song list; the original is moved to `done/`. Title and artist come from the
file's tags, or from a name like `Artist - Title.mp3`.

Afterwards record where each song came from and its licence:

```
node scripts/library.mjs list
node scripts/library.mjs set 4 --license "CC BY 4.0" --source "https://..."
```

To put the new songs straight into a playlist (it is made if it does not
exist), or to group songs later:

```
node scripts/library.mjs inbox --playlist "Raid night"
node scripts/library.mjs playlist new "Calm" 1 2 3
node scripts/library.mjs playlist
```

The DJ picks a playlist on the My station page; "After each song" then stays
inside it.

Only add music you are allowed to redistribute: shipping a song in the addon
hands a copy of the file to everyone who installs it.

Nothing in this folder is committed to git except this note.
