# Node tags: first model pass

Status: creation, upload, incoming, bootstrap and pure reconciliation are extended.
Production Emacs serialization and sync are not implemented. This is bounded
protocol evidence, not an end-to-end client test.

## Interfaces and scope

- [tag_model.py](tag_model.py) supplies a finite client normalization preview,
  a separate server fixture oracle, effective local tags and a pure three-way
  reconciliation result. Inputs to the merge are symbolic canonical tag names.
- `None` means an omitted property or an unknown base field, according to its
  position. `()` is known-empty. A replace with an omitted field preserves
  server tags; a create with one defaults to empty.
- Create payloads, upload attempts and bases carry tags. An upload attempt
  freezes its raw tag field, its presence and its expected canonical set.
- A matching success adopts the returned node. The durable model state keeps
  the submitted/accepted correspondence until its raw value is superseded or
  its canonical property write completes. Saving that same raw value retains
  the correspondence. A canonical write checks generation and raw value.
- A recovery read must agree on tags too. `Server Future` is a deliberate
  fixture with no provable client equivalence: success can acknowledge it,
  but an unattributed recovery read cannot establish agreement automatically.
  Slice 0g adds `日本`, which the server stores as itself and the client
  cannot fold, so the model's words are provable only where the real
  client's are; a word equal to a stored tag is proven.
- Reconciliation returns `Content` or a `Review` reason. It uses an existing
  normalization correspondence when supplied. Since slice 0g it reviews an
  unproven local word only where the remote removed a base name, and
  otherwise sends each proven word as its stored form and each unproven
  one as typed ([tags.md](tags.md#when-a-tag-difference-goes-to-review)). Both concurrent renames are
  retained as additions; a union over 50 needs review. Competing prose is
  handed to review. The caller still owns the remote revision and Org write.
- Incoming stores full-node targets and agreed bases, including canonical
  tags, independently of snapshot numbers. A tag-only change needs a property
  write. Local tag saves are divergence even when prose is unchanged. A review
  retains the full remote node; writing the file leaves the base pinned until
  acknowledgment, including across a modeled restart.
- Bootstrap downloads tags with current nodes. Its concurrent tag-change
  fixture advances revision 1 to 2 while the latest snapshot remains 1. A
  staged target is discarded before commit on restart. A body fetch advances
  neither the durable feed cursor nor the required revision's snapshot number.

At the time of this model pass, snapshot was diagnostic metadata only. Techo's
later [decided feed contract](feed-contract.md) supplies `node.snapshot` for body
freshness. These earlier checkers do not model that wire shape or the corrected
page/graph rules; their original bounds/results remain unchanged.

The `Work Space` and `WORK` transformations are explicit fixtures. Other names
are symbolic canonical atoms, not arbitrary Unicode accepted by an algorithm.
This model does not establish Emacs/Chez Unicode compatibility or validate
the server's character rules. The server source checked is `8db1085` (historical: on no branch now).

## Checks run

From the repository root, using Python 3.10 or later (first run on Python 3.15.2 on a macOS machine; rerun in the pinned container on Python 3.12.12 with the same counts):

```sh
python3 -B .plans/check-tag-nodes.py -v
python3 -B .plans/check-tag-mutations.py
python3 -B .plans/check-note-create.py
python3 -B .plans/check-note-upload.py
# historical models of the superseded design:
python3 -B .plans/check-incoming.py
python3 -B .plans/check-bootstrap.py
```

| Check | Result |
|---|---|
| Named tag specifications | 345 named tag specifications pass, including all eight membership truth-table rows and slice 0g's review rule, sound and precise against every folding of a small universe, M1r2's 65 of the restore mark in the create and upload machines ([restore-mark.md](restore-mark.md)), M1r4's 16 of a hold interrupted and of its review, M1a2's one of a new Note's probes lost until its budget is spent, M1a3's one of two new Notes sharing the flag, M1a5's one of a probe not settled meeting a flag another Note set, and M1d6's 14 of a tag reorder with the acknowledgment held |
| Mutation check, [recorded](tag-model-mutations.md) | 396 mutants: 395 killed, 1 survived. The survivor is equivalent: the merge is symmetric in local and remote. M1r2's late `412` `restored` that held a request a second time, once listed as equivalent, is killed since its review: a named spec, and a check that `unknown_request` is never final while a copy with the mark now is out |
| Create exploration | Depth 7 with the request ID: 156,616 states, 542,470 transitions; depth 6 without it: 46,687 states, 181,736 transitions; mid-flight seeds, depth 5: 337,326 states, 1,268,416 transitions; answers late, depth 4: 145,813 states, 563,898 transitions; a backup and a restore, depth 5: 98,744 states, 381,792 transitions; a proxy that strips the mark, depth 7: 106,140 states, 558,048 transitions; a hold interrupted (M1r4), depth 6: 65,640 states, 299,180 transitions; FIFO recovery passed; the authorship oracle agreed with every decision before a restore, the mark's checks after one |
| Upload exploration | With the request ID, depth 5: 135,494 distinct states, 373,939 transitions; without it, depth 4: 23,187 distinct states, 67,097 transitions; mid-flight seeds, depth 4: 136,599 distinct states, 401,366 transitions; given-up IDs mid-flight, depth 3: 74,122 distinct states, 179,125 transitions; two peer actions, depth 4: 21,437 and 27,125 distinct states, 60,156 and 77,125 transitions; three peer actions, depth 3: 9,527 and 10,499 distinct states, 16,612 and 18,821 transitions; a backup and a restore, refusals included, depth 4: 62,758 distinct states, 214,417 transitions; records across a restore, depth 5: 94,204 distinct states, 400,095 transitions; a late refusal after the hold released its request, depth 5: 650 distinct states, 1,265 transitions; an install from before the mark, depth 5: 134,127 distinct states, 376,296 transitions, and with a restore and both its sides in either order: 111,017 distinct states, 367,071 transitions; a proxy that strips the mark, from the sync's read or from every answer, depth 7: 229,492 distinct states, 944,276 transitions, each drain ending at the sync stalled or at rest; a hold interrupted (M1r4), depth 6: 81,682 distinct states, 364,257 transitions; recovery passed; the oracle agreed with every recovery decision before a restore, the mark's checks after one |
| Incoming exploration (historical model) | Depth 10: 37,863 states, 160,853 transitions; recovery passed |
| Bootstrap exploration (historical model) | Depth 16: 4,759 states, 9,740 transitions; offline-copy drain passed |

The first four tag tests failed before the behavioral changes: a tag-only
edit looked clean, prose-only recovery ignored divergent tags, an omitted
field lost server tags, and a create stored its raw normalization fixture.
Later failing-first tests exposed an acknowledgment lost on a same-value
save, a correspondence omitted from reconciliation, redundant correspondences
for already canonical tags, and a premature incoming acknowledgment based on
prose equality alone.

The mutation pass also exposed a weak omission fixture: a remote rename
already removed the base tag, so incorrectly treating the local omission as
empty changed nothing. The corrected fixture keeps that base tag remotely;
the omission-as-empty mutant now fails its named assertion. The full replayable
record is [tag-model-mutations.md](tag-model-mutations.md). The
[mutation runner](mutation_runner.py) runs each mutant against the named
specifications and then the four explorations, and rejects syntax/import
errors as evidence. Logic mutants of the merge replaced eight that
special-cased one truth-table row each.

## Bounds and remaining work

Create/upload exploration retains the original message bound of two, one peer
write and finite local content values. It adds two tag-edit events and a peer tag change.
The exhaustive graph uses the known `Work Space` fixture; unknown equivalence,
omitted fields, guarded canonical writes, cap boundaries, restoration as an
observed remote tag change and create/upload handoff have named traces.
The local generation and immutable client state are abstract durable records;
restart does not reopen SQLite. Server history in the upload model records
observed versions, not retrievable historical snapshots. Incoming retains its
four feed notifications, three nodes, two files and one unsaved buffer, and
adds local tag saves. Bootstrap retains its nine ordered server changes,
one staged response and one-item pages; one change is now a tag-only revision.
Its unchanged state count reflects the same transition shape, not an
unchanged content model. The feed was a proposal at this pass; Techo has since
[decided it](feed-contract.md), with separate focused client checks.

The [following boundary pass](org-tag-boundary.md) tests real property parsing,
buffer guards, local-save recovery and promotion. It also finds that full
Unicode normalization parity does not hold on the measured runtimes. These
model bounds remain unchanged. Account scoping, invalid HTTP requests and
wire serialization remain outside the models. Reconciliation is checked as a
pure handoff, not as a crash-safe remote file application. Bulk commands follow
ordinary node tag support.
