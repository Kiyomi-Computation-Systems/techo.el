# Changelog

Each release's changes. Dates are UTC.

## Unreleased

No release yet, and nothing for a user to install. Notes, Projects,
Journals, Tasks and Contacts sync both ways, with their tags, links and
archives. The package builds but is not released. Still to come: the first
download of a whole account. Developers can run the round trip against a disposable server
(`make check-e2e`).

### Changed

- With many notes, Emacs no longer stops for a second or more at each check
  for changes: a check, a save and an idle check no longer read every note.
- Opening a session no longer blocks Emacs when you have many notes. Your
  files are checked just after, a little at a time.
- `(techo-start)` at the end of your init file signs you in when Emacs
  starts, with the key from your last login. So a save made right after a
  restart is sent. It never asks for your Techo password.
- A login on an Emacs or SQLite that is too old sends nothing, and says why.
- Techo has a directory of its own, `techo-directory`, by
  default `techo` in your Org directory. The first login makes it. If you
  logged in before this change, the next login asks before it makes one:
  log in soon, for no save is kept for sending until then.
  Files you already sync stay where they are and go on syncing.
- A login asks before Techo uses a Techo directory that is on a network file
  system, or one that holds files and names no account.
- A Techo directory belongs to one account, and one Emacs on a machine syncs it
  at a time. A login for another account is refused, and sends none of your text.
- `M-x techo-adopt` takes a new or copied Techo directory, when no file you
  sync is in the old one.
  `M-x techo-repair-marker` sets a damaged `.techo-account` aside.
- Techo no longer runs with `techo-data-directory` on a network file system,
  which can damage its store.
- `M-x techo-sync-show-review` shows a review before you choose: a diff
  of your text and the server's. `k` keeps yours, `t` takes the server's,
  `q` decides later. If either side changed since it was shown,
  the key does nothing and you see the new state.
- Taking the server's version no longer loses the text the file held. Techo
  keeps it, whether you had edited it or not, until you drop it.
  `M-x techo-sync-show-replaced` shows the kept texts, newest first, and
  `M-x techo-sync-drop-replaced` drops them. Forgetting the note or
  heading drops them too, and says so.
- `M-x techo-status` lists every Note, Task and folder that needs you or
  is waiting, why, and the command that ends it. `x` on a line asks which
  command to run there; `RET` visits it.
- `M-x techo-tags-view` lists the nodes synced on this machine that have a
  Techo tag. It works offline.
- A synced file shows how it stands beside the text, never in it: a Note
  in its header line, with its links counted, and a Task or Contact after its
  heading. `!` means it needs you. `C-c (`, or a click on the mark, opens
  the review or the line in `M-x techo-status`.
- Org's own tags on a synced Task or Contact have a face of their own:
  they stay on this device.
- A Note whose folder is missing or empty no longer names a restore that
  would be refused, and a folder that cannot be searched no longer stops
  `M-x techo-missing`.
- Dropbox's settings folder, `~/.dropbox`, no longer stops Techo. A data
  directory is refused where Techo finds a Dropbox or Syncthing marker,
  in a folder Dropbox's own settings name, and in macOS's folders for
  cloud storage. The message names what it found.
- A login makes the data directory if it is missing. If it cannot be made
  or written, nothing is sent and you are told why.
- On Emacs 31, a first login makes the `auth-source` file if it is missing.
- `M-x techo-sync-enrol` takes a file or a heading that already has an
  Org `ID`, an org-roam file too. It keeps that `ID` and gains a
  `TECHO_ID` line. Links by its Org ID still open, on this device only;
  links by its Techo ID open while a Techo session is open. A property
  drawer that is not where Org reads it is refused, and you are told.
  [IDs and links](docs/ids-and-links.md) has the details.
- If such a `TECHO_ID` line is lost while the file or heading is still
  synced, enrol again: the same one comes back. `M-x techo-sync-forget`
  is refused until it is back, so a second node is not made by mistake. `M-x techo-sync-attach` takes such a heading.
- `M-x techo-promote` takes a TODO with its own Org `ID`, or in a Note
  with one. The Task keeps that `ID`.
- The client no longer supports a Techo from before request IDs and
  restore marks: the server's guide describes none. It asks no question
  before a Note's first save, and it sends no write until it has read
  the server's restore mark.
- An answer to a write that does not carry the request ID back is
  treated as a failed request and sent again, never as the server's
  word. A `413` of that kind stops the Note.
- A Note open in a buffer no longer has to be closed to take a change
  from the server. If the buffer has no unsaved edits, the change goes
  into the file and the buffer together: your place in the buffer is
  kept, the buffer's undo history is cleared, and nothing is sent. A
  buffer with unsaved edits still holds its Note back, and
  `techo-sync-behind` says to save or revert.
- A save that meets a newer version on the server (a `412`) no longer
  stops the Note. The client reads the server's version and merges by
  line. Lines changed on each side are both kept: first in the file,
  and in an open buffer with no unsaved edits, then on the server as
  a new edit. If both sides changed the same lines or the title, the
  Note goes to review: nothing is written or sent, and
  `M-x techo-sync-resolve` is the way out. A buffer with unsaved
  edits holds the merge until it is saved. A Note moved to another
  parent on the server meanwhile stops, saying so.
- Tags changed on two devices merge by name: each tag added is kept,
  each one taken off goes. Where the client cannot tell if a word of
  yours is a tag the server took off, it asks the server. The Note goes
  to review only when the server does not say, or when there would be
  more than 50 tags; it says which.
- `M-x techo-sync-refresh-tags` reads your account's tags from the
  server. A save with a tag stored there is then not held back as one
  Techo cannot take. A save held already is not sent by itself: you are
  told that the tag is stored, and saving the file again sends it.
- A tag Techo cannot take, such as one with a tab or an invisible
  character in it, no longer gets your whole save refused. The save is
  kept in the file and not sent, and you are told which tag and which
  character. Change the tag and save. Or `M-x techo-sync-strip-tag`
  turns an emoji's `❤️` into the `❤` Techo takes; you save. Or `M-x
  techo-sync-send-tag-as-typed` sends it anyway, and Techo decides.
- `C-c C-q` or `C-c C-c` on a Task or a Contact heading, `C-c C-q`
  above a Note's first heading, and `M-x techo-set-tags` anywhere in
  one, set its Techo tags. Type a tag to add it, or one it has to take
  it out; an empty answer ends it. Your account's tags are offered, and
  it works offline. Only the buffer changes: save to send. Each tag is
  one undo. A tag Techo cannot take is explained, and you choose what to
  do with it. A node with no `TECHO_TAGS` line whose last save is still on
  its way is refused: sync it first. On any other heading the keys are Org's, as before.
- `M-x techo-tags-rename` and `M-x techo-tags-remove` change a tag
  across your whole account, on notes not held in Emacs too. You are
  asked once. It works offline, and edits saved before it go first.
  `M-x techo-tags-resume` goes on after a stop; `M-x techo-tags-cancel`
  stops one, and does not undo. An unsent save of yours that adds the
  old name follows the rename: its `TECHO_TAGS` line is changed, in the
  file and an open buffer. A buffer with unsaved edits is changed after
  you save it, and you are told. A rename or removal no longer waits
  for ever on an edit to a node the server has deleted for good.
- Typing `Errands` over the stored tag `errands` sends nothing.
- Once a node is at rest, its `TECHO_TAGS` line is rewritten the way
  Techo stores the tags (`Work` becomes `work`). A list that differs
  only in order is left alone. Nothing is sent, and you are told once.
- A `TECHO_TAGS` or `TECHO_CONTENT_TYPE` line you delete, or a
  Contact's `TECHO_CONTACT` block, comes back with the server's value,
  and nothing is sent, unless Techo refused your last edit: then a
  deleted `TECHO_TAGS` line is sent as an edit first. To clear tags,
  write `[]`.
- Tags Techo stored in another spelling no longer hold back the
  server's next change.
- An edit Techo refused and you took out again no longer holds back
  another device's change: a poll asks Techo what became of the refused
  edit, then takes the change. If the edit had landed after all, you are
  told once, and your file is kept and sent on top.
- After the server is restored from a backup, a node with an edit on its
  way no longer waits for a version the restore took back. A move to the
  parent that version showed is sent. An edit not yet sent to a
  node the restore put back in the server's trash stays held.
- An edit to an archived Note, or to a Task archived on another
  device, brings it out: the edit goes, then its unarchive. An edit in
  an archive file does not. If another device archived the Note while
  you were editing, the edit is merged into it and it stays archived;
  you are told once. The feed and `techo-restore-local-copy` take
  archived Notes too.
- A Task's status change that the server answers but does not make is
  sent once, not again and again. You are told, and `M-x
  techo-sync-retry` or `M-x techo-sync-cancel` settles it. What you
  save meanwhile waits, saying so.
- `M-x techo-sync-rotate-key` says when the old key's line is still in
  your `auth-source` file, so you can remove it.
- An edit to a Note in the server's trash is kept in its file and
  not sent. When the Note is out of the trash you are told, and the
  edit goes by itself.
- `M-x techo-trash`, `techo-untrash` and `techo-purge` put a Note,
  a folder, a Task or a Contact away from here, offline too. A
  trashed Note's file moves to `NAME_trash` and back; a heading
  stays in place. A purge asks first and keeps your text, synced no
  more. It is not sent if the node leaves the trash or changes after
  you are asked, even while you are asked; you are told. In
  `M-x techo-missing`, `t` trashes a node deleted here and `u`
  untrashes one.
- Archive a Task with `org-archive-subtree`, or by moving its heading
  to the archive file, and save: it is archived on the server too,
  offline included. It still syncs from the archive file. Move it back
  and save, and it is unarchived. Undo an archive, and Org's copy stays
  in the archive file: once you save the Task file, that heading stops
  syncing until you remove one copy, and Techo tells you. `M-x techo-archive` and
  `techo-unarchive` do the same for a Note or a folder, whose file stays
  where it is.
- `M-x techo-purge` on a Project or Journal first moves what it holds
  into its own parent, then trashes and deletes it. It asks once,
  saying where things go. A folder in the server's trash comes out of
  it for a moment first. What cannot move, a node in the trash or one
  the parent cannot hold, stops it for you: `M-x techo-sync-resolve`
  goes on, `M-x techo-sync-cancel` drops the rest. It stops, saying
  what it did, if the folder changes elsewhere meanwhile. It is
  refused at once when the folder's own parent cannot take what it
  holds: in the trash, or not synced here.
- `techo-sync-server` may end in a path, such as
  `https://example.com/techo`, for a Techo behind a proxy that serves
  it there. A slash at its end does not change where requests go, but
  any change to the address, a slash too, means logging in again. A
  URL with a query, a fragment, a user name or password, a `.` or
  `..` in its path, or a character a URL cannot hold as it is, is
  refused at login. The key is stored by host and port, so keep one
  Techo to a host and port.
- A new Note or folder can be filed under a Project or Journal
  with a `TECHO_PARENT` line. It is created after its parent, and
  says what it is waiting for. A parent that is not synced here,
  cannot hold it, is in the trash, is nested too deep or leads
  back to the file itself is refused when you save, and the edit
  is kept.
- `M-x techo-sync-enrol` now sends a file with no unsaved edits at
  once.
- A long Note with text of your own in it (clock lines, log
  drawers) now takes a change from another device however far
  apart the changed lines are.
- `M-x techo-links` shows the links of the Note or Task at point:
  links out with their state, links in, and Notes whose text
  links here. `RET` visits; `g` refreshes.
- Contacts. Enrol a file of Contacts with `C-u` and the kind
  "contacts": each heading is a person, its details JSON in a
  `:TECHO_CONTACT:` drawer. They sync as Tasks do, offline too.
  Details the client does not know are sent back untouched.
  Contacts made on another device are appended to the file named
  by the new option `techo-contacts-file`; until it is set they
  wait.
- Links made on any device are now kept in the local store,
  filled once by reading the feed from its start. New option `techo-sync-replay-limit` sets that
  reading's page size; `nil` holds it back.
- Links on purpose. List node IDs in a node's `TECHO_MENTIONS`,
  `TECHO_RELATED` or `TECHO_BLOCKS`: each save makes or removes
  the links that changed, offline too. Techo never writes those
  lines.
- A Note or Task whose body is not Org, such as Markdown written
  by another app, now syncs. Emacs shows its body as a read-only
  source block and never changes it; its title, tags, parent,
  keyword and dates still sync. `M-x techo-sync-revert-body` puts
  back a block edited anyway and leaves the edit on the kill
  ring.
- A Task made on another device is added at the end of your
  capture file. A Task you told this device to forget stays
  forgotten.
- `M-x techo-sync-attach` at a heading you told this device to
  forget syncs it again. If it differs from the server, it goes to
  review: nothing is sent or written until `M-x techo-sync-resolve`.
  With `C-u` it asks for an ID, and adds that Task to your capture
  file.
- `M-x techo-promote` moves a TODO out of a Note into your
  capture file (`techo-capture-file`) as a Task and leaves a link
  to it. A crash part way is finished at the next start. `M-x
  techo-promote-abandon` gives up an attempt that cannot finish
  and says what each file holds.
- Tasks. `C-u M-x techo-sync-enrol` in a plain Org file makes it
  a Task file; `M-x techo-sync-enrol` on a heading in it makes
  that heading a Task. A save creates it and sends its title,
  body, deadline and scheduled time; other headings stay plain
  Org. A change from another device is written into the heading,
  and a conflict is merged there; deadline and scheduled are
  reviewed when both sides changed one. Changing a Task's
  keyword and saving marks it done, won't-do or open again on
  every device, offline too. When two devices change the status
  differently you are asked which to keep.
- A Note keeps its clocks, LOGBOOK and other log or clock drawers,
  logged notes and clocktables in place, and never sends them.
  Before, a Note holding any of these was refused. When a version
  from the server leaves no place for one of them, the Note waits
  and says what to move.
- A Note under a Project or Journal in the server's trash is
  listed by `M-x techo-missing` as in the trash with it. It is
  not trashed itself and still syncs. You are told once, and once
  when the folder is untrashed.
- Filing into a folder in the server's trash, or one deleted
  there, says which folder and how to go on.
- A move that meets a newer version on the server is read and
  sent again by itself. When both devices moved a Note, a review
  offers keeping your parent or taking the server's
  (`C-u M-x techo-sync-resolve`); your text is merged either way.
- Taking the server's version in any review drops a move not yet
  made, and says so.
- `M-x techo-sync-undo-merge` waits while the Note's move is
  unanswered.
- Changing a synced Note's `TECHO_PARENT` line and saving moves it
  on the server. If the server refuses, `M-x techo-sync-retry`
  tries again, and `M-x techo-sync-cancel` puts the line back to
  where the Note is.
- A Note moved to another Project or Journal on another device
  gets its `TECHO_PARENT` line written here. An edit not yet sent
  when it moved is merged and sent, where it used to stop.
- A parent ID may be written in upper case.
- Project and Journal files sync as Notes do, at the top level.
  `C-u M-x techo-sync-enrol` asks which kind a new file is.
  Changing a synced file's `TECHO_KIND` stops it; put the kind
  back and run `M-x techo-sync-resume`.
- Enrolling a file from a narrowed buffer no longer puts a second
  drawer in the middle of the file.
- A save that changes only your own properties no longer blocks
  later changes from the server.
- A save the client gave up on that turns out to have landed is
  read back from the server and merged from, not guessed at.
- A new Note whose ID another Note on the server already has, as
  after copying a Note file, goes to review and sends nothing.
  `M-x techo-sync-forget` gives its file a new ID; enrol it again
  to make it as a new Note.
- `M-x techo-sync-cancel` says why it refuses a Note being read
  after a `412`.
- A request that times out with url.el no longer makes Emacs ask
  whether to kill a running process.
- `M-x techo-sync-retry` sends a refused save again, under a new
  request ID.
- `M-x techo-sync-cancel` takes back a new Note whose create never
  left: nothing was sent, and the file is kept.
- `M-x techo-sync-forget` warns before forgetting a Note whose
  create was sent and may have landed; `C-u` forgets it anyway.
- After a `412`, a server version at or below the revision the
  edit was sent on stops the Note at once: the server may have
  been restored from a backup. A resume reads it again.
- `make check-e2e-kills` now also kills Emacs in the middle of a
  merge, of a restore of the server, and just as the answer to a
  write arrives; each run, finished by a new Emacs, ends right.
- A Note's file you delete is listed, and nothing is ever sent for
  it. `M-x techo-missing` lists each Note whose file is missing
  here (deleted, renamed or moved), and each the server trashed,
  purged or no longer holds, and says why and where its text is.
  On a row, `RET` visits the file, `r` restores a missing one, `g`
  lists them again. A directory found empty, as an unmounted disk
  shows, is listed as such.
- `M-x techo-restore-local-copy` brings back a file missing here,
  as the server has it now: one read, then a new file, which never
  replaces one that appeared meanwhile. Comment lines above the
  drawer and properties Techo does not sync were never on the
  server, so they do not come back; Techo says so. It refuses,
  saying why and what to do, while anything is at the name, a
  buffer visits it, the directory is not there or read-only, or
  the Note is gone, purged, in the server's trash, not Org, or
  holds an edit, a request, a review, a stop or a merge. In an
  empty directory it needs `C-u`, for you to say you emptied it:
  restoring under an unmounted disk could later overwrite another
  device's edit.
- `M-x techo-sync-enrol` refuses a Note's local trash file.
- A Note trashed on another device now leaves your notes. Its file
  is renamed beside it to `NAME_trash` (`todo.org` →
  `todo.org_trash`), as Org's `_archive` files are, and comes back
  under its own name if the Note is untrashed. A Note deleted for
  good on the server is moved the same way, its text kept. Nothing
  is sent for it, saving the trash file sends nothing, and nothing
  is written into the file or an open buffer. A Note open in a
  buffer moves once you close it and poll; one with an edit not
  sent stays where it is. A file already at a name is never
  replaced. Techo says which of these happened, and `M-x
  techo-sync-behind` says it again. If `org-agenda-files` names
  the file, Org's agenda asks about it once moved; Techo says so.
  On a file system without hard links the file stays where it is.
- Techo now polls the server by itself while you are logged in:
  every minute, the first a second after you log in. Set
  `techo-sync-poll-interval` to another number of seconds (never
  under half a second), or to nil to poll only when you run `M-x
  techo-sync-poll`. Logging out stops the polls. After the server
  refuses the key they send nothing until you log in again.
- What repeats at every poll is told once, not every minute: a
  stopped or paused feed, the start of a wait for the server, a
  Note whose write could not be finished. `M-x techo-sync-poll` or
  a login tells it again, and `M-x techo-sync-behind` now also says
  whether the feed is stopped or Techo is waiting for the server.
- A server's version of a Note open in a buffer is compared only
  where it differs, so a small change keeps your view of even a
  1 MB Note in any script. A wide change that cannot be compared
  in half a second is replaced outright and no longer blocks Emacs
  (every line of a 1 MB Note took 40 minutes): point, the mark and
  each window's place are kept; folds and narrowing there are
  lost. Read-only text the change does not touch no longer holds
  the Note.
- A search under way (`C-s`), or a prefix key with its next key
  still to come, holds a server change back from an open buffer,
  as a command does.
- When the server fails (a `5xx` or a `429`) or does not answer, the
  client now waits as a whole: nothing is sent until the wait ends,
  then one request tries the server. Each failed try doubles the
  wait, from `techo-sync-backoff` (never under a second) up to the
  new `techo-sync-backoff-most` (5 minutes). A server's
  `Retry-After` is honoured up to 15 minutes. You are told once
  when the wait starts (why, and until when) and once when the
  server answers again. An outage costs each Note one request of
  its budget, so Notes no longer stall in it. Poll, push, resume,
  resolve or a login during the wait tries the server at once,
  unless the server asked for a longer wait. Changing the server
  address ends the old server's wait. `techo-sync-down` says why
  and till when.
- A node read's or a lookup's `429` or `502` no longer stops the
  Note: it is read again. A page's `5xx` or `429` no longer stops
  the feed: the page is asked again once the server answers.
- When Techo has written a Note but not yet recorded the write as
  done (Emacs stopped, or the disk sync failed), it now checks the
  Note's open buffers and its auto-save file first. A buffer with
  unsaved edits or other text, or an auto-save file newer than the
  Note, makes the write wait. `techo-sync-behind`,
  `techo-sync-resume`, `techo-sync-resolve` and
  `techo-sync-undo-merge` name the buffer and say what to do: save
  or revert it; close a buffer opened literally or in another
  coding; recover or delete the auto-save file. The next poll then
  finishes. Before, that buffer's next save could have put the old
  text back as your edit.
- After a `412`, each of the Note's requests given up earlier is
  looked up before the merge. One found to have landed after all
  stops the Note, saying so. A lookup that gets no answer is asked
  again; when its tries are spent the Note says to resume, and one
  `techo-sync-resume` carries on.
- After a restore of the server, a held edit whose Note the server
  now holds differently puts the Note in review for `M-x
  techo-sync-resolve`; it used to stop. A save made during that
  review is kept, and the review says when the server's version
  was archived, trashed or moved.
- A save past one of the server's limits is kept in the file but not
  sent: a title over 1,000 characters, a body over 1 MiB, or a write
  over 2 MiB as sent. You are told once, with the limit and the size,
  and `M-x techo-sync-behind` says so. Nothing of the Note goes until
  a save within the limit.
- If the server refuses a save because its props are too large, the
  file is kept and you are told; nothing is sent again until a save
  that differs.
- A Note's `TECHO_AT` is sent with its other changes; before,
  changing it stopped the Note. Changed here and on the server at
  once, the Note goes to review. Undoing a merge puts the file's own
  back.
- If another client changes a Note away from Org, a save goes to
  review instead of merging. Keeping your file sends it as Org; the
  server's version cannot be taken into the file.
- A merge can be undone: `M-x techo-sync-undo-merge` puts back what a
  Note's file held before a merge, while the file still holds the
  merge. The Note is then in review, and nothing is sent until you
  resolve it: `M-x techo-sync-resolve` sends your text, and `C-u M-x
  techo-sync-resolve` takes the server's.
- A Note in review has a way out: `M-x techo-sync-resolve`. It keeps
  your file and sends it on top of the server's version the review
  read. With `C-u` it takes that server's version into the file
  instead and sends nothing. It refuses while a buffer has unsaved
  edits, and it will not keep a file whose `TECHO_AT` or content
  type you changed. `techo-sync-resume` on a stopped Note in review
  clears the stop and keeps the review.
- A `410` from the server's feed, or a restore of the server from a
  backup, no longer stops the feed. The client starts again: it reads
  each Note once. A Note the server holds as before carries on. A
  Note the server holds differently takes the server's version, and
  the message names the revision lost; if it has an edit of yours it
  goes into review instead, and nothing is sent or overwritten.
  `techo-sync-behind` names each.
- A change of a kind this client does not know is taken as "this
  Note changed", as the server's guide says; it no longer stops the
  feed.
- A page of changes that contradicts itself is refused whole: an
  empty page that is not at the end, an item with no node, or a node
  older than its item.
- A Note that cannot take a change from the server (open in a buffer,
  edited locally, stopped, archived, a file that cannot be written) no
  longer stops the feed for every other Note. It is marked behind and
  tried again at each poll; `techo-sync-behind` says why. A Note whose
  node was deleted on the server is marked gone.
- `M-x techo-move` moves a node to a Project or Journal you choose by
  title, or to the top level. Only the buffer changes: save to send. One
  undo takes it back.
- `M-x techo-copy-link` copies a link to the node at point that names
  the same node on every device. Which links open where:
  [docs/ids-and-links.md](docs/ids-and-links.md).
- A `TECHO_PARENT` that holds an Org ID is still refused, and the message
  now gives the Techo ID to use.
- With curl, "The server could not be reached" is said when nothing was
  sent. A login that failed so made no key, and says so.

### Fixed

- `x` in `M-x techo-status` runs the command as if you had called it. Taking
  the server's version, or putting a body back, no longer says that Emacs is
  busy.
- `M-x techo-sync-show-review` offers only the keys that work. Where `k` or
  `t` would be refused, it says why, and what to do.
- The texts kept when you took the server's version can still be shown and
  dropped after the node is purged or its heading is gone: open the file's
  name. For a purged node that works even if the file is gone. The question
  before a drop says when the node was purged.
- Security: the client no longer follows a redirect. Emacs's own
  transport sent the request's body again, a login's password or a
  Note's text, to whatever host the redirect named. A redirect now
  ends the request with its status, and nothing more is sent.
- With curl, a `{}` or `[]` in a request's URL is sent as it is, never
  as several requests, each with the key and the text.
- A save made while a Note was stopped could be lost: at the resume
  the save before it was sent, and the next change from the server
  replaced the later one in the file. The latest save is now the
  one sent.
- A changed Note whose item does not say whether its body changed is
  read again. Before, the old body was kept as if current.
- A save that only reorders a Note's tags no longer stops the Note
  when the server stores those tags otherwise (`Work` kept as `work`).
  Two rare cases still stop: see `.plans/one-note.md`, "Waiting".

### Added

- Techo is an Emacs package: a main file `techo.el` and a tarball to install
  (`make dist`).
- The store has a new format, schema 3. An older store is upgraded when it
  is opened; after that an older Techo refuses it by name.
- `techo-machine.el`: the create, upload and queue sync machines as pure
  transition tables, checked against the models' traces. `make checkdoc`
  and `make machine-traces`.
- `techo-machine.el`: a fourth table, the sync that learns the server's
  restore mark, and the restore mark in the other three.
- The restore mark in the shell: `Techo-Mark` is read from every answer
  and sent on every write, and after a server restore a waiting write
  is held, its Note read again and its request looked up before it is
  sent again. A hold met by a timeout, a server
  error, a save or a second restore stays held and reads its Note
  again; when its budget is spent it stalls until resumed.
- `techo-sync.el`, `techo-http.el`, `techo-note.el`, `techo-store.el`: one
  Note goes round trip against a real server (`make check-e2e`). Every
  package file requires Emacs 30.1.
- Sync records are kept in SQLite, so a
  restart or a crash of Emacs loses none. An Emacs below 30.1 or a
  SQLite below 3.39.3 is refused by name. `make check-e2e-kills`.
- A new Note whose first requests get no answer, as when offline,
  stalls and says so, and `techo-sync-resume` sends it again.
- A sync record is no longer read as absent when Emacs collects garbage
  in the middle of the read.
- Login refuses plain `http:` to another machine unless
  `techo-sync-allow-plain-http` is set, refuses an account other than
  the store's, and revokes a new key it cannot keep. After
  `techo-sync-server` changes, the key is not sent until you log in
  again.
- A key the server refuses (a `401`) is dropped for good; the next
  login revokes it and carries on what was waiting.
  `techo-sync-logout`, `techo-sync-keys`, `techo-sync-revoke-key` and
  `techo-sync-rotate-key`.
- `techo-data-directory`. After too many login tries the wait the
  server gives is kept there, so a restart does not forget it.
- Each account's records are kept under `techo-data-directory`, and
  only one Emacs at a time syncs an account. A second one is told.
  Log in before enrolling a file.
- A save is never failed by a busy store: it is taken a few seconds
  later.
- On first use, two Notes saved together no longer leave one waiting
  for good.
- A server version written into a Note file is recorded before the
  write and agreed only once the file and its directory are synced. A
  write cut by a crash or a failed sync is finished or undone at the
  next start or poll, and leftover temporary files are removed.
- A Note file Techo cannot safely replace (a second hard link, another
  user's file, a read-only file or directory) stops the feed with one
  sentence naming the cause and the fix; nothing is written. A newer
  auto-save file defers the write until you recover or delete it.
- Two new Notes saved before either has synced are both created; a Note
  that stalls or stops no longer holds up the Note behind it.
- A Note in a case the client has no rule for waits, says so once, and
  is tried again when something changes; `techo-sync-resume` tries it
  at once. It used to stop.
- A new Note whose create gets no answer stalls after 4 requests, like
  every other write, not 7; `techo-sync-resume` sends it again. The
  option `techo-sync-create-resends` is gone.
- A buffer left on a deleted file no longer counts as visiting a Note
  that later gets that file's number, which stopped the feed for it.
- Logged sentences keep a straight apostrophe in every locale.
- A refused save's request is no longer kept in the Note's record
  after it is settled; the record grew with each refusal.
- A new Note in four rare situations after lost or refused requests no
  longer waits for good: it stalls and `techo-sync-resume` sends it, or
  it is sent.
- A Note file with two or more comment lines above its drawer no longer
  has the drawer's last lines sent as part of its body.
- CI runs the specs and the lint on Emacs 30.1.
- The build: a Makefile whose `make help` lists every target, and a pinned
  Guix container (Emacs 30.2, Python 3.12) reached through
  `scripts/guix-env`.
