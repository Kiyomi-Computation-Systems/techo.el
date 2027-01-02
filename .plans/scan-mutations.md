# Slice M5 A2's scan: mutation evidence

Mutants of the scan, [techo-scan.el](../techo-scan.el), each run against the specs of
[techo-scan-test.el](../test/techo-scan-test.el) that a mutant names. Only the guards on a person's text have one: a
name that is taken, a name the scan would skip, an ID in two places, an ID in a file that
cannot be read. Each names the spec written to kill it. The rules are
[org-format.md](org-format.md)'s, "Local files".

36 mutants: 36 killed, 0 survived.

A quick run wrote this record, each mutant in its own scratch copy.
0 met only the tests the previous record names for them, and one of
those failed: their rows say "(its recorded tests, run alone)" and name
only those that failed. The other 36 met the whole suite and stopped
at the first check that failed; there, a check that did not load, or ran
a different number of tests from the baseline, would have stopped the run.
A quick record does not show that every test is failed by some mutant;
a whole run does.

Baseline: `scan-ert` 27 tests.

## Killed

| Mutant | File | Verdict | First failing check and tests |
|---|---|---|---|
| `name-there-is-free` | `techo-scan.el` | killed | scan-ert: `a-name-with-anything-at-it-is-taken`, `a-taken-name-gets-the-id`, `the-facts-now-see-what-is-there` and 1 more |
| `name-compared-with-its-case` | `techo-scan.el` | killed | scan-ert: `a-name-a-buffer-visits-is-taken`, `a-name-a-record-or-an-intent-names-is-taken`, `a-name-whose-trash-or-archive-is-there-is-taken` and 4 more |
| `name-of-a-trash-is-free` | `techo-scan.el` | killed | scan-ert: `a-name-whose-trash-or-archive-is-there-is-taken` |
| `name-of-an-archive-is-free` | `techo-scan.el` | killed | scan-ert: `a-name-whose-trash-or-archive-is-there-is-taken` |
| `name-a-buffer-visits-is-free` | `techo-scan.el` | killed | scan-ert: `a-name-a-buffer-visits-is-taken`, `the-facts-now-see-what-is-there` |
| `name-with-an-auto-save-is-free` | `techo-scan.el` | killed | scan-ert: `a-name-with-unsaved-work-beside-it-is-taken` |
| `name-with-a-lock-is-free` | `techo-scan.el` | killed | scan-ert: `a-name-with-unsaved-work-beside-it-is-taken` |
| `name-a-record-names-is-free` | `techo-scan.el` | killed | scan-ert: `a-name-a-record-or-an-intent-names-is-taken`, `a-record-by-another-name-of-the-directory-counts`, `the-facts-now-see-what-is-there` |
| `name-with-a-backup-is-free` | `techo-scan.el` | killed | scan-ert: `a-name-with-a-backup-is-taken` |
| `name-just-chosen-is-free` | `techo-scan.el` | killed | scan-ert: `a-name-a-record-or-an-intent-names-is-taken` |
| `buffer-s-true-name-not-asked` | `techo-scan.el` | killed | scan-ert: `the-facts-now-see-what-is-there` |
| `record-s-true-name-not-asked` | `techo-scan.el` | killed | scan-ert: `a-record-by-another-name-of-the-directory-counts` |
| `unsaved-work-elsewhere-not-asked` | `techo-scan.el` | killed | scan-ert: `unsaved-work-kept-elsewhere-takes-the-name`, `what-is-kept-elsewhere-is-known-by-any-name` |
| `backup-elsewhere-not-asked` | `techo-scan.el` | killed | scan-ert: `a-backup-kept-elsewhere-takes-the-name`, `what-is-kept-elsewhere-is-asked-under-both-names`, `what-is-kept-elsewhere-is-known-by-any-name` |
| `elsewhere-not-asked` | `techo-scan.el` | killed | scan-ert: `a-backup-kept-elsewhere-takes-the-name`, `unsaved-work-kept-elsewhere-takes-the-name`, `what-is-kept-elsewhere-is-asked-under-both-names` and 1 more |
| `elsewhere-asked-by-the-true-name-alone` | `techo-scan.el` | killed | scan-ert: `what-is-kept-elsewhere-is-asked-under-both-names` |
| `elsewhere-asked-by-the-given-name-alone` | `techo-scan.el` | killed | scan-ert: `what-is-kept-elsewhere-is-asked-under-both-names` |
| `kept-by-a-link-s-name-not-known` | `techo-scan.el` | killed | scan-ert: `what-is-kept-elsewhere-is-known-by-any-name` |
| `taken-not-asked` | `techo-scan.el` | killed | scan-ert: `a-name-with-a-backup-is-taken`, `a-taken-name-gets-the-id` |
| `skipped-name-chosen` | `techo-scan.el` | killed | scan-ert: `a-skipped-name-is-never-chosen` |
| `unfit-not-asked` | `techo-scan.el` | killed | scan-ert: `a-skipped-name-is-never-chosen` |
| `id-twice-takes-the-first` | `techo-scan.el` | killed | scan-ert: `an-id-found-twice-is-held-and-named` |
| `id-line-not-read-is-free` | `techo-scan.el` | killed | scan-ert: `an-id-found-twice-is-held-and-named`, `an-id-line-that-says-more-still-holds`, `an-id-no-drawer-read-has-is-not-free` |
| `nul-bytes-read-as-text` | `techo-scan.el` | killed | scan-ert: `a-nul-byte-holds-everything` |
| `nul-holds-nothing` | `techo-scan.el` | killed | scan-ert: `a-directory-not-read-holds-everything`, `a-file-that-cannot-be-read-is-not-empty`, `a-nul-byte-holds-everything` |
| `id-in-raw-bytes-is-free` | `techo-scan.el` | killed | scan-ert: `an-id-in-a-file-not-read-waits` |
| `conflict-markers-read-as-text` | `techo-scan.el` | killed | scan-ert: `an-id-in-a-file-not-read-waits` |
| `directory-not-read-holds-nothing` | `techo-scan.el` | killed | scan-ert: `a-directory-not-read-holds-everything` |
| `file-not-read-is-empty` | `techo-scan.el` | killed | scan-ert: `a-file-that-cannot-be-read-is-not-empty` |
| `link-not-looked-behind-is-dangling` | `techo-scan.el` | killed | scan-ert: `a-link-not-looked-behind-holds-everything` |
| `linked-folder-not-entered` | `techo-scan.el` | killed | scan-ert: `a-folder-with-a-marker-is-another-tree-s`, `a-linked-folder-is-entered-like-a-folder` |
| `another-tree-s-folder-entered` | `techo-scan.el` | killed | scan-ert: `a-folder-with-a-marker-is-another-tree-s` |
| `folder-named-tilde-is-home` | `techo-scan.el` | killed | scan-ert: `a-folder-named-tilde-is-not-home` |
| `id-in-a-skipped-file-is-free` | `techo-scan.el` | killed | scan-ert: `an-id-in-a-skipped-file-is-not-free` |
| `skipped-file-not-yet-searched-is-free` | `techo-scan.el` | killed | scan-ert: `a-skipped-file-not-searched-is-named` |
| `id-line-with-more-in-it-is-free` | `techo-scan.el` | killed | scan-ert: `an-id-line-that-says-more-still-holds` |
