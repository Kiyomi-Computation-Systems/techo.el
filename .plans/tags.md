# Tags in the Emacs client

Status: **accepted** by the owner on 2026-11-28. The server contract is
implemented; the production client remains unimplemented. Creation, upload,
incoming, bootstrap and pure reconciliation now cover tags within the
[recorded model bounds](tag-verification.md). The [Org boundary and persistence
probes](org-tag-boundary.md) are checked; full Unicode normalization parity
does not hold on the measured runtimes. Earlier results retain their original,
narrower bounds. The production client is still pending.

Server snapshot read: `8db1085` on `slice-7a-tags`, with a clean working tree
(historical: that commit is on no branch now). The normalization probe was
rerun at the server pin, `eec26de`, on 2026-11-30.

Read with [Org format](org-format.md), [sync](sync.md),
[creation](note-create.md), [upload](note-upload.md),
[incoming](incoming.md) and [bootstrap](bootstrap.md).

## Accepted decisions

| Question | Decision |
|---|---|
| Where node tags live in Org | One direct `TECHO_TAGS` property, a JSON array, for every kind |
| Concurrent changes to tags | Merge additions and removals by canonical tag name; review a result over the server cap |
| Account-wide commands | A separate durable operation, with repeated server steps and ordinary per-node reconciliation |

Implement the node format and node sync before exposing account-wide commands.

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
- The tag editor works on a list with completion from the local index. Users
  need not edit JSON. Editing the property by hand remains possible offline.
- New captures default to `[]`. Imported server nodes store the canonical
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

A matching successful response is authoritative: record its returned node,
including tags and revision, as the base. If normalization changes the local
spelling, prepare a guarded metadata write using the incoming-write protocol.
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

## Account-wide command workflow

Scope each durable command to its original server and account. Freeze its
identity, rename/remove kind, exact request, canonical name(s), phase and
request token before dispatch. A credential or configuration change must not
retarget it to another account. Changing its names starts a separate command.

| State/event | Effect and next state |
|---|---|
| Queued, dispatch | Persist Awaiting and a fresh token; POST the frozen command without node preconditions. |
| Awaiting, matching 200 with `left > 0` | Persist the observation, schedule a refresh pass for known nodes, return to Queued. Yield between steps. |
| Awaiting, matching 200 with `left = 0` | Persist server completion and a refresh obligation atomically; retire the token. |
| Awaiting, timeout, restart or ambiguous failure | Keep the frozen command; retry with a fresh token and backoff. An earlier request can still execute. |
| Definite refusal | Preserve the command and error; wait for credentials, corrected input or explicit cancellation as appropriate. Do not spin on a permanent refusal. |
| Late callback with retired token | Ignore it. It cannot overwrite a later observation or revive a completed command. |
| Stop requested | Stop dispatching steps. An in-flight step may still land; retain a refresh obligation. No rollback is implied. |

Do not sum returned counts as an exact total: a lost response hides completed
work. `left` is a server observation, not a monotonic progress counter. Another
client can add the source tag between steps. Completion means no carriers
were left when that response's transaction ran, not that the name is reserved
or cannot return. Serialize locally initiated bulk commands per account.

Retries do not provide exactly-once execution. A delayed request may affect
nodes tagged after the first request, including after an observed completion.
Local serialization cannot fence that request at the server. Stronger ordering
would need a server operation identity/status contract; do not promise it in
the UI or use count responses as proof of an atomic global rename.

The response names no affected nodes. Do not rewrite every local tag set from
its counts. Refresh known nodes through normal reconciliation, preserving dirty
buffers and offline edits. With no usable change feed yet, use a durable pass
over the local index; once the feed exists, reconcile its per-node obligations
too. A command with an unknown outcome requires conservative refresh of known
nodes. Newly discovered nodes arrive through ordinary bootstrap/incoming sync.
Track server completion separately from local freshness, and show a pending
refresh if it is offline. Never advance the feed cursor from a POST response.

## Implementation and verification backlog

The [first model pass](tag-verification.md) completes the create/upload and
incoming/bootstrap extensions and pure reconciliation interface below. The
mutation evidence is separate from the original baseline. The [boundary
pass](org-tag-boundary.md) adds direct property parsing, guarded buffer writes,
actual save/promotion crash probes and measured normalization compatibility.
The [incoming-write pass](incoming-write-verification.md) now checks the real
file-write/base-ack crash boundaries and a live HTTP case. Next is the complete
node projection and guarded reconciliation application; full Unicode candidate
normalization remains disabled.

1. The functional-core model interfaces and per-name merge are checked. The
   direct-property parser is prototyped; production implementation remains pending.
   Keep account-wide commands after node tag support and preserve earlier
   evidence with its original bounds.
2. Complete for the prototypes: direct file/heading properties, inherited
   tags, unusual names, malformed values and sibling preservation. The actual
   server comparison records the supported ASCII proof domain and Unicode
   mismatches; it does not establish full Unicode parity.
3. Complete in the first model pass: create/upload content plus tags, with
   named traces for tag-only edits; normalization on 201/200; newer tag edits
   after dispatch;
   lost responses; remote rename/removal; tags restored from history; and a
   tag-only occupied-ID mismatch. Include the create-to-upload handoff.
4. Complete for the models: incoming/bootstrap with tag-only revisions that
   have no historical snapshot, a metadata write racing a local save, and a
   restart on each side
   of the modeled file/SQLite acknowledgment. Actual local-save recovery and
   promotion probes now carry tags. Remote incoming write/ack persistence is
   checked in the combined probe, with its projection and concurrency limits.
5. After node tag support, model bulk commands: lost step replies,
   duplicate/late requests, restart, growing `left`, account changes and
   completion before local refresh.
   Verify cancellation preserves possible server effects and refresh work.
6. For each new assertion, break the specific property in a scratch copy,
   observe that named assertion fail for that reason, restore and rerun.
   Record mutants and bounds alongside the new results. Old state counts are
   not evidence for the extended models.

## Resume checklist

- Read the current server [tag contract](../../techo/docs/api.md#tags) and
  [pure rules](../../techo/src/techo/tags.sls); recheck its branch and revision.
- Follow the accepted decisions above and the evidence in org-tag-boundary.md.
  Resume with the complete node projection and reconciliation application;
  do not enable the Unicode normalization candidate as an authority.
- Preserve the existing untracked planning files; do not reset or replace them.
- Run original model checks as a baseline, then report new bounds separately.
- Keep feed integration conditional on the server's eventual feed contract.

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
