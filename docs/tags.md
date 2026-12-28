# Tags on every node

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
