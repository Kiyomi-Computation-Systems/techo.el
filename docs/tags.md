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
- A rename is refused while an unsent save of yours adds the old name, or a word
  that may be the same tag. Let the save sync first.
