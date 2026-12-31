# IDs and links

A note, a Task or a Contact has a **Techo ID**: the same on all your devices.
A file or heading may have an **Org ID** already, from Org or org-roam. It can keep it.

## Enrolling

`M-x techo-sync-enrol`, then save.

| The file or heading has | What enrolling does |
|---|---|
| no `ID` | adds one: it is the Techo ID |
| an `ID` from Org or org-roam | keeps it, and adds a `TECHO_ID` line under it |
| an `ID` of the kind Techo makes (UUID version 7) | uses it as the Techo ID |

- Techo adds a few `TECHO_` lines of its own. The rest of the drawer stays, and so do your links.
- With both lines there, edit neither. If you do, nothing is sent until you put it back and save.
  Do not enrol a heading whose two lines you replaced: that makes a second one.

## Which links open

For something with both lines:

| Link | On this device | On your other devices |
|---|---|---|
| `[[id:` its Org ID `]]` | yes | no |
| `[[id:` its Techo ID `]]` | while a Techo session is open | where Techo has put it: Tasks and Contacts for now, not notes |

- With one `ID` line only, that link opens as any Org link does.
- Once you are logged in, any Techo command that syncs opens a session, such as `M-x techo-sync-poll`.
- For a link your other devices can use, use the Techo ID.
- `TECHO_PARENT` takes the Techo ID only.
- org-roam counts backlinks by the Org ID only.

## When something is off

| What happened | What to do |
|---|---|
| The `TECHO_ID` line is lost, the `ID` line as it was | `M-x techo-sync-enrol` again, and save: the same line comes back. **Not after a forget:** Techo no longer knows it, and enrolling makes a second one. Put the old line back by hand |
| You copied a file or heading, both lines too | in the copy, take the `TECHO_ID` line out and change the `ID`. Save, then enrol it. Then save the original again. Until then edits to either may not be sent |
| You want to stop syncing it | `M-x techo-sync-forget`; for a heading, save after. The `ID` lines stay, and so does the node on the server. With one of two lines missing it is refused: put it back, save (this sends the text), then forget again |
| You want a forgotten heading back | save, `M-x techo-sync-attach` on it, and save again. If it differs from the server, nothing is sent until you choose: `M-x techo-sync-show-review` shows both, `k` sends yours over the server's, `t` puts the server's in your file. `M-x techo-sync-resolve` and `C-u M-x techo-sync-resolve` do the same |
| You took the server's version and want back the text the file held | `M-x techo-sync-show-replaced` shows every text Techo kept; copy what you need. `M-x techo-sync-drop-replaced` deletes them |

A forgotten file cannot be attached. Enrol it, and Techo tells you its ID is taken:
forget it once more for a new Techo ID, then enrol it as a new note.
The old one stays on the server, so the server then has both. Links and
`TECHO_PARENT` lines with the old Techo ID still mean the old one: change them.

## Promoting a TODO

`M-x techo-promote` makes a TODO in a note a Task, in the file `techo-capture-file` names.
A TODO with an Org ID keeps it.
The link left in the note uses the Techo ID.
