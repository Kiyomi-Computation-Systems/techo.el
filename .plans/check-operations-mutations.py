"""Mutants of the operation queue's model (slice 0d), each against the whole suite.

Run directly with Python 3.10+. Optional --report PATH writes the evidence.
See mutation_runner.py for what counts as killed. Every mutant is a plain
mistake in one rule of operations.md, not a change built to break one test.
"""

from pathlib import Path
import sys

from mutation_runner import Check, Mutant, Suite, main

ROOT = Path(__file__).resolve().parent
MODEL = "check-operations.py"
FILES = (MODEL, "check-operations-specs.py", "check-request-traces.py", "check-note-upload.py",
         "check-note-create.py", "tag_model.py")


def m(name, old, new, *tests):
    return Mutant(name, MODEL, old, new, tests)


DEPENDENCIES = (    # E
    m("dep-parent-create-not-awaited",
      'return p is None or (known(c, p) and rec(c, p).base.state != "trashed"\n',
      'return p is None or (rec(c, p) is not None and (rec(c, p).base is None or rec(c, p).base.state != "trashed")\n'),
    m("dep-trashed-parent-ok",
      'return p is None or (known(c, p) and rec(c, p).base.state != "trashed"\n',
      'return p is None or (known(c, p)\n'),
    m("dep-our-trash-in-flight-ignored",
      '                         and not any(st.op == "trash" for st in steps(rec(c, p))))',
      '                         )'),
    m("dep-trash-does-not-wait-for-a-child",
      '    if st.op == "trash" and sent_into(c, n) is not None:',
      '    if False:'),
    m("dep-move-ignores-its-parent",
      'if st.op in ("move", "children") and not ready(c, st.arg):',
      'if st.op in ("children",) and not ready(c, st.arg):'),
    m("dep-children-ignore-their-target",
      'if st.op in ("move", "children") and not ready(c, st.arg):',
      'if st.op in ("move",) and not ready(c, st.arg):'),
    m("dep-promotion-waits-for-the-record-only",
      'if st.op == "replace" and r.dep is not None and not known(c, r.dep):',
      'if st.op == "replace" and r.dep is not None and rec(c, r.dep) is None:'),
    m("dep-promotion-not-recorded",
      'c = setrec(c, s, r._replace(save=sbody, dep=t))',
      'c = setrec(c, s, r._replace(save=sbody))'),
    m("dep-link-waits-for-its-source-only",
      '    for x in (src, tgt):\n        if not known(c, x):',
      '    for x in (src,):\n        if not known(c, x):'),
    m("overtaking-widened-to-lifecycle",
      'PASSES = ("replace",) + TASK ',
      'PASSES = ("replace", "trash", "archive") + TASK '),
    m("overtaking-by-any-waiting-step",
      'if st.op == "move" and why != "held":',
      'if why != "held":'),
    m("waiting-step-blocks-nothing",
      '                break\n        if why == "held":',
      '                break\n            continue\n        if why == "held":'),
)

QUEUE = (           # C
    m("held-ignored",
      'HELD = ("replace", "move", "children") + TASK + ("archive", "unarchive", "trash") ',
      'HELD = () '),
    m("held-blocks-its-untrash",
      '                if later.op == "untrash" or (later.op == "purge" and not loop_ahead):',
      '                if False:'),
    m("slot-jumps-the-queue",
      'return setrec(c, n, r._replace(queue=r.queue + (Step("replace", seq=c.seq),)))._replace(seq=c.seq + 1)',
      'return setrec(c, n, r._replace(queue=(Step("replace", seq=c.seq),) + r.queue))._replace(seq=c.seq + 1)'),
    m("slot-stays-when-the-save-is-the-base",
      '    if has and not want:\n        return setrec(c, n, r._replace(queue=tuple(st for st in r.queue if st.op != "replace")))',
      '    if False:\n        return setrec(c, n, r._replace(queue=tuple(st for st in r.queue if st.op != "replace")))'),
    m("precheck-move-after-trash",
      '    if op == "move":\n        if p.state == "trashed":\n            return "trashed"',
      '    if op == "move":\n        if False:\n            return "trashed"'),
    m("precheck-status-ignored",
      'return None if TASK_TABLE.get((p.status, op)) else "status"',
      'return None'),
    m("self-link-allowed",
      '        if a == b:\n            return c',
      '        if False:\n            return c'),
    m("journal-holds-any-kind",
      '"journal": ("note",),',
      '"journal": ("note", "task", "contact"),'),
    m("timeout-never-resends",
      'if r.ph == "out" and (cfg.resends and not drain or not out_for_node(w, n, r.frozen)):',
      'if r.ph == "out" and cfg.resends and not drain:'),
    m("precheck-no-loop",
      '                if x == n:\n                    return "loop"',
      '                if False:\n                    return "loop"'),
    m("precheck-kind-ignored",
      'if n not in HOLDS[q.kind] and r.kind not in HOLDS[q.kind]:',
      'if False:'),
    m("precheck-after-purge",
      '    if holds_purge(r):\n        return "a purge is queued"',
      '    if False:\n        return "a purge is queued"'),
    m("refused-step-not-blocking",
      'r = r._replace(ph="refused", why=a.code, frozen=None, sends=0, queue=(sent.step,) + r.queue,',
      'r = r._replace(ph="idle", why=a.code, frozen=None, sends=0, queue=(sent.step,) + r.queue,'),
    m("budget-never-stalls",
      'if r.sends >= BUDGET:',
      'if r.sends >= BUDGET * 100:'),
)

ANSWERS = (         # A, B and 0c's rules in each class
    m("applied-201-not-taken",
      'APPLIED = (200, 201, 204)',
      'APPLIED = (200, 204)'),
    m("command-answer-keeps-the-old-revision",
      '    if sent.body is not None:\n        node = node._replace(text=sent.body[0], mentions=sent.body[1])\n'
      '    return setrec(c, n, drop_given(r, sent.e)._replace(base=node))',
      '    if sent.body is not None:\n        node = node._replace(text=sent.body[0], mentions=sent.body[1])\n'
      '    else:\n        node = effect(r.base, sent.step)\n'
      '    return setrec(c, n, drop_given(r, sent.e)._replace(base=node))'),
    m("replace-answer-patches-the-old-base",
      '        node = node._replace(text=sent.body[0], mentions=sent.body[1])\n    return setrec(c, n, drop_given',
      '        node = (r.base or node)._replace(text=sent.body[0], mentions=sent.body[1])\n    return setrec(c, n, drop_given'),
    m("base-takes-the-latest-save",
      '        node = node._replace(text=sent.body[0], mentions=sent.body[1])\n    return setrec(c, n, drop_given',
      '        node = node._replace(text=r.save[0], mentions=r.save[1])\n    return setrec(c, n, drop_given'),
    m("task-create-forgets-its-status",
      'return Req(sent.rid, n, "create", None, (r.kind, sent.step.arg, sent.body, r.status0))',
      'return Req(sent.rid, n, "create", None, (r.kind, sent.step.arg, sent.body, "TODO" if r.kind == "task" else None))'),
    m("purge-204-dead",
      '        if a.op == "purge":\n            return setrec(c, n, r._replace(ph="purged", frozen=None, queue=()))',
      '        if a.op == "purge":\n            return setrec(c, n, r._replace(ph="dead", frozen=None, queue=()))'),
    m("gone-always-purged",
      'def gone(c, n):\n    """A 404 or a replay of a purged node: purged, if a purge of ours was queued; else dead (0c)."""\n'
      '    r = rec(c, n)\n    ph = "purged" if any(st.op == "purge" for st in steps(r)) else "dead"',
      'def gone(c, n):\n    """A 404 or a replay of a purged node: purged, if a purge of ours was queued; else dead (0c)."""\n'
      '    r = rec(c, n)\n    ph = "purged"'),
    m("replay-at-r-recovers",
      '        if a.replayed and a.now.rev != a.rev:\n            return recover(c, n, sent, a.rev)\n        return settle(adopt',
      '        if a.replayed:\n            return recover(c, n, sent, a.rev)\n        return settle(adopt'),
    m("refusal-not-given-up",
      'given=r.given + ((sent,) if sent.rid is not None else ()))',
      'given=r.given)'),
    m("given-up-kept-past-the-base",
      '    return setrec(c, n, drop_given(r, sent.e)._replace(base=node))',
      '    return setrec(c, n, r._replace(base=node))'),
    m("late-answer-ignored",
      '    if mine:\n        return on_late(c, n, a, mine[0])',
      '    if False:\n        return on_late(c, n, a, mine[0])'),
    m("late-landing-leaves-the-refused-step",
      '    queue = r.queue[1:] if own else r.queue',
      '    queue = r.queue'),
    m("replay-past-r-adopts-the-head",
      '        if a.replayed and a.now.rev != a.rev:\n            return recover(c, n, sent, a.rev)',
      '        if False:\n            return recover(c, n, sent, a.rev)'),
    m("move-replay-reads-a-copy",
      '    if sent.step.op in COPIES:\n        r = r._replace(ph="read", copy=rev, tb=None, head=None)',
      '    if sent.step.op in COPIES + ("move",):\n        r = r._replace(ph="read", copy=rev, tb=None, head=None)'),
    m("task-replay-computes",
      'COPIES = ("create", "replace") + TASK ',
      'COPIES = ("create", "replace") '),
    m("purge-404-dead",
      '    ph = "purged" if any(st.op == "purge" for st in steps(r)) else "dead"',
      '    ph = "dead"'),
    m("replay-of-purged-node-dead",
      '    if a.replayed and a.now is None:\n        return gone(c, n)\n    if a.status in APPLIED or a.replayed:',
      '    if a.replayed and a.now is None:\n        return setrec(c, n, r._replace(ph="dead", frozen=None, queue=()))\n'
      '    if a.status in APPLIED or a.replayed:'),
    m("create-412-skips-rule-9",
      'ph="look" if r.given else "review"',
      'ph="review"'),
    m("late-landing-frees-another-refusal",
      '    stays = r.ph == "refused" and not own',
      '    stays = False'),
    m("rule-9-skipped",
      '    if head is not None and r.tb is not None and unsettled(r) and r.tb.rev == (r.base.rev if r.base else 0):',
      '    if False:'),
    m("rule-9-landed-mark-ignored",
      '    found = (g.landed.rev if g.landed is not None else 1, None) if g.landed is not None else lookup(s, g.rid)',
      '    found = lookup(s, g.rid) if g.landed is None else None'),
    m("request-id-reused-not-stopped",
      '    if a.status == 409 and a.code == "request_id_reused":\n        return setrec(c, n, r._replace(ph="stopped"',
      '    if False:\n        return setrec(c, n, r._replace(ph="stopped"'),
)

REBASE = (          # D
    m("rebase-satisfied-steps-kept",
      '            keep = [st for st in keep if st not in on]   # the steps are satisfied',
      '            pass'),
    m("rebase-unchanged-remote-drops-steps",
      '        if getattr(h, f) == getattr(tb, f):\n            continue                               # the steps are kept',
      '        if getattr(h, f) == getattr(tb, f):\n            keep = [st for st in keep if st not in on]\n            continue'),
    m("rebase-conflict-drops-steps",
      '        return setrec(c, n, r._replace(ph="review", why=f, settled=False))',
      '        keep = [st for st in keep if st not in on]'),
    m("rebase-keeps-the-old-parent",
      '    r = r._replace(base=h, save=save, queue=tuple(keep), given=())',
      '    r = r._replace(base=h._replace(parent=tb.parent), save=save, queue=tuple(keep), given=())'),
    m("rebase-prose-conflict-keeps-ours",
      '            return setrec(c, n, r._replace(ph="review", why="prose", settled=False))',
      '            text = save[:2]'),
    m("rebase-content-takes-the-head",
      '        save = (text[0], text[1], merge_tags(tb.tags, save[2], h.tags))',
      '        save = content(h)'),
    m("purged-elsewhere-dead-with-our-purge",
      '    if h == "gone":\n        return gone(c, n)\n    keep = list(r.queue)',
      '    if h == "gone":\n        return setrec(c, n, r._replace(ph="dead", queue=()))\n    keep = list(r.queue)'),
)

FOLDER = (          # the folder purge (E)
    m("purge-before-the-loop-ends",
      '        if moved > 0:\n            return setrec(c, n, r._replace(queue=(st,) + r.queue))',
      '        if moved > 0 and left > 0:\n            return setrec(c, n, r._replace(queue=(st,) + r.queue))'),
    m("has-children-ignored",
      '        if left > 0:\n            return setrec(c, n, r._replace(ph="review", why="has_children"',
      '        if False:\n            return setrec(c, n, r._replace(ph="review", why="has_children"'),
    m("children-not-re-checked",
      '            c = setrec(c, i, m._replace(queue=(Step("recheck"),) + m.queue))\n    r = rec(c, n)\n    st = r.frozen.step',
      '            pass\n    r = rec(c, n)\n    st = r.frozen.step'),
    m("folder-purge-without-the-loop",
      '        c = queue_step(c, n, Step("children", p.parent, grp=g))\n',
      ''),
)

CANCEL = (          # F
    m("cancel-never-left-is-watched",
      '        return c._replace(recs=put(c.recs, n, None))   # never left: nothing is owed',
      '        return setrec(c, n, r._replace(ph="watch", queue=(), cancelled=True, save=None))'),
    m("cancel-drops-a-refused-create",
      'if r.ph == "idle" and r.frozen is None and not r.given and r.k == 0:',
      'if r.frozen is None and r.ph in ("idle", "refused"):'),
    m("cancel-forgets-the-trash",
      '    if r.cancelled and r.base is not None and r.base.state != "trashed" \\',
      '    if False and r.base is not None and r.base.state != "trashed" \\'),
    m("cancel-ignores-dependants",
      '    if dependants(c, n):\n        return c                                   # refused while',
      '    if False:\n        return c                                   # refused while'),
    m("watch-takes-unknown-as-final",
      '        if found is not None:\n            return setrec(c, n, r._replace(ph="dead", given=()))',
      '        if True:\n            return c._replace(recs=put(c.recs, n, None))'),
    m("orphan-not-marked",
      '        c = setrec(c, i, rec(c, i)._replace(ph="review", why="orphaned"))',
      '        pass'),
)

LINKS = (           # G
    m("link-opposite-frozen-early",
      'if e.out is not None or e.want is None or e.want == e.ack or e.ph == "moot":',
      'if e.want is None or e.want == e.ack or e.ph == "moot":'),
    m("intents-born-from-an-adopted-head",
      '    r = r._replace(base=h, save=save, queue=tuple(keep), given=())',
      '    c = born(c, n, tb.mentions, h.mentions)\n    r = rec(c, n)._replace(base=h, save=save, queue=tuple(keep), given=())'),
    m("intents-never-born",
      '    if sent.step.op in ("create", "replace"):\n        before = r.base.mentions',
      '    if False:\n        before = r.base.mentions'),
    m("link-put-404-present",
      '        e = e._replace(out=None, ph="moot")        # an end is gone: the edge is moot',
      '        e = e._replace(out=None, ack="present")'),
    m("link-wrong-state-not-held",
      '        e = e._replace(out=None, ph="held", seen=ends_now(c, edge))',
      '        e = e._replace(out=None)'),
    m("link-held-sent-to-a-trashed-end",
      '        return "held"                              # a new link on a trashed base',
      '        return "go"'),
    m("unlink-404-not-absent",
      'if a.status in APPLIED or a.replayed or (a.status == 404 and op == "unlink"):',
      'if a.status in APPLIED or a.replayed:'),
)

BULK = (            # H
    m("sweep-not-owed-after-the-loop",
      'and (b.out or (b.finished and sent.carrier)):',
      'and b.out:'),
    m("sweep-not-owed-during-a-call",
      'and (b.out or (b.finished and sent.carrier)):',
      'and (b.finished and sent.carrier):'),
    m("given-up-carrier-not-marked",
      'given=tuple(mark(g) for g in r.given))',
      'given=r.given)'),
    m("loop-waits-for-later-steps",
      'before = [st for st in steps(r) if st.seq < b.seq and st.op not in ("recheck",)]',
      'before = [st for st in steps(r) if st.seq != b.seq and st.op not in ("recheck",)]'),
    m("loop-waits-for-nothing",
      '    b = c.bulk\n    for n, r in c.recs:\n        before = [st for st in steps(r)',
      '    b = c.bulk\n    for n, r in ():\n        before = [st for st in steps(r)'),
    m("loop-waits-for-a-refused-step",
      '        if r.ph in ("out", "read", "look"):\n            return n',
      '        if r.ph in ("out", "read", "look", "refused"):\n            return n'),
    m("sweep-owed-forgotten",
      '    if left > 0 or b.owed:\n        return c._replace(bulk=b._replace(out=False, owed=False))',
      '    if left > 0:\n        return c._replace(bulk=b._replace(out=False, owed=False))'),
)

RECHECK = (         # I, J
    m("settled-review-not-re-checked",
      '        if r.ph == "review" and r.settled:\n            # I:',
      '        if False:\n            # I:'),
    m("late-answer-leaves-the-review-unresolved",
      'settled=r.why == "unresolved" or r.settled,',
      'settled=r.settled,'),
    m("resolution-leaves-the-create-unanswered",
      '    r = r._replace(base=head, queue=queue, save=save, given=(), frozen=None, tb=None, head=None, why=None)',
      '    r = r._replace(queue=queue, save=save, given=(), frozen=None, tb=None, head=None, why=None)'),
)

SERVER = (          # the model's own server, held to the Techo server's traces
    m("server-replays-a-link-by-revision",
      '        return (typ, target) == tuple(q.arg)',
      '        return (typ, target) == tuple(q.arg) and rev == (q.pre or 0)'),
    m("server-move-ignores-a-trashed-parent",
      '    if p.state == "trashed":\n        return "trashed"\n    if loop:',
      '    if loop:'),
    m("server-keeps-an-id-on-a-kept-link",
      '            return s, ans(200), None\n        if q.op == "unlink" and not there:',
      '            return s, ans(200), (q.node, "link", n.rev, typ, target)\n        if q.op == "unlink" and not there:'),
)

REVIEW_0D_1 = (     # the first review's repairs: T1, T2, T3, and the folder purge on the guide alone
    m("purge-accepted-with-dependants",
      '    if op in ("purge", "folder-purge") and dependants(c, n):\n        return "depended on"',
      '    if False:\n        return "depended on"'),
    m("waiter-not-orphaned",
      '        if r.ph == "idle" and any(lost(c, depends(r, st)) for st in r.queue):',
      '        if False:'),
    m("end-accepts-waiting-on-lost",
      '    if why in seen or lost(c, why):',
      '    if why in seen or rec(c, why) is None:'),
    m("edge-to-a-lost-end-not-moot",
      '        if e.ph != "moot" and e.out is None and (lost(c, edge[0]) or lost(c, edge[2])):',
      '        if False:'),
    m("has-children-rests-refused",
      '    if a.status == 409 and a.code == "has_children" and sent.step.grp is not None and r.loops < BUDGET:',
      '    if False:'),
    m("reloop-without-untrash",
      '        again = (Step("untrash", grp=g), Step("children", sent.step.arg, grp=g), Step("trash", grp=g))',
      '        again = (Step("children", sent.step.arg, grp=g), Step("trash", grp=g))'),
    m("untrash-first-skipped",
      '        if p.state == "trashed":\n            c = queue_step(c, n, Step("untrash", grp=g))',
      '        if False:\n            c = queue_step(c, n, Step("untrash", grp=g))'),
    m("folder-purge-trashes-first",
      '        c = queue_step(c, n, Step("children", p.parent, grp=g))\n        c = queue_step(c, n, Step("trash", grp=g))',
      '        c = queue_step(c, n, Step("trash", grp=g))\n        c = queue_step(c, n, Step("children", p.parent, grp=g))'),
    m("purge-passes-held-with-its-loop-ahead",
      '                if later.op == "untrash" or (later.op == "purge" and not loop_ahead):',
      '                if later.op in ("untrash", "purge"):'),
    m("cancel-keeps-the-compound",
      '        rest = tuple(st for st in r.queue[1:] if head.grp is None or st.grp != head.grp)',
      '        rest = r.queue[1:]'),
    m("cancel-orphaned-keeps-its-step",
      '        rest = tuple(st for st in r.queue if not lost(c, depends(r, st)))',
      '        rest = r.queue'),
    m("unresolved-review-cancel-dropped",
      '        given = r.given + ((r.frozen,) if r.frozen is not None else ())\n'
      '        c = setrec(c, n, r._replace(ph="watch", given=given, frozen=None, queue=(), cancelled=True, save=None))',
      '        c = c._replace(recs=put(c.recs, n, None))'),
    m("identity-review-cancel-watched",
      '    elif r.why == "identity" and not r.settled:\n        c = c._replace(recs=put(c.recs, n, None))',
      '    elif r.why == "identity" and not r.settled:\n'
      '        c = setrec(c, n, r._replace(ph="watch", queue=(), cancelled=True, save=None))'),
    m("link-replay-revision-read",
      'if a.status in APPLIED or a.replayed or (a.status == 404 and op == "unlink"):',
      'if (a.status in APPLIED and not a.replayed) or (a.replayed and a.rev == rec(c, a.node).base.rev)'
      ' or (a.status == 404 and op == "unlink"):'),
    m("settled-review-cancel-dropped",
      '    elif r.why == "identity" and not r.settled:',
      '    elif r.why == "identity" or r.settled:'),
)


# None. `task-replay-computes` would give the same outcome here, since the model has no `closed`; the spec
# that a Task command's replay reads its copy kills it.
SURVIVORS = {}

SUITE = Suite(
    title='Operation queue mutation evidence',
    intro=('Mutants of [check-operations.py](check-operations.py), slice 0d, against the named\n'
           'specifications in [check-operations-specs.py](check-operations-specs.py), the server\n'
           'traces in [check-request-traces.py](check-request-traces.py), and the explorations.\n'
           'Each is a plain mistake in one rule of [operations.md](operations.md).'),
    files=FILES,
    checks=(Check('check-operations-specs.py', 'unittest',
                  (sys.executable, '-B', '{dir}/check-operations-specs.py'), prefix='test_'),
            # The servers against the Techo server's own traces: read-only data, from here.
            Check('check-request-traces.py', 'script',
                  (sys.executable, '-B', '{dir}/check-request-traces.py', str(ROOT / 'request-traces')),
                  timeout=300),
            Check(MODEL, 'script', (sys.executable, '-B', '{dir}/' + MODEL), timeout=1200)),
    mutants=DEPENDENCIES + QUEUE + ANSWERS + REBASE + FOLDER + CANCEL + LINKS + BULK + RECHECK + SERVER + REVIEW_0D_1,
    expected_survivors=SURVIVORS,
)

if __name__ == '__main__':
    main(SUITE)
