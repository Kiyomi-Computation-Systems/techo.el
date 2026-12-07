"""Mutants of techo-machine.el, its design note, the trace export and the models, each against the whole suite.

The suite is the machines' ERT (static checks, the replay of every named
trace, every named and explored key taken by exactly one row, the witnessed
literals and machines.md's vocabulary),
then the export's own check: regenerating the named traces from the models
gives the committed files byte for byte. A table mutant must fail the ERT. An
export mutant changes what the named traces say. A model mutant changes what
a model does: the regenerate check must see it, or the model's own named
specs, which the export runs, fail. The explored keys' check takes minutes
and is not run here (`make check-models` runs it). The scratch copies keep
the repository's layout.
"""

import os
from pathlib import Path
import sys

from mutation_runner import Check, Mutant, Suite, main

PLANS = Path(__file__).resolve().parent
ROOT = PLANS.parent
M = 'techo-machine.el'
D = '.plans/machines.md'
X = '.plans/machine_traces.py'
G = '.plans/machine_tables.py'
C = '.plans/check-note-create.py'
U = '.plans/check-note-upload.py'
O = '.plans/check-operations.py'
MODELS = ('.plans/check-tag-nodes.py', C, U, '.plans/check-incoming.py', '.plans/check-bootstrap.py',
          '.plans/tag_model.py', O, '.plans/check-operations-specs.py')
TRACES = tuple(f'test/traces/{m}{kind}.json' for m in ('create', 'upload', 'queue', 'sync')
               for kind in ('', '-explored'))
FILES = (M, D, 'test/techo-machine-test.el', X, G) + MODELS + TRACES
ERT = 'techo-machine-test.el'
TABLES = 'machine_tables.py --check'

# The step function: how a table is read. Written blind to which test fails.
STEP = (
    ('negation-ignored', '      (not (memq (cadr literal) facts))', '      (memq (cadr literal) facts)'),
    ('last-literal-ignored', '(while (and guard (techo-machine--literal-holds-p (car guard) facts))',
     '(while (and (cdr guard) (techo-machine--literal-holds-p (car guard) facts))'),
    ('ambiguity-unnoticed', '          ((cdr rows)\n', '          ((cddr rows)\n'),
    ('no-transition-silent', "    (cond ((null rows)\n           (signal 'techo-machine-no-transition",
     "    (cond ((null rows)\n           (list state 'techo-machine-no-transition"),
    ('effects-shared', '(copy-sequence (nth 4 (car rows)))', '(nth 4 (car rows))'),
    ('facts-dropped', '  (and (consp event) (cdr event)))', '  nil)'),
    ('machine-untested', '                                       techo-machine-sync)\n',
     "                                       techo-machine-sync\n                                       '(:name incoming))\n"),
)

# The tables. For each machine: a changed next state, an effect dropped, one
# added, two swapped, a row removed, a guard inverted, guard literals dropped
# (T1 and T2 are the review's, moved to the rows the rebuilt tables hold);
# and one per static check.
CREATE = (
    ('create-next-changed', '(review recheck ((not base-known)) fetching', '(review recheck ((not base-known)) checking'),
    ('create-effect-dropped', '(queued flag-set () queued (clear-flag-fresh set-flag))',
     '(queued flag-set () queued (set-flag))'),
    ('create-effect-added', '(refused retry () queued (clear-refused))', '(refused retry () queued (clear-refused set-flag))'),
    ('create-effects-swapped', '     (checking dispatch ((not mark-unheld) (not syncing) held frozen\n                         budget-spent (not fresh) flag-set covered) stalled\n               (set-result set-stage))',
     '     (checking dispatch ((not mark-unheld) (not syncing) held frozen\n                         budget-spent (not fresh) flag-set covered) stalled\n               (set-stage set-result))'),
    ('create-row-removed', '     (stalled save ((not refused-differs)) stalled (set-save))\n',
     ''),
    ('create-guard-inverted', '     (creating precondition-failed (bare live (not own-write) covered\n                                    (not may-have-landed) echo given-up-open\n                                    holds-frozen budget-left) looking\n               (set-flag set-outcome))',
     '     (creating precondition-failed (bare live (not own-write) covered\n                                    (not may-have-landed) echo holds-frozen\n                                    budget-left (not given-up-open)) looking\n               (set-flag set-outcome))'),
    ('T1-create-literal-dropped', '     (creating created ((not mark-old) (not mark-new) (not syncing) (not held)\n                        bare (not live) own (not given-up) (not maker)\n                        (not base-known) (not at-rest) (not uncertain-review)\n                        parent-intended (not tags-acknowledged) (not own-write)\n                        covered may-have-landed echo (not given-up-open)\n                        budget-left) established\n               (clear-frozen clear-head clear-tag-ack set-base set-outcome\n                write-given-up write-maker-parent write-request-count))',
     '     (creating created ((not mark-old) (not mark-new) (not syncing) (not held)\n                        bare (not live) own (not given-up) (not maker)\n                        (not base-known) (not at-rest) (not uncertain-review)\n                        parent-intended (not own-write) covered may-have-landed\n                        echo (not given-up-open) budget-left) established\n               (clear-frozen clear-head clear-tag-ack set-base set-outcome\n                write-given-up write-maker-parent write-request-count))'),
    ('create-own-write-dropped', '     (fetching revision ((not mark-new) (not bare) live tags-acknowledged\n                         (not own-write) covered) checking\n               (clear-tag-ack set-base))',
     '     (fetching revision ((not mark-new) (not bare) live tags-acknowledged\n                         covered) checking (clear-tag-ack set-base))'),
    ('create-budget-left-dropped', '                     (not may-have-landed) (not may-have-applied)\n                     (not given-up-open) holds-frozen (not budget-left))\n              creating\n              ())',
     '                     (not may-have-landed) (not may-have-applied)\n                     (not given-up-open) holds-frozen) creating ())'),
    ('create-state-undeclared', '     (creating unauthorized ((not syncing) (not held) bare (not asked-held)\n                             (not no-node) live (not own-write) covered\n                             may-have-landed (not given-up-open)) stalled\n               (set-result set-stage))',
     '     (creating unauthorized ((not syncing) (not held) bare (not asked-held)\n                             (not no-node) live (not own-write) covered\n                             may-have-landed (not given-up-open)) stall\n               (set-result set-stage))'),
    ('create-fact-unused', '    :facts (mark-old mark-new mark-none mark-unheld syncing held bare',
     '    :facts (spare mark-old mark-new mark-none mark-unheld syncing held bare'),
    ('create-effect-undeclared', '    :effects (clear-covered clear-flag clear-flag-fresh clear-frozen clear-head',
     '    :effects (clear-flag clear-flag-fresh clear-frozen clear-head'),
    ('create-row-unused', '     (stalled save ((not refused-differs)) stalled (set-save))\n',
     '     (stalled save ((not refused-differs)) stalled (set-save))\n     (handoff save () handoff (set-save))\n'),
    ('create-stages-not-exclusive', ':exclusive ((stage-creating stage-probing stage-checking stage-fetching stage-looking))',
     ':exclusive ()'),
    # Rows only explored keys take: the ERT's check that every key is one row's, as the model, holds them.
    ('create-explored-stale-answer-moves', '     (queued fault ((not syncing) (not held) (not bare) (not asked-held)\n                    (not no-node) (not live) (not own-write) covered\n                    given-up-open (not holds-frozen) budget-left) queued ())',
     '     (queued fault ((not syncing) (not held) (not bare) (not asked-held)\n                    (not no-node) (not live) (not own-write) covered\n                    given-up-open (not holds-frozen) budget-left) stalled ())'),
    ('create-explored-save-writes-nothing', '     (probing save ((not held) (not refused-differs)) probing (set-save))',
     '     (probing save ((not held) (not refused-differs)) probing ())'),
    ('create-explored-restart-effect-changed', '     (probing restart (mark-unheld (not held) frozen (not budget-spent) fresh\n                       (not flag-set) covered) probing (set-may-have-landed))',
     '     (probing restart (mark-unheld (not held) frozen (not budget-spent) fresh\n                       (not flag-set) covered) probing\n              (clear-may-have-landed))'),
    ('create-explored-effects-swapped', '(empty flag-set () empty (clear-flag-fresh set-flag))',
     '(empty flag-set () empty (set-flag clear-flag-fresh))'),
    ('create-explored-row-removed', '     (queued unauthorized ((not syncing) (not held) (not bare) (not asked-held)\n                           (not no-node) (not live) (not own-write) covered\n                           given-up-open (not holds-frozen) budget-left) queued\n             ())\n',
     ''),
    ('create-explored-idle-literal', '     (queued refused ((not syncing) (not bare) (not live) (not own-write)\n                      covered echo given-up-open (not holds-frozen) budget-left)\n             queued\n             ())',
     '     (queued refused ((not syncing) (not bare) (not live) (not own-write)\n                      covered echo given-up-open (not holds-frozen) budget-left\n                      (not purged)) queued ())'),
    ('create-merging-unreachable', '     (checking head ((not held) bare live tags-acknowledged own-write covered\n                     may-have-landed (not given-up-open) outcome-known\n                     (not life-changed) (not meta-changed) (not merge-conflict)\n                     (not merge-kept) (not adoptable)) merging\n               (set-head set-result write-request-count))',
     '     (checking head ((not held) bare live tags-acknowledged own-write covered\n                     may-have-landed (not given-up-open) outcome-known\n                     (not life-changed) (not meta-changed) (not merge-conflict)\n                     (not merge-kept) (not adoptable)) review\n               (set-head set-result write-request-count))'),
    # M1r3: a declared state no row reaches (the split tables reach merging by several rows).
    ('create-state-unreached', '    :states (empty queued probing', '    :states (empty spare queued probing'),
    # Round 5 (S2-A): a literal only the closure needs, dropped: the row takes a combination no model met.
    ('create-closure-literal-dropped', '     (probing fault (syncing (not held) (not bare) (not asked-held)\n                     (not no-node) (not own-write) covered may-have-landed\n                     (not given-up-open) holds-frozen budget-left) probing ())',
     '     (probing fault (syncing (not held) (not bare) (not asked-held)\n                     (not no-node) (not own-write) covered\n                     (not given-up-open) holds-frozen budget-left) probing ())'),
)
UPLOAD = (
    ('upload-next-changed', '     (waiting unauthorized ((not syncing) base-mark-stale (not reading)\n                            (not held) live (not own-write)\n                            (not landed-covered) (not given-up-landed)\n                            (not budget-spent) flag-set covered may-have-landed)\n              stalled\n              (set-result set-stage))',
     '     (waiting unauthorized ((not syncing) base-mark-stale (not reading)\n                            (not held) live (not own-write)\n                            (not landed-covered) (not given-up-landed)\n                            (not budget-spent) flag-set covered may-have-landed)\n              waiting\n              (set-result set-stage))'),
    ('upload-effect-dropped', '     (idle flag-set ((not covered)) idle (clear-flag-fresh set-flag))',
     '     (idle flag-set ((not covered)) idle (set-flag))'),
    ('upload-effect-added', '(review recheck (base-is-write) checking\n             (clear-result write-request-count send-get))',
     '(review recheck (base-is-write) checking\n             (clear-result set-head write-request-count send-get))'),
    ('upload-effects-swapped', '     (merging apply ((not base-mark-stale) (not reading) refusal-stands\n                     (not merge-conflict) flag-set) refused\n              (clear-attempt clear-head clear-result clear-tag-ack set-refused\n               write-base write-generation write-request-count write-tags\n               write-text write-title))',
     '     (merging apply ((not base-mark-stale) (not reading) refusal-stands\n                     (not merge-conflict) flag-set) refused\n              (clear-head clear-attempt clear-result clear-tag-ack set-refused\n               write-base write-generation write-request-count write-tags\n               write-text write-title))'),
    ('upload-row-removed', '     (merging save ((not base-mark-stale) (not reading) (not held) flag-set\n                    covered (not refused-differs)) merging\n              (write-generation write-text))\n',
     ''),
    ('upload-guard-inverted', '     (probing fault ((not syncing) (not base-mark-stale) (not reading)\n                     (not held) (not held-open) live (not own-write)\n                     (not landed-covered) (not given-up-landed)\n                     (not given-up-open) (not budget-spent) budget-left fresh\n                     (not flag-set) covered) probing\n              (clear-result write-request-count send-probe))',
     '     (probing fault ((not syncing) (not base-mark-stale) (not reading)\n                     (not held) (not held-open) live (not own-write)\n                     (not landed-covered) (not given-up-landed)\n                     (not given-up-open) (not budget-spent) budget-left\n                     (not flag-set) covered (not fresh)) probing\n              (clear-result write-request-count send-probe))'),
    ('upload-given-up-dropped', '     (refused applied ((not mark-old) (not mark-new) (not syncing)\n                       (not base-mark-stale) (not held) (not live) (not own)\n                       given-up (not maker) (not no-news) at-rest at-revision\n                       (not refusal-cleared) (not unresolved-review)\n                       (not tags-acknowledged) (not own-write) given-up-covered\n                       echo (not given-up-landed) flag-set covered\n                       (not may-have-landed)) refused\n              (clear-tag-ack write-base write-given-up))',
     '     (refused applied ((not mark-old) (not mark-new) (not syncing)\n                       (not base-mark-stale) (not held) (not live) (not own)\n                       (not maker) (not no-news) at-rest at-revision\n                       (not refusal-cleared) (not unresolved-review)\n                       (not tags-acknowledged) (not own-write) given-up-covered\n                       echo (not given-up-landed) flag-set covered\n                       (not may-have-landed)) refused\n              (clear-tag-ack write-base write-given-up))'),
    ('upload-echo-dropped', '     (waiting not-found ((not mark-new) (not syncing) (not base-mark-stale)\n                         (not reading) (not held) live (not own-write)\n                         (not landed-covered) (not echo) holds-attempt\n                         (not given-up-landed) budget-spent (not flag-set)\n                         (not covered) may-have-landed) dead\n              (clear-attempt clear-flag clear-head set-refusal-code\n               write-request-count))',
     '     (waiting not-found ((not mark-new) (not syncing) (not base-mark-stale)\n                         (not reading) (not held) live (not own-write)\n                         (not landed-covered) holds-attempt\n                         (not given-up-landed) budget-spent (not flag-set)\n                         (not covered) may-have-landed) dead\n              (clear-attempt clear-flag clear-head set-refusal-code\n               write-request-count))'),
    ('upload-landed-dropped', '     (stalled resume ((not syncing) (not base-mark-stale) (not reading)\n                      (not held) given-up-landed flag-set (not covered)\n                      stage-looking) fetching\n              (clear-result set-outcome write-given-up write-request-count\n               send-getrev))',
     '     (stalled resume ((not syncing) (not base-mark-stale) (not reading)\n                      (not held) flag-set (not covered) stage-looking) fetching\n              (clear-result set-outcome write-given-up write-request-count\n               send-getrev))'),
    ('upload-state-undeclared', '     (waiting not-found ((not mark-new) (not syncing) (not base-mark-stale)\n                         (not reading) (not held) live (not own-write)\n                         (not landed-covered) (not echo) holds-attempt\n                         (not given-up-landed) budget-spent (not flag-set)\n                         (not covered) may-have-landed) dead\n              (clear-attempt clear-flag clear-head set-refusal-code\n               write-request-count))',
     '     (waiting not-found ((not mark-new) (not syncing) (not base-mark-stale)\n                         (not reading) (not held) live (not own-write)\n                         (not landed-covered) (not echo) holds-attempt\n                         (not given-up-landed) budget-spent (not flag-set)\n                         (not covered) may-have-landed) gone\n              (clear-attempt clear-flag clear-head set-refusal-code\n               write-request-count))'),
    ('upload-effect-undeclared', '    :effects (clear-attempt clear-covered clear-flag clear-flag-fresh',
     '    :effects (clear-covered clear-flag clear-flag-fresh'),
    ('upload-stopped-unreachable', '     (waiting request-id-reused (live echo holds-attempt flag-set covered)\n              stopped\n              (clear-attempt clear-head set-flag set-refusal-code\n               write-request-count))',
     '     (waiting request-id-reused (live echo holds-attempt flag-set covered) dead\n              (clear-attempt clear-head set-flag set-refusal-code\n               write-request-count))'),
    ('upload-state-unused', '    :states (idle waiting probing', '    :states (idle spare waiting probing'),
    ('upload-explored-stale-answer-moves', '     (waiting fault ((not syncing) (not base-mark-stale) (not reading)\n                     (not held) (not live) (not own-write) landed-covered\n                     holds-attempt given-up-landed (not budget-spent)\n                     (not budget-left) (not fresh) flag-set covered) waiting\n              ())',
     '     (waiting fault ((not syncing) (not base-mark-stale) (not reading)\n                     (not held) (not live) (not own-write) landed-covered\n                     holds-attempt given-up-landed (not budget-spent)\n                     (not budget-left) (not fresh) flag-set covered) stalled\n              ())'),
    ('upload-explored-save-title-effect-dropped', '     (waiting save-title (base-mark-stale (not reading) (not held) flag-set\n                          covered (not refused-differs)) waiting\n              (write-generation write-title))',
     '     (waiting save-title (base-mark-stale (not reading) (not held) flag-set\n                          covered (not refused-differs)) waiting (write-title))'),
    ('upload-explored-stale-guard-inverted', '     (waiting too-large ((not syncing) (not base-mark-stale) (not live)\n                         (not own-write) echo (not budget-spent) flag-set\n                         covered) waiting ())',
     '     (waiting too-large ((not syncing) (not base-mark-stale) (not own-write)\n                         echo (not budget-spent) flag-set covered live) waiting\n              ())'),
    ('upload-explored-row-removed', '     (idle head ((not mark-old) (not mark-new) (not syncing)\n                 (not base-mark-stale) (not reading) (not held) (not as-it-was)\n                 (not live) (not refusal-stands) (not tags-acknowledged)\n                 (not own-write) (not landed-covered) (not holds-attempt)\n                 given-up-none true-base-known life-changed (not adoptable)\n                 (not budget-spent) flag-set covered may-have-landed) idle ())\n',
     ''),
    ('upload-explored-idle-literal', '     (idle head ((not mark-old) (not mark-new) (not syncing)\n                 (not base-mark-stale) (not reading) (not held) (not as-it-was)\n                 (not live) (not refusal-stands) (not tags-acknowledged)\n                 (not own-write) (not landed-covered) (not holds-attempt)\n                 given-up-none true-base-known life-changed (not adoptable)\n                 (not budget-spent) flag-set covered may-have-landed) idle ())',
     '     (idle head ((not mark-old) (not mark-new) (not syncing)\n                 (not base-mark-stale) (not reading) (not held) (not as-it-was)\n                 (not live) (not refusal-stands) (not tags-acknowledged)\n                 (not own-write) (not landed-covered) (not holds-attempt)\n                 given-up-none true-base-known life-changed (not adoptable)\n                 (not budget-spent) flag-set covered may-have-landed\n                 (not purged)) idle ())'),
    ('upload-groups-not-exclusive', '                (life-changed merge-conflict merge-kept merge-changes)\n', ''),
    # M1r3: the closure's literal that keeps a late answer showing a mark left behind off a row.
    ('upload-mark-old-literal-dropped', '     (waiting applied ((not mark-old) (not mark-new) (not syncing)\n                       (not base-mark-stale) (not held) (not live) (not own)\n                       given-up (not maker) (not no-news) (not at-rest)\n                       at-revision (not refusal-cleared)\n                       (not unresolved-review) tags-acknowledged\n                       (not own-write) given-up-covered echo\n                       (not given-up-landed) flag-set covered\n                       (not may-have-landed)) waiting (write-given-up))',
     '     (waiting applied ((not mark-new) (not syncing)\n                       (not base-mark-stale) (not held) (not live) (not own)\n                       given-up (not maker) (not no-news) (not at-rest)\n                       at-revision (not refusal-cleared)\n                       (not unresolved-review) tags-acknowledged\n                       (not own-write) given-up-covered echo\n                       (not given-up-landed) flag-set covered\n                       (not may-have-landed)) waiting (write-given-up))'),
    ('upload-closure-literal-dropped', '     (idle save ((not base-mark-stale) (not reading) (not held) flag-set\n                 (not refused-differs)) idle (write-generation write-text))',
     '     (idle save ((not base-mark-stale) (not reading) (not held) flag-set) idle\n           (write-generation write-text))'),
)
QUEUE = (
    ('queue-next-changed', '     (out request-id-reused (live copy-step) stopped\n          (clear-frozen set-reason))',
     '     (out request-id-reused (live copy-step) dead (clear-frozen set-reason))'),
    ('queue-effect-dropped', '(idle orphaned () review (set-reason))', '(idle orphaned () review ())'),
    ('queue-effect-added', '(out timeout ((not syncing) (not budget-spent)) out\n          (write-request-count send-request))',
     '(out timeout ((not syncing) (not budget-spent)) out\n          (clear-frozen write-request-count send-request))'),
    ('queue-effects-swapped', '     (out not-found (live purge-step (not copy-step) purge-queued) purged\n          (clear-frozen clear-reason write-queue))',
     '     (out not-found (live purge-step (not copy-step) purge-queued) purged\n          (clear-reason clear-frozen write-queue))'),
    ('queue-explored-stale-answer-moves', '     (out not-found ((not live) (not purge-step) (not copy-step)\n                     (not purge-queued)) out ())',
     '     (out not-found ((not live) (not purge-step) (not copy-step)\n                     (not purge-queued)) dead ())'),
    ('queue-explored-idle-literal', '     (out not-found ((not live) (not purge-step) (not copy-step)\n                     (not purge-queued)) out ())',
     '     (out not-found ((not live) (not purge-step) (not copy-step)\n                     (not purge-queued) (not purged)) out ())'),
    ('queue-explored-carrier-effect-dropped', '     (idle carrier-marked ((not took-landing)) idle\n           (clear-frozen write-given-up))',
     '     (idle carrier-marked ((not took-landing)) idle (write-given-up))'),
    ('queue-explored-live-dropped', '     (out replayed ((not mark-old) (not mark-new) (not syncing)\n                    (not sent-mark-stale) (not base-mark-stale)\n                    (not took-landing) (not held) (not live) applied-for-us\n                    (not purged) past-revision (not purge-step)\n                    (not create-step) (not copy-step) (not given-up-held)\n                    (not purge-queued) (not trash-owed) (not review-own)\n                    (not given-up) (not given-up-copy-step) (not step-own)\n                    (not no-base)) out ())',
     '     (out replayed ((not mark-old) (not mark-new) (not syncing)\n                    (not sent-mark-stale) (not base-mark-stale)\n                    (not took-landing) (not held) applied-for-us (not purged)\n                    past-revision (not purge-step) (not create-step)\n                    (not copy-step) (not given-up-held) (not purge-queued)\n                    (not trash-owed) (not review-own) (not given-up)\n                    (not given-up-copy-step) (not step-own) (not no-base)) out\n          ())'),
    ('queue-explored-effect-added', '     (out command ((not took-landing) (not held) (not refused-at-command)\n                   (not waits-on-lost)) out (write-queue))',
     '     (out command ((not took-landing) (not held) (not refused-at-command)\n                   (not waits-on-lost)) out (set-frozen write-queue))'),
    ('queue-row-removed', '     (look look ((not mark-new) (not held) (not held-given-found)\n                 (not held-given-unknown) (not held-given-landed)\n                 (not unmarked) (not as-it-was) (not create-step)\n                 (not copy-step) no-base (not field-changed-both)\n                 (not prose-conflict) found (not no-node)) read\n           (clear-head set-copy set-landing-taken write-given-up write-queue))\n',
     ''),
    ('queue-guard-inverted', '     (read read ((not mark-new) (not took-landing) (not held)\n                 (not purge-queued) (not trash-owed) rule-9-due (not copy-due)\n                 (not copy-missing) (not head-gone) (not field-changed-both)\n                 (not prose-conflict)) look (set-head))',
     '     (read read ((not mark-new) (not took-landing) (not held)\n                 (not purge-queued) (not trash-owed) (not copy-due)\n                 (not copy-missing) (not head-gone) (not field-changed-both)\n                 (not prose-conflict) (not rule-9-due)) look (set-head))'),
    ('T2-queue-literal-dropped', '     (idle applied ((not mark-old) (not mark-new) (not syncing)\n                    (not sent-mark-stale) (not base-mark-stale)\n                    (not took-landing) (not held) (not live) applied-for-us\n                    (not move-children) (not moved) (not left) (not emptied)\n                    (not purge-step) (not create-step) (not copy-step)\n                    given-up-held (not purge-queued) (not trash-owed)\n                    (not review-own) given-up given-up-copy-step step-own\n                    no-base) idle\n           (clear-copy clear-frozen clear-head clear-reason clear-settled\n            clear-true-base keep-content-slot set-base write-given-up\n            write-queue write-request-count))',
     '     (idle applied ((not mark-old) (not mark-new) (not syncing)\n                    (not sent-mark-stale) (not base-mark-stale)\n                    (not took-landing) (not held) (not live) applied-for-us\n                    (not move-children) (not moved) (not left) (not emptied)\n                    (not purge-step) (not create-step) (not copy-step)\n                    (not purge-queued) (not trash-owed) (not review-own)\n                    given-up given-up-copy-step step-own no-base) idle\n           (clear-copy clear-frozen clear-head clear-reason clear-settled\n            clear-true-base keep-content-slot set-base write-given-up\n            write-queue write-request-count))'),
    ('queue-live-dropped', '     (out not-found (live (not purge-step) (not purge-queued)) dead\n          (clear-frozen clear-reason write-queue))',
     '     (out not-found ((not purge-step) (not purge-queued)) dead\n          (clear-frozen clear-reason write-queue))'),
    ('queue-orphaning-ignored', '(none make ((not refused-at-command) (not waits-on-lost)) idle',
     '(none make ((not refused-at-command) waits-on-lost) idle'),
    ('queue-state-undeclared', '(out timeout ((not syncing) budget-spent) stalled ())',
     '(out timeout ((not syncing) budget-spent) stall ())'),
    ('queue-moved-not-exclusive', ':exclusive ((moved left emptied)\n',
     ':exclusive ((left emptied)\n'),
    ('queue-effect-undeclared', '    :effects (clear-copy clear-frozen clear-head clear-held clear-landing-taken',
     '    :effects (clear-frozen clear-head clear-held clear-landing-taken'),
    ('queue-closure-literal-dropped', '(none make (refused-at-command (not waits-on-lost)) none ())',
     '(none make (refused-at-command) none ())'),
)

# Round 3 of the M1r2 review: the sync table, and the queue's row for a restore that changes nothing.
SYNC = (
    ('sync-stall-never-taken', '(due dispatch (budget-spent) stalled (set-sync-stalled))',
     '(due dispatch (budget-spent) due (set-sync-stalled))'),
    ('sync-restore-not-fanned-out', '          (clear-sync-due clear-sync-stalled restore-learned write-marks-left\n',
     '          (clear-sync-due clear-sync-stalled write-marks-left\n'),
    ('sync-guard-inverted', '((synced answer (mark-new) due (set-sync-due write-sync-round))',
     '((synced answer ((not mark-new)) due (set-sync-due write-sync-round))'),
    ('sync-unmarked-restored-row-removed', '     (synced answer (unmarked-restored) due (set-sync-due write-sync-round))\n', ''),
    ('sync-answer-while-due-settles', '     (due answer ((not mark-old)) due ())',
     '     (due answer ((not mark-old)) synced (clear-sync-due))'),
    ('sync-state-undeclared', '     (stalled answer ((not mark-old)) stalled ())',
     '     (stalled answer ((not mark-old)) stall ())'),
    ('sync-fact-unused', '    :facts (unauthorized mark-none', '    :facts (spare unauthorized mark-none'),
    ('sync-literal-unwitnessed', '(stalled resume () due', '(stalled resume ((not mark-new)) due'),
    ('sync-effect-undeclared', '    :effects (clear-sync-due clear-sync-stalled restore-learned set-sync-due',
     '    :effects (clear-sync-due clear-sync-stalled set-sync-due'),
    ('sync-state-unreached', '    :states (synced due stalled)', '    :states (synced due stalled waiting)'),
    # Round 4: a send while the sync is due; a read answered after the stall; a read of an earlier sync.
    ('queue-sends-while-syncing', '     (out timeout (syncing base-mark-stale (not budget-spent)) out ())',
     '     (out timeout (syncing base-mark-stale (not budget-spent)) out\n          (write-request-count send-request))'),
    ('sync-late-read-after-the-stall-ignored', '     (stalled mark-read (mark-first) synced\n', '     (stalled mark-read (mark-first) stalled\n'),
    ('sync-earlier-round-decides', '     (due mark-read (other-round) due ())\n', ''),
    # Round 5 (S2-A): a stalled sync's late read of an earlier round, its row gone: it has no row.
    # M1r3: the closure's literal on a due sync's answer, dropped: it takes a mark left behind, never met.
    ('sync-closure-literal-dropped', '     (due answer ((not mark-old)) due ())', '     (due answer () due ())'),
    ('sync-stalled-earlier-round-decides', '     (stalled mark-read (other-round) stalled ())\n', ''),
    ('queue-restore-holds-a-read-with-no-landing', '     (read restore-learned ((not took-landing) (not given-up-landed)\n                            (not no-base)) read\n           (clear-copy clear-head set-true-base write-given-up))',
     '     (read restore-learned ((not took-landing) (not given-up-landed)\n                            (not no-base)) read\n           (clear-copy clear-head set-frozen set-held set-true-base write-given-up))'),
)

# The design note, which the ERT holds to the tables and the explored keys.
DOC = (
    ('doc-state-missing', '| States | `empty` `queued` `probing`', '| States | `empty` `probing`'),
    ('doc-answer-missing', '`not-found`, `refused`, `has-children`, `request-id-reused`, `restored` |',
     '`not-found`, `refused`, `request-id-reused`, `restored` |'),
    ('doc-upload-state-missing', '| States | `idle` `waiting`', '| States | `waiting`'),
    ('doc-sync-state-missing', '| States | `synced` `due` `stalled` |', '| States | `synced` `due` |'),
)

# The export. Each changes what a named trace says, so the files no longer
# match it. X1, X3 and X4 are the review's, moved to the new code.
EXPORT = (
    ('X1-holds-frozen-from-the-outcome', '        facts |= create_answer_facts(event, c, msg)\n',
     "        facts |= create_answer_facts(event, c, msg) - {'holds-frozen'} | "
     "({'holds-frozen'} if d.phase == 'refused' else set())\n"),
    ('X3-never-sent-counts-freezes', '        if r.k == 0 and r.frozen is None and not r.given:', '        if r.k == 0:'),
    ('X4-trash-owed-ignores-a-queued-trash',
     "            and a.now.state != 'trashed' and not any(st.op in ('trash', 'purge') for st in r.queue):",
     "            and a.now.state != 'trashed':"),
    ('export-effects-reordered', '    return sorted(names) + list(sends)', '    return list(sends) + sorted(names)'),
    ('export-flag-value-inverted', "            names.add(('set-' if value else 'clear-') + stem)",
     "            names.add(('clear-' if value else 'set-') + stem)"),
    ('export-create-head-stem', "'detail': 'head'", "'detail': 'detail'"),
    ('export-create-ghost-write-counted', "    quiet(real, 'send', watch)\n", ''),
    ('export-create-413-as-refused', "'409': 'refused', '413': 'too-large', '503'", "'409': 'refused', '413': 'refused', '503'"),
    ('export-create-restart-misnamed', "'restart/timeout': 'restart'", "'restart/timeout': 'restarted'"),
    ('export-upload-tags-as-text', "    if head == 'tags':\n        return 'save-tags'", "    if head == 'tags':\n        return 'save'"),
    ('export-upload-probe-flag-ignored', "            facts.add('fresh')                  # asked again",
     "            pass                  # asked again"),
    ('export-upload-unknown-as-open', "        facts.add('given-up-unknown')\n        return facts\n    facts.add('given-up-none')",
     "        facts.add('given-up-open')\n        return facts\n    facts.add('given-up-none')"),
    ('export-queue-resend-unseen', "        sent = [m for m in (Counter(v.wire) - Counter(w.wire)).elements() if isinstance(m, M['Req'])]",
     "        sent = [m for m in set(v.wire) - set(w.wire) if isinstance(m, M['Req'])]"),
    ('export-queue-slot-uncredited', "        writes.credit(n, {'with-slot'})\n", ''),
    ('export-queue-cause-misnamed', "QUEUE_CAUSES = {'orphan_waiters': 'orphaned'", "QUEUE_CAUSES = {'orphan_waiters': 'recheck-queued'"),
    ('export-queue-budget', "        if r.sends >= M['BUDGET']:", "        if r.sends > M['BUDGET']:"),
    ('export-queue-step-own-lost', "            facts.add('step-own')", "            pass"),
    ('export-entries-unwatched', '            project(self, _name, args, after, sent, fields)', '            pass'),
    # Slice M1r2: the restore mark's facts.
    ('export-mark-new-missed', "    elif msg.mark != c.synced:\n        facts.add('mark-new')",
     "    elif msg.mark != c.synced:\n        facts.add('mark-old')"),
    ('export-upload-held-never-missed', "        facts.add('held-never')               # rule 5: it never lands",
     "        pass"),
    ('export-upload-base-mark-stale-missed', "        facts.add('base-mark-stale')          # the base was read before the last sync (M1r2, rule 1)",
     "        pass"),
    ('export-queue-held-as-it-was-missed', "    if as_it_was:\n        facts.add('as-it-was')\n        return facts",
     "    if as_it_was:\n        return facts"),
    ('export-restored-as-precondition', "    if a.code == 'restored':\n        return 'restored'\n", ''),
    ('export-mark-facts-takes-now', "def mark_facts(c, msg):", "def mark_facts(c, msg, now=None):"),
    # Round 3 of the M1r2 review: the sync machine, and the keys that change nothing.
    ('export-sync-fields-as-node-effects', "    return set(fields) - set(SYNC_FIELDS) - {FAN}", "    return set(fields) - {FAN}"),
    ('export-sync-restore-learned-dropped', "    return sorted(names + (['restore-learned'] if FAN in fields else [])) + list(sends)",
     "    return sorted(names) + list(sends)"),
    ('export-sync-unmarked-restored-missed',
     "    unmarked = msg.kind == 'restored' and msg.mark is None and c.mark == c.synced\n", "    unmarked = False\n"),
    ('export-sync-read-first-missed', "    if c.synced is None:\n        return {'mark-first'}\n", ''),
    ('export-queue-fan-out-skips-unchanged', "                    for n, rb in cb.recs:\n                        ra = M['rec'](ca, n)\n",
     "                    for n, rb in cb.recs:\n                        ra = M['rec'](ca, n)\n                        if ra == rb:\n"
     "                            continue\n"),
    ('export-syncing-on-sends-missed', "    if c.suspect is not None and event in ('dispatch', 'timeout', 'resume'):", "    if False:"),
    ('export-sync-other-round-missed', "    if read_round != c.sync_round:\n        return {'other-round'}\n", ''),
    ('export-queue-no-change-cause-skipped', "            if rb == ra and (not causes or None in causes):",
     "            if rb == ra:"),
)

# The generator. Each changes the tables it gives from the committed traces,
# so they no longer match techo-machine.el; the ERT alone, on the committed
# tables, cannot see it until the tables are rewritten.
GENERATOR = (
    ('generator-tie-break-alphabetical', "for f in sorted(facts, key=lambda f: (rank.get(f, len(rank)), f)):",
     "for f in sorted(facts):"),
    ('generator-tie-last-wins', 'if best is None or gain > best[0] + 1e-9:', 'if best is None or gain >= best[0] - 1e-9:'),
    ('generator-witness-any-outcome', """        return any(holds(rest, k[2]) and not holds(r['guard'], k[2])
                   and (k[3], list(k[4])) != (r['next'], r['effects'])""",
     """        return any(holds(rest, k[2]) and not holds(r['guard'], k[2])"""),
    ('generator-prune-ignores-witnesses', """                if witnessed(r, lit):
                    continue""", """                if False:
                    continue"""),
    ('generator-groups-not-exclusive', """        if x and y and x != y:
            return True""", """        if False:
            return True"""),
    ('generator-singleton-groups-skipped', '        grow(m, groups[(state, event)], [], rows, state, event)',
     '        if len(groups[(state, event)]) > 1:\n            grow(m, groups[(state, event)], [], rows, state, event)'),
    ('generator-leaf-takes-two-outcomes', '    if len(outs) == 1:', '    if len(outs) <= 2:'),
    ('generator-merge-any-literal', "if fx.lstrip('!') == fy.lstrip('!') and fx != fy:", "if fx != fy:"),
    ('generator-no-merge', """    for _ in range(2):
        merge(rows)
        prune(m, rows, keys)""", """    for _ in range(2):
        prune(m, rows, keys)"""),
    ('generator-guard-order-alphabetical', "r['guard'].sort(key=lambda l: (rank.get(l.lstrip('!'), len(rank)), l))",
     "r['guard'].sort()"),
    # Round 5 (S2-A): the closure off, or stopping once no single fact is unmet.
    ('generator-closure-off', '    closed(m, rows, keys)\n    rank = {f: i', '    rank = {f: i'),
    ('generator-closure-never-splits', '        if len({frozenset(k & set(free)) for k in taken}) == cube(free):',
     '        if len({frozenset(k & set(free)) for k in taken}) <= cube(free):'),
    # M1r3: an event's fact free in every row left unnamed, so the shell cannot tell it from a stray one.
    ('generator-event-facts-unnamed', '            out[i:i + 1] = [dict(r, guard=r[\'guard\'] + [f]), dict(r, guard=r[\'guard\'] + [\'!\' + f])]',
     '            pass'),
    # M1r3: the closure over only the facts the event's rows name, as before: the rows of many answers
    # took `syncing' or `mark-old', which no model met there.
    ('generator-closure-over-named-facts', """    named = defaultdict(set)
    for k in keys:
        named[k[1]] |= set(k[2])
""", """    named = defaultdict(set)
    for r in rows:
        named[r['event']] |= {l.lstrip('!') for l in r['guard']}
"""),
)

# The models. M1, M4, M6, M7, M8 and M11 are the review's; the others were
# written from each model's code alone, before running the export on them.
MODEL = (
    ('M1-create-refusal-code-unrecorded', C, 'refused=self.frozen if held else None, error=code)',
     'refused=self.frozen if held else None)'),
    ('M4-create-rebase-keeps-the-old-base', C,
     'return replace(self, phase="established", base=head, frozen=None, sends=0, detail=None)',
     'return replace(self, phase="established", frozen=None, sends=0, detail=None)'),
    ('M6-upload-refusal-keeps-no-request', U, 'kept=self.kept + (a,)).rest()', 'kept=self.kept).rest()'),
    ('M7-upload-probe-budget-one-lower', U, 'if msg.kind in FAULTS and self.sends < ATTEMPT_BUDGET - 1:',
     'if msg.kind in FAULTS and self.sends < ATTEMPT_BUDGET - 2:'),
    ('M8-queue-settle-keeps-settled', O,
     'r = r._replace(ph="idle", frozen=None, sends=0, tb=None, head=None, copy=None, why=None, settled=False,',
     'r = r._replace(ph="idle", frozen=None, sends=0, tb=None, head=None, copy=None, why=None, settled=r.settled,'),
    ('M11-create-echo-elsewhere-leaves-fresh', C,
     'yield "elsewhere", replace(w, client=replace(c, keeps=True, fresh=False), flagged=True, previous=None)',
     'yield "elsewhere", replace(w, client=replace(c, keeps=True), flagged=True, previous=None)'),
    ('create-refusal-gives-nothing-up', C,
     'c = replace(self, given_up=self.given_up + ((self.rid, self.frozen.parent, self.covered, None),))',
     'c = replace(self, given_up=self.given_up)'),
    ('create-budget-one-late', C, 'if self.frozen is not None and self.sends >= ATTEMPT_BUDGET:',
     'if self.frozen is not None and self.sends > ATTEMPT_BUDGET:'),
    ('create-restart-forgets-the-send', C,
     'c = replace(self, live=None, unresolved=self.unresolved or self.frozen is not None)',
     'c = replace(self, live=None, unresolved=self.unresolved)'),
    ('create-revision-acknowledges-any-maker', C,
     'tag_ack=self.acknowledge(base) if self.outcome[0] == self.rid else None)', 'tag_ack=self.acknowledge(base))'),
    ('create-recheck-skips-revision-1', C,
     'return replace(self, phase="checking" if self.base is not None else "fetching", result=None, sends=0)',
     'return replace(self, phase="checking", result=None, sends=0)'),
    ('upload-412-final-uncovered', U,
     'return replace(self, outcome=(a.rid, None) if msg.echo and self.covered else None).issue("get")',
     'return replace(self, outcome=(a.rid, None) if msg.echo else None).issue("get")'),
    ('upload-tag-save-keeps-any-ack', U, 'ack = self.tag_ack if same_raw(tags, self.tags) else None',
     'ack = self.tag_ack'),
    ('upload-recover-forgets-the-send', U,
     'client = replace(self, unresolved=self.unresolved or self.attempt is not None and not self.reading)',
     'client = replace(self, unresolved=self.unresolved)'),
    ('upload-retry-keeps-the-refusal', U, 'return replace(self, phase="idle", refused=None).issue("put")',
     'return replace(self, phase="idle").issue("put")'),
    ('upload-canonical-write-any-generation', U, 'if (generation == self.generation and self.tag_ack is not None',
     'if (self.tag_ack is not None'),
    ('queue-freeze-keeps-the-reason', O,
     'r = r._replace(ph="out", frozen=sent, sends=1, queue=q, k=r.k + (rid is not None), why=None)',
     'r = r._replace(ph="out", frozen=sent, sends=1, queue=q, k=r.k + (rid is not None))'),
    ('queue-412-reads-without-a-true-base', O, 'return setrec(c, n, r._replace(ph="read", tb=r.base, head=None))',
     'return setrec(c, n, r._replace(ph="read", tb=None, head=None))'),
    ('queue-gone-never-purged', O, 'ph = "purged" if any(st.op == "purge" for st in steps(r)) else "dead"',
     'ph = "dead"'),
    ('queue-cancel-keeps-a-create-never-sent', O,
     'return c._replace(recs=put(c.recs, n, None))   # never left: nothing is owed',
     'return setrec(c, n, r._replace(ph="watch", cancelled=True))'),
    ('m1r3-queue-answer-taken-while-syncing', O,
     '    if c.suspect is not None:\n        return c                                  # set aside',
     '    if False:\n        return c                                  # set aside'),
    ('queue-move-children-stops-early', O,
     'return setrec(c, n, r._replace(queue=(st,) + r.queue))   # call until moved is 0',
     'return setrec(c, n, r)'),
)

EMACS = os.environ.get('EMACS', 'emacs')
SUITE = Suite(
    title='Machine tables, design note, trace export and models: mutation evidence',
    intro=('Mutants of [techo-machine.el](../techo-machine.el), its step function and its four\n'
           'tables (the sync\'s since round 3 of the M1r2 review), of [machines.md](machines.md), of the trace export,\n'
           '[machine_traces.py](machine_traces.py), and of the three models it watches, each\n'
           "run against the machines' ERT, [techo-machine-test.el](../test/techo-machine-test.el)\n"
           '(the static checks, the replay of every named trace, every named and explored\n'
           "key taken by one row, the witnessed literals and the note's vocabulary), then the\n"
           "export's own check that\n"
           'regenerating the named traces gives the committed files, then the check that the\n'
           'table generator, [machine_tables.py](machine_tables.py), gives the committed\n'
           'tables. Table and note mutants run against the ERT alone: the generator owns the\n'
           'tables, and its check would catch any edit by comparison alone.'),
    files=FILES,
    checks=(Check('techo-machine-test.el', 'ert',
                  (EMACS, '-Q', '--batch', '-l', '{dir}/test/techo-machine-test.el',
                   '-f', 'ert-run-tests-batch-and-exit'), prefix='techo-machine-', timeout=300),
            Check('machine_traces.py --check', 'script',
                  (sys.executable, '-B', '{dir}/.plans/machine_traces.py', '--check', '{dir}/test/traces'),
                  timeout=600),
            Check(TABLES, 'script', (sys.executable, '-B', '{dir}/.plans/machine_tables.py', '--check'))),
    # A table or note mutant edits what the generator owns, which its check
    # catches by comparison alone: they run against the ERT alone, to show the
    # specs catch them.
    mutants=tuple(Mutant(name, M, old, new, checks=(ERT,)) for name, old, new in CREATE + UPLOAD + QUEUE + SYNC)
    + tuple(Mutant(name, M, old, new) for name, old, new in STEP)
    + tuple(Mutant(name, D, old, new, checks=(ERT,)) for name, old, new in DOC)
    + tuple(Mutant(name, X, old, new) for name, old, new in EXPORT)
    + tuple(Mutant(name, G, old, new, checks=(ERT, TABLES)) for name, old, new in GENERATOR)
    + tuple(Mutant(name, path, old, new) for name, path, old, new in MODEL),
    root=ROOT,
    expected_survivors={
        'X3-never-sent-counts-freezes': (
            'equivalent: a node is cancelled this way only with no base, so only its create can have been '
            'frozen, and every freeze of a create counts; with no freeze counted nothing is frozen or given up.'),
        'X4-trash-owed-ignores-a-queued-trash': (
            'unreached: no named trace, and no transition of the explorations, answers a cancelled '
            "create's step while a trash of it is already queued (the explored keys' check passes on it "
            'too, run 2026-12-03). Left to a named trace in M1.'),
        'generator-witness-any-outcome': (
            'equivalent once every leaf is a row: each literal left after the merge is the one that splits '
            'its row from a sibling subtree, whose rows it alone keeps it exclusive of, so the prune keeps it '
            'without asking for a witness.'),
        'generator-prune-ignores-witnesses': (
            'equivalent for the same reason: with every leaf a row, exclusivity alone keeps every literal, '
            'so whether the prune asks for a witness changes nothing.'),
        'generator-groups-not-exclusive': (
            "equivalent since round 5's closure: a literal the prune drops only because a group keeps its row "
            'exclusive is true of every key the row then takes, so the closure puts it back, or drops it when '
            'a member of its group is in the guard; the tables come out the same.'),
        'create-revision-acknowledges-any-maker': (
            "the explored keys' check in make check-models kills it (create-explored.json out of date, run "
            '2026-12-03); no named trace reads revision 1 of a node a given-up ID made while the server '
            'folded the tags. Left to a named trace in M1.'),
    },
)

if __name__ == '__main__':
    main(SUITE)
