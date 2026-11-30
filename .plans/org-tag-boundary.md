# Org tag boundary and persistence

Status: prototype boundary checked on Emacs 30.2, Org 9.7.11 and built-in
SQLite, with the actual Techo tag library on Chez 10.4.1. All implementation
here is under `.plans`; it is not a production sync client.

## What is implemented

[org-tags.el](org-tags.el) reads direct drawer entries and returns one of
`(:status absent)`, `(:status invalid)` or `(:status present :tags VECTOR)`.
The empty vector is present, never absent. Raw spelling, array order and
duplicates survive parsing; normalization belongs to the server/proof step.
The reader checks raw array/member caps. Duplicate property lines,
continuations, malformed JSON, wrong JSON shapes and an unterminated drawer
are invalid. Reading preserves the buffer, point and modification flag.

The writer finds one direct ID in the widened buffer. It defers a modified
buffer, refuses duplicate/missing IDs or a stale full-node image, and refuses
to repair malformed metadata implicitly. It changes only the selected
property, preserving sibling headings, native labels and prose. JSON bytes
are decoded as UTF-8 before insertion. The caller still selects managed
files/kinds and saves the buffer; `written` does not mean durable or synced.

## Normalization compatibility

[check-tag-normalization.py](check-tag-normalization.py) imports the sibling's
actual `(techo tags)` through [tag-oracle.sps](tag-oracle.sps). It compares a
candidate Emacs port and the restricted preview against that oracle. No sibling
source is copied or changed. The result records source hashes, runtimes and
the deterministic corpus hash in [tag-normalization-results.json](tag-normalization-results.json).

The recorded run is the pinned one: server `eec26de`, Chez 10.4.1, Emacs 30.2
and Python 3.12.12, on 2026-11-30. The first run used a newer Python on a
macOS machine, whose Unicode tables generate a wider corpus; its figures are
kept beside it.

| Measure | Pinned run | First run (historical) |
|---|---|---|
| Corpus, distinct strings | 33,010; generator Unicode 15.0.0 | 33,445; generator Unicode 17.0.0 |
| ASCII inputs, including every one- and two-character ASCII string | 16,657 | 16,657 |
| Restricted ASCII preview differences | 0 | 0 |
| Unproven non-ASCII words incorrectly claimed by the restricted preview | 0 | 0 |
| Candidate Unicode differences | 837 | 1,094 |
| Server accepts, candidate refuses | 792 | 1,049 |
| Both accept, different stored spelling | 45 | 45 |

Two concrete mismatches, the first from the first run's wider corpus:

- `A` followed by U+0897 is accepted by Techo, but Emacs calls U+0897
  unassigned and the candidate refuses it.
- U+1680 followed by capital sigma U+03A3 becomes U+03C3 on Techo and
  U+03C2 in the Emacs candidate. Both results are accepted words, but different.

**Do not use the full Unicode candidate as an authority.** The restricted
preview in [tag-normalize.el](tag-normalize.el) handles ASCII with explicit
character rules, independent of the buffer's customizable case table. A
failing-first test established that `downcase` could otherwise turn `A` into
`z` under a custom buffer table.

A new non-ASCII word returns `unverified`, not `invalid`. Preserve and send
it to the server; a matching successful response supplies its canonical
form. Recovery requires proof of agreement or review, as the models specify.
An exact word already present in an agreed canonical server representation
can be reused without folding it. `techo-tag-preview-with-known` checks that
membership before the restricted preview. Its known-word argument must come
from server data, not local drafts. The prototype does not yet assemble a
whole-set wire payload or implement the request worker.

## Actual file and SQLite probes

[probe-save-recovery.el](probe-save-recovery.el) now keeps tag field presence,
raw tags, canonical base tags, frozen request tags and the normalization
correspondence in SQLite. A tag-only save increments the local generation.
SQL NULL (omitted) and text `[]` (explicit clear) remain distinct. A same-value
raw save retains its acknowledgment; a superseding value retires it.

Eight fixtures run at three interruption points: after the file save,
before the SQLite transaction commits, and after commit. The disposable
writer is killed with SIGKILL, then its database is reopened and rescanned
twice. **All 24 cases pass.** Fixtures cover capture, an existing upload,
normalization acknowledgment, omitted and empty values, a tag-only change,
omitted-to-empty and a superseded acknowledgment. Bases and frozen attempts
remain unchanged. These are successful-save/process-crash checks, not power-loss
or interrupted-file-replacement guarantees.

The base, attempt and acknowledgment are seeded fixture state; this checks
their local durability, not how an HTTP worker first establishes them.

[probe-task-promotion.el](probe-task-promotion.el) carries direct `TECHO_TAGS`
through extraction, intent persistence and recovery. The original 14
interruption/review cases pass with Unicode tags; a separate missing-property
case confirms that a Task borrows neither the Note's, ancestor's nor capture
file's tags. Native heading labels still survive. Both save-hook/rescan cases
in [probe-promotion-hooks.el](probe-promotion-hooks.el) pass with the tagged fixture.

## Verification and replay

```sh
emacs -Q --batch -l .plans/check-org-tags.el -f ert-run-tests-batch-and-exit
python3 -B .plans/check-org-tag-mutations.py
scripts/server-env python3 -B .plans/check-tag-normalization.py  # on the host
emacs -Q --batch -l .plans/probe-save-recovery.el -f techo-probe-save-recovery
emacs -Q --batch -l .plans/probe-task-promotion.el -f techo-probe-task-promotion
emacs -Q --batch -l .plans/probe-promotion-hooks.el -f techo-probe-promotion-hooks
```

The normalization probe expects a sibling `../techo` with its pinned
`jsonparse` and `byte-machine` trees present; `--server PATH` selects another
checkout. It does not fetch dependencies. Its Unicode corpus follows the
generator's tables, so compare the recorded corpus hash when changing Python.

**56 ERT specifications pass.** The mutation run reports **77 mutants: 77 killed, 0 survived**. Two
blind sets are among them, each written without reading the tests: of the
first, all 6 survived; of the second, written after the first set's specs,
12 of 13 did. A third set would likely find more. Each mutant runs against the whole suite ([mutation_runner.py](mutation_runner.py)); a syntax or load error is not evidence.
See [org-tag-mutations.md](org-tag-mutations.md). The checks include
the real crash fixtures, JSON escaping, Unicode byte/text boundaries, node
isolation and the restricted proof domain.

## Next

- The [incoming-write pass](incoming-write-verification.md) now checks remote
  prepared writes across the file-save/base-ack boundary, including modified
  buffers and a real HTTP tag-only revision. Its remaining limits are recorded
  separately from this boundary pass.
- Design the complete Org body serializer and node projection. The Note
  save probe has a minimal fixture reader; the prototype index is not a
  dispatcher and does not implement per-node invalid-input isolation.
- Connect the model transitions to a request worker and durable queue, keeping
  unknown normalization separate from rejection and preserving frozen field
  presence. Build completion/editing commands on that boundary afterward.
- Revisit full Unicode parity only with additional evidence; no current
  measurement justifies enabling the Unicode candidate automatically.
