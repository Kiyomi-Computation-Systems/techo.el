# Tags

## On one note

| Command | What it does |
|---|---|
| `C-c C-q` | sets the tags of the Task or Contact whose heading you are on, or of a note, above its first heading |
| `M-x techo-set-tags` | the same, from anywhere in it |
| `M-x techo-sync-refresh-tags` | reads your account's tags again, to offer them |
| `M-x techo-sync-strip-tag` | mends a tag from an emoji picker: `❤️` becomes `❤` |
| `M-x techo-sync-send-tag-as-typed` | sends a tag Techo refuses anyway; the server decides |

- Type a tag to add it. Type one it has to take it out. Press return on nothing to stop.
- Only the buffer changes. Save to send.
- Setting tags works offline.
- On any other heading `C-c C-q` sets Org's own tags, as always.
- Some tags Techo cannot take, such as one with an invisible character. Your save is then
  kept in the file and not sent, and you are told why. Change the tag and save, or use one
  of the last two commands. After `techo-sync-strip-tag`, save.

## On every note

These commands change a tag across your whole account, on notes you do not hold
in Emacs too.

| Command | What it does |
|---|---|
| `M-x techo-tags-rename` | gives a tag a new name everywhere |
| `M-x techo-tags-remove` | takes a tag off everything |
| `M-x techo-tags-resume` | goes on after a stop, or says how far it is |
| `M-x techo-tags-cancel` | stops one for good |

- You are asked once before anything is sent.
- It works offline: it is sent once you are back online and logged in.
- Edits you saved before it are sent first. If one has to wait, you are told which note
  and why. `M-x techo-tags-resume` says it again.
- With many nodes it takes several steps. They go by themselves.
- One runs at a time. The next one waits.
- Cancelling does not undo: what was changed stays changed.
- If a note you have not synced yet adds the old name, Techo changes the tag in that note
  too, then sends it. If the note has unsaved changes, save it first: nothing of it is
  sent until then, and you are told.
- Type the old name again later, and it is a new tag.
