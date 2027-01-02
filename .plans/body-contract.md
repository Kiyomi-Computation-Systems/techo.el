# The Org contract

Status: **accepted**. Slice 0e of [M0](m0.md): what a Techo node is in an
Org file, byte for byte. It closes the [review's](reviews/2026-11-29/README.md)
D1, D2, D3, D4, D5, D7, D10, T2, T6, L5 and L10, and the Org half of D6.
Other Techo clients inherit this format.

**The contract, and this build.** The server's guide, `docs/api.md` in the
Techo repository, is the only contract; it is cited by section ("Props, by
kind", "A Task"). Where the guide is silent the client is built to be
right whichever way a server behaves, and the question is in
[Questions for the guide](#questions-for-the-guide). Org's side is what
Org 9.7.11's own parser reads, in the pinned container: the prototype asks
that parser what each line is, and fixtures hold it to Org
([verification](#executable-verification)).

The prototype is [body-contract.el](body-contract.el): pure functions, no
file or network I/O; Org's parser runs in a temporary buffer.
`techo-body-project` reads a node's Org text into a node value;
`techo-body-inject` writes a node value into the node's current text.
Their laws, checked on every fixture:

1. `project (inject (text, v))` is `v`, normalised ([normal values](#normal-values)).
2. `inject (text, project (text))` is `text`, byte for byte. A write
   changes only the lines whose value changed.
3. Injecting a remote value never moves, drops or duplicates local-only
   text: every run of it keeps the headings it was under, or the write is
   refused.
4. Every fixture round-trips or is refused by a [named rule](#named-rules).

## What it closes

| Gap | How |
|---|---|
| D1, body undecided (Reported; the escape reproduced) | Per kind, the exact title, body and props ([below](#per-kind)). Heading levels are relative; an incoming heading goes under its node, never beside it. Nested managed headings, file keywords, planning lines and LOGBOOK each have a rule. |
| D2, Task status (Checked) | The keyword maps to `status` (decision 5); a change is a Task command, never content; a replace leaves `status` and `closed` out. `closed` is the server's (decision 6). Repeaters and moments have a rule ([dates](#dates)). |
| D3, archive (Reproduced) | A heading archived from F to F's archive file wishes an archive at F's save (D7); the archive file is read as F's, so the node is never "missing" when it goes to one of F's archive files ([delete and archive](#delete-and-archive)). |
| D4, trash does not cascade (Checked) | Org half: a node under a trashed folder keeps its text, stays writable, and is shown as in the trash with its folder. Fetching trashed folders is 0h's (I8): the scan lists all three states ([bootstrap.md](bootstrap.md#two-ways-in)). |
| D5, existing IDs are v4 (Checked) | Decision 1: an enrolled node keeps its `ID` and gains `TECHO_ID` ([identity](#identity)). |
| D6, Org half (Reported) | `mentions`, `related` and `blocks` in properties, made on purpose; a body's `id:` links make none, and are backlinks only ([links](#links-and-the-parent)). |
| D7, non-Org content (Reported) | Decision 7: a read-only source block ([content types](#a-body-that-is-not-org)). |
| D10, prose conflicts (Reported) | Decision 4: a three-way line merge on projected bodies, so clock churn never conflicts ([prose merge](#prose-merge)). |
| T2, tags cleared by Org commands (Reproduced) | A missing `TECHO_TAGS` is restored; an empty value clears ([tags](#tags)). |
| T6, native tag tools (Reported; reproduced here) | `C-c C-q` edits a node's Techo tags on its own heading, or before a file's first one; native tags are local text ([tags](#tags)). |
| L5, links through Org (Reproduced) | Org `ID`s are registered with `org-id`; a `TECHO_ID` resolves through the index ([identity](#identity)). |
| L10, final newline and coding (Reproduced) | What the client writes is UTF-8, Unix line ends, a final newline; a file Emacs would read otherwise is refused ([bytes](#writing-bytes)). |

Rule 1 of M0: the Reported findings were reproduced first, with scripts
under the review's untracked `work/0e/`. D1: a body with `* Section`
inserted under a level-1 Task leaves the Task's subtree; Org reads the
section as the Task's sibling (it is a fixture now). T6: `org-set-tags`
on a managed heading adds a native tag, `TECHO_TAGS` is unchanged, and
Org's tag match for the Techo tag finds nothing. D6, D7 and D10 are
absences in the records: `production-worker-and-feed.md` keeps `id:`
links as prose and leaves an unsupported content type as a projection
obligation forever; `sync.md` sends every concurrent prose change to
Ediff "even when the text edits touch different lines".

## A node in Org

A node is a **file** (Note, Project, Journal) or a **heading** in a shared
file (Task, Contact). The node's text is the whole file, or the heading's
subtree. `techo-body-file-nodes` splits a shared file into its managed
subtrees; a heading is managed when its own property drawer, as Org reads
it, has `TECHO_KIND`.

A file node, in normal form:

```org
# -*- mode: org -*-
:PROPERTIES:
:ID: 019ae000-0000-7000-8000-000000000001
:TECHO_KIND: note
:TECHO_PARENT: [[id:019ae000-0000-7000-8000-000000000002][Winter edition]]
:TECHO_TAGS: ["c++","日本"]
:TECHO_RELATED: ["019ae000-0000-7000-8000-000000000003"]
:TECHO_AT: 2026-12-01T15:00
:TECHO_CONTENT_TYPE: text/org
:END:
#+title: Study notes
Opening prose.
* Meeting
:LOGBOOK:
CLOCK: [2026-12-01 Tue 10:00]--[2026-12-01 Tue 11:00] =>  1:00
:END:
Agenda.
```

- **The head**: comment lines before the drawer, kept as they are. Org
  sees no file drawer after a blank line ([trap](traps.md)), so neither
  does the contract.
- **The drawer** comes first. Its keys are read in any case.
- **The title** is the `#+title:` keyword, wherever Org reads one; its
  value is trimmed as Org trims it, of spaces, tabs and a carriage return.
  A new title line goes first, right after the drawer.
- **The body** is every other line after the drawer, without local-only
  text ([below](#local-only-text)). Other keywords, such as `#+filetags:`
  or `#+startup:`, are body text.

A heading node, in normal form:

```org
** DONE [#A] Buy milk :errand:
DEADLINE: <2026-12-04 Fri +1w> SCHEDULED: <2026-12-01 Tue 09:00> CLOSED: [2026-11-30 Mon 10:00]
:PROPERTIES:
:ID: 019ae000-0000-7000-8000-000000000004
:TECHO_KIND: task
:TECHO_TAGS: []
:TECHO_BLOCKS: ["019ae000-0000-7000-8000-000000000005"]
:TECHO_CONTENT_TYPE: text/org
:CLIENT: Maya
:END:
:LOGBOOK:
- State "DONE"       from "TODO"       [2026-11-30 Mon 10:00]
:END:
Body prose.
*** Shop list
- [ ] milk
```

- **The heading line** is read as Org reads it (`org-complex-heading-regexp`
  with the file's keywords): stars, keyword, priority cookie, title,
  native tags. The title is the part `org-get-heading` returns without
  keyword, priority and tags; `COMMENT` and statistics cookies are title
  text. A write changes only the title's or the keyword's span.
- **The planning line**, only on a Task, then **the drawer**, which a
  managed heading must have.
- **The body** is the rest of the subtree without local-only text, with
  every heading made relative: a heading `L + k` stars deep under a node
  at level `L` has `k` stars in the body. Here the body is
  `"Body prose.\n* Shop list\n- [ ] milk\n"`.

## Per kind

| Kind | Shape | Title | Body | Props |
|---|---|---|---|---|
| Note | file | `#+title:` | the file's body | `at` from `TECHO_AT`, a When kept as written |
| Project, Journal | file | `#+title:` | the file's body | none |
| Task | heading | the heading's title | the subtree's body | `status` from the keyword; `deadline` and `scheduled` from the planning line |
| Contact | heading | the heading's title, the full name | the subtree's body after the block | the `:TECHO_CONTACT:` block |

A Note is a file, and so is a Project and a Journal; a Task and a Contact
are headings. `TECHO_KIND` in the wrong shape is refused
(`kind-misplaced`); a word that is no kind, `kind-unknown`.

### The field table

Every server field, and where it lives. "Store" is the local SQLite store
of 0f and 0i; it is never in the file.

| Field | In Org | Notes |
|---|---|---|
| `id` | `TECHO_ID` when present, else `ID` | a v7 UUID, lower case, or `id-not-v7` |
| `kind` | `TECHO_KIND` | fixed at create; a local edit is refused (`identity-changed`) |
| `state` | store only | changed by commands and `org-archive-subtree` ([delete and archive](#delete-and-archive)) |
| `parent` | `TECHO_PARENT`: `[[id:X][title]]`, `[[id:X]]` or `X`; absent or empty is the top level | `X` is a node ID, in either case, else `parent-invalid`: a parent's Org ID too (B6), but for one that is itself a version 7 UUID, which reads as a node ID, for only the shape is checked; the description is display only, and a write keeps the line while the parent is the same |
| `title` | file: `#+title:`; heading: the heading's title | blanks at the ends are trimmed; a line break is refused |
| `body` | the body as above; a body that is not Org, the source block's content | ends in a newline ([normal values](#normal-values)) |
| `content_type` | `TECHO_CONTENT_TYPE`, always written | missing on an existing node keeps the agreed type and is restored; a new node with none is `text/org`; a local edit is refused (`content-type-changed`) |
| `props.at` (Note) | `TECHO_AT`, the When as written | empty or absent is none |
| `props.status` (Task) | the keyword, by the [status table](#task-status) | the keyword itself is local text |
| `props.closed` (Task) | store only | the server's time (decision 6); Org's `CLOSED:` is local text |
| `props.deadline`, `props.scheduled` (Task) | the planning line; a moment also in `TECHO_DEADLINE` or `TECHO_SCHEDULED` | [dates](#dates) |
| Contact props | the `:TECHO_CONTACT:` block, one JSON object | members the client does not know stay in the block; compared in any order |
| Task and Note props members the client does not know | store only | sent back as received ("Props, by kind": "send back what you do not know"); never a reason for a write |
| `tags` | `TECHO_TAGS`, a JSON array | [tags](#tags) |
| `revision`, `created`, `updated` | store only | |
| `mentions`, `related`, `blocks` edges from the node | `TECHO_MENTIONS`, `TECHO_RELATED`, `TECHO_BLOCKS`: JSON arrays of node IDs, the person's lists | edges made elsewhere, and edges into the node, are in the store; a body's `id:` links are none ([links](#links-and-the-parent)) |

## Normal values

The projection gives a normalised value, and `project (inject (text, v))`
is `v` normalised:

- **`title-trim`**: spaces and tabs at either end of a title go, as Org
  drops them from a heading and a keyword. The client sends the trimmed
  title with its next content write.
- **`final-newline`**: a body that is not empty ends in a newline. A file
  ends in one, and so does every line before a heading. A server body
  without one agrees with its normalised form; the next content write
  sends the newline.

**Decided 2026-12-03:** the owner kept both rules. Techo keeps a title and
a body as sent, but this client does not hand another client's outer
spaces or missing final newline back: its next content write sends Org's
form. The guide allows it at the pin, `4e3b902` (since `76314ad`):
"Another client may store a value in a form that cannot hold all of it,
such as a title without spaces at its ends or a body that ends in a
newline, and send that form with its next change. Do not rely on another
client to keep your exact bytes."
- **`owned-props`**: props are the members the contract owns for the
  kind (`at`; `status`, `deadline`, `scheduled`), in that order, and they
  are compared as a set. A member the client does not know is the
  store's: it never makes a write, a difference or a refusal.

## Local-only text

Decision 3: LOGBOOK drawers, CLOCK lines and logged notes are local-only:
in no body, never sent, kept in the file where they are through every
incoming change. What they are is what Org's own parser reads, asked
line by line in a temporary buffer:

- **A LOGBOOK drawer**: a drawer Org reads, named `LOGBOOK` in any case,
  wherever Org reads one, in a quote block or a list item too. Text that
  only looks like one is prose: one with no `:END:` before the next
  heading, one inside a source, example, export, comment or verse block,
  a LaTeX environment, or another drawer.
- **A clock**: a clock element, which Org reads as `CLOCK:` in any case,
  blanks, then an inactive date stamp, or `=>` and a duration
  (`CLOCK: =>  1:00`), wherever Org reads one ([trap](traps.md)).
  `CLOCK: x` and `CLOCK:[2026-12-01]` are prose.
- **A logged note**: a list item Org reads at a heading's log position
  whose first line is a default `org-log-note-headings` heading (`- State
  "DONE" from …`, also with no keyword, `- Note taken on […]`,
  `- CLOSING NOTE […]`, `- Rescheduled from …`, `- Not scheduled, was …`,
  `- New deadline from …`, `- Removed deadline, was …`, `- Refiled on
  […]`). It goes on as far as Org's item does, past a blank line to its
  indented lines. The log position starts after the heading's planning
  line and property drawer and runs through LOGBOOK drawers, clocks, a
  Contact's block and note items; the first other element ends it, and
  so does an item that is no note. The same line elsewhere is prose.

Other text that is local, by this contract's choice (flagged, F1): the
keyword's spelling, the priority cookie, native heading tags, the
`CLOSED:` timestamp, a timestamp's repeater, warning and time-range end,
properties the contract does not own (`:CLIENT:`, `:CATEGORY:`), and a
file's head comments. Each stays in place; none is sent.

**How local text stays in place.** An incoming body is aligned with the
old one, line by line, twice: by a longest common subsequence that
prefers early matches and by one that prefers late ones. A line's
**image** is its match when both alignments agree; where duplicate lines
leave a choice, it has none.

- A run of local text at a heading's log position is anchored to that
  heading. It goes after the heading's image and after the incoming
  planning line and property drawer that follow it, so Org still reads
  them as the heading's (review round 2, f06).
- Any other run is anchored to the body line before it, and goes right
  after that line's image. A run at the top stays at the top, so a Task's
  own LOGBOOK never blocks a write.
- A run whose anchor has no image is refused (`local-anchor-lost`).
- After writing, each run's heading chain (the headings above it) must be
  the image of its old chain; otherwise the write is refused
  (`local-anchor-lost`), never re-homed. This catches a heading above
  the run renamed or deleted, a heading come in between, and twin
  headings whose survivor is ambiguous. It also refuses a body that only
  moves a section with local text in it: under the two alignments the
  moved heading has two images. The review shows the clock data that
  would have moved.

An incoming body that holds local-only syntax, as Org would read it in
the node (a LOGBOOK, a clock, a note at a log position), is refused
(`body-local-syntax`): written, it would vanish from the body on the next
read. Inject checks its own output against the value; any field that
would read back otherwise is refused as `unrepresentable`, naming the
field.

## Heading levels

A body's headings are relative to the node. An incoming body's heading
with `k` stars is written `L + k` deep under a node at level `L`, so it
is always inside the node's subtree: never a sibling (D1). Org reads a
heading at level 15 or deeper as an inline task when `org-inlinetask` is
loaded, so a heading that would reach `:inline-level` (15) is refused
(`heading-too-deep`), in a file's text and in an incoming body. A heading
in a node's text at or above the node's own level means the text is not
one subtree (`not-a-subtree`).

A managed heading inside another node's text is refused for the outer
node (`nested-managed`); the inner one syncs on its own. Its drawer is
read as Org reads it: a broken property drawer is no drawer, and makes no
managed heading. Flagged, F5.

## Identity

Decision 1, closing D5. A node Techo creates has Org `ID` equal to its v7
node ID. A heading or file enrolled with another `ID` (Org's default is a
v4 UUID) keeps it and gains `TECHO_ID`, its node ID. The node's ID is
`TECHO_ID` when present, else `ID`; it must be a v7 UUID with the RFC
9562 variant in lower case (`id-not-v7`); no `ID` at all is `no-id`.
Links are never rewritten.

Enrolment adds the ID's line by one rule, a file's and a heading's
alike (M4b1). No `ID`, or a blank one: `ID` is the node's, the blank
line filled. A v7 `ID` in lower case is the node's, with no second line.
Any other `ID` stays, and `TECHO_ID` goes right after its line, in its
indentation, or into a blank `TECHO_ID` line there. A `TECHO_ID` that is
not blank, beside an `ID` that is not, is kept. A blank one beside a v7
`ID`, a blank `ID` or none is refused (`property-invalid`), and so is a
`TECHO_ID` with no `ID` to stand beside. A managed node that lacks the
ID's line gains it alone: no tags, content type or Contact block.

A file's own drawer is taken, every other line in it kept. Refused are a
drawer with a line Org does not read or with no end, and one with `ID` or
`TECHO_ID` given twice. So is one Org does not read as the node's
(`drawer-not-first`): a `:PROPERTIES:` line with only blank, comment,
keyword, planning or clock lines or closed drawers between it and its
place, or with a byte order mark or a CR in its way. One below prose or
another heading is the body's. A result that does not read as the node
is refused too. A heading whose text ends at its heading line, planning
line or drawer, with no newline, gains one; a file gains one only after a
comment that ends it.

So is a second drawer below the node's own, one below a drawer with no
end, and one below a stray `:END:` (M4b2): Org reads none of them, and
their `ID` would stay in the body.

The shell enrols so (M4b2). The node ID N is made once, into the text;
its record takes N, and the Org ID O as `:org-id`, from the text at the
first save. Enrolment asks the store before it makes an ID. A node here
that has O: the same N goes back, whatever O is, where no enrolled file
holds N. To another place than its record's own file it goes only when
that file, read now, has neither N nor O on an ID line; one that cannot
be read counts as having them, and one not there as gone. For a node held
for its IDs (below), its file's directory must be there too (M4b2b): one
absent or empty may be an unmounted drive, and the held text, perhaps
never sent, may come back. A node not held follows its file, renamed with
its directory. A record follows its text to another file
by the same rule: else both are blocked, as an ID in two files is, until
the copy's next save or enrolment finds the rule met. At
enrolment, and in a Task file's save, O stands once in one text: twice,
neither is taken. Refused, the original is
named. Another file that cannot be read never bars the original. The two
lines are judged at
each save that changed the text, and at enrolment:

| The text's pair | |
| --- | --- |
| N's record has this O | taken |
| N's record has another O, or none; or N's line, or O's, is gone | `identity-changed`: held |
| no record of N; O is a node here, not re-keyed as N | refused |
| no record of N; O is another node's Org ID | refused |
| none of these | taken; O kept in the first save's commit |

Held: Techo sends, makes and trashes nothing by itself, and writes no
server version into the text, until a save shows both lines again, or a
restore writes them. A lost `TECHO_ID` line goes back by enrolling again.
The missing list shows the node as `unmanaged`, its text here, and offers
no trash; its file or heading gone since, it is `deleted`. A file whose
whole drawer is gone is not held: it is "not sent".

A promoted TODO is enrolled by the same rule (M4b5): its Org ID stays on
its Task, `TECHO_ID` beside it, and is judged by the table before
anything is written and again before each step of the promotion. A TODO
that has a `TECHO_ID` already is refused: a promotion makes a new node.

Limits (M4b5), of a promotion:

- The link replaced by `[[id:O]]`, or deleted, before the Task's create is
  answered: the Note stops waiting, and its cut may be sent before the
  Task is made. The message that the Note "no longer holds the link" is
  then untrue for a link by O. Only the order is lost: the text is in the
  capture file.
- Plain TODOs refused since, with words and nothing written: one with a
  `:PROPERTIES:` drawer Org does not read (after a blank line, a comment,
  a `CLOCK:` line, a `LOGBOOK` drawer, a `#+key:` line, a second planning
  line or a first drawer, or with CRLF); one whose drawer has a second
  `:PROPERTIES:` line in it; one whose v7 `ID` stands again in its own
  subtree, even in an example block. Accepted since: a blank `ID` line,
  which is filled, and a v7 `ID` in upper case, kept as an Org ID.
- A v7 `ID` in upper case that is a node here in lower case is taken as an
  Org ID: the judge looks it up letter for letter, at an enrolment too.
- After an abandon while O's other owner is still here, the Note's wait
  says "it goes at t.org's next save", untrue until that owner is gone.
  Some drawer refusals reach the person raw (`drawer-invalid junk`,
  `property-invalid ID`).
- B3 is told after the commit that makes the record: a kill between the
  two, and it is never told.
- A promotion whose O another node took before either file was written
  is held, where it was once dropped by itself: an edit of the Note waits
  until the person abandons the promotion or forgets that node.
- Held for O with both files written, and the Task then taken out of the
  capture file and saved: the review says "nothing was written", though
  the Note holds the link. The intent keeps the text, and abandon writes
  it out; the review that the Task may be deleted shows once O is free.
- O is judged after the step's reads and before its sync, not in the
  transaction that makes the record. Nothing yields between them for a
  local file; for a remote one a timer could.

Limits (M4b2). A heading's two lines replaced by one new `ID`, saved, then
enrolled: a second node; the first is listed missing, and Techo never
trashes it by itself. A file so changed makes none: it stays held, enrolled
again or not, until both its lines are back. A file with CR LF line ends
or a byte order mark is refused at its save, not at its enrolment.

The ways out of a pair (M4b4):

- **Forget** is refused while the text does not say its node: in the file
  on disk, or in any buffer visiting it. N counts only in the node's own
  drawer, beside O; on another line, or in the drawer of a copy with
  another `ID` while O still stands, it does not. (O changed beside the
  only N still names the node, and may go.) Forgotten otherwise, nothing
  would say which node the text is. The words say to put both lines back;
  the save then sends the text. Where O is not in the text either, it may
  be another text: the words say to put the lines back only if it is the
  node's, and else to move it away, then forget.
- **Forget** is refused too for a file that cannot be read, or one held
  with its directory away. A node whose text is gone is forgotten, unless
  its O stands without N in another enrolled file, or its archive file, as
  saved or in a buffer. A blank text, as the buffer of a deleted file, is
  no node's text.
- **Enrol after a forget** takes the same N. The create meets the node
  that exists, and ends in the review `identity`, as a plain file's does.
- **Attach** (a heading) takes any pair the table above takes, O standing
  once in the file: one read, then at rest or in review.
- **The review `identity`** is answered by a new ID in the `TECHO_ID`
  line. O stays.
- **Purged elsewhere with an unsent edit:** kept here only; `techo-rekey`
  refuses a pair. To send it again: forget it, take the `TECHO_ID` line
  out, enrol, save. That makes one new node. An archived Task is moved
  back to its Task file after the forget, and enrolled there.
- **A copy** with both lines blocks both. Take the `TECHO_ID` line out of
  the copy, change its `ID`, save, enrol. A new `ID` alone leaves N twice.

Limits (M4b4). A pair not held whose directory is away is forgotten
unseen: had another program taken its `TECHO_ID` line out, enrolling it
later makes a second node. So does a file renamed outside Techo with its
`TECHO_ID` line lost: forgotten unseen under its old name, then enrolled
under the new one. An enrolled file that cannot be read is not searched
for a lost heading. A `TECHO_ID` line with no `ID` line beside it is
neither enrolled nor attached: the person puts the `ID` back. A copy with
both lines, beside an original that lost its `TECHO_ID` line, is forgotten
as the node; with the copy then deleted, enrolling the original makes a
second node; its text is kept. Where a file's own O was changed beside N
while O alone stands in another enrolled file, the words say to put both
lines back in that other file. That puts N in two files: both are blocked,
and nothing is sent. A pair forgotten with both lines there, its `TECHO_ID`
line lost after, then enrolled: a second node, for no record knows N; nothing
says so.

Limits (M4b2b), of an original whose directory is away:

- A mount point that has files of its own when unmounted, the original
  directly in it, reads as there: a copy takes the node, and the server
  the copy's text.
- A node not held, its drive away, still counts as moved: a copy saved
  then takes it, and an edit Techo never saw stays in the old file,
  unsent. Only a hold Techo has recorded tells "away" from "moved".
- A plain Note stopped for an edited `ID`: its record follows a copy with
  the old ID, and `techo-sync-resume` in the copy then sends the copy's
  text. The same with the directory there, and older than M4b2b.
- A held node whose own directory was renamed, or left empty by moving
  the file out, stays blocked until the old directory exists with
  something in it. The words say so, and the ways out.

A value written into text with another ID or
kind is refused (`identity-mismatch`), and a save that changed the kind,
the `ID` or the `TECHO_ID` against the agreed node is a local refusal
(`identity-changed`) that blocks the node. A re-key writes the same form:
`ID` O kept, `TECHO_ID: N` added, and its record names O as `:rekey-of`,
never as `:org-id` too (D1,
[incoming.md](incoming.md#purged-with-unsent-edits-re-key-or-keep-local)).

**Links resolve through Org (L5).** Built in M4b3. Each value of an `ID`
line goes into Org's own table by `org-id-add-location`, as its node's
record is made or its file changes: a first save, an arrival, an attach,
a promotion, a re-key, a rename, a refile, an archive, a move to the local
trash and back. Nothing else of Org's is touched: no entry is taken out,
and `org-id-extra-files` is the person's option; Org rescans the files its
table names without it. With `org-id-track-globally` nil nothing goes in.
An error there is logged and stops no save.

Just after a session's open, in short pieces (M5 slice G5), each live node
whose file is there goes in too, when
Org's table has no entry for it or one naming a file that is gone: a node
enrolled before M4b3, or one Emacs was killed before Org saved. An entry
naming a file that exists is never replaced: the file may have been
renamed while Emacs was closed. No file of a node is read, and each is
looked for once. An error is logged. A quit waits for the piece under
way. If the work fails midway, the next open puts in the rest.

Org's table is loaded only to put an ID in. What is lacking is judged on a
copy read for that alone: Org saves a loaded table when Emacs exits, over
what another Emacs saved since.

Nothing goes in, at a save or at the open, while the table's file has
text and Org loads no ID from it, as one cut short: Org would save this
session's few entries over it. Nor while Org has loaded an empty table and
another Emacs has saved IDs in the file since. Either is logged once a
session, and the file is not read again until its time or size changes. A
blank file, or the `nil` Org writes for an empty table, holds nothing to
lose.

A `TECHO_ID` cannot be found that way: Org searches the file for an `ID`
property, so registering N does nothing ([trap](traps.md)). While a
session is open, advice on `org-id-find` answers first, for a node ID
whose record has an Org ID beside it (enrolled so, or re-keyed), so
`[[id:N]]` from another client opens the file or heading. It looks for
the `TECHO_ID` line in a buffer visiting the record's file, unsaved or
narrowed too, else on disk, and returns what Org would. Of two entries
with N, it takes the one whose `ID` is the record's O, else the first. It comes before
Org's lookup, which on a miss scans every file it knows and rewrites its
table. Every other ID goes to Org, and so does one the lookup does not
find, or fails on.

The lookup only reads: one read of the record on the session's own
connection, which no transaction holds up, and the file. It opens no
session, and asks nothing of the scope's lock.

Limits (M4b3):

- With no session open, `[[id:N]]` is Org's "Cannot find entry";
  `[[id:O]]` opens.
- An exported HTML link reaches the right file but not the heading, by
  either ID, unless `org-html-prefer-user-labels` is on: then by O only.
  With no session open, exporting a file that holds `[[id:N]]` stops with
  "Unable to resolve link", unless `org-export-with-broken-links` is set.
- `org-lint` and completion of stored links ask `org-id-find-id-file`,
  which the lookup does not cover (A3).
- In a buffer narrowed away from the node, a followed link stops at the
  narrowing's edge, by either ID: Org does not widen.
- After a rename while Emacs was closed, `[[id:O]]` does not open until the
  file is saved in a session or an Org scan reaches it, whether or not the
  old name still exists. Nor does it, from another file, with
  `org-id-track-globally` nil.
- Org writes its table when Emacs exits and at each scan. With two Emacs
  sessions, the exit save of one can drop an entry the other saved since.
  That is Org's own behaviour; Techo loads Org's table only when it has an
  ID to add. And if another Emacs saves the table while a session's open
  is judging it, an entry of theirs naming a file that exists can be
  replaced by the record's own file. A table file made readable again by
  its mode alone is not looked at again until the session ends.
- A link by N whose large file the person declines to visit costs one full
  scan by Org: the lookup has failed, so Org's goes on.

The index maps both IDs to the node. An edge names the node ID: a member
of a link property is one, or `links-invalid`. A body's `id:` links make
no edge ([links](#links-and-the-parent)); one to an ID no node has is
shown as broken, never refused ("A link written in a body").
The pure functions take the index as an alist in their configuration
(`:index`). In the prototype, `TECHO_PARENT` can name a parent by its Org
`ID` through it; production refuses that ([links](#links-and-the-parent)).

## Tags

The [accepted tag design](tags.md) stands: one direct `TECHO_TAGS`
property, a JSON array, read as [org-tags.el](org-tags.el) reads it.
Native tags are not Techo tags. Three rules are this contract's (T2, T6):

- **A missing `TECHO_TAGS` on an existing node keeps the agreed tags,
  and is restored.** The value is `:keep`: no tag change is sent. The
  next write of the node (an incoming change, or the guarded metadata
  write the save queues) puts the line back with the agreed set, and the
  user is told: "TECHO_TAGS restored; to clear the tags, leave the value
  empty or write []". `org-entry-delete` is no longer a silent no-op.
- **An empty value clears**: `:TECHO_TAGS:` with nothing after it, which
  is what `org-entry-put` writes for "", reads as `[]` and sends a clear.
  Before this rule it read as malformed and blocked the node. Here the
  contract refines tags.md, whose malformed-JSON rule now excludes the
  empty value; the tag prototype `org-tags.el` still reads it invalid,
  and the production reader follows this contract.
- **`C-c C-q` on a node's own tags edits its Techo tags:** on a Task's or
  a Contact's own heading, and before a Note's, a Project's or a Journal's
  first one (F7, as T5 narrows it; the owner, 2026-12-27). On a heading
  inside a node it stays Org's, and so with a prefix argument;
  `M-x techo-set-tags` works anywhere in a node. The client's minor mode,
  `techo-mode`, remaps `org-set-tags-command` there to the tag editor:
  completion from the account's tags, the JSON written for the user. The
  remap does not catch `C-c C-c`, for Org calls that command by name: a
  function on `org-ctrl-c-ctrl-c-hook` does, on such a heading where Org
  would set tags, and on a node's own `TECHO_TAGS` line
  ([the table](one-note.md#the-tag-editor-m4a5)). Outside a managed node,
  and through `org-set-tags` or the agenda, native tags are set as always;
  on a managed heading they are local text. They are shown in a face that
  says so, `techo-local-tags`, an overlay on the tags alone (M4c4); only
  on a managed heading of a Task or Contact file, for a heading inside a
  Note is the Note's text.
  Org's tag searches see native tags only; `techo-tags-view` searches
  Techo tags: it reads the latest save's, sent or not. Native Org tags are
  in no record, so it cannot list them. Flagged, F7.

A tag line whose value did not change is never rewritten, so
`["a", "b"]` stays spelt as the user wrote it.

## Task status

Decision 5. The keyword maps to `status`:

| Keyword | `status` |
|---|---|
| a done keyword in the configured WONTDO set (default `CANCELLED`) | `WONTDO` |
| any other done keyword (`DONE`) | `DONE` |
| any other keyword (`TODO`, `NEXT`, `WAITING`), or none | `TODO` |

The keyword itself stays in the text. A save whose keyword maps to
another status queues a Task command: `done`, `wontdo` or `reopen`
([steps](#where-each-queue-step-comes-from)). `TODO` to `NEXT` is no
change. A replace leaves `status` and `closed` out, so it can never meet
`status_fixed` ("A Task": "Send them back as you read them, or leave them
out").

An incoming status is shown by the keyword: one that maps to it already
stays (`NEXT` stays for `TODO`, and a heading with no keyword stays
without one); otherwise the first not-done keyword, the first done
keyword not in the WONTDO set, or the first WONTDO keyword that is a done
keyword. A new Task Techo writes always gets that first keyword, so
`TODO` shows as `* TODO`. A status with no keyword to show it is refused
(`no-todo-keyword`, `no-done-keyword`, `no-wontdo-keyword`); the client's
setup adds `CANCELLED` to a capture file's `#+TODO:` line at enrolment,
with consent (F9).

**`closed`** (decision 6) is the server's time, kept in the store. Org's
`CLOSED:` timestamp is local text: an incoming status change never adds,
changes or removes it. A Task created already finished sends `closed`
(operations.md's create row): from its `CLOSED:` line in the local zone
when it has one, else the time of the save. That is the one place an Org
timestamp becomes a moment.

## Dates

`deadline` and `scheduled` are Whens ("Dates and times you set: a When"):
a date, a local time or a moment in UTC.

| Planning timestamp | When |
|---|---|
| `<2026-12-01 Tue>` | `2026-12-01` |
| `<2026-12-01 Tue 9:05>` | `2026-12-01T09:05` |
| `<2026-12-01 Tue 15:00-16:30 .+1d -2d>` | `2026-12-01T15:00`; the range end, repeater and warning are local text |
| an inactive `[…]`, a date range, an impossible date, an hour past 23, junk on the line, a key given twice | refused, `planning-unreadable` |
| a key in lower or mixed case: `deadline:`, `Scheduled:` | refused, `planning-unreadable`: Org's parser reads the line as the planning line but not its timestamp, and the agenda does not show it ([trap](traps.md)) |

The day name is not read; Org writes it from the date, and so does a
write (in English). A write replaces only the timestamp whose When
changed, keeping its repeater and warning, and its range end while it
has a time; it removes a timestamp the value no longer has, adds one at
the end of the line (or on a new line right after the heading), and
removes a line left empty. A planning line on a Contact is refused
(`planning-not-task`).

**Repeaters (F2).** The guide: "A time in a named zone, a repeat and a
range are not props: keep them in the body." A repeat is local text in
the planning line, not body: Org advances a repeating Task's date itself
when it is marked done, and that new date goes out as a plain
`deadline`. Nothing is lost on this device and nothing the server
refuses is sent; other devices see the next date, not the rule.

**Moments (F3).** Org has local times only. A moment is shown in the
planning line as the local time at the device's zone when it is written,
and kept whole in `TECHO_DEADLINE` or `TECHO_SCHEDULED` with the offset
used, minutes and sign included: `2026-12-01T23:30:15Z +0530` beside
`<2026-12-02 Wed 05:00>`. While the timestamp shows that time, the value
is the moment, read anywhere in any zone. When the user moves the
timestamp it becomes a local time, and the next write removes the stale
property. Seconds survive.

A Note's `at` is `TECHO_AT`, the When exactly as written; one that is
none of the three forms is refused (`when-invalid`).

## Contacts

The [accepted Contact design](org-format.md#contacts) stands: one heading
in `contacts.org`, the heading the full name, the body ordinary prose, a
folded block for the props. The block is a drawer, which Org folds:

```org
* Maya Chen
:PROPERTIES:
:ID: 019ae000-0000-7000-8000-000000000006
:TECHO_KIND: contact
:TECHO_TAGS: ["friends"]
:TECHO_CONTENT_TYPE: text/org
:END:
:TECHO_CONTACT:
{"name":{"components":[{"kind":"given","value":"Maya"}]},"emails":{"e1":{"address":"maya@example.com","pref":1}}}
:END:
Met at the fair.
```

- The block is a drawer Org reads at the node's log position: after the
  property drawer and any local text there. One later in the subtree, or
  one Org does not read as a drawer, is prose. It holds one JSON object,
  written as `json-serialize` writes it, on one line; a multi-line object
  is read. Not an object, or not JSON: `contact-invalid`. Members the
  client does not know stay in it ("send back what you do not know").
  Members are compared in any order, so the server's own order never
  rewrites the block.
  Production (M3d7) differs: one element per block line; a block
  Emacs cannot write back exactly is `contact-invalid`
  ([one-note.md](one-note.md#a-contact-pure-m3d7)). In the shell
  (M3d8) the server's own form of the props is acknowledged, not
  written over the block, and server props Emacs cannot write
  back hold the Contact
  ([one-note.md](one-note.md#contact-files-in-the-shell-m3d8)).
- No block on an existing Contact keeps the agreed props and is restored,
  as for tags. `{}` is a Contact with no details.
- The summary line (preferred email and phone above the prose) is display
  only: an overlay, never file text.

**Local checks** (`techo-body-contact-problems`) list what today's guide
refuses, only in members whose value differs from the agreed ones: what
the server sent, it took, and "a later Techo may accept what this one
refuses". An unknown member, an empty or blank string, an empty list or
map, a control character or line separator (a newline only in an
address's `full`), a map entry ID outside `[A-Za-z0-9_-]{1,255}`, an
entry missing its required member, a `pref` outside 1 to 100. A problem
blocks the save's dispatch with the problem shown; the props size is the
server's 413.

## A body that is not Org

Decision 7. Techo stores any content type; another client may make a
`text/markdown` Note. Emacs never converts it.

**Which types are Org** is the guide's reading rule (at the pin,
`4e3b902`, "A link written in a body"): "When you read, compare the type
before any `;`, without regard to case: `Text/Org; charset=utf-8` is
Org." Spaces at either end of that part are dropped too. Such a body is
Org prose, never a block, and its type stays as the server gave it.
Every other type is shown as below.

**What the user sees.** The node is in its usual place, with its title,
tags, parent and planning line as for any node. Its body is one source
block, read-only, its language from the content type's part before any
`;`, in lower case (`markdown`, `text`, `html`, `json`; anything else
`text`), escaped as Org escapes a source
block (`,* apples`), so no line inside is read as a heading or ends the
block:

```org
:PROPERTIES:
:ID: 019ae000-0000-7000-8000-000000000007
:TECHO_KIND: note
:TECHO_TAGS: []
:TECHO_CONTENT_TYPE: text/markdown
:END:
#+title: Shopping
#+begin_src markdown
,* apples
- pears
#+end_src
```

**What the user can do.** Rename it, change its tags, move it (its
parent), archive, trash, purge it, and on a Task change its keyword and
planning line: none of these touches the body. Clock it and take notes in
it: the LOGBOOK sits outside the block. Read and copy the body, and view
it in its own mode with `C-c '`.

**What the user cannot do.** Edit the body, or the content type. The
block is read-only text in the buffer. A body edited anyway
(`inhibit-read-only`, another editor) is never sent: the save asks for
`(refused read-only-body)` in place of a replace, the node shows
"read-only body edited: revert it", and that local refusal blocks the
node's later steps, as a refused step does (operations.md C), until the
block equals the agreed body again. An edited `TECHO_CONTENT_TYPE` is
`(refused content-type-changed)`, which blocks the node the same way: an
edit to `text/org` would send the escaped block as an Org body. A
deleted `TECHO_CONTENT_TYPE` line changes nothing: the agreed type is
kept, the block is read against it, and the next write restores the
line, as for `TECHO_TAGS`.

**What Emacs sends for it.** A replace must carry the whole content
("replace a node's content": "Send the whole content: title, body and
content_type"), so a title, tag or props change sends the agreed body and
content type exactly as the server last gave them, from the store, never
read back from the block. Task commands, moves and lifecycle commands send
no body. If another client changes the body meanwhile, our body did not
change, so the merge takes theirs. No backlink is read from such a body:
only Org's `id:` link is agreed.

**What Emacs sends for its own nodes.** `content_type` is `text/org`, and
`TECHO_CONTENT_TYPE: text/org` is written on every node, so that a
missing line can be told from an Org node. A base stored as an Org
variant (`Text/Org; charset=utf-8`) is replaced with the bare type,
and two spellings of the Org type are one type, no edit (production,
M3d2). Emacs never makes a node of
another type: a new node whose text says a type that is not Org is
refused (`content-type-changed`). On a node already sent, any other
string than the agreed one is an edit, an Org variant included. When
another client makes a node Org, its body
becomes an ordinary body. A value outside the guide's rule (1 to 255
printable ASCII characters, with a `/`) is refused
(`content-type-invalid`); a non-Org node whose body is not exactly one
source block is refused (`foreign-body-malformed`).

## Links and the parent

Decision 8, the Org half of D6, re-cut by the owner on 2026-12-16 and
2026-12-22 ([M3d](milestones.md#m3d-contacts-bodies-that-are-not-org-links)):
a link is made only on purpose ("A link written in a body": "Do not make
or remove `mentions`, `related` or `blocks` from what a body says").

- **`mentions`, `related` and `blocks`** from this node are
  `TECHO_MENTIONS`, `TECHO_RELATED` and `TECHO_BLOCKS`, JSON arrays of
  node IDs. A save asks for a link for each member added since the last
  save, and an unlink for each one removed, once each however often it
  is listed; at enrolment every member is new. The base for these steps
  is the last save whose steps were taken, not the agreed value: a save
  refused locally does not become it (pinned in M3d3 by
  `techo-queue-test-twin-a-head-adopted-from-another-client-gives-no-intents`
  and `techo-queue-test-edge-intents-are-the-saves-difference`).
  Production reads a member in either case, in lower case, and
  sends the links as steps since M3d4: a restored file holds no link
  line, its baseline takes that, and no unlink is asked; cancel
  drops a wish and keeps the line. A change to one is no content:
  it sends no replace. Missing or empty is no edge; the property is
  written only when the set is not empty (F6). A member that is not a v7
  ID, or that is the node's own ID (a node cannot link to itself), is
  refused (`links-invalid`).
- **The property is the person's list.** A link made or removed
  elsewhere is never written into it, and it is never merged. Such
  edges, and edges into the node, are shown from the store, never
  written into the file. The prototype's inject writes a link property
  only from a value that carries it; the shell never passes one from the
  feed (it passes none, or the file's own), so the properties are never
  written from elsewhere. The shell enforces that from M3d3 and M3d4,
  not the prototype.
- **A body's `id:` links make no link.** They are backlinks, worked out
  from the bodies held. `techo-body-links` reads them as Org's parser
  finds them with the body in a node, under a heading and its drawer:
  not in a source block or a comment, not in local text, not in a
  property of the node; in a drawer the body starts with, yes.
- **The parent** is `TECHO_PARENT`, a link or a bare ID, naming a node
  ID, in either case; anything else is `parent-invalid`, and no move is
  asked for. So is a parent's own Org ID (B6), unless it is a version 7 UUID, which
  reads as a node ID: name its `TECHO_ID`. A move
  comes from a change of this property. `techo-move` asks for a folder by
  title and changes that one line in the buffer; the save sends the move.
  `techo-copy-link` puts `[[id:N][Title]]` on the kill ring, N the Techo
  ID. An Org ID there is refused with words that give the node's Techo ID
  when it is held here, and the line is never changed by itself.
  `org-refile` changes only where a node is stored, as moving a Note's
  file does (org-format.md, "Project membership").
  Flagged, F4.

Limits (M4c2):

- A `TECHO_PARENT` holding an Org ID that is itself a version 7 UUID reads
  as a node ID. The save is held, `parent-not-held`, and nothing is sent;
  the words give the Techo ID. Written in another letter case than the
  node's own `ID` line, or with that line in upper case, the node is not
  recognised and the words are the plain ones; it is held all the same.
- Other commands that read such a node (`techo-set-tags`, for one) still
  give the bare rule, `parent-invalid`.
- `techo-move` offers what this device holds. A folder not synced here is
  not offered.
- A folder inside one whose trash is still waiting to be sent is offered
  by `techo-move`, though the folder itself is not: the server takes such
  a move.
- `techo-move` says "save the file to send the move" even where the save
  will be refused, for example while the node's create is not answered:
  the save's own words say why.
- A buffer made read-only during the prompt gets Emacs's own error;
  nothing is changed.
- An Org ID of a folder inside a trashed one: the words also name
  `techo-move`, which does not offer it; naming its Techo ID works.
- At enrolment a file whose drawer has only an `ID` line is judged with no
  node ID of its own, so an Org ID of a folder inside it is still advised;
  the save after it says "is itself or a folder inside it".
- A re-keyed node in the review `identity` still has no way out: a forget
  gives it no new ID, says so, and changes nothing. A new `TECHO_ID` would
  also need the old node's record to name it, in the same event as the
  file's write.

## Delete and archive

Decision 2, closing D3; the Org half of D4.

- **A killed heading or a deleted file** is missing locally. It is never
  trashed silently: the missing-nodes list shows it with one key to trash
  it, one to restore the local copy (sync.md, "Local removal").
- **What archives is the change, not the place** (D7, the owner,
  2026-12-23). A managed heading whose record is F's, found once in one
  of F's archive files and no longer in F, wishes an archive, judged at
  F's save; one whose record is an archive file's, found once back in F,
  wishes an unarchive. A heading that only sits in an archive file
  wishes nothing. `org-archive-hook` only marks where the heading went,
  so an undo before the save sends nothing. Moved back before its
  archive is sent, the wish is taken back.
- **F's archive files** are F's first `#+ARCHIVE:` line, which Org
  applies to the whole file, or `org-archive-location` (`%s_archive` by
  default), and each `ARCHIVE` property in F, as `org-all-archive-files` lists them, and F's
  `#+PROPERTY: ARCHIVE`, which that list leaves out. A location in F
  itself is none: it archives nothing. Where these do not show the
  target, the heading is missing, with words.
- **In both files, a heading is held,** with words: Org saves the archive
  file before it cuts the subtree from F, so until F's save the ID is on
  disk twice. Nothing is wished, and nothing of it is sent.
- **An archive file is read under F's context** (its `#+TODO:` and local
  drawers), never its own, whether or not it has keyword lines; its new
  level changes nothing. With F not here (an `x.org_archive` with no
  `x.org`), it is read under the context the record keeps, F's when it
  was last read; with neither it is refused, `archive-source-missing`.
  Its headings stay synced: an edit there is an edit, and the node stays
  archived. An incoming archive moves nothing: the node shows as
  archived where it is. A file node is archived with `techo-archive` and
  unarchived with `techo-unarchive`.
- **The `ARCHIVE_*` properties** Org's archive writes (`ARCHIVE_TIME`,
  `ARCHIVE_FILE`, `ARCHIVE_OLPATH`, `ARCHIVE_CATEGORY`, `ARCHIVE_TODO`,
  `ARCHIVE_ITAGS`) are local-only text (A4): never sent, kept in place.
  That is the node's own drawer, where Org writes them. In a heading
  inside the node's body, as `org-archive-to-archive-sibling` leaves
  one, they are body text, as every property there is.
- **The scan.** Since M3e0 (A3) slice 0i's scan prototype no longer
  skips `NAME.org_archive` as `not-org`: it lists and reads it as one
  more Org file, and `techo-lb-scan-skips-lock-backup-and-conflict-files`
  holds that. `techo-lb-archive-source` names `NAME.org` as its source,
  but nothing in the prototype reads it under `NAME.org`'s context,
  and an ID in both files is the prototype's identity conflict. The
  rules above are built pure in `techo-note.el` and `techo-sync.el`
  ([one-note.md](one-note.md#archive-pure-m3e6)), and
  [wired to Org's hook and to saves](one-note.md#archive-in-the-shell-m3e7)
  (M3e7). The production scan stays M5a's.
- **Org's own changes in an archive file** (M3e7) are no edit: blank
  lines at a body's end, and the spaces before a sub-heading's tags. In
  F every byte of a body counts, as before.
- **A keyword only the archive file knows** (M3e7) is never sent as
  title text: the node is held till the heading reads alike under both.
- **A trashed folder above a node (D4).** The node keeps its file or
  heading and stays writable: it is active ("Trashing a folder does not
  trash what is in it"). The buffer says "in the trash with Winter
  edition", and lists and completion hide it, as the guide asks. A move
  or create into the trashed folder is refused at the command
  (operations.md C).
- **An incoming trash** of a node with no local edits: F8, built in
  M2d1 ([one-note.md](one-note.md#the-local-trash)).

## Writing bytes

Closing L10 for what the client writes; the save itself is 0i's.

- **A managed file is UTF-8 with Unix line ends, no BOM and no NUL.**
  `techo-body-decode` refuses (`file-encoding`) a file starting with a
  BOM, one that is not valid UTF-8, one holding a NUL byte (Emacs visits
  it as binary), one whose every line ends in CR LF (Emacs reads it as
  DOS and rewrites it), and one with carriage returns and no line feed
  (Emacs reads it as old Mac). Enrolment converts such a file once, with
  consent. A carriage return inside a line is a character: Emacs reads a
  file with any LF-only line as Unix and keeps it, so a body holding
  `\r\n` round-trips exactly.
- **Inject never writes U+0000**: a title or body holding one is refused
  (`unrepresentable`), so it never makes such a file.
- **Inject's output always ends in a newline**, so `require-final-newline`
  adds nothing and the acknowledgment compares what was meant with what
  is on disk. `techo-body-encode` writes UTF-8, Unix, with a final
  newline. 0i's write puts exactly the target's UTF-8 bytes on disk and
  compares the node's decoded text before acknowledging
  ([local-boundary.md](local-boundary.md)).
- **A line whose value did not change is never rewritten.** Spelling,
  indentation and order survive a write; a new property takes its
  drawer's indentation and goes last.

## Prose merge

Decision 4, closing D10. `techo-body-merge` merges two edits of a body:

- **The unit is a line.** Bodies are normalised and split into lines;
  each side is matched to the base by a longest common subsequence.
- **The rule is diff3's.** A base line kept by both sides is stable. Each
  stretch between stable lines is a hunk: changed on one side, that
  side's lines win; changed alike on both, taken once; changed
  differently on both, a conflict. A one-sided insertion before a stable
  line is a hunk of its own, taken.
- **Overlapping** means not separated by a stable base line. Changes to
  adjacent lines overlap, and so do two insertions at the same place,
  unless they are the same.
- **It runs on projected bodies**, so local-only text is in neither
  input. Clock churn, logged notes and a moved repeater never make a
  conflict. The merged body is then injected into the local text, and its
  local runs keep their anchors as for any incoming body.
- **The undo record**, kept durable by the shell, holds the base,
  local and remote bodies, the merged result, the remote revision and the
  hunks taken from each side (`(local 3 4)`, `(remote 7 7)`). Undoing an
  automatic merge puts the local body back, marks the node for review
  against that remote revision, and sends nothing on its own. Slice 0i
  did not list this record; M2b adds it to the store.
- **A conflict** is a review `prose`, with the conflicting hunks. Taking the
  server's version writes over the node's text in the file, so the
  text it held is kept first, byte for byte, until the person drops it: a file node's whole
  file, a heading's subtree alone ([one-note.md](one-note.md#a-review-shown-and-the-texts-kept-at-takes-m4c1), M4c1).

## Where each queue step comes from

`techo-body-steps` compares the agreed value with the saved one and
returns the steps the save asks for, in this order. For the three link
properties the base is the last save whose steps were taken, not the
agreed value ([links](#links-and-the-parent)).

| In Org | Step (operations.md) |
|---|---|
| a new managed file or heading (capture, enrolment, promotion) | create |
| a change of title, body, tags, `at`, a planning timestamp, or the Contact block | the content slot: a replace |
| a change of `TECHO_PARENT` | move |
| a keyword that maps to another status | `done`, `wontdo` or `reopen` |
| a member added to or removed from `TECHO_MENTIONS`, `TECHO_RELATED` or `TECHO_BLOCKS` | a link or unlink per member, and no replace |
| an `id:` link added or removed in the body | the body's replace only: no link |
| a heading moved from F to F's archive file, or back, judged at F's save (D7); `techo-archive`, `techo-unarchive` for a file node | archive, unarchive |
| a killed heading or deleted file | none: missing, then the user's one-key trash |
| `techo-trash`, `techo-untrash`, `techo-purge` | trash, untrash, purge |
| a keyword change within one status, the priority, native tags, `CLOSED:`, a repeater, a LOGBOOK, a clock, a note, other properties, a props member the client does not know, `org-refile` | nothing |
| a missing `TECHO_TAGS`, `TECHO_CONTENT_TYPE` or Contact block | nothing sent; the line is restored |
| an edited `TECHO_KIND`, `ID` or `TECHO_ID` | refused at the save: `identity-changed` |
| an edited `TECHO_CONTENT_TYPE`, or a new node of another type | refused at the save: `content-type-changed` when the body is one source block, `foreign-body-malformed` with an Org body; nothing sent either way |
| an edited body that is not Org | refused at the save: `read-only-body` |

A local refusal asks for nothing else: it blocks the node until fixed.

**How the queue shows in a buffer.**

- Never as file text (R8): the header line and overlays, so a save writes
  the same bytes. The mode line counts nothing (left out, C6).
- A file node's header line: "Techo", its mark when it has a row, then
  `links N out, M in`, with "(incomplete)" while a replay is owed. The
  counts are of the lines `techo-links` shows out and in, not of text
  that links here. A header line the person had stays beside it.
- A Task's or a Contact's heading with a row has its mark in brackets
  after the text that shows, on a folded heading too. No row, no mark.
- A mark is the node's row in `techo-status`, in short. "! " before it
  means it needs you. The row's words show when the mouse is over a
  heading's mark.

| Family | Mark, for instance | Face |
|---|---|---|
| needs you | `! review: prose` (any review: its kind is said), `! refused: save`, `! held: title-too-long`, `! blocked: RULE`, `! stopped` | `techo-mark-act` |
| waits | `sending`, `waiting`, `newer version waits` | `techo-mark-wait` |
| kept here only | `kept here only` | `techo-mark-kept` |
| could not be worked out | none; the list says why | |

- All the phrases are in `techo-sync-mark-phrases`.
- One key, `C-c (`, or a click on the mark: `techo-status-here`. For a
  review it opens the review's view, else `techo-status` on the node's
  line. It runs no command. It goes by the node as it is now, not as the
  mark was drawn; if the node has no row any more it says so and opens
  nothing.
- Marks are drawn by one timer, soon after a save, a revert, a visit, or
  anything Techo writes. Drawing writes, sends and stores nothing.

**The status list (M4c3).** `M-x techo-status` lists every node here that
needs the person or waits. A row has the node, its file, its state, why,
and the command that ends it. It is worked out from the records and the
disk each time; nothing is stored, written or sent. That is of the list:
the first Techo command of a session opens the store, which recovers
unfinished writes and arms the lines timer, as `techo-missing` does. One
function gives a node's row, `techo-sync-status-of`; the marks (M4c4)
use the same row, through `techo-sync-status-of-file`, which reads a file
once for all its nodes.

Rows come in four families, and the cause decides which. A state of
"waits" is in "needs you" when what holds it now asks the person for
something. That can be so of `behind`, `rewrite`, `waiting` and
`local-trash`. The states of each family are those of
`techo-sync-status-states`:

| Family | State | Meaning |
|---|---|---|
| needs you | `write-held` | a write into its file is held by a buffer |
| | `promotion` | a TODO is being promoted out of it |
| | `two-files` | its ID is in two files, or twice in one |
| | `missing` | its file or heading is not there, or not managed; also when its file is gone and something else holds it, as a choice, an edit held for the trash, a stop or a refusal |
| | `id-changed` | its ID was edited, and its text is still in its file; cut from it since, the node is `missing` |
| | `context` | its heading reads otherwise for its file's settings |
| | `choice` | deleted on the server for good, with text never sent, its file still here |
| | `stopped` | the node is stopped; a stop for an edited ID or kind names no command till the ID or the kind is put back and saved; then the resume. A file that does not read as its node keeps the stop's own words and the resume |
| | `review` | in review |
| | `refused` | the server refused a step; the retry is named only when it would not refuse (`techo-sync--retry-problem`; a move's file changed on disk too) |
| | `limit` | a save past a limit, kept and not sent |
| | `orphaned` | its parent is lost |
| | `trash` | an edit held, the node in the server's trash |
| | `promoted` | waits for a promoted Task that needs you |
| | `blocked` | the server's change cannot be written into the file |
| | `links` | a link that does not go by itself |
| | `unexplained` | a step waits for a reason with no words of its own |
| | `tag-stopped` | a tag's rename or removal stopped |
| waits | `writing` | a write into its file is not finished |
| | `purge-waits` | a folder's purge waits |
| | `promoted-waits` | waits for a promoted Task's create |
| | `rewrite` | its file is to follow a tag's rename or removal first |
| | `behind` | a newer version, or a merge, is not written into its file yet |
| | `local-trash` | a move to or from the local trash waits |
| | `waiting` | its create or its move waits for its parent, or its move for an edit after one given up |
| | `no-rule` | a case the client has no rule for |
| | `sending` | a request is out, or due |
| | `links-wait` | a link that goes by itself |
| | `line` | its file is owed a drawer line |
| | `tag-under-way` | a tag's rename or removal under way |
| kept here only | `kept` | kept here and never sent, by the person's choice |
| could not be worked out | `unread` | an error stood in the way of its row |

A node has one row, for the first thing that bars it. What else stands
shows once that ends. A row's words may also name a command that is for
another place or a later time; the key offers those it can run at the node
now. The key `x` asks which command, always.
A review's row offers the view, then a command by the review's kind:
`techo-sync-resolve`; `techo-sync-forget` for `identity` and for a review
with no server version; none for `props-held`. The view asks the resolve
itself at each drawing (`techo-sync--resolve-refusals`), and names only the
keys it accepts.
The row is then worked out again, and one that changed is said and not
acted on. The command is called on the node by its ID, a Task's at its
heading, with its own checks and questions, as the command under way
(`this-command`), so its writes do not wait for the key. The key uses the buffer that
visits the file as it is. It never reads it again, so unsaved text stays.
It checks the node at the place, and for a tag's resume that the row's
command is the one it would take; else it runs nothing. An error in one
node's row is that row's words; the others stand. That holds for a tag's
command too.

`M-x techo-tags-view` lists the nodes synced on this machine that have a
tag, from the records, offline. A node never synced here is not listed,
and the view says so.

Limits (M4c3):

- A file enrolled but not synced yet, its save refused here, has no record,
  so no row. So has a synced Note whose text no longer reads as its node:
  the save is refused, the record keeps the save before. Both are told at
  the save, and are in the log.
- The disk is read for each node at each drawing.
- Cost: Notes are linear, 2,000 in 0.6 s. A list or a drawing reads each
  file once (M4c4), so Tasks are linear too, but in two states: Tasks held
  in a merge, and Tasks waiting on a tag change, cost more than linearly in
  one file (800 such Tasks, 7 to 10 seconds a drawing). 2,000 Tasks in one
  file took 1.7 s, not compiled. `techo-sync-status-of` alone still reads the file
  for its one node.
- A version the file cannot hold, as a status with no keyword for it, is
  known only from the last read of it: once the person mends the file, the
  row asks still, till a poll.
- A version in a state Techo does not know is in "waits": nothing here ends
  it, and its words ask for nothing.
- An orphaned move has no command: `techo-sync-cancel` refuses a node the
  server has. Saving another parent ends it.
- A row judged again compares its words too, so a change of words alone is
  told as a change.
- An edit its trash let go, sent again by a save: till it is answered the
  row still says it "goes at your next save", stands in "needs you" and
  offers the resume, though the edit is on its way. The words are the
  last hold's, kept. A resume then sends nothing (tried once).
- The rows of a `props-held` review, a cut merge, and a stop the server
  answered with a move or a 404 name commands the key does not offer:
  each is for another place or a later time. No test makes these rows;
  the review's sweep did.
- A review's row may offer `techo-sync-resolve` where the resolve refuses
  both sides: a server version the file cannot take, an anchor lost, a
  restore missed, a `TECHO_KIND` edited in review. The review's view, which
  the row offers first, asks the resolve, and shows only the keys that work
  and its way out. Asking it for every row parsed a Task file again for each
  review (100 Tasks in review: 2 s, compiled; measured, M4c5), so rows do not.
- `orphaned create` offers `techo-sync-cancel`, which refuses a create that
  was sent once, as one refused `invalid_parent` and tried again. The cancel
  says so, and names the forget. Its judgement is spread over the command,
  and the row's words name the cancel too.
- A review's take is offered by what the resolve judges. What holds the write
  after that is not asked: with a buffer's unsaved edits, or a hard link to
  the file, the view still offers `t`. The take is refused, the log says why,
  and the file and the review stay as they were; the record may be left a
  `:behind` note.
- `RET` in a list visits with `find-file`: with unsaved edits and a file
  changed on disk, Emacs asks its own question about rereading. The list's
  `x` never rereads.
- A stopped, missing, choice, writing or promotion row comes before a review
  that is still open. `M-x techo-sync-show-review` there still shows the
  review, its keys only those that work.

Limits (M4c4):

- A change Techo is not told of, a file changed outside Emacs or an edit
  not saved yet, shows at the next drawing.
- Native tags just typed, and a heading cut and put back later, have
  their face or mark from the next drawing.
- A drawing of 2,000 Tasks holds Emacs for one to two seconds. The next
  one waits ten times as long as the last took, and never more than 30
  seconds, so a mark in such a file may be late by some 20 seconds.
  Drawings take a tenth of the time at most while one takes up to 3
  seconds; a longer one is followed by the next after 30 seconds.
- A mark that cannot be worked out is left out, and logged once for the
  buffer.
- A node at rest under a trashed folder has no row, so no mark.
- With no session open there are no marks.
- `C-c (` is also RefTeX's `reftex-label`. With `reftex-mode` on in a
  Techo buffer, the one loaded last wins: Techo's if RefTeX was loaded
  before Techo, else RefTeX's.
- With the mode turned off while Org's column view is on, quitting the view
  leaves an empty header line (or the person's, indented) until the mode is
  turned on and off again.
- When the last Techo buffer is killed the pending timer fires once,
  draws nothing and is not armed again.
- Not checked: a graphical display and a real mouse click; Emacs other
  than 30.2.

## Named rules

Each refusal names its rule; `:detail` names the line or field.

| Rule | Raised by | When |
|---|---|---|
| `not-managed` | project | no drawer first in a file (only comments before it), none on a heading, or no `TECHO_KIND` |
| `kind-unknown`, `kind-misplaced` | project | `TECHO_KIND` is no kind, or a heading kind in a file or the reverse |
| `no-id`, `id-not-v7` | project | no `ID`; the node ID is not a lower-case v7 UUID |
| `drawer-invalid` | project | the node's own property drawer has no `:END:` before the next heading, or a line Org does not take in a property drawer |
| `property-invalid` | project | a contract key given twice in any case, or continued with `+` |
| `tags-invalid`, `links-invalid`, `parent-invalid` | project | a value the property cannot hold; a parent that is no node ID and that the index does not map |
| `links-invalid` | project | a link property that names the node itself ("A node cannot link to itself: `400`") |
| `content-type-invalid`, `foreign-body-malformed` | project | as [above](#a-body-that-is-not-org) |
| `contact-invalid` | project | the block is not one JSON object |
| `planning-unreadable`, `planning-not-task`, `when-invalid` | project | as in [dates](#dates) |
| `title-twice` | project | a file's text holds two `#+title:` keywords |
| `body-has-title` | project, inject | a heading node's text holds a `#+title:`, where it would be the file's title; or an incoming body of any node holds one |
| `nested-managed` | project, inject | a managed heading inside the node's text |
| `not-a-subtree`, `heading-too-deep` | project, inject | as in [heading levels](#heading-levels) |
| `body-local-syntax` | inject | an incoming body holds local-only syntax, as Org would read it in the node |
| `local-anchor-lost` | inject | a run of local text whose anchor has no image, or whose heading chain would change ([above](#local-only-text)) |
| `identity-mismatch` | inject | the value's ID, Org ID or kind is not the text's |
| `no-todo-keyword`, `no-done-keyword`, `no-wontdo-keyword` | inject | no keyword shows the status |
| `unrepresentable` | inject | the written text would read back otherwise: a title with a line break, a title or body with U+0000, a heading title Org would read as tags or a keyword, a body that would join a block; `:detail` names the field |
| `identity-changed`, `content-type-changed`, `read-only-body` | steps | a save that edited the node's identity or content type, or a body that is not Org |
| `file-encoding` | decode | a BOM, invalid UTF-8, a NUL byte, CR LF on every line, or CRs with no LF |

A refusal on project or steps blocks that node's dispatch and shows the
rule; the saved file and other nodes go on. A refusal on inject keeps
the file and puts the incoming change in review.

`techo-body-precheck` adds note-upload.md's local pre-checks a value can
show: a non-v7 ID, U+0000 in the title or body, a title over 1,000
characters, a body over 1,048,576 bytes of UTF-8.

## Executable verification

```sh
scripts/guix-env sh -c 'make check-prototypes'        # includes the ERT file below
scripts/guix-env python3 -B .plans/check-body-contract-mutations.py
```

[check-body-contract.el](check-body-contract.el) holds 84 ERT
specifications on [body-contract.el](body-contract.el):

- **Per kind**, the exact value and residue of a Note, a Task, a Contact,
  a Project and a Journal; a new node of each kind, a new TODO Task with
  its keyword.
- **The two laws** on every normal fixture and on a change of every field
  of every kind; odd spellings and indentation kept byte for byte.
- **The review's hostile bodies**, thirty-four incoming bodies:
  top-level headings, a planning line or a property drawer as the first
  line, a LOGBOOK, an unterminated one, a clock line and one that only
  looks like one, logged notes at and away from a log position, a managed
  heading, a `#+title:`, local syntax inside a verbatim block, a quote
  block, a LaTeX environment and another drawer, a heading inside an
  unterminated block, a lone `:END:`, `*bold*`, an empty body, blank
  lines, CR LF, no final newline, U+0000, a heading too deep, a Contact
  block. Each round-trips or is refused by the named rule.
- **Heading levels**: relative at three levels, demoted in a shared file,
  with the second Task's text untouched and Org reading the same tree;
  the D1 escape, shown on Org itself.
- **Local-only text in every position**, as Org reads it: drawers, clocks
  of both forms, every default note heading, a note past a blank line, a
  state note with no keyword, notes then an item that is no note, export,
  comment and verse blocks, a LaTeX environment, a drawer in a drawer, a
  broken sub-heading drawer. An incoming body that adds, edits and
  deletes around it; twin headings, a renamed heading above, a heading
  come in between, a moved section, a lost anchor, local text that would
  land in a block; a sub-heading's incoming planning line and drawer
  written before its LOGBOOK.
- **Every named rule**, both ID cases, an edited identity, the parent by
  node ID and through the index, tags missing, empty, malformed and
  native, the keyword table and the keyword kept or chosen, planning
  lines read and written, keys in any case, moments at offsets east and
  west with minutes, Whens, `at`, the Markdown Note and a plain-text Task,
  which types are Org by the guide's reading rule (an Org variant kept
  as written, a parameter on a type that is not), a missing or edited
  content type, props in any order and members the
  client does not know, the Contact block and its checks, the three link
  properties (upper case and the node's own ID refused, kept by an
  inject not given them) and their link and unlink steps, once per
  member, a body's `id:` links (in a
  leading drawer too) read for backlinks and making no step, the steps
  from Org edits, the merge (separate, adjacent,
  same, one side, an insertion before a stable line, and on projected
  bodies with clock churn), the byte rules and the pre-checks.
- **Agreement with Org**: on every fixture and twenty-four variants, what
  the prototype reads equals what Org 9.7.11 reads: the `ID`, the title,
  the keyword, native tags, `DEADLINE` and `SCHEDULED` by `org-entry-get`
  and by the planning element, and the lines that start a LOGBOOK or a
  clock.
- **A seeded fuzz**, Org's parser the oracle: 150 random bodies, where
  every line Org reads as a clock or LOGBOOK is local and every local
  line is one or a note item, and law 2 holds; then 100 incoming bodies
  written into a node with local text under two headings, where the same
  holds of the written text, no heading escapes the node, and the local
  text is unchanged. It runs in about a second.

**Each specification was watched failing.** The mutation run fails when a
named specification is failed by no mutant, and fails on a kill by an
error rather than an assertion; it passes. The [mutation
record](body-contract-mutations.md) lists each mutant's first failing
specifications: 163 mutants: 163 killed, 0 survived. They are logic
mutants written from the contract by the author of the specifications,
each run against the whole suite; ten of them are the blind set's,
below. Running them this round found six gaps, each closed with a case
that kills its mutant (notes after another drawer, a lower-case `:end:`,
a lost anchor with no heading above it, the exact placement of a run, a
heading removed above a kept anchor, a run under a second sibling); two
kills by an error, which the specification now turns into failed
assertions; and two redundant forms, removed.

**The blind set.** Before this round, a reviewer wrote twelve mutants of the
first prototype without reading the specifications; all 12 survived its
56 specifications, and a read-only review found 5 serious and 11 lesser
defects behind them, each with a script. Each script reproduced here but
one (f03, whose run of Org stores no note in batch); its pattern is a
specification now. This round rebuilt
what is local text on Org's own parser and fixed each defect. Of the 12,
ten are in the run above, adapted where the code moved: B1 to B10, B8
now mutating the case rule, which is what refuses a mixed-case duplicate
key. B11 (an export block parsed) and B12 (a note going on past a blank
line) mutated line rules that no longer exist, since Org's parser now
decides what a block or an item is. Their specifications stay: an
export, comment or verse block's lines are prose, and a note goes on past
a blank line (which the first prototype failed). Of this round's 75
specifications, 19 fail on the first prototype; the rest held there and
are failed by their mutants. On the reviewer's own fuzz
corpus (the same seed: 2,717 texts read, 3,149 written) the prototype
and Org's parser disagree on no line; the reviewer's helper still counts
11, each a line inside a local element that merely starts with
`:LOGBOOK:` or `CLOCK:`.

`checkdoc` finds nothing in the prototype, and it byte-compiles with no
warning.

## Open

- **Handed to 0i:** the save policy that writes inject's output (coding,
  final newline, the acknowledgment by bytes), which 0i built. 0i did not
  take the rest (local-boundary.md, "Not done here"); each now has a
  slice in [milestones.md](milestones.md): archive files and
  `org-archive-hook`'s mark (M3e6, M3e7), `org-id` registration and the
  `TECHO_ID` lookup hook (built, M4b3), the guarded metadata write that restores
  `TECHO_TAGS`, `TECHO_CONTENT_TYPE` and a Contact block (M4a), the
  read-only source block (M3d), the marks in the buffer (built, M4c4).
- **0h** ([incoming.md](incoming.md#applying-a-node), [bootstrap.md](bootstrap.md#two-ways-in)): fetching trashed folders above a node (I8); an incoming
  edge another client made, kept in the store and never written into a
  property; the feed's content type change.
- **The production code:** `C-c C-q`'s remap and the tag editor (M4a),
  the merge's
  undo record and its UI (M2b), and a finished Task's `closed` from its
  `CLOSED:` line at create, which the prototype does not compute (built
  in M3c4). The
  merge and the anchors here are a prototype; production should use
  Myers' diff with a size bound, since this LCS is quadratic, and parse
  each text with Org once, not per check. Production's anchors do
  since M3c8d (2026-12-21); its merge keeps the line table and a
  cell bound, and could share the matcher with the same results.
- **Decided by the owner, 2026-12-20** (M3c's C2). Built for file
  nodes in M3c1: a `clocktable` dynamic block is local text; the
  drawer `org-log-into-drawer` or `org-clock-into-drawer` names,
  and a node's own `LOG_INTO_DRAWER` or `CLOCK_INTO_DRAWER`, are
  local like `LOGBOOK`; notes under the person's
  `org-log-note-headings` are local. Built in M3c2:
  `org-odd-levels-only` counts stars, not levels; Org's inline
  tasks stay refused; the file's own `#+PROPERTY:` lines and
  file-level drawer name local drawers for every node in it, as
  the file's `#+TODO:` lines name its keywords, and a property
  on a heading above the node is not read (the review, M3c2:
  in a Task file that line is how the setting is usually made).
- **The tag prototype** `org-tags.el` reads an empty `TECHO_TAGS` value as
  invalid; this contract reads it as `[]`. The prototype is left as it
  is (accepted); production follows the contract.

## Decisions flagged for the owner

**Decided 2026-12-02: the owner took every recommendation, F1 to F10.**
Each is built as recommended.

| # | Choice | Recommendation, built | The alternative |
|---|---|---|---|
| F1 | Org metadata with no server field: the priority cookie, native heading tags, unowned properties | Local text: other clients see a clean title, nothing is lost on this device | Carry the priority and native tags in the title: every client sees them, as literal text |
| F2 | Repeaters, warnings and time ranges | Local text in the planning line; the next date is sent | Also copy the planning line into the body, as the guide suggests: other Org clients see the rule; two copies of each date to keep equal, and echo writes |
| F3 | Moments in a planning line | Local time at write, the moment kept whole in `TECHO_DEADLINE`; a user edit makes it a local time | Show it in UTC: exact, but the agenda shows the wrong hour |
| F4 | What `org-refile` means | Location only; a move is a `TECHO_PARENT` change | Refiling into a Project's file sets the parent: location becomes membership, though a Project's file body is its description |
| F5 | A managed heading inside another node's text | Refused for the outer node | Kept as text like local-only text, so both sync; costs a rule for incoming text placed after it |
| F6 | Missing `TECHO_MENTIONS` (since M3d0), `TECHO_RELATED`, `TECHO_BLOCKS` | No edges; written only when not empty | Tags' rule: always written, a missing line restored |
| F7 | `C-c C-q` in a managed node | Remapped to the Techo tag editor on a node's own heading and before a file's first one; Org's on a heading inside a node (T5, 2026-12-27); native tags stay local | Native as always, with a warning when a managed node's native tags change |
| F8 | An incoming trash of a node with no local edits | Move its text, with its local-only text, out of the managed file into a local trash file beside it, so the agenda stops showing it; an untrash moves it back | Leave it in place, marked trashed: simpler, but the agenda shows a trashed Task's deadline |
| F9 | A status with no keyword to show it | Add `CANCELLED` to the capture file's `#+TODO:` at enrolment, with consent | Refuse every incoming `WONTDO` until the user configures one |
| F10 | `TECHO_CONTENT_TYPE` on every node | Always written, `text/org` included, so a deleted line is told from an Org node and restored | Written only for another type, and a missing line judged against the store's agreed type alone: a cleaner drawer, but the text no longer says what it is |

## Questions for the guide

Where the guide is silent; each is in the slice's report to the owner.
The client is correct either way on each.

**What the build at `f0122af` does** (the server's own probe on its
routes, 2026-12-02; a fact about that build, not a promise): 1, 2, 4, 6
and 7 are as the sentence says. On 3, an upper-case id is the same node
as its lower-case form, and answers are lower case; in a `parent` this
was read from source, not probed. On 5, a parameter is simply kept as
part of the stored string; Techo never parses a content type.

**The guide says all seven since Techo `453cf48`** (2026-12-02), so they
are contract: a title and a body are "kept as sent", a body may be empty,
upper and lower case name the same node, a content type's parameter "is
kept as part of the string", a replace leaving a field out is a `400`,
and a When has hours 00 to 23 and minutes and seconds 00 to 59. The one
gap left then, id case beyond the `id` row, is closed at the pin,
`4e3b902` (since `76314ad`): "Upper case and lower case are the same node
wherever an id is sent: in a path, as a `parent`, as a link's target."
The client sends lower case only, so it was right either way. The
questions stay below as they were asked.

1. **Bodies byte for byte.** Add: "A body is stored as sent, byte for
   byte: `\r\n`, a lone `\r`, and a final newline or its absence are
   kept." The client writes a body's CRs into Org as characters and
   compares bytes. Today it assumes byte for byte ("Techo never reads
   it"); if a server changed line ends, the client would take the
   server's form as the base and send the file's form again on each save.
2. **Titles.** Add: "A title may hold any character but U+0000, line
   breaks and leading or trailing spaces included; Techo stores it as
   sent, with no Unicode normalisation." Org cannot show a line break in
   a title or keep its edge spaces. Today the client refuses an incoming
   title with a line break (review) and trims edge blanks, sending the
   trimmed title with its next content write.
3. **ID case.** Add: "An id is lower case; an upper-case UUID is a
   `400`" (or "is the same node as its lower-case form"). The client
   writes lower case and refuses an upper-case node ID locally, so it
   never sends one; it cannot tell whether a server would.
4. **Times in a When.** Add: "Hours are 00 to 23 and seconds 00 to 59;
   `24:00` and a leap second are a `400`." The guide says only "a real
   date". The client never sends either and refuses both when read from
   Org.
5. **Content type parameters.** Answered at the pin, `4e3b902` ("A link
   written in a body"): "Write the bare type: `text/org` for Org,
   `text/markdown` for Markdown, with no parameter. … When you read,
   compare the type before any `;`, without regard to case:
   `Text/Org; charset=utf-8` is Org." The pure core reads so since M3d1
   (`techo-body-org-type-p`, production's `techo-note-org-type-p`); it
   compared the string exactly before. The shell refuses every type but
   exactly `text/org`, as before, until M3d2.
6. **A replace's required fields.** Add: "A replace must send `title`,
   `body` and `content_type`; leaving one out is a `400`." The guide says
   to send the whole content, but not whether a missing body is refused
   or kept. The client sends the agreed body for a non-Org node's title
   or tag change, which is right either way.
7. **An empty body.** Add: "A body may be empty." The client sends `""`
   for a Task with no prose; the guide says only "Text, up to 1 MiB".
