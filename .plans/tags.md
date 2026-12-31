# Tags in the Emacs client

Status: **accepted** by the owner on 2026-11-28. The server contract is
implemented. In production since M4a1 (2026-12-27): the property, tags
as sets, the acknowledgment, the feed's `tags` items, the classifier, the
preview and rules 1 to 5 ([one-note.md](one-note.md#the-tag-core-m4a1)); since
M4a3 the hold of a refused word, its mark and its strip
([one-note.md](one-note.md#a-refused-word-m4a3)); since M4a4 the ask for a word's
stored form and the account's tags ([one-note.md](one-note.md#asking-the-server-m4a4));
since M4a5 the tag editor and its keys ([one-note.md](one-note.md#the-tag-editor-m4a5));
since M4a6 [the bulk command's pure core](#the-core-in-elisp-m4a6), and since M4a7
[its commands and its calls](#the-command-in-the-shell-m4a7); since M4a8 [the rewrite of
the saves here](#the-rewrite-m4a8). Creation, upload,
incoming, bootstrap and pure reconciliation now cover tags within the
[recorded model bounds](tag-verification.md). The [Org boundary and persistence
probes](org-tag-boundary.md) are checked; full Unicode normalization parity
does not hold on the measured runtimes. Earlier results retain their original,
narrower bounds.

Slice 0g of [M0](m0.md), 2026-12-02, corrects three parts. Each is marked
**proposed** where it stands, and the accepted text it refines says so:
[proven, refused, unproven](#proven-refused-unproven) and the U+FE0F strip
(B3's tag half); [when a tag difference goes to
review](#when-a-tag-difference-goes-to-review) (T1); [the bulk
command](#the-bulk-command) (T4), which replaces the account-wide workflow
first proposed here, before the feed. Its [product choices](#product-choices)
G1 to G5 and its [questions for the guide](#questions-for-the-guide) follow
the bulk command.

Server snapshot read: `8db1085` on `slice-7a-tags`, with a clean working tree
(historical: that commit is on no branch now). The normalization probe was
rerun at the server pin, `4e3b902`, on 2026-12-27 (before it at `99c8f03` on 2026-12-26, at `913a884` on 2026-12-25, at `4891289` on 2026-12-23, at `99b1b40` on 2026-12-22, at `d05caf1` on 2026-12-19, at `3a37dba` on 2026-12-18, at `da5e736` on 2026-12-17, at `c2e63f0` on 2026-12-16, at `aab486a` on 2026-12-15, at `fc17c17`
on 2026-12-14, at `4b829a3` on 2026-12-13, at `748a236` on 2026-12-06, and at `6c2d7a1`
on 2026-12-04, slice M1r1, and at `453cf48` on 2026-12-02). The server's
`chars.sls` there is byte for byte that at `eec26de`, where it ran on
2026-11-30. Its `tags.sls` gained one function in the server's slice 12
(`9066a81`): `parse-normalise-body`, the normalise route's body, which
calls `normalise-tag`; `normalise-tag` and all it calls are unchanged
(`git diff 6c2d7a1 748a236`), and the probe's record differs from
`6c2d7a1`'s only in the revision and that file's hash; the record at
`4b829a3`, and those at `fc17c17`, `aab486a`, `c2e63f0`, `da5e736`, `3a37dba`, `d05caf1`, `99b1b40`, `4891289`, `913a884`, `99c8f03` and `4e3b902`, differ from `748a236`'s only in the
revision. Server
citations below are at the pin, and are what this build does; the contract
is the guide, `docs/api.md`, cited by section.

Read with [Org format](org-format.md), [sync](sync.md),
[creation](note-create.md), [upload](note-upload.md),
[incoming](incoming.md) and [bootstrap](bootstrap.md).

## Accepted decisions

| Question | Decision |
|---|---|
| Where node tags live in Org | One direct `TECHO_TAGS` property, a JSON array, for every kind |
| Concurrent changes to tags | Merge additions and removals by canonical tag name; review a result over the server cap |
| Account-wide commands | A separate durable operation, with repeated server steps and ordinary per-node reconciliation |

The node format and node sync came first, then the account-wide commands (M4a).

## What the local Org probe established

Emacs 30.2 with Org 9.7.11, using ordinary heading text and
`org-get-tags` with LOCAL set:

| Text in a heading | Parsed direct tags |
|---|---|
| `:work:` | `work` |
| `:home-life:` | none; the text remains part of the heading title |
| `:c++:` | none; the text remains part of the heading title |
| `:a/b:` | none; the text remains part of the heading title |
| `:a:b:` | two tags, `a` and `b` |
| `:日本:` | `日本` |
| `:❤:` | none; the text remains part of the heading title |

The server can store every name in this table as one tag, including `a:b`.
A JSON array in a direct property round-tripped `home-life`, `c++`, `a:b`,
`日本` and `❤` without changes. A child heading had no direct property;
an inherited property lookup returned its parent's value. The probe is
[probe-tag-format.el](probe-tag-format.el); it prints observations and is not
a client implementation or a regression suite.

This evidence favours one lossless representation. It avoids moving a tag
between two storage locations when the server folds a space into a hyphen.

## Org representation

Store the property in the existing file-level drawer for a Note, Project or
Journal, and in the managed heading's own drawer for a Task or Contact:

```org
:PROPERTIES:
:ID: 019ae000-0000-7000-8000-000000000001
:TECHO_KIND: note
:TECHO_TAGS: ["c++","home-life","日本"]
:END:
#+title: Study
```

- The property's value is one JSON array of strings, not a colon-separated
  list. Use a JSON writer, never string interpolation, for quoting. On the
  probed Emacs, `json-serialize` returns UTF-8 bytes in a unibyte string;
  decode them before inserting into the multibyte Org buffer. Direct insertion
  corrupted the Unicode fixture and its next JSON parse failed. The probe
  includes both file-level and heading properties with the corrected boundary.
- Read only the node's direct property. Never inherit a parent heading's
  property, native heading tags, `FILETAGS` or the Techo parent's tags.
- Native Org tags are not the source of the server's `tags` member. Keep
  them intact when applying incoming Techo metadata. Their broader transport
  in the Org body belongs to the body serializer's design.
- The tag editor works on a list, with completion from the account's tags as last
  read and those of the nodes held here (T4). Users
  need not edit JSON. Editing the property by hand remains possible offline.
- Enrolment writes no `TECHO_TAGS` line: a new node without one has no tags, and
  none is put into every file (T1). Imported server nodes store the canonical
  array returned by the server. `[]` explicitly clears the set.
- A missing property on an existing managed node means keep its agreed tags,
  not clear them. If no agreed tags are known, omit the field on a replace
  and obtain the current node before claiming full agreement. Index this
  distinction durably: unknown tags and known-empty tags are different.
- Malformed JSON, a non-array, a non-string member, duplicate properties or
  property continuation forms block this node's dispatch with a local error.
  Preserve the saved file and queued attempt; other nodes continue syncing.
- Extract this metadata separately from prose. A tag-only edit must not
  become a prose conflict just because the Org property line changed.

Promotion copies a TODO's direct `TECHO_TAGS` property into the new Task.
Missing means the new Task has no server tags. Preserve native heading tags
as the existing extraction probe does. Do not copy tags from the source
Note or ancestors. Importing native labels as server tags, if offered, is
an explicit action at enrollment, not an automatic inheritance rule.

## Canonical identity and acknowledgments

The server's tag rule is NFKC, lowercase, NFKC again, the specified dashes
to `-`, trim spaces, collapse interior spaces to `-`, then validate. It
returns a sorted, duplicate-free set. Do not use case folding, generic
whitespace splitting or Org's tag grammar as substitutes.

Keep both the exact submitted value and the expected canonical set in an
attempt. Model them separately. The client normalizer remains unverified until
cross-runtime probes agree with the server's pure tag library, including
contextual lowercasing and Unicode-version differences. A normalization
preview cannot silently discard or rewrite a refused character.

The [cross-runtime probe](org-tag-boundary.md#normalization-compatibility)
finds both acceptance and spelling differences. The prototype therefore proves
only new ASCII words, using rules independent of a buffer's case table.
Unproven non-ASCII words stay `unverified`, not refused. An exact canonical
word from an agreed server representation is reusable without folding. This
keeps the recovery rule below conservative while permitting Unicode input.
Slice 0g sharpens this into [three classes](#proven-refused-unproven).

A matching successful response is authoritative: record its returned node,
including tags and revision, as the base. If normalization changes the local
spelling, prepare a guarded metadata write using the incoming-write protocol.
A list that differs from the server's in order alone, or types a tag twice, is
left as typed ([body-contract.md](body-contract.md#tags); T2).
Persist the submitted-local/accepted-remote correspondence with that base
so an unchanged local spelling does not queue an echo upload before the file
write. Recheck the latest local generation and unsaved buffer before writing;
a newer edit survives and is compared with the new base. Retire the
correspondence when the file is canonical or a new local value supersedes it.

A recovery GET has no attribution to the earlier request. Adopt it only when
the full intended state agrees under a verified comparison. If normalization
equivalence cannot be established, preserve both versions for review. Do not
infer success from matching prose alone or rewrite a frozen request on retry.

## Reconciliation

Use three sets with exact canonical names: agreed base B, saved local L and
current remote R. Reordering or repeated equivalent tags is not an edit.
Unchanged tags on one side take the other side's set. Equal results agree.
Combine an independent prose edit with a remote tag change.

The per-name merge removes a base name removed by either side and
keeps additions from either side:

`M = (B - ((B - L) union (B - R))) union (L - B) union (R - B)`

Membership has no third value, so this rule resolves every per-name choice.
It cannot recover intent: two devices renaming `work` to different names
produce both new names. An add and later remove that return to the base set
carry no observable intent either. These are accepted consequences of the
per-name policy; this representation cannot detect them as intent conflicts.

Never truncate a merged set. A result above 50 requires review. Validate the
whole outgoing result and use the reviewed remote revision for its PUT. A
new 412 starts reconciliation again and preserves the accepted local result.

Local tags the client cannot fold no longer review by themselves: slice
0g's [rule](#when-a-tag-difference-goes-to-review) says when they can.

## Node machine amendments

| Machine | Change to data, guards and effects |
|---|---|
| Create | Add tags to the frozen payload and established base. Model normalization of a successful response. Compare tags during occupied-ID recovery. A tag edit while creating remains pending after establishment. |
| Upload | Replace the text-only abstraction with content that includes tags and their known/unknown state. Freeze tag values and field presence. A tag-only save is pending. Acknowledging A leaves a later tag edit B pending. |
| Incoming | Take current tags from the feed item's `node` head ([feed contract](feed-contract.md)); a tag change alone needs no node read. Include tags in durable prepared writes, disk comparisons, the base and review inputs. A metadata-only target still advances the base revision. |
| Bootstrap | Include tags in downloaded full nodes and concurrent changes during cursor catch-up. No new discovery phase. |
| Save recovery | Recover the property and its known/unknown state after file-save/SQLite interruption. Preserve the old base, frozen attempt and accepted normalization correspondence. |
| Promotion | Freeze the direct property with the Task subtree before either save. Repeated recovery publishes one create with the same tags. |

These changes do not require a new transport phase for ordinary node edits.
Local validation and canonical-file-write obligations need explicit guards
and durable data. Existing transport states alone do not prove those effects.

Bulk tag changes bump node revisions and write `tags` change records but no
content snapshot. Their current tags arrive in the change feed's `node` head
([feed contract](feed-contract.md)), so a tag change alone needs no node read.
Do not read `/revisions/{revision}` for one: it can return 404. Keep the complete
agreed representation locally. Restoring a historical snapshot can reintroduce
old tags; the client must display the restored tags, not reapply an earlier
rename as a permanent rule.

## Proven, refused, unproven

Status: **accepted**, slice 0g, 2026-12-02. It refines [canonical
identity](#canonical-identity-and-acknowledgments).

Each raw word of a tag set is one of three, judged in this order
(`techo-tag-classify` in [tag-normalize.el](tag-normalize.el)):

1. **Proven:** the client knows its stored form. It equals a stored tag the
   client holds from the server: in the node's base or remote head, or in
   any node head of the account (the feed's `node.tags`, `GET /v1/tags`).
   Techo stores a stored tag as itself: the guide says so at the pin
   ("Tags": "A stored tag, sent again, is stored as it is."), this build's
   source says so (`tags.sls:30-32`), and the probe finds every stored form
   in its corpus folds to itself. Or it is ASCII and the restricted preview folds it, or
   an acknowledgment from our own write's answer maps it (both accepted).
2. **Provably refused:** it holds a character from the server's lists,
   which its source writes out code point by code point: a control
   character (U+0000 to U+001F, U+007F to U+009F), a line or paragraph
   separator, a noncharacter, one of 4,196 invisible characters or a
   private-use character (`chars.sls:26-38`, `65-98`, `100-107`). Or it is
   empty or only the server's 17 spaces (`chars.sls:53-63`), over 256
   characters as typed, or ASCII whose stored form is over 64. Folding maps
   each listed character to itself, or to another listed one (U+3164 and
   U+FFA0 to U+1160), and none composes with a neighbour, so the word is
   refused whatever it folds to (`tags.sls:122-131`). That rests on
   Emacs's Unicode data, 15.1 in the pinned container, which
   `techo-tags-refused-characters-survive-folding` reads in `make test`
   (no listed character in any canonical decomposition, none a Hangul jamo
   that composes, each folding inside the lists), and on the probe's
   contexts below, which ask the server's own folding. The guide names the
   classes ("Tags": a control character, a line break, an invisible
   character from a fixed list, a private-use character, only spaces), not
   the code points.
3. **Unproven:** anything else. It is sent raw, and the server's answer
   is authoritative, as accepted.

**What the probe pins.** `make check-tag-normalization` (host) runs
[check-tag-normalization.py](check-tag-normalization.py) against the
server's own `(techo tags)` and `(techo chars)` at the pin. The client's
lists equal the server's, code point by code point. Each of the 141,797
refused code points, in eight folding contexts (between letters, between a
letter and a combining mark, between two Hangul jamo that compose, beside
a capital, between spaces), is refused by the real `normalise-tag`:
1,134,376 strings, none taken. So are all 307 strings of one or two spaces
and the empty one. No corpus word the client calls refused is taken by the
server (of 33,010 words, the client proves 9,418 of the server's
refusals and leaves 5,038 to it). Every stored form in the corpus is a
fixed point. The run fails if `tags.sls` or `chars.sls` differ from the
hashes in [tag-normalization-results.json](tag-normalization-results.json)
until a new record is written with `--report`. The record keeps the
server's lists as ranges, and `make test` holds tag-normalize.el's lists to
them (`techo-tags-refused-lists-match-the-recorded-server`), so an edit of
the lists fails without the server at hand.

**A server that refuses more** (an unassigned code point, a combining mark
first once stored, a stored form over 64 characters): the word goes, and
the server's 400 is [0c's Refused state](note-upload.md#refusals). It
holds the request, durable, until a save differs.

**A server that takes more.** The guide says "A later Techo may accept
what this one refuses" ("What can go wrong with a node"). A false "refused"
would block a tag the server takes, so the lists never decide alone (G1):

- In the tag editor a refused word is not added. The editor names the
  character and its class; "add as typed" adds it anyway, for the server
  to judge.
- A refused word in the file (typed by hand, pasted, synced) blocks the
  node's freeze with a local error naming the character, like the other
  [pre-checks](note-upload.md#local-pre-checks). "Send anyway" puts a
  durable mark on that word of that node. While the word stays in the
  node's tags, freezes and resends skip the lists for it, and rules 1 to 5
  below treat it as unproven. The mark goes when the word leaves the tags.
  In production since M4a3: `M-x techo-sync-send-tag-as-typed`, the mark
  `:tag-marks` on the node's record. In the tag editor since M4a5: "as
  typed" keeps the word in the buffer, and marks it at once only when the
  node's latest save holds it, for a mark goes with its word, and the
  buffer has no unsaved changes.
- A word equal to a stored tag is proven before the lists are asked:
  whatever a server stored, Emacs takes again.

### The U+FE0F strip

`techo-tag-strip-fe0f` is pure: a word holding U+FE0F, without it, when the
classifier refuses it no more; else nil (65 letters and U+FE0F offer
nothing: 65 letters store as more than 64). Emacs's emoji picker inserts `❤️`,
U+2764 and U+FE0F; Techo refuses U+FE0F and takes `❤` (B3, reproduced: the
preview called `❤️` unverified and sent it; the server answers invalid).
The tag editor shows both, `❤️ → ❤`, says why, and takes the stripped word
only when the person accepts. It never strips silently, and never rewrites
the file behind the person. Nothing else is stripped: U+FE0E, a joiner
(👨‍👩‍👧) or tag characters (the flags of England, Scotland, Wales) keep the
word refused, as the guide says they cannot be tags. A keycap, `#️⃣` to `#⃣`,
is offered; the guide warns some screens draw it as `#`. Every U+FE0F
goes, not only the first. A refused word in the file offers the strip
as a command beside "send anyway" (`M-x techo-sync-strip-tag`, M4a3: the
buffer only, the person saves). The tag editor is where `C-c C-q` goes in
a managed node ([body-contract.md](body-contract.md), F7), as T5 narrows it
since M4a5: on a Task's or a Contact's own heading, and before a Note's first;
a heading inside a node keeps Org's own command
([the table](one-note.md#the-tag-editor-m4a5)).

## When a tag difference goes to review

Status: **accepted**, slice 0g, 2026-12-02. It refines
[reconciliation](#reconciliation).

T1, checked before the change: `reconcile` reviewed whenever a local word
was unproven, even when the remote never touched tags. In the upload model,
`Server Future` (the model's word the client cannot fold, as `日本` is for
the real client) added offline, then a peer's prose edit, a 412 and a head
read, ended in `Review("normalization")` with the server's tags unchanged.

The rule, [`tag_model.reconcile`](tag_model.py), from base B and remote R
(stored forms), local L (raw words, or the property omitted) and the stored
tags the client knows:

1. **L omitted:** nothing local to merge. The PUT omits `tags` and the server
   keeps its own: the result is R, the property stays omitted. This holds
   with B unknown too.
2. **B unknown, L given:** review; there is no merge without a base.
3. **Every word of L proven:** the accepted per-name merge on stored forms.
   Over 50 reviews.
4. **A word unproven, and every base name still on the remote** (B ⊆ R: the
   remote left the tags alone, or only added): send each proven word as its
   stored form, once, each unproven word as typed, and R's additions. Each
   local word stays whatever it is stored as, so this is the per-name merge
   under every folding. The server counts entries as sent: the cap counts
   this list, and over 50 reviews.
5. **A word unproven, and the remote removed a base name:** review. The
   word may be stored as that name, and then it decides whether the name
   comes back.

A named spec checks the rule against every folding the server could give:
every base and remote over three names and every local set over five raw
words, two of them unprovable. Every merge, folded, is the per-name result
under every folding. Every review is one where no list the client could
send, drawn from its raw words, the stored names and the stored forms its
unprovable words might take, folds to the per-name result under every
folding. The rule before 0g makes 504 needless reviews there, which the
spec fails; this one makes none. The
case 0g's "done when" names, `日本` added offline with the remote's tags
unchanged, syncs without review (`test_upload_nihon_added_offline_syncs_without_review_when_remote_tags_are_unchanged`).
In the explorations, normalization reviews with the ID fall from 4,796 to
2,768 in the upload's first run and from 171 to 6 in the create's. What is
left is rule 5: a peer removed a tag from the same node while it held a new
word the client cannot fold. It ends when the word is stored anywhere in the
account, or when the client asks the server what the word would be stored
as. The guide offers that at the pin, `4e3b902` ("Ask what a tag would be
stored as", `POST /v1/tags/normalise`; [the ask](#questions-for-the-guide)).
Since M4a4 the client asks after the `412`, before it reads the head, so the
word is proven and rule 3 merges. The review is left for a word the server
would refuse (`null`) and for an ask that failed.

## The bulk command

Status: **accepted**, slice 0g, 2026-12-02. It replaces the account-wide
workflow first proposed here, which assumed no feed, a refresh pass per step
and frozen canonical names the client cannot compute (T4: the preview calls
any non-ASCII name unverified, and the full candidate folds U+1680 Σ to `ς`
where Techo stores `σ`). The queue's part is [operations.md
H](operations.md#bulk-tag-commands-h) and is not restated.

**What the guide says** ("Rename or remove a tag", "Request IDs",
"Changes"). `POST /v1/tags/rename` with `{"from","to"}`, `/v1/tags/remove`
with `{"tag"}`, answers 200 `{"renamed"` or `"removed": n, "left": m}`. A
call changes at most 500 nodes, fewer when their bodies are large, always
one; call again until `left` is 0; `left` can grow. Sending it twice is
safe; a tag no node carries answers `left` 0. No `If-Match` (400), and the
request ID is refused (400). A `from` and `to` that are one tag stored are a
400; a body over 16 KiB a 413. Each changed node gets a revision and no
copy, in every state. The guide at the pin says each name "is folded as a
node's tags are", and "Each node it changes gets one more revision and a
`tags` item in the feed." This build writes that item with `request` null
(`node-store.sls:1336-1351`) and folds both names (`tags.sls:220-235`).

**The record.** One durable entry for the account (0f's scope), queued as
H says. It holds the kind; the names, frozen raw at issue (`from` as chosen,
`to` as typed) and sent byte for byte on every call; the phase; the live
call's token; the calls since the person last resumed; the sweep owed;
whether the saves were rewritten; the last answer, shown and never summed;
the error. Other names are another command. The sweep owed need not be
durable: a restart retires the live call, and the next call, sent after
every landing the client knew of, is the sweep.

**Issue.** A `to` that is provably refused is not issued (G1's "as typed"
applies). Two names both proven and one stored tag are not issued. The
client never folds a name to send it. Nothing local changes yet.

**The rewrite** (G2) happens in the same local transaction that records
the command's first live 200: the server has then taken the names. Every
local save whose tags add a word proven to be `from`, one its base lacks,
as an unsent addition or a create, has it replaced by `to` as typed, or
dropped for a removal. The transaction does not change the stored save: that
is the file's own text, and the next save would put the old name back. It
marks the node (T7). A marked node sends nothing new until its file holds the
new name; one whose buffer is modified waits for the person's save, which is
taken as it is, and then the line is written ([the rewrite](#the-rewrite-m4a8)).
Until the
first 200 nothing local is rewritten: a step frozen before it holds `from`
and is a carrier (H). So a 400 leaves no rewritten save. A frozen request
is never rewritten. A save that holds `from` where its base does too is
left: the server's change bumps that node, so a write from it gets a 412
and the per-node merge takes the new name.

**The loop.**

| Phase, event | Next |
|---|---|
| Waiting, a node step queued before it can still move (H) | Waiting |
| Waiting or ready, dispatch | Calling: the frozen names, a new token, the count up |
| Calling, the live call's first 200 | The rewrite, in the transaction that records it; then as the next two rows |
| Calling, the live call's 200 with `left` above 0, or a sweep owed | Ready |
| Calling, the live call's 200 with `left` 0, nothing owed | Finished; every request of ours recorded now that may carry `from` is a carrier |
| Calling, a timeout, a lost reply, a 500 or 504 | Ready: the call may have run; the same call again is safe |
| Calling, a 503 | Ready, after a back-off; the count stands |
| Calling, a 400 (or a 413, which no valid command meets) | Refused: the error kept; nothing more is sent. Saves an earlier 200 rewrote stay rewritten, as after cancel |
| Calling, a 401 | Stalled for credentials (0f) |
| Calling, a 404 or 405 (a Techo without these routes), or another unexpected status (409, 415, another 4xx) | Stalled, the status shown; nothing is sent until the person resumes |
| Any, a retired call's answer | Nothing: only the live call's answer moves the record |
| Calling, a carrier's applied answer (H) | The sweep is owed: this call's answer cannot finish the loop; the next call, sent once the landing is known, is the sweep |
| Finished, a carrier's applied answer, or its landing learnt (H) | Ready: one more call |
| Ready, the count at the budget | Stalled, "budget", shown with the last answer |
| Stalled, the person's resume | Ready, the count reset |
| Any but refused, cancel | Cancelled: nothing more is sent; a call out may still land |
| Any, a restart | The record kept, its phase and its count too; a call that was out is called again |

**The step budget.** At most N calls between the person's resumes, every
call counted: a resend after a timeout, a lost reply, a 500 and a 503 too,
as 0c's attempt budget. A `left` that never reaches 0 (another device adding
the tag as fast as it goes, or a server fault) stalls where the person sees
it, not in an unseen loop. Only the person's resume resets the count; a
back-off, the scheduler and a restart never do. The model's N is 3, to
reach the stall. Production's N is at least the calls `GET /v1/tags`'s count
asks for (500 a call; a count of 1,000 means more) and a margin, but that
is a floor, not a promise: a call may change fewer than 500, so a stall can
meet a healthy loop, and the person's resume continues it (G4).

**What the client learns.** The command reads no node. Each changed node
comes as a feed item, op `tags`, whose `node` head carries the stored tags;
incoming (0h, [incoming.md](incoming.md#applying-a-node)) applies it as a remote tag change through the per-node merge,
B holding `from` and R the new name. A node with unsent edits gets a 412 on
its next write and merges the same way (0c). The command is done locally once
the feed is applied through the `latest.seq` of a page asked for after the last
answer; no read of `GET /v1/changes/latest` is made for it (M4a6). Counts are shown, never summed: a lost
reply hides work done.

**What finished promises.** The client relies on the guide's "call it
again until `left` is 0". What this build does beyond it: a step's `left`
is the count of the name's rows read in the same transaction, after its
changes (`node-store.sls:1353-1375`, `node-store.sls:672`), so when the
last call answered `left` 0, no node carried `from` in that call's
transaction. No request of ours recorded before then lands `from` after it
without one more call. The name can come back: another device adds it
later; restoring a revision from before the command brings it back (the
guide); a word of ours the client could not prove is `from` lands after
the loop finished; a save from a buffer with no "rewrite owed" mark that
adds `from` after the rewrite is the person's new word and goes as typed.
Cancel promises nothing of the server: what was changed stays changed, and
rewritten saves stay rewritten (G3).

**A server refusing `to` in a node write** was a bound here. The guide excludes
it: a stored form "is exactly what a write, or a rename's `to`, would store".

**A late call after the reverse command** (known, not closed; M4a6's review). A call that
timed out, or was out at a cancel, may still run. If the reverse command ran in between,
that one call renames up to 500 nodes back, and nothing here learns why: they come as
ordinary `tags` items. The guide refuses a request ID on these calls, so no rule of the
client's closes it.

**Retiring the record.** A finished record is kept until every carrier's
request ID is settled: its answer known, or its landing known through an
answer or a feed item carrying that request. A given-up carrier whose
landing is never learnt keeps the record, finished and watching, without
limit: one row.

**Carriers.** H's carrier holds the old name in its raw tags. A raw word
the client cannot prove is not `from`, an unproven one, may be stored as
it, so it makes a carrier too: a needless call is cheaper than the name
left behind, and calling twice is safe.

**H's open items, settled.** What a step frozen after the loop finished
carries: its local save, rewritten with the first live 200. The step
budget: above.

### The model

[check-tag-bulk.py](check-tag-bulk.py) explores the command against three
nodes, one changed a call, a peer who adds the name back or takes it off, a
wire that loses and reorders messages and holds late copies, a 500, 503,
401 or 404, a crash, resume and cancel. Two steps of ours were queued
before the command, each adding the name, each request with its own ID: X,
sent with it, perhaps with a second copy out; Y, refused before the
command. The person may retry a refused step at any time, while an old copy
may still be in flight: the retry freezes a new request from the save as it
is then, rewritten or not, and the old one is a given-up ID that may land
yet. Only one request of a step lands (they share an `If-Match`); the
other's copy meets a 412 and the give-up rule finds which landed. Every
transition is checked: the frozen names on every call, the budget, the
barrier, finishing only on the live call's `left` 0 with nothing owed, a
retired call's answer changing nothing, a refused or cancelled command
sending nothing, the count falling only at the person's resume, a resume
only from a stall, a restart keeping the phase, the rewrite only with a
live 200, and on the refusing server no save holding `to`. Every state is
drained, with no more interference, to an end, and every settled end is
sound: the name is left only where the peer gave it after the last call.
Settled is a drain criterion that uses what only the model knows (which
request landed, what is on the wire), not the client's rule for retiring
the record, which is above. Each exploration runs to a fixpoint:

| Run | Explored |
|---|---|
| Rename; a peer, a loss, a 500, 503 or 401, a crash | 2,728,931 distinct states, 12,170,104 transitions |
| Removal; a peer, a loss | 130,866 distinct states, 494,522 transitions |
| Rename, X's second copy out, one refused, retried while the copy is out; a peer, a loss, a resend racing a copy | 1,292,266 distinct states, 4,713,191 transitions |
| Rename on a server that refuses the names; a loss, a crash, cancel | 48,974 distinct states, 202,929 transitions |
| Rename, cancelled at any point; a peer, a loss, a 404 | 1,063,760 distinct states, 4,497,054 transitions |

Each run retries a refused step once, at any time. The five take about
thirteen minutes and 3 GB.

[check-tag-bulk-specs.py](check-tag-bulk-specs.py) names the traces:
33 named bulk specifications, among them operations.md's finding 1 (a
carrier's answer while a call is out), a carrier learnt after the loop
finished, a `left` that grows from 1 to 2, a retry while the old copy is out
(the old lands, the new meets a 412, the give-up rule learns which), a retry before
the first 200 carrying `from` and one after the loop carrying the rewritten
save, a refused command that rewrites nothing, only the first call waiting
at the barrier, a 503 keeping the count, and a restart keeping a stall. Each was watched
failing. [tag-bulk-mutations.md](tag-bulk-mutations.md) records 41 mutants:
41 killed, 0 survived, M1r2's five of the mark among them. Applying every copy of a write, a mistake of the
model's first version, is caught by a named spec now, not by the
exploration alone.

**The restore mark** (slice M1r2, [restore-mark.md](restore-mark.md)). A
call names no revision, so it carries the mark of the last sync. A call
whose mark is not the database's is a `412` `restored`, and nothing
changes; that answer, or any showing another mark, settles nothing: the
command takes the new mark and calls again, as a call always may, until
`left` is 0 in the database now serving. Four named bulk specifications
hold it (the call's mark, the refusal, the call again, an answer with no
mark judged as before). The five explorations have no restore: a server
restored mid-loop is a bound here, and the operation queue's restore run
holds a tag command's call again with the new mark only by its named spec.

Bounds, not modelled: saves after the rewrite (the mark) and the record's end,
which ERT and the `tags` kill trip hold since M4a8; a server that takes the
names on one call and refuses them on a later one (the table's 400 row holds
there too: Refused, rewrites stay, as after cancel); more than three messages on the wire at once; a
resend while a copy of the same request is still out, more than once. Our
writes apply when served, so the server's change never bumps a node we
then write and no 412 of that kind arises; 0c's merge after it is the tag
model's. The old name is one symbol: no unproven word stands for it. The
feed and the local freshness read are not modelled (0h, [incoming.md](incoming.md#applying-a-node)).

### The core in Elisp (M4a6)

[techo-tags.el](../techo-tags.el), "The bulk command", ports the table above:
pure, with no store, request or buffer. The comment at the head of that section
documents the record, each event's data and each effect.

| The shell calls | For |
|---|---|
| `techo-tags-bulk-step` | one event on the record: the next record, and what to do |
| `techo-tags-bulk-answer` | an HTTP answer, decoded for the `answer` event |
| `techo-tags-bulk-earlier` | the command that goes before this one, for `dispatch` |
| `techo-tags-bulk-barrier` | the work that holds the first call; the `dispatch` event asks it |
| `techo-tags-bulk-carrier-p` | whether a request's tags may carry the old name |
| `techo-tags-bulk-rewritten` | a save's tags with the old name replaced (M4a8) |
| `techo-tags-bulk-mark` | the mark the first live `200` leaves on such a save (M4a8) |
| `techo-tags-bulk-marked` | what the marks, applied together, make of a save's tags (M4a8) |
| `techo-tags-bulk-ended-p` | whether the record may go |
| `techo-tags-bulk-words` | what the person is told |

**Where it differs from the model, or says more than the table:**

- *The mark.* The record holds none. A call says it goes with the last sync's mark,
  and the shell puts it there. An answer counts only when no sync is due and any mark it
  shows is the one the client is synced to **when the answer is taken**, not when the
  call went: a slow answer of the replaced database would else finish the loop. One set
  aside, or a `412` `restored`, leaves the command Ready and asks for a sync. The model
  takes the answer's own mark; the guide says the mark synced to is the one the sync's
  own reads show.
- *Whose answer.* An answer and a feed page name the command they were asked for (its
  `:seq`): each record counts its calls from 1, and a late answer to one is not the next's.
- *A `400` or `413` with no code,* or an empty one, is not Techo's word (the guide,
  "Errors"), so it stalls and the person may resume. With a code it is Refused, as the
  table has it.
- *A `200` without its counts* is no answer: the call goes again.
- *Any `5xx`, and a `429`,* is as a `500`: Ready, the same call again, within the budget,
  as `techo-sync-failure` has it.
- *The wait.* After each of those and after no answer the core asks for the wait, not
  after a `503` alone.
- *The budget* (A2) is 50, or twice what the count asks for at 500 a call.
  `GET /v1/tags` stops counting at 1,000, so today it is always 50.
- *The record's end.* The feed is past the last call once it reaches the least
  `latest.seq` of the pages asked for since the loop last finished. A page asked before
  proves nothing (`:finishes` tells them apart), and a sweep starts this again. Nor does a
  page of a database not synced to, or a place in the feed past the page's own end.
- *A refused or cancelled record* has no end here: nothing more is sent, and the shell
  drops it once the person was told.

**One command at a time.** No command calls while an earlier one is not ended, refused or
cancelled: `dispatch` has to be given it (`:earlier`). `a` to `b` finished and still
watching a carrier, `b` to `a` done after it, and the carrier's landing would have the
first one's sweep undo the second. An earlier command that waits on a carrier never
learnt is cancelled by the person, and the words say so.

**While a sync is due** `dispatch` holds, and has to be told whether one is (`:syncing`,
since M4a7): the call would go with a mark the server refuses, and be counted.

**The shell's duties** (M4a7), which the core cannot see to:

- no `dispatch` while the client-wide wait is on: time offline would spend the budget;
- `:latest` and `:through` of a `feed` event come from one database;
- `:seq` is the step counter's, moved on at each issue, so no two commands share one.

**The twins.** Each test is `techo-tags-test-bulk-` and the name here. Of the 33 named
bulk specifications 30 have a twin, over the record alone: what the model's server and
wire do comes as events, so the half of a spec that reads the nodes stays the model's.

| Specification (`test_`) | Twin |
|---|---|
| `issue_freezes_the_raw_names_and_rewrites_nothing` | `issue-freezes-the-raw-names` |
| `the_first_live_200_rewrites_saves_not_requests` | `first-live-200-rewrites-saves-not-requests` |
| `a_refused_command_rewrites_nothing` | `refused-command-rewrites-nothing` |
| `the_first_call_waits_for_a_step_sent_before_it` | `first-call-waits-for-a-step-queued-before` |
| `only_the_first_call_waits` | `only-the-first-call-waits` |
| `the_loop_does_not_wait_for_a_refused_step` | `loop-does-not-wait-for-a-blocked-step` |
| `every_call_sends_the_frozen_names` | `every-call-sends-the-frozen-names` |
| `a_lost_reply_is_a_call_sent_again` | `lost-reply-is-a-call-sent-again` |
| `a_growing_left_keeps_calling` | `growing-left-keeps-calling` |
| `left_zero_from_a_retired_call_finishes_nothing` | `left-zero-from-a-retired-call-finishes-nothing` |
| `a_carriers_answer_while_a_call_is_out_owes_the_sweep` | `carrier-while-a-call-is-out-owes-the-sweep` |
| `a_call_sent_after_a_carriers_answer_is_the_sweep` | `call-sent-after-a-carrier-is-the-sweep` |
| `a_carrier_learnt_after_the_loop_finished_owes_the_sweep` | `carrier-learnt-after-the-end-owes-the-sweep` |
| `a_retry_while_the_old_copy_is_out_learns_which_landed` | `retry-while-the-old-copy-is-out` |
| `a_retry_before_the_first_200_carries_the_name_and_is_a_carrier` | `retry-before-the-first-200-is-a-carrier` |
| `a_retry_after_the_loop_finished_carries_the_rewritten_save` | `retry-after-the-end-is-no-carrier` |
| `the_budget_stalls_and_only_a_resume_resets_it` | `budget-stalls-until-a-resume` |
| `a_503_keeps_the_count` | `503-keeps-the-count` |
| `resume_is_from_a_stall_only` | `resume-is-from-a-stall-only` |
| `a_crash_keeps_the_record_and_the_count` | `restart-keeps-the-record-and-the-count` |
| `a_400_refuses_and_nothing_more_is_sent` | `400-refuses-and-nothing-more-is-sent` |
| `a_401_or_a_404_stalls_until_resumed` | `401-or-404-stalls-until-resumed` |
| `a_500_may_have_run_and_a_503_did_not_both_call_again` | `500-and-503-both-call-again` |
| `cancel_sends_nothing_more_but_a_call_out_may_land` | `cancel-sends-nothing-more` |
| `a_late_copy_changes_only_the_server` | `late-copy-changes-nothing-here` |
| `a_removal_takes_the_name_off` | `removal-calls-until-none-is-left` |
| `every_seed_drains_to_a_sound_end` | `each-command-drains-to-its-end` |
| `a_call_carries_the_mark_of_the_last_sync` | `call-carries-the-last-sync-s-mark` |
| `a_restored_answer_calls_again_with_the_new_mark` | `restored-answer-calls-again` |
| `an_answer_with_no_mark_is_judged_as_before` | `answer-with-no-mark-is-judged-as-before` |
| `a_rename_onto_an_existing_tag_merges_them` | none: the server's own |
| `a_call_changes_one_node_and_says_how_many_are_left` | none: the server's own |
| `a_call_with_another_mark_is_refused_restored_and_changes_nothing` | none: the server's own |

The last three say what the server does with a call. A twin would test only a fake
server; the refusal of the last is an answer row.

The tag command's specifications in
[check-operations-specs.py](check-operations-specs.py), six of `Bulk` and the restore
mark's one:

| Specification (`test_`) | Twin |
|---|---|
| `t3_an_offline_create_with_the_old_tag_lands_after_the_loop_and_a_sweep_is_sent` | `carrier-while-a-call-is-out-owes-the-sweep` |
| `t3_the_carrier_answer_after_the_loop_finished_owes_the_sweep` | `carrier-learnt-after-the-end-owes-the-sweep` |
| `the_loop_waits_for_a_step_queued_before_it_that_can_move` | `first-call-waits-for-a-step-queued-before` |
| `the_loop_does_not_wait_for_a_blocked_step` | `loop-does-not-wait-for-a-blocked-step` |
| `steps_queued_after_the_command_do_not_wait` | `steps-queued-after-do-not-hold` |
| `a_given_up_carrier_learnt_by_rule_9_owes_the_sweep` | `carrier-learnt-after-the-end-owes-the-sweep` |
| `a_restored_tag_command_calls_again_with_the_new_mark` | `restored-answer-calls-again` |

**The rest of the tests.** Each answer's row starts from its bytes on the wire. The
shapes are the guide's: no exported trace holds a tag command. A `404` `not_found`, a
`409` and the two `412`s are also read from the traces of a node's and a link's
requests ([request-traces](request-traces)). `every-event-in-every-state` holds the model's safety
checks (`check`) over every record that three calls reach. The mutants are `bulk-` in
[check-shell-mutations.py](check-shell-mutations.py).

### The command in the shell (M4a7)

[techo-sync.el](../techo-sync.el), "A tag renamed or removed across the account". The
core decides; the shell gives it facts, keeps its record and does its effects.

| Command | Does |
|---|---|
| `techo-tags-rename`, `techo-tags-remove` | ask once (T8), then issue; offline too |
| `techo-tags-resume` | has a stopped one go on; with none stopped, says where each stands |
| `techo-tags-cancel` | ends one: nothing more is sent; asks which when there are several |

**The record** is one entry of the store's field `:tag-commands`, oldest first. Its
`:seq` is taken from `:queue-seq` in the event that keeps it. The shell adds two keys:
`:before`, the nodes with a step not yet answered at the issue, and `:retry-at`, a
backoff. It goes on `(ended)`, and once a refusal or a cancel is told, in that commit.

**Issuing.** Online, names not proven here are asked first (`/v1/tags/normalise`).
Signed out, while the server fails, or with no answer, the command is issued without:
the server refuses one tag for both names. A new name Techo refuses is mended, sent as
typed or dropped, as in the editor. The command is judged before the question and again
in the event that keeps it.

A save here that adds the old name stops no rename: [the rewrite](#the-rewrite-m4a8)
takes care of it. (M4a7 refused such a rename.)

**A call** goes from the pump, on a free wire, after every node's request that may go
(`techo-sync--tag-commands-turn`). So never in the client-wide wait. Its record is
committed as calling before it is sent. It carries the mark of the last sync.

| Fact given | Is |
|---|---|
| `:work` | each node of `:before` with a step left, its `:seq` the one before the command's: a note's step holds no place in the queue. `:eligible`, so it holds the first call, unless only the person ends what keeps it (below) |
| `:requests` | each create or replace frozen, or given up, not known to have landed or never to land, with the tags it sends (`techo-sync--tag-requests`). A move, a Task command, a lifecycle step and a link send none; nor does a node deleted for good (M4a10, below) |
| `settled` | in the pump, each watched request no longer among those; to every command |
| `feed` | at a page's end, for the commands finished when that page was asked for |

| Effect | Does |
|---|---|
| `(wait)` | nothing while the client-wide wait runs; else the command's own backoff |
| `(poll restored)` | the sync due goes by the pump; with none due, a backoff |
| `(poll finished)` | the feed is wanted too; nothing else of its state changes (`techo-sync--feed-want-also`) |

**A node deleted for good is no carrier (M4a10).** No command watches a request of it,
and one that does already is told it never lands, at the next turn: no call more. Deleted
for good is what the guide says is final: the feed's purge, our own purge, or a write's
echoed `404` (`techo-sync--deleted-for-good-p`). Its id "is never a node again". A node in
the server's trash can come back, so its requests are watched; so are those of a node gone,
or Dead, by a read's `404` alone, till the feed says purged. The rule needs no timing:

- `techo restore` can bring the node back, but it changes the mark, and every copy sent
  before it carries the old one and is refused. One that landed before the backup came
  back with the node, where any later call finds it. Two copies are not covered: one to a
  database file put back by hand, which keeps its mark, and one an early build sent with
  no mark ([restore-mark.md](restore-mark.md#what-the-mark-closes-and-what-it-does-not)).
- The record is purged no more once its node is read, or shown, alive. From then its
  requests are watched again, as any live node's.
- A node Dead by that `404` stays Dead, and sends nothing, till its read after a restore
  opens a review and the person resolves it. That ends the `404`'s word
  (`techo-sync--review-ended`: no row of the table leaves `dead`, the end of a
  review does), and what it sends then is
  watched.
- A node re-keyed, kept here only or purged from here stays as it was: nothing more of it
  is sent.

**What holds the first call.** A node of `:before` holds it until its step is answered or
given up, unless it waits for what only the person ends. Those are a named list,
`techo-sync--tag-person-only`; every other reason holds, one not known here too. Nothing
is timed. `techo-sync--tag-wait-reason` names the first that applies, in this order.

| Reason | Is | Holds |
|---|---|---|
| `purged`, `rekeyed`, `kept` | the person chose: it never sends | no |
| `moving` | out, owed or due; a backoff counts as over; a wait whose facts changed | yes |
| `intent` | a write into its file not acknowledged, any kind (`:lines`, `:arrival`) | yes: a poll decides it |
| `conflict` | its ID in two files | yes: a poll sees when it is in one again |
| `missing` | its heading gone from its file | yes: a poll looks in the archive |
| `promotion` | a promotion open | yes: a poll carries it on |
| `stopped` | stopped, or handed off | no: a resume |
| `settle` | its base in doubt after a restore | yes: a poll reads it, and may end what is below |
| `offered` | deleted for good, the re-key's choice due | no: the choice |
| `rewrite` | its file is to follow an earlier command first (M4a8) | yes: tried at every save and poll |
| `limit` | its save past a limit, or with a refused word | no: a save, or "send as typed" |
| `context` | it reads otherwise for its file's settings | no: a save |
| `props-held` | that review alone | yes: a later version of the server's ends it |
| `review` | any other review | no: a resolve |
| `facts` | `:waiting`: no row took its event | yes: tried again as its facts change |
| `merge` | a merge due, or waiting for its file | yes: tried at every pump |
| `refused`, `stalled`, `dead` | the state of its request | no: a save, a retry, a resume or a login |
| `held` | its base in the server's trash | no: an untrash, a save or a resume |
| `orphaned` | its parent lost | no: another parent |
| `waiting` | its parent, or a promoted Task, not created yet, or its parent in the trash | yes; the words name the parent, and say why it is not there (M4a8) |
| `behind` | a newer version to be read first | yes: a poll reads it |
| `unknown` | anything else | yes |

The client-wide wait and a sync that is due hold every call. While the command waits for
such a node the person is told which, and why; with no poll timer, to poll. It is told at
the issue, once when it changes, and by `techo-tags-resume`. `techo-tags-cancel` ends it.

**An answer** goes through the client's sync first, then to its command if it is still
there, in one event. An error in it leaves the command calling with nothing out: the next
turn takes that as a restart, and it calls again. The feed goes on. After a kill each
record takes `restart`. No error in a command's code stops the pump, the feed or the
store's opening (`techo-sync--tag-guarded`): it is told once, and the rest goes on.

**After a prompt** nothing read before it is trusted: the store has to be the one it was
asked for (`techo-sync--tag-store-gone`), and the record is read again in the event that
changes it. `techo-tags-resume` asks nothing.

**Limits**

- A node that waits for the person does not hold the command. Its edit goes after it, and
  if it adds the old name it is rewritten first (M4a8). One whose server version had the
  name, in a review the person ends by keeping the file, does bring it back.
- A node in two files, or a heading gone, with an edit not sent, holds the command till the
  person mends it: a poll may find it mended already, so it is not taken as theirs alone.
- A re-key not finished at the issue makes a new node, which the command never noted.
- A save made after the issue that adds the old name, or a tag being removed, is not held.
  Before the first `200` it goes at once and the command finds it there, or it is rewritten
  (M4a8). After it, it is the person's new word.
- A node of `:before` saved again before it comes to rest holds the first call longer.
- A watched request another write replaced, or whose node was forgotten, is taken as
  landed: one call more. A forgotten one that lands after that call keeps the old name.
- A request whose fate is never learnt, its node not deleted for good, keeps its command,
  and those after it, waiting: cancel it, as the words say. So does a proxy that strips
  the mark from the feed's pages, which then prove nothing.
- A finished command is not made again when the server is restored to a backup older than
  its end. So a write that landed unseen, on a node deleted since, comes back with the
  node, the old name in it, if the backup is from between the two. The write may have
  landed after the command's last call, or before the command was issued at all, the node
  deleted by then (M4a10; before it, a command still watching that write called again).
- A login does not resume a command a `401` stopped: `techo-tags-resume` does.

**Checked** by `techo-sync-test-tag-command-*`, each answer through the transport, by the
round trip (`techo-e2e-bulk-tags`), and by the mutants `tag-` under M4a7.

### The rewrite (M4a8)

[techo-sync.el](../techo-sync.el), "The rewrite of a save a renamed tag is in". One rule
for every case:

> At no time after a command's first live `200` does this client send a write, not frozen
> before that `200`, that adds a word proven to be the old name on a node it held a pending
> save for at that `200`.

**The mark.** The commit that records the first live `200` marks each node whose latest save
adds the old name: its base lacks it, or it is a create (`techo-sync--rewrites-marked`). The
mark is one more entry of `:tag-rewrites` on the node's record: the names, the kind, and the
stored forms that prove a word the old name, as they were then (`techo-tags-bulk-mark`). So it
needs neither the command's record nor the account's tags again. It goes with the record from
create to upload, and to the new node of a re-key.

**While it stands** nothing new is made from that save (`techo-sync--rewrite-holds-p`): no
create or replace is frozen, and no refused save is retried. A request frozen before goes
again byte for byte. It is a carrier, and its landing owes one more call.

**The file** is written as a [metadata write](one-note.md) is, its `TECHO_TAGS` line alone,
from the bytes the last save took: soon after the `200`, after each save, at each poll and at
the session's opening. The intent is `(:rewrite t :before HASH :after HASH)`. The commit that
acknowledges it gives the latest save the same tags, and clears every mark
(`techo-sync--rewrite-taken`). A new name the lists refuse is marked to go as typed: the
server took it.

| The file | Then |
|---|---|
| in no buffer, or in one with nothing unsaved | written, the buffer too; the person is told |
| in a buffer with unsaved edits | nothing is written or sent; the person is told once to save it. Their save is taken, still nothing goes, and then the line alone is changed |
| changed on disk since its last save, read-only, in two buffers | nothing is written or sent; told once, with why |
| away: its directory is absent or empty | nothing is written or sent; told once, with why. Back, it is written as any file |
| in a directory that cannot be read | nothing is written or sent; the write fails at each poll, and only the log says so |
| deleted from a directory that is there, with no unsaved buffer on it, or in the local trash | no file is written. The latest save's own tags are changed, in the commit that finds this, and the node goes on as one with no mark |
| gone, a buffer on it with unsaved edits | as an unsaved buffer. Killed instead of saved, it is as gone |
| Emacs is in the middle of a command | tried again in `techo-sync-pending-retry` seconds |

Every wait says which of these it is (`techo-sync--rewrite-words`), judged as it is said.

**The marks' end.** A node's marks are applied together, in the order set, once, to one save,
and go in that commit. They go unused, all of them, as soon as together they change nothing
of the latest save (`techo-sync--rewrites-kept`): the word is out of it, a carrier landed so
the base has it, or a second rename took back the first. No mark is kept for a later save, so
a name typed later is a new word.

**It is no save of the person's.** The rewrite changes the tags of the pending save, and
nothing else. What a save does (`techo-sync--save-events`), and whether the rewrite does it:

| A person's save | The rewrite |
|---|---|
| makes its value the latest, with its hash | the tags and the hash; body, title, parent, dates and status stay |
| moves the generation on, drops a tag acknowledgment that is not of its tags | yes: a request out is an older save's |
| makes a refused save go again | no: it stays refused, and a retry sends the new tags |
| is judged for the limits and the parent, and told | only a save held for a refused word that the marks took out, by the save's own judgement (`techo-sync--prechecked`): the hold ends, and the links it kept back go, or it names the next one. A refused word's hold ends only by the person's act (M4a4), and their rename is that act. Any other hold stays, and none is made. The dispatch of an upload judges it, as always |
| drops a merge's undo record when it differs from the merge | no: the record holds the merge with the new tags, so it can be undone |
| takes an archived node out of the archive | no |
| sends an edit held for the server's trash (`:untrashed`) | no |
| asks for a move, a Task command, link changes | no: it holds none |
| ends a wait for a promoted Task, an ID in two files, a heading missing or held for its context | no |
| takes a new file name, a new kind or ID, or stops for one | no |
| in a stop or a review, is kept there | yes, the tags alone: the stop and the review stay |
| makes local text the agreed bytes | only when the save is then what the server holds, at rest |
| says again what holds the node (a refused move, a trash, a choice due) | no: it says one line, that the tags followed |
| wakes a merge that waits | by the pump, as after any commit |

**A word that only may be the old name** is never rewritten: `Ｏｌｄ`, not asked about, in a
rename of `old`. It goes as typed. Frozen before the command finished, its request is watched,
and its landing brings one more call. Sent later, it stays, and brings the name back if the
server stores it so. The person renames again.

**Cancelled after its first `200`**, a command marks nothing more, and the marks it set stand:
the server took the names, and the rule above holds for them. One refused never had a `200`.

**An ended command** left in the store by an error between the feed's record and `(ended)` is
dropped at the next turn (`techo-sync--tag-commands-swept`). The core says what is ended: no
carrier open, and the feed past the last call.

**A kill**, by what is committed:

| After | At the next session |
|---|---|
| the `200` is on the wire, not taken | no mark; the command calls again |
| the `200` and its marks | the file is written |
| the intent | the file has the old bytes: the intent is retired, the write is made again |
| the file | it has the new bytes: synced, then the save follows, once |

**Limits**

- The old name saved again by the person while the command still calls, on a node with no
  mark, goes as typed, and a later call of the same command may rename it.
- A re-key of a node whose server version had the old name makes a new node with it.
- A Task being promoted at the `200` has no record yet, so no mark: its create has the old
  name if the TODO had.
- A node forgotten loses its mark. Enrolled again, its file is sent as it is.
- Reverted instead of saved, a buffer's file waits for the next poll.
- A command cancelled while its first call is out marks nothing: its record is gone when the
  `200` comes. A save pending then goes with the old name, and brings it back.
- A file that was gone and is put back still has the old name, and so has a buffer left open
  on it. The server's next version is written over it; saved first, it goes as typed.
- A file deleted at the `200` and later put back with its old bytes, from a backup say, is
  taken as agreed: nothing is said, and its next save sends the old name.
- With `a→b` and `b→c` both waiting on an unsaved buffer, a `b` the person types themselves
  becomes `c`.
- A merge undone puts back the text from before it, its old name too. Kept, it goes as typed.
- The write not synced to disk, then another Task of that file saved before the next poll:
  that save takes the new line as an edit of the person's.

**Checked** by `techo-sync-test-rewrite-*` and `techo-tags-test-bulk-marks-*`, by the round trip
(`techo-e2e-rewrite`), by the `tags` kill trip (`techo-e2e-kills-rename`), and by the mutants
`rewrite-` and `tag-command-dropped-with-a-carrier-open`. The kill trip's end counts the copies
the server kept of its note: two, whatever the kill, so a doubled write fails it.

## Product choices

Each is recommended, with its alternative. **Decided 2026-12-02:** the
owner took every recommendation, G1 to G5.

| # | Choice | Recommendation | Alternative |
|---|---|---|---|
| G1 | A provably refused word | Never decided by the lists alone: refused at entry with "add as typed"; in the file, a local error with "send anyway"; a word equal to a stored tag always taken | A hard block: wrong if a later server takes more, as the guide says it may. Or advisory only: the 400 then refuses the node's whole write, prose included (B3) |
| G2 | Local saves holding the old name | Rewritten with the first live 200, where they add it (base without it, or a create), and a modified buffer marked to be rewritten at its next save; agreed carriers left to the server's change and the 412 | Rewrite every save holding it: an upload per carrier, racing the server, up to thousands of needless writes. Rewrite none: a step frozen after the loop finishes lands the old name again (T3). Rewrite at issue: a refused command leaves saves holding a name the server refused |
| G3 | Cancel | Stops calls only; the server's changes and the rewritten saves stay | Revert the rewritten saves: they would then differ from the nodes the server changed. The person can issue the reverse command |
| G4 | The step budget | A stall the person sees, resumed by them only; production's N from `GET /v1/tags`'s count with a margin, a floor and not a promise | No budget: an unseen loop when `left` never reaches 0. Or an automatic resume after a long back-off |
| G5 | An unproven word and a remote removal on one node | Review (rule 5) | Send, then correct: write the raw words, and if the answer brings back the removed name, write again without it. No review, but a wrong state other devices may see, and a second write that must survive a crash |

## Questions for the guide

Where the client needs more than the guide says. Each: the sentence to add,
why the client needs it, and what the client does today.

**Answered 2026-12-02, contract at the pin since slice M1r1:** the guide
on Techo `main` says 1, 3 and 4 since `0af1484`, and the pin holds it
(`6c2d7a1` then; `748a236` from 2026-12-06, `4b829a3` from 2026-12-13, `fc17c17` from 2026-12-14, `aab486a` from 2026-12-15, `c2e63f0` from 2026-12-16, `da5e736` from 2026-12-17, `3a37dba` from 2026-12-18, `d05caf1` from 2026-12-19, `99b1b40` from 2026-12-22, `4891289` from 2026-12-23, `913a884` from 2026-12-25, `99c8f03` from 2026-12-26 and `4e3b902` since 2026-12-27, each sentence unchanged). In "Tags": "A stored tag, sent again, is stored as it is." (1).
Of a rename's and a removal's body: "Each is folded as a node's tags are."
(3), and "Each node it changes gets one more revision and a `tags` item in
the feed." (4). Of 2: "A later Techo may take more of these characters. It
never refuses a tag this one takes, and stores it the same." It still names
classes, not code points: the lists stay what this build does. The
questions stay below as they were asked.

1. **"A stored tag, sent again, is stored as it is."** The client proves a
   word equal to a stored tag without folding it; the review rule and every
   agreement check rest on it. Today: this build says so (`tags.sls:30-32`)
   and the probe finds it on its corpus; the client relies on it.
2. **"These lists are fixed: a later Techo may take more of these
   characters, never refuse more", with the code points** (the invisible
   characters, the controls, U+2028 and U+2029, the noncharacters, private
   use). The client refuses a word at entry only where it can prove the
   server will; the guide names classes, not code points, and says a later
   Techo may accept what this one refuses. Today: the lists come from this
   build's `chars.sls`, pinned by the probe, and the person can always send
   a word anyway (G1).
3. **"A rename's `from` and `to` are folded as a node's tags are."** The
   guide implies it ("a `from` and `to` that are one tag once stored are a
   400", "Techo keeps one form of each tag") and says it outright only of
   `?tag=`; the ask is to say it of a rename's names. The client sends `to`
   as typed and never computes its stored form. Today: this build folds both
   (`tags.sls:220-235`), and the client relies on the guide's implication.
4. **"Each node a rename or removal changes has a `tags` item in the
   feed."** The client reads no node after a command; the feed is how it
   learns what changed. Today: the guide lists the op `tags` and says a
   rename raises a node's revision; this build writes one item per node
   (`node-store.sls:1336-1351`).
**An ask, not needed for correctness: a pure normalise route** (M0's ask).
"`POST /v1/tags/normalise` answers each sent tag's stored form, or why it is
refused, and stores nothing." The client could then prove every word, and
rule 5's review would go. Today: the review, or G5.

**Answered, contract at the pin since 2026-12-06** (`748a236`, and `4b829a3`, `fc17c17`, `aab486a`, `c2e63f0`, `da5e736`, `3a37dba`, `d05caf1`, `99b1b40`, `4891289`, `913a884`, `99c8f03` and `4e3b902` after it; the
server's slice 12, `9066a81`), without the why: "Ask what a tag would be
stored as". "Nothing is stored." "`stored` has one entry for each word, in
the order you sent them." A `null` "means Techo refuses that word as a
tag; it does not say why." "A stored form is exactly what a write, or a
rename's `to`, would store for that word." "Each word is answered alone."
"Keep a stored form for as long as you like. A `null` holds only for now:
a later Techo may take the word, so ask again." It shows no `Techo-Mark`.
The guide no longer says what a Techo from before the route answers; the
client takes any `404` as no answer. It asks since M4a4 ([one-note.md](one-note.md#asking-the-server-m4a4)).
Learning that a held word is stored does not send it: the person is told, and
saves. A stored form or tag kept here is not promised for an earlier Techo, after a
downgrade ([the limit](one-note.md#asking-the-server-m4a4)).

## Where M4a stands

The limits and open items of M4a1 to M4a8 still true on 2026-12-28, each once.
None is fixed here. "Probed" was run that day; the rest rests on the code or on the
slice's own record, not run again. The design's backlog is done; full Unicode
normalization stays disabled in the client, and the server is asked instead.

### Can bring a renamed or removed tag back

1. A review ended by keeping the file, on a node whose server version had the name.
2. A call timed out or cancelled that runs late, after the reverse command: up to 500
   nodes ([above](#the-bulk-command)).
3. A word that only may be the old name (`Ｏｌｄ`), not asked about, sent after the
   command finished.
4. A command cancelled while its first call is out, whose `200` then comes: no save is
   marked.
5. A file gone at the `200`, put back with its old bytes, or a buffer left open on it:
   its next save sends the old name.
6. A merge undone: the text from before it, its old name too.
7. A re-key of a node whose server version had the name, or one not finished at the
   issue: a new node, made with the old name. A marked node's re-key carries its mark.
8. A TODO being promoted at the `200`: its create carries the name it had.
9. A node forgotten: its mark goes, and a request of it that lands after the last call
   is not swept.
10. The server restored to a backup older than a finished command's end: it is not made
    again, nor is a write it had stopped watching, its node deleted since, swept (M4a10).
11. A server put back on an earlier Techo, where a kept stored form or listed tag may
    not hold: one tag a peer removed can come back.
12. Outside this client: another device adds it, or restores an old revision (the guide).

### Holds something until a person acts

1. A marked node sends nothing while its file has unsaved edits, changed on disk since
   its last save, is read-only, is open in two buffers, or its directory is away.
2. A node in two files, or its heading gone, with an edit not sent holds the first call.
3. So does a create whose parent is refused or in the trash. The words name the parent.
4. A request whose fate is never learnt, on a live node or one in the server's trash,
   keeps its command, and those after it, waiting till cancelled. The command says "done"
   and stays; every later command waits on the same request, so cancelling one does not
   cure the next. So does a proxy that strips the mark from the feed's pages. On a node
   deleted for good it holds nothing ([M4a10](#the-command-in-the-shell-m4a7)).
14. A `props-held` review holds a command's first call until it is resolved or a later
   version of the server comes.
15. A request that may have landed stays so marked until its node's next dispatch
   (M4a2b's close-out; not looked at again in the code).
5. A command a `401` stopped is not resumed by the login: `techo-tags-resume`.
6. A tag on more than about 25,000 nodes stalls every 50 calls, till resumed.
7. A refused word's hold, once the word is found stored: the person saves. When only the
   node's base came to hold it, they are told at the next tags answer or start.
8. A re-keyed Note's word, marked "as typed" before, is held again.
9. A request given up, with nothing pending, holds its node till the server's copy moves
   or another edit is sent. After a restore it can take one more change there.
10. After a restore's `base-mark-stale` stop and a resume, the edit goes only once saved
    again.
11. A review `tags` that asking would have spared: the server could not be asked, the
    word was saved while the head's read was out, or respelling another tag dropped its
    acknowledgment.
12. A Task forgotten and enrolled again: the editor starts from no tags, and the save
    ends in an `identity` review. No tag leaves the server.
13. A node that does not read: the editor waits till it is mended.

### Words that mislead, or are not said

1. "Is sent as typed", when the file cannot be read or a Task file's settings changed on
   disk: the save waits for the next one, or the command again.
2. The editor's "its latest save changes its tags, and is not sent yet", when the tag is
   only stored in another form (`É` as `é`) and its line is taken out, unsaved. Probed.
   Saving the file ends it.
3. "Save it to send it" of a word found stored, though a stop or a review also stands.
4. A marked file in a directory that cannot be searched: the write fails at each poll,
   and only the log says so. Probed. **The write is not fixed:** the poll
   still fails there, and "Permission denied" is in the log only. M4c3's
   list shows the file: its row says its directory cannot be read
   (`techo-status`), and `techo-missing` and `techo-sync-behind`, which
   signalled for such a file, say it too.
5. A marked file whose directory is empty: `techo-sync-behind` names
   `techo-restore-local-copy`, which then refuses for the edit not sent. Probed.
   **Closed in M4c3:** while something holds the Note, the words of an absent or
   empty directory name no restore, and say once to mount it and once what to
   do if it was deleted.
6. A held save that adds a link, its file deleted, its hold ended by a rename: it goes
   without the link, unsaid.
7. A size limit's hold ended by a moved base or a create's hand-off, on a Task or a
   Contact: a link of that save is never sent, or one taken out is, unsaid.

### Tests

1. The editor's prompt is answered by the round trip, not typed, and `C-c C-c` is in no
   phase. Vertico, Ivy and Helm were not tried.
2. The ask for a stored form, the editor and a command's resume are in no kill trip.
   ERT on a disk store holds the form's commit.
3. The spec that a latest save drops its marks sees only a literal `plist-put`.
4. "At rest" has a mutant for an edit pending alone (M4a1), and the give-up rule's
   `:attempt` and `:in-flight` have none (M4a2b).
5. The store's and the queue's mutant sites are looked for only by their runs, late in
   the gate.
6. Seen once, not explained: the harness's restore timed out under a load of 23 (M4a2b).
7. Not reproduced: restart tests failing alone (M4a2), as each of the 1,746 sync and
   store tests passes alone in the container; and
   `techo-sync-test-links-writes-no-file-changes-no-record-sends-nothing` failing among
   the tag tests (M4a8), in three selections tried.

### None of these

1. The old name typed anew while the command still calls, on a node with no mark, may be
   renamed by a later call.
2. With `a→b` and `b→c` both waiting on an unsaved buffer, a `b` the person types becomes
   `c`.
3. A rewrite not synced to disk, then another Task of that file saved: the new line is
   taken as the person's edit.
4. A merge with one word respelled writes the whole tag line as stored, sorted. `É` and
   `é` count as two of the 50 where the server was not asked.
5. A Contact's block typed, saved unsent and taken out comes back empty. A restored line
   goes last in its drawer. Props a block cannot hold exactly are not put back.
6. A `PUT` freed by an untrash, out at a restore, goes again to the node in the trash
   (M4a2c, open).
7. "As typed" sends the file as it is on disk, changed outside Emacs or not, without a
   buffer's unsaved edits.
8. Three older paths that take a file (an archive poll, a refused create's answer, a
   promotion's end) can end a hold whose word is proven. Reasoned, not probed.
9. Under `fido-mode` a candidate moved to without typing is not taken. Org's speed key
   `:` and Lisp callers set Org's tags.
10. `techo-sync--url` leaves `+` as it is in the feed's cursor and the links' `after`:
    harmless at the pin, where neither holds one.
11. Small costs: one timeout for an ask with no answer; one `PUT` for `É` retyped `é`;
    two polls to settle a request given up; a longer wait when a node the command waits
    for is saved again; a reverted buffer's file waits for a poll.
12. Records an earlier build kept: a number from before a restore stays till the feed
    starts again, a create queued with a refused word goes, and a node already behind
    waits for its next change. The build before M4a2c fails on such a number in a store
    written since.

## Baseline run

Historical: the four original Python model checkers passed unchanged during
this design pass, before tags were added to them. The first three counts no
longer reproduce; today's are in the [verification record](tag-verification.md#checks-run).

| Checker | Depth | States | Transitions |
|---|---|---|---|
| Note creation | 12 | 11,265 | 42,119 |
| Note upload | 10 | 19,333 | 59,604 |
| Incoming | 10 | 12,536 | 56,555 |
| Bootstrap | 16 | 4,759 | 9,740 |

The Org observation probe passed after decoding the JSON writer's UTF-8
result before buffer insertion. Its output establishes representation
feasibility on the versions named above, not crash safety or wire correctness.
