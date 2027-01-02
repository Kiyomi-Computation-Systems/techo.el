# Org file format and editing

Status: **proposed**. Working notes from the design discussion, 2026-11-27.
The owner has accepted two sections, which say so: Tags and Contacts.
[M0](m0.md) slice 0e's [Org contract](body-contract.md), also proposed,
now decides what a node is in Org, byte for byte; a section below points
to it where it decides something.

## Local files

Each installation has one configurable Techo directory, defaulting to `techo/` under `org-directory`. Note, Project and Journal files live in that tree. Explicitly configured capture files, such as an existing `todos.org` or `contacts.org`, may live outside it. These paths are local to each installation. The option is `techo-directory` (M5 slice A1, 2027-01-01); a session holds that directory since A3. No file is put in it before A5.

A downloaded Note, Project or Journal is named from its title, flat in that directory, and never renamed later ([P9](milestones.md#the-owners-decisions-for-m5-2027-01-01), 2027-01-01). A Markdown Note is a `.org` file too. The chooser is built (`techo-scan-name`, M5 slice A2); A5 makes the files. It takes the first of these that is fit and not taken:

1. the title made safe: `shopping.org`;
2. with the last 8 characters of the ID, `shopping-456789ab.org` (the first ones are a time, which nodes made together share);
3. with the whole ID;
4. the kind and the last 8 characters, then the kind and the whole ID, for a title that leaves nothing or is a Windows device's name with a dot (`con.notes`).

When all are taken the node waits, and gets a row.

**Made safe** means: a run of blanks, line ends and controls is one space; each of `/ \ < > : " | ? *` is a hyphen; invisible marks that turn text round go; the name is in NFC. Blanks, dots, `#`, `~` and hyphens go from the start; blanks, dots and `~` from the end. Case, spaces and letters of any script stay.

A name is **taken** when any of these holds, compared without regard to case and in NFC (what is kept in another directory is compared by Emacs's own names, and an auto-save or lock is asked of the name itself, not of its `_trash` and `_archive` names):

- anything is at it, a dangling link too;
- its `_trash` or `_archive` name exists;
- its auto-save file or its lock link is there, beside it or where Emacs is set to keep them;
- a backup of it, or of its `_trash` or `_archive` name, is there (`NAME~`, `NAME.~N~`), beside it or where `backup-directory-alist` puts it: the first save would replace it, and it may be the only copy;
- a live buffer visits it, or its `_trash` or `_archive` name, saved or not;
- a record or a write intent names it, or its `_trash` or `_archive` name.

A name is **never used** when:

- the scan would skip it ([which files](local-boundary.md#the-scan-in-production-m5-a2));
- it holds `/`, a control character, or a character Windows or UTF-8 refuses;
- it starts with a dot, `#`, `~` or a space, or has a dot, `~` or space before `.org`;
- Windows reserves it, whatever its extension;
- it is over 200 bytes of UTF-8.

A node an Org file cannot hold gets no file but a reason for its row (`techo-scan-no-file-reason`): a line break in the title, a U+0000, a title line in the body, or a clock, logbook, logged note or clocktable there.

Discovery is limited to this tree and the named capture files. Capture or enrollment marks a participating file or heading with a Techo kind and node ID. Unmarked files and headings remain ordinary Org content. Syncing a heading in a shared file preserves the surrounding content.

## Notes and links

Each Note is an individual Org file. Its headings organize the text. A Note can belong to one Project or Journal and reference other nodes, including Notes and Contacts. A reference can cross project boundaries. The body's `id:` links make no link on the server: they are backlinks, worked out from the bodies held. A `mentions` link is made on purpose, in `TECHO_MENTIONS` ([the contract](body-contract.md#links-and-the-parent)).

## Completing a reference

In a Techo buffer, typing `[[id:` makes node completion available at point. The text after the colon is a title query. For example, completing `[[id:may` and choosing Maya Chen inserts an ordinary Org link:

```org
[[id:019ae000-0000-7000-8000-000000000003][Maya Chen]]
```

The inline completion function and interactive link command use the same local node index. Candidates retain their IDs and show enough context to distinguish duplicate titles. Manual completion works immediately after the colon. Company can use its CAPF backend and the user's usual automatic-popup settings.

## Project membership

Status: **proposed**. The [Org contract](body-contract.md#links-and-the-parent)
decides the spelling: `TECHO_PARENT` holds an `id:` link or a bare ID, and
absent is the top level.

Assign the parent from inside the note using title completion. One possible spelling in the file-level property drawer is:

```org
:TECHO_PARENT: [[id:019ae000-0000-7000-8000-000000000002][Winter edition]]
```

With this spelling, the property supplies the parent ID. Body links are backlinks only; edges come from `TECHO_MENTIONS`, `TECHO_RELATED` and `TECHO_BLOCKS`. Moving the file between local directories preserves its parent. A move comes from a change of this property; `org-refile` changes only where a node is stored. The edges' protocol is the [operation queue's](operations.md#links-g).

## Tags

A node stores its server tags in a direct `TECHO_TAGS` property containing a
JSON array of strings: in the file-level drawer or the managed heading's own
drawer. Native Org tags and inherited tags do not supply this value. Native
syntax cannot represent names such as `home-life` or `c++` losslessly.

`[]` clears the set. A missing property on an existing node preserves its
agreed tags, and the next write restores the line; an empty value clears,
like `[]` ([the contract](body-contract.md#tags)). Malformed values block
that node's upload without losing the local save. Keep this metadata separate from prose when comparing edits.
The [accepted tag design](tags.md) specifies the remaining rules and checks.
The [node models](tag-verification.md) and [Org boundary prototypes](org-tag-boundary.md)
have bounded verification. The [incoming-write probe](incoming-write-verification.md)
checks actual file/SQLite persistence boundaries. The [Org
contract](body-contract.md) decides the body's serialisation; production
code and guarded resolution application remain pending.

## Projects and Journals

Each Project or Journal has its own Org file. Start with a title and a brief description, then add items from the collection view. The title and description are editable. The member list is derived from the local index using each item's parent ID, so filing an item from its own buffer updates the same list.

- A Project groups its direct members by kind. It can contain Notes, Tasks, Contacts, Journals and other Projects.
- A Journal lists its Notes newest first by entry date (`at`). Capture defaults the entry date to today's local date and allows backdating. Notes without an entry date appear in an **Undated** group at the bottom.

## Promoting a TODO

Promotion extracts a TODO from a Note into a separately stored Task and leaves an Org `id:` link in its place. The Task owns the editable heading, planning lines and subtree text. An ordinary TODO in a Note stays part of that Note until promoted.

Promotion uses the user's configured Org task capture target, such as `todos.org`. One file can hold Tasks from several Projects. Direct capture and promotion produce the same heading format. Each participating heading carries its node ID (a UUIDv7) and `TECHO_KIND` set to `task`. The node ID is the `ID` of a heading that had none. It syncs as one Task. An ordinary TODO at the same target remains local unless explicitly enrolled; enrolled or promoted with another `ID` of its own, it keeps that, and its node ID goes in `TECHO_ID` ([identity](body-contract.md#identity)).

The [two-file promotion probe](task-promotion.md) tests extraction, link resolution and recovery after interruption between saves.

## Contacts

Accepted 2026-11-27.

Each Contact has one heading in `contacts.org`. The heading supplies the display name, and the body holds ordinary Org prose. A folded block stores the structured Contact props locally ([its format](body-contract.md#contacts)). Capture and routine edits use a form that preserves entry IDs and any fields it does not expose.

Expanding the heading immediately shows the preferred email address and phone number on one line above the prose. Omit missing fields. For email and phone separately, select the lowest explicit `pref`. Use stable entry ID order to break ties or select an entry when none has a preference. Derive the summary from the local card for display only, including while offline.
