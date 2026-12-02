# Adversarial review of the plans, 2026-11-29

Seven read-only reviewers went through the designs, models and probes under
`.plans/` against the built Techo server (`main` at `eec26de`, slices 1–8
merged). This file is the consolidated result. The scripts they wrote are
beside it, and `output/` holds what each printed when rerun from this layout.

**Verdict.** The safety core holds: fencing, frozen requests, conditional
writes and the feed's wire facts are right. Most of the product has no
design yet, two protocol defects lose data, and the mutation records
overstate what the suites catch.

## How to read the evidence

| Mark | Meaning |
|---|---|
| **Reproduced** | A script here shows it; its output is in `output/` |
| **Checked** | Read in the server source or docs at the cited line |
| **Reported** | A reviewer's reasoned finding, not rerun or reread afterwards |

Rerun everything from the repository root:

```sh
scripts/guix-env sh .plans/reviews/2026-11-29/run-all.sh
```

It rebuilds the working copies under `work/` (untracked), runs 29 scripts in
about three minutes and rewrites `output/`. The three `incoming/` scripts are
not rerun: they load the feed model as reviewed, which M0 slice 0h replaced;
their outputs are kept and their traces are named cases in
`check-feed-contract.py`. The four `outgoing/` scripts are
not rerun either: they load the create and upload models as reviewed (commit
`c7bfbc8`), which M0 slice 0c replaced. Their outputs are kept, and their
traces are named cases in `check-tag-nodes.py` (`OutgoingTests`). Server paths below are relative
to the sibling `../techo` checkout.

## Blockers

### B1. No milestone delivers a usable notebook (Reported)

The only outgoing operation M1–M5 schedule is replacing an existing Note's
content. Creation has a verified machine and no milestone
(`production-worker-and-feed.md`, "Implementation milestones"). There is no
machine for moves, Task commands, archive/trash/purge, link publication, or
creating a Project, Journal, Task or Contact. A Note filed into a new local
Project waits forever: the create waits for its parent, and nothing creates
the parent.

**Do:** design one ordered operation queue per node (create, replace, move,
command, lifecycle, link), each step using the previous response's revision,
with dependencies across nodes. Put creation in M2.

### B2. Upload recovery merges against a stale base (Reproduced)

`output/outgoing-stale_base.txt`, `output/outgoing-base_oracle.txt`.

1. Base is revision 7. Our PUT lands as revision 8; the reply is lost.
2. Another device restores the old text: revision 9.
3. Recovery reads revision 9, which differs from the attempt, and reconciles
   with revision 7 as the base (`note-upload.md`, "remote differs from both").
4. Against that base the remote looks unchanged, so our text wins and is
   uploaded again over the restore.

The same path puts back a tag another device removed. Within the upload
model's own bounds, 157 of 1,825 reconcile entries merge wrongly (69
silently, 88 as needless reviews); adding a peer revert gives 267 of 2,487.

**Do:** when the head is past the expected revision and differs from the
attempt, read `/v1/nodes/{id}/revisions/{expected+1}`. Equal to the attempt
means it landed: use it as the merge base. Different or 404 means it did
not. Unavailable means review, never an automatic merge. The reviewer cites
`src/techo/node-store.sls:1117-1128` for every content write keeping a
snapshot; confirm that before relying on it.

### B3. A definite refusal has no state (Reproduced)

`output/outgoing-refusals.txt`, `output/tags-emoji.txt`.

Delivering a 400, 404 or 409 crashes both models: they know only success,
412, timeout and restart. Requests are frozen, so every retry resends the
refused payload and the user's correction never goes out.

It is easy to hit. Emacs's emoji picker inserts `❤️` with U+FE0F, which the
server refuses (`docs/api.md:749`, `src/techo/chars.sls:88`). The client's
preview calls it "unverified" and sends it. The 400 refuses the whole PUT,
prose included. Other refusals with no handling: a body over 1 MiB (413), a
title over 1,000 characters, a Task status change in a replace (409
`status_fixed`), any write to a trashed node (409 `wrong_state`).

**Do:** add a Refused state with a durable error. 400, 409 and 413 are known
not applied: retire the frozen request and allow a new one. Check locally
what can be checked: v7 ID, sizes, tag count, and the server's fixed lists
of refused characters.

### B4. Promotion deletes the TODO when both files are one file (Reproduced)

`output/local-promo-same-file.txt`.

With the capture target set to the Note's own file, `probe-task-promotion.el`
appends the Task, then writes the precomputed source text over the same
file, then deletes the intent row holding the only other copy. A create is
queued for a Task that exists nowhere.

**Do:** compare paths by truename; refuse the case or do both edits in one
buffer and one save. Keep the extracted subtree until the server
acknowledges the create.

## Design gaps

### Product and Org model

| # | Gap | Evidence |
|---|---|---|
| D1 | **The body contract is undecided for every kind.** Heading level, planning lines, LOGBOOK, nested managed headings and file keywords have no rule. A body with top-level headings from another client escapes the Task's subtree when inserted. | Reported |
| D2 | **Task status conflicts with the server.** A replace may not change `status` or `closed`; the server sets `closed` when the command runs. Custom TODO keywords, repeaters and UTC moments have no mapping. | Checked: `docs/api.md:606-616` |
| D3 | **Delete and archive do not propagate.** `org-archive-subtree` moves the heading to `tasks.org_archive`, outside the scan pattern; the node becomes "missing locally" and stays active elsewhere. | Reproduced: `output/local-archive.txt` |
| D4 | **Trash does not cascade on the server.** Children of a trashed folder stay active, and a new device downloads them with a parent it never fetched. | Checked: `docs/api.md:366-392` |
| D5 | **Existing Org IDs are version 4.** `org-id-uuid` makes v4; the server accepts only v7. Enrolling org-roam files fails or breaks inbound links. | Checked: `docs/api.md:149` |
| D6 | **Links are never published.** `id:` links stay prose, so backlinks are empty for other clients. No milestone schedules it. | Reported |
| D7 | **Non-Org content is invisible.** A `text/markdown` Note is an unsupported projection forever. | Reported |
| D8 | **Authentication is undesigned.** No login flow, no `auth-source`, no handling of the 100-key cap, the login rate limit or a password reset revoking every key. Scope identity is undefined. | Reported |
| D9 | **Nothing orders operations across nodes.** Promotion can strip the Note while the Task create fails. | Reported |
| D10 | **Prose conflicts always go to Ediff,** even on different lines, and a modified shared buffer defers every node in it. LOGBOOK and clock churn make both common. | Reported |

### Outgoing

| # | Gap | Evidence |
|---|---|---|
| O1 | **A trashed node becomes a clean base, then livelocks.** The upload version has no lifecycle state or parent. After a lost reply and a remote trash, the next save loops on 409 `wrong_state`. | Reproduced: `output/outgoing-refusals.txt` |
| O2 | **A lost 201 plus any remote change always goes to review,** though revision 1 always has a snapshot that could attribute it. | Reported |
| O3 | **404 after 412 is a dead end.** A purged ID is unusable for everyone and no re-key operation is designed. | Reported |
| O4 | **Props are compared literally on a 201,** but the server fills Task defaults and rewrites Contact props. | Reported |

### Incoming

| # | Gap | Evidence |
|---|---|---|
| I1 | **Slice 9 will expire every stored cursor.** The 410 policy quarantines all frozen uploads with no automatic resend, so a server upgrade sends every pending edit to manual reconciliation. | Checked: `.plans/progress.md:116-125` in techo |
| I2 | **The model parses the cursor,** rejecting anything but 48 hex digits, against the plan's own rule. A format change wedges the feed. | Checked: `feed_model.py:57` |
| I3 | **The client contradicts the server on 404.** The server says a 404 on a node read means purged; `feed-contract.md:55`, `bootstrap.md:61` and the production plan say it does not. | Checked: `docs/api.md:1028` |
| I4 | **Own writes are outside rollback detection.** After a server restore, revisions are reused and a later `If-Match` can overwrite another device's edit. | Reported; trace T3 in `output/incoming-traces.txt` |
| I5 | **A remote purge strands offline edits** under a dead ID. | Reported |
| I6 | **The model never folds GET metadata into heads,** so it can pair a revision-5 title with a revision-6 body. | Reproduced: T1 in `output/incoming-traces.txt` |
| I7 | **An old-epoch body callback is accepted after a rebuild.** | Reproduced: T4 in `output/incoming-traces.txt` |
| I8 | **Scan-plus-replay misses archived and trashed nodes** and their links; the server offers `?state=` and `direction=in`. | Reported |
| I9 | **The links-refresh fence starves** while pages keep arriving. | Reproduced: T2 in `output/incoming-traces.txt` |
| I10 | **Durable records lack the graph cache, tombstones and refresh fences.** | Reported |

### Tags

| # | Gap | Evidence |
|---|---|---|
| T1 | **Non-English tags go to manual review routinely.** `reconcile` reviews whenever local tags hold an unverifiable word, even when the remote never touched tags. `日本` is unverifiable. | Checked: `tag_model.py` `reconcile` |
| T2 | **Org's own commands do not clear tags.** `org-entry-delete` removes the line, which reads as "keep agreed tags". An empty value reads as invalid and blocks the node. | Reproduced: `output/tags-org-attack.txt` |
| T3 | **A bulk rename can be undone by the user's own queue.** An offline create carrying the old tag lands after the rename finishes. | Reported |
| T4 | **The bulk-command machine is stale.** It assumes no feed and a refresh pass per step, and requires freezing canonical names the client cannot compute. | Reported |
| T5 | **Reordering the same tags triggers an upload,** against "reordering is not an edit". | Reported |
| T6 | **Native Org tag tools never see `TECHO_TAGS`,** and tags set with `C-c C-q` silently never sync. | Reported |

### Local boundary

| # | Gap | Evidence |
|---|---|---|
| L1 | **Nested SQLite transactions commit partial work.** `sqlite-transaction` returns nil when one is open; the inner commit commits the outer work. | Reproduced: `output/local-sql3.txt` |
| L2 | **Org saves are not fsynced; SQLite is.** After power loss the acknowledgment can be durable and the file not. The probes pass unchanged with `synchronous=OFF`. | Reproduced: `output/local-nosync-*.txt` |
| L3 | **The "non-yielding" write runs save hooks and can prompt.** A hook that yields lets a timer change the file; the save fails and remote text is left in the buffer. | Reproduced: `output/local-save.txt`, `output/local-save2.txt` |
| L4 | **Quitting between intent and save forces a manual review** of a file that was never touched. | Reproduced: `output/local-scan.txt` |
| L5 | **Promotion links do not resolve through Org.** Nothing registers the new ID with `org-id`. | Reproduced: `output/local-promo.txt` |
| L6 | **Promotion destroys unsaved edits** in an open capture buffer. | Reproduced: `output/local-promo-dirty.txt` |
| L7 | **The scope scan crashes on `.#` lock files** and flips content on sync-conflict copies. | Reproduced: `output/local-scan.txt`, `output/local-crashlock.txt` |
| L8 | **External changes are invisible until restart,** then upload as local edits. A backup or git restore overwrites newer server edits. | Reported |
| L9 | **A live-buffer apply resets point and folding,** and ordinary undo reverts the remote change. | Reproduced: `output/local-live.txt` |
| L10 | **`require-final-newline` and coding systems change what is written,** so a valid target is never acknowledged. | Reproduced: `output/local-save.txt` |
| L11 | **Dirty-buffer guards match the exact path only;** a buffer visiting through a symlink is missed. | Reproduced: `output/local-scan.txt` |
| L12 | **A full rescan of 2,000 Notes takes about 0.9 s** against a proposed 50 ms budget. | Reproduced: `output/local-live.txt` |
| L13 | **SQLite's default busy timeout is 0,** and a locked database makes the save hook's error escape the user's save. | Reproduced: `output/local-sql2.txt`, `output/local-hook.txt` |

## The verification is weaker than recorded

Each mutation runner pairs a mutant with the one test written to kill it,
so "N of N caught" measures that pairing. Mutants written without looking
at the tests mostly survive:

| Suite | Independent mutants surviving | Output |
|---|---|---|
| Feed model, 24 cases | 18 of 20 | `incoming-mutate.txt` |
| Incoming-write ERT, 27 specs | 11 of 11 | `local-mutate.txt` |
| Create and upload explorations | 2 of 3 | `outgoing-mutants.txt` |
| Tag model, 59 specs and both explorations | 3 of 4 | `tags-py-mutants.txt` |
| Org tag boundary, 29 in-process ERT specs | 6 of 6 | `tags-el-mutant2.txt` |

Some survivors are harmful, not cosmetic:

- Feed: a body fetched forever, a permanent wedge after a 410, catch-up
  reported two items early (`output/incoming-mutant_traces.txt`).
- Incoming write: a revision-6 target overwrites the file and moves the
  base from 7 back to 6 (`output/local-mut-harm-m1.txt`).
- Tags: a local tag addition silently dropped when the remote is unchanged.

Other weaknesses:

- The create and upload explorations accept any review or reconcile state
  as a valid end, so they cannot see a wrong merge or a needless review.
- `reconcile` and `merge_tags` are never explored; the eight `membership-*`
  mutants are killed by construction.
- `check-incoming.py` and `check-bootstrap.py` model the superseded
  two-cursor design. One of their rules, skipping items at or below the
  base revision, is what the server forbids for link events.
- The Python models have no link to the Elisp that will ship. Nothing
  replays their traces against production transition functions.
- Several quoted figures are never printed by the scripts: the six crash
  checkpoints, the 32-step recovery bound, the five server configurations.

## What held up

- All 15 checks pass in the container and every current count in the
  records reproduces (`replay/`). The four model checkers are deterministic.
- All ten "Wire facts" rows hold against the built server. Body freshness,
  full replay and catch-up termination are correct.
- `If-None-Match: *` creation, the `If-Match` compare-and-swap, token
  fencing and frozen-request immutability are sound.
- The tag normalisation order, the merge formula and the JSON property
  round trip are correct (`output/tags-roundtrip.txt`).
- Restart never recreates a write permission; late tokens are fenced.
- SQLite's exclusive locking mode works as an ownership lock and releases
  on SIGKILL (`output/local-sql2.txt`).
- No broken local links in the plans (`output/staleness-links.txt`).

## Stale records

- About ten places still say slice 8 is in progress or the feed does not
  exist: `README.md`, `progress.md`, `feed-contract.md`,
  `production-worker-and-feed.md`, `tags.md`.
- Server commits `2f0075a` and `8db1085` are on no branch; the HTTP probe
  pins the first and works only until git collects it.
- `tags.md` "Baseline run" quotes state counts that no longer reproduce.
  `tag-verification.md` cites Python 3.15.2 and `sync.md` SQLite 3.54.1;
  neither was found on this host.
- `org-format.md` calls project membership a working proposal and
  `incoming.md` calls itself a draft; the production plan treats both as
  accepted.
- `tags.md` still says to always fetch the node on a tag change, which the
  feed contract no longer requires.

## Recommendation

Hold M1 as cut and do three things first.

1. **Decide the missing design:** the body contract per kind, the Task
   status mapping, delete and archive semantics, the ID policy for existing
   Org files, authentication, and the ordered operation queue of B1.
2. **Fix the two protocol defects:** the true merge base (B2) and the
   Refused state (B3). Add precision properties and a merge-base oracle to
   the explorations so the models can see them.
3. **Run a thin slice against the real server** before M1's infrastructure:
   log in, enrol one Note, save to PUT, poll the feed, apply a remote edit
   to a closed file. Replace the paired mutation runners with independent
   ones.

## Files

| Path | What it is |
|---|---|
| `run-all.sh` | Rebuilds `work/` and reruns every script into `output/` |
| `outgoing/` | Stale-base traces, refusal traces, mutants and the merge-base oracle |
| `incoming/` | Feed-model mutants, traces on the unmutated model, harmful-mutant traces |
| `local/` | Emacs experiments on saves, scans, SQLite, promotion and live buffers; `variants/` holds the four one-patch variants |
| `tags/` | Org property attacks, round trips, emoji cases and mutants of both tag layers |
| `staleness/links.py` | Link and anchor check for `.plans/*.md` |
| `replay/` | Output of the 15 project checks, replayed once in the container |
| `output/` | Output of each review script |

The reviewers' work was not itself reviewed line by line. Findings marked
Reported should be reproduced before a design changes because of them.
