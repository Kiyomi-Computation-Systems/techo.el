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
TRACES = tuple(f'test/traces/{m}{kind}.json' for m in ('create', 'upload', 'queue') for kind in ('', '-explored'))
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
    ('machine-untested', '                                       techo-machine-queue)\n',
     "                                       techo-machine-queue\n                                       '(:name incoming))\n"),
)

# The tables. For each machine: a changed next state, an effect dropped, one
# added, two swapped, a row removed, a guard inverted, guard literals dropped
# (T1 and T2 are the review's, moved to the rows the rebuilt tables hold);
# and one per static check.
CREATE = (
    ('create-next-changed', '(review recheck ((not base-known)) fetching', '(review recheck ((not base-known)) checking'),
    ('create-effect-dropped', '(queued flag-set () queued (clear-flag-fresh set-flag))', '(queued flag-set () queued (set-flag))'),
    ('create-effect-added', '(refused retry () queued (clear-refused))', '(refused retry () queued (clear-refused set-flag))'),
    ('create-effects-swapped', '(checking dispatch (budget-spent) stalled (set-result set-stage))',
     '(checking dispatch (budget-spent) stalled (set-stage set-result))'),
    ('create-row-removed', '     (stalled save () stalled (set-save))\n', ''),
    ('create-guard-inverted', '(creating precondition-failed (live covered given-up-open) looking',
     '(creating precondition-failed (live covered (not given-up-open)) looking'),
    ('T1-create-literal-dropped', '(creating created ((not live) own (not tags-acknowledged)) established',
     '(creating created ((not live) own) established'),
    ('create-own-write-dropped', '(fetching revision (live (not own-write)) checking', '(fetching revision (live) checking'),
    ('create-budget-left-dropped', '(probing fault ((not budget-left)) creating ())', '(probing fault () creating ())'),
    ('create-state-undeclared', '(creating unauthorized (live) stalled', '(creating unauthorized (live) stall'),
    ('create-fact-unused', '    :facts (live own given-up maker purged base-known at-revision',
     '    :facts (spare live own given-up maker purged base-known at-revision'),
    ('create-effect-undeclared', '    :effects (clear-covered clear-flag clear-flag-fresh clear-frozen clear-head',
     '    :effects (clear-flag clear-flag-fresh clear-frozen clear-head'),
    ('create-row-unused', '     (stalled save () stalled (set-save))\n',
     '     (stalled save () stalled (set-save))\n     (handoff save () handoff (set-save))\n'),
    ('create-stages-not-exclusive', ':exclusive ((stage-creating stage-probing stage-checking stage-fetching))',
     ':exclusive ()'),
    # Rows only explored keys take: the ERT's check that every key is one row's, as the model, holds them.
    ('create-explored-stale-answer-moves', '(queued fault () queued ())', '(queued fault () stalled ())'),
    ('create-explored-save-writes-nothing', '(probing save () probing (set-save))', '(probing save () probing ())'),
    ('create-explored-restart-effect-changed', '(probing restart () probing (set-may-have-landed))',
     '(probing restart () probing (clear-may-have-landed))'),
    ('create-explored-effects-swapped', '(empty flag-set () empty (clear-flag-fresh set-flag))',
     '(empty flag-set () empty (set-flag clear-flag-fresh))'),
    ('create-explored-row-removed', '     (queued unauthorized () queued ())\n', ''),
    ('create-explored-idle-literal', '(queued refused () queued ())', '(queued refused ((not purged)) queued ())'),
    ('create-merging-unreachable', '                     (not merge-conflict) (not merge-kept) (not adoptable))\n               merging',
     '                     (not merge-conflict) (not merge-kept) (not adoptable))\n               review'),
)
UPLOAD = (
    ('upload-next-changed', '(waiting unauthorized (live) stalled (set-result set-stage))',
     '(waiting unauthorized (live) waiting (set-result set-stage))'),
    ('upload-effect-dropped', '(idle flag-set () idle (clear-flag-fresh set-flag))', '(idle flag-set () idle (set-flag))'),
    ('upload-effect-added', '(review recheck (base-is-write) checking\n             (clear-result write-request-count send-get))',
     '(review recheck (base-is-write) checking\n             (clear-result set-head write-request-count send-get))'),
    ('upload-effects-swapped', '     (merging apply (refusal-stands) refused\n              (clear-attempt clear-head',
     '     (merging apply (refusal-stands) refused\n              (clear-head clear-attempt'),
    ('upload-row-removed', '     (merging save () merging (write-generation write-text))\n', ''),
    ('upload-guard-inverted', '(probing fault (live fresh) probing', '(probing fault (live (not fresh)) probing'),
    ('upload-given-up-dropped', '(refused applied (given-up (not refusal-cleared)) refused',
     '(refused applied ((not refusal-cleared)) refused'),
    ('upload-echo-dropped', '(waiting not-found (live (not echo)) dead', '(waiting not-found (live) dead'),
    ('upload-landed-dropped', '(stalled resume (given-up-landed stage-looking) fetching', '(stalled resume (stage-looking) fetching'),
    ('upload-state-undeclared', '(waiting not-found (live echo) dead', '(waiting not-found (live echo) gone'),
    ('upload-effect-undeclared', '    :effects (clear-attempt clear-covered clear-flag clear-flag-fresh',
     '    :effects (clear-covered clear-flag clear-flag-fresh'),
    ('upload-stopped-unreachable', '(waiting request-id-reused () stopped\n', '(waiting request-id-reused () dead\n'),
    ('upload-state-unused', '    :states (idle waiting probing', '    :states (idle spare waiting probing'),
    ('upload-explored-stale-answer-moves', '(waiting fault ((not live)) waiting ())',
     '(waiting fault ((not live)) stalled ())'),
    ('upload-explored-save-title-effect-dropped', '(waiting save-title () waiting (write-generation write-title))',
     '(waiting save-title () waiting (write-title))'),
    ('upload-explored-stale-guard-inverted', '(waiting too-large ((not live)) waiting ())',
     '(waiting too-large (live) waiting ())'),
    ('upload-explored-row-removed', '     (idle head () idle ())\n', ''),
    ('upload-explored-idle-literal', '(idle head () idle ())', '(idle head ((not purged)) idle ())'),
    ('upload-groups-not-exclusive', '                (life-changed merge-conflict merge-kept merge-changes)\n', ''),
)
QUEUE = (
    ('queue-next-changed', '(out request-id-reused () stopped (clear-frozen set-reason))',
     '(out request-id-reused () dead (clear-frozen set-reason))'),
    ('queue-effect-dropped', '(idle orphaned () review (set-reason))', '(idle orphaned () review ())'),
    ('queue-effect-added', '(out timeout ((not budget-spent)) out (write-request-count send-request))',
     '(out timeout ((not budget-spent)) out (clear-frozen write-request-count send-request))'),
    ('queue-effects-swapped', '(out not-found (live purge-step) purged\n          (clear-frozen clear-reason write-queue))',
     '(out not-found (live purge-step) purged\n          (clear-reason clear-frozen write-queue))'),
    ('queue-explored-stale-answer-moves', '(out not-found ((not live)) out ())', '(out not-found ((not live)) dead ())'),
    ('queue-explored-idle-literal', '(out not-found ((not live)) out ())', '(out not-found ((not live) (not purged)) out ())'),
    ('queue-explored-carrier-effect-dropped', '(idle carrier-marked () idle (clear-frozen write-given-up))',
     '(idle carrier-marked () idle (write-given-up))'),
    ('queue-explored-live-dropped', '(out replayed ((not live) given-up-held) out (write-given-up))',
     '(out replayed (given-up-held) out (write-given-up))'),
    ('queue-explored-effect-added', '(out command ((not refused-at-command)) out (write-queue))',
     '(out command ((not refused-at-command)) out (set-frozen write-queue))'),
    ('queue-row-removed', '     (look look (no-base found) read\n           (clear-head set-copy write-given-up write-queue))\n', ''),
    ('queue-guard-inverted', '(read read (rule-9-due (not head-gone)) look (set-head))',
     '(read read ((not rule-9-due) (not head-gone)) look (set-head))'),
    ('T2-queue-literal-dropped', '(idle applied (given-up-held) idle', '(idle applied () idle'),
    ('queue-live-dropped', '(out not-found (live (not purge-step)) dead', '(out not-found ((not purge-step)) dead'),
    ('queue-orphaning-ignored', '(none make ((not refused-at-command) (not waits-on-lost)) idle',
     '(none make ((not refused-at-command) waits-on-lost) idle'),
    ('queue-state-undeclared', '(out timeout (budget-spent) stalled ())', '(out timeout (budget-spent) stall ())'),
    ('queue-moved-not-exclusive', ':exclusive ((moved left))', ':exclusive ()'),
    ('queue-effect-undeclared', '    :effects (clear-copy clear-frozen clear-head clear-reason clear-save',
     '    :effects (clear-frozen clear-head clear-reason clear-save'),
)

# The design note, which the ERT holds to the tables and the explored keys.
DOC = (
    ('doc-state-missing', '| States | `empty` `queued` `probing`', '| States | `empty` `probing`'),
    ('doc-answer-missing', '`not-found`, `refused`, `has-children`, `request-id-reused` |', '`not-found`, `refused`, `request-id-reused` |'),
    ('doc-upload-state-missing', '| States | `idle` `waiting`', '| States | `waiting`'),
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
    ('export-upload-unknown-as-open', "        facts.add('given-up-unknown')", "        facts.add('given-up-open')"),
    ('export-queue-resend-unseen', "(Counter(v.wire) - Counter(w.wire)).elements()", "set(v.wire) - set(w.wire)"),
    ('export-queue-slot-uncredited', "        writes.credit(n, {'with-slot'})\n", ''),
    ('export-queue-cause-misnamed', "QUEUE_CAUSES = {'orphan_waiters': 'orphaned'", "QUEUE_CAUSES = {'orphan_waiters': 'recheck-queued'"),
    ('export-queue-budget', "        if r.sends >= M['BUDGET']:", "        if r.sends > M['BUDGET']:"),
    ('export-queue-step-own-lost', "            facts.add('step-own')", "            pass"),
    ('export-entries-unwatched', '            project(self, _name, args, after, sent, fields)', '            pass'),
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
     'r = r._replace(ph="idle", frozen=None, sends=0, tb=None, head=None, copy=None, why=None, settled=False)',
     'r = r._replace(ph="idle", frozen=None, sends=0, tb=None, head=None, copy=None, why=None, settled=r.settled)'),
    ('M11-create-echo-elsewhere-leaves-fresh', C,
     'yield "elsewhere", replace(w, client=replace(c, keeps=True, fresh=False), flagged=True, previous=None)',
     'yield "elsewhere", replace(w, client=replace(c, keeps=True), flagged=True, previous=None)'),
    ('create-refusal-gives-nothing-up', C,
     'c = replace(self, given_up=self.given_up + ((self.rid, self.frozen.parent, self.covered, None),))',
     'c = replace(self, given_up=self.given_up)'),
    ('create-budget-one-late', C, 'if self.frozen is not None and self.sends >= ATTEMPT_BUDGET:',
     'if self.frozen is not None and self.sends > ATTEMPT_BUDGET:'),
    ('create-restart-forgets-the-send', C,
     'return replace(self, live=None, unresolved=self.unresolved or self.frozen is not None)',
     'return replace(self, live=None, unresolved=self.unresolved)'),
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
     'client = replace(self, unresolved=self.unresolved or self.attempt is not None)',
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
    ('queue-move-children-stops-early', O,
     'return setrec(c, n, r._replace(queue=(st,) + r.queue))   # call until moved is 0',
     'return setrec(c, n, r)'),
)

EMACS = os.environ.get('EMACS', 'emacs')
SUITE = Suite(
    title='Machine tables, design note, trace export and models: mutation evidence',
    intro=('Mutants of [techo-machine.el](../techo-machine.el), its step function and its three\n'
           'tables, of [machines.md](machines.md), of the trace export,\n'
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
    mutants=tuple(Mutant(name, M, old, new, checks=(ERT,)) for name, old, new in CREATE + UPLOAD + QUEUE)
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
        'generator-merge-any-literal': (
            'unreached: on the committed traces no two rows of one outcome differ in one literal of two '
            'different facts, so the wider merge never fires and the tables are the same.'),
        'create-revision-acknowledges-any-maker': (
            "the explored keys' check in make check-models kills it (create-explored.json out of date, run "
            '2026-12-03); no named trace reads revision 1 of a node a given-up ID made while the server '
            'folded the tags. Left to a named trace in M1.'),
    },
)

if __name__ == '__main__':
    main(SUITE)
