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
    # M3b3b: re-pointed; M3b1 dropped the always-true term, leaving the kind test alone.
    m("precheck-kind-ignored",
      'if r.kind not in HOLDS[q.kind]:',
      'if False:'),
    # The canary, 2026-12-21: M3b1's spec of a move into a trashed folder had no mutant.
    m("precheck-parent-trash-ignored",
      '            if parent_trashed(c, arg):\n                return "parent trashed"',
      '            if False:\n                return "parent trashed"'),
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
      'return Req(sent.rid, n, "create", None, (r.kind, sent.step.arg, sent.body, r.status0), sent.mark)',
      'return Req(sent.rid, n, "create", None, (r.kind, sent.step.arg, sent.body, "TODO" if r.kind == "task" else None),'
      ' sent.mark)'),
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


# Slice M1r2: the restore mark in the queue (restore-mark.md), one mutant a rule.
MARK = (
    m("m1r2-link-sends-no-mark",
      'Req(rid, edge[0], op, None, (edge[1], edge[2]), c.synced)', 'Req(rid, edge[0], op, None, (edge[1], edge[2]))'),
    m("m1r2-write-carries-the-synced-mark",
      "mark=r.mark if r.base is not None else c.synced, was=r.base)", "mark=c.synced, was=r.base)"),
    m("m1r2-base-mark-not-kept",
      '                   **({} if r.mark == c.synced else {"mark": c.synced}),\n', '\n'),
    m("m1r2-wrong-mark-answer-settles",
      "        return c                                  # late, from the database a restore replaced (rule 4)",
      "        return None"),
    m("m1r2-hold-skipped",
      "        if r.frozen is not None and r.ph in (\"out\", \"stalled\") and r.frozen.mark != mark:\n            c = hold(c, n)",
      "        if False:\n            c = hold(c, n)"),
    m("m1r2-lookup-skipped", "    found = lookup(s, sent.rid) if sent.rid is not None else None\n",
      "    found = None\n"),
    m("m1r2-resend-without-comparing",
      "    if (head is None and sent.was is None and n not in s.purged) if sent.step.op == \"create\" else head == sent.was:",
      "    if True:"),
    m("m1r2-resend-on-revision-only",
      "    if (head is None and sent.was is None and n not in s.purged) if sent.step.op == \"create\" else head == sent.was:",
      "    if (head is None and sent.was is None and n not in s.purged) if sent.step.op == \"create\" else "
      "(head is not None and sent.was is not None and head.rev == sent.was.rev):"),
    m("m1r2-restored-as-a-plain-412", '    if a.code != "restored":\n        return None', "    return None"),
    m("m1r2-edge-not-held", "            c = c._replace(edges=put(c.edges, edge, e._replace(kept=True)))", "            pass"),
    m("m1r2-server-ignores-the-mark", "    if mark is not None and mark != s.mark:", "    if False:"),
    m("m1r2-no-mark-is-a-restore", "    if a.mark is None:\n        return None\n    if a.mark in c.left:",
      "    if a.mark is None and c.synced is None:\n        return None\n    if a.mark in c.left:"),
    m("m1r2-server-judges-the-mark-first",
      '    if q.rid is not None:\n        row = get(s.ids, q.rid)',
      '    if q.mark is not None and q.mark != s.mark:\n'
      '        return s, Ans(q.rid, q.node, q.op, 412, "restored", arg=q.arg, mark=s.mark)\n'
      '    if q.rid is not None:\n        row = get(s.ids, q.rid)'),
    # The M1r2 review's round: a recovery the sync meets, the hold's given-up IDs.
    m("m1r2-look-record-not-read-again",
      '        elif r.ph in ("read", "look") and not r.held:\n            c = setrec(c, n, read_again(r))\n', ''),
    m("m1r2-hold-keeps-given-up-landings",
      "                                   given=tuple(g._replace(landed=None) for g in r.given)))",
      "                                   given=r.given))"),
    # Round 2: no mark is taken from an answer; the sync's own read decides; a landing taken under the old
    # mark is held again.
    m("m1r2-another-mark-taken-at-once",
      "        return c._replace(suspect=a.mark, sync_round=c.sync_round + 1)\n    if a.code",
      "        return (sync(c._replace(synced=a.mark, left=c.left | {c.synced}), a.mark) if c.synced is not None\n"
      "                else c._replace(synced=a.mark))\n    if a.code"),
    m("m1r2-late-mark-taken-as-a-restore", "    if c.synced is None or a.mark == c.synced:\n        return d",
      "    if c.synced is None:\n        return d"),
    m("m1r2-sync-read-never-sent",
      '    if room and c.suspect is not None and not c.sync_stalled:',
      "    if False:"),
    # Round 3 (the M1r2 review's third round).
    m("m1r3-answer-taken-while-syncing", "    if c.suspect is not None:\n        return c                                  # set aside",
      "    if False:\n        return c                                  # set aside"),
    m("m1r3-unshown-restored-judged-as-a-412", "        if not stale_copy(c, a):\n            return c._replace(suspect=UNSHOWN,",
      "        if False:\n            return c._replace(suspect=UNSHOWN,"),
    m("m1r3-unshown-restored-of-a-stale-copy-syncs", "        if not stale_copy(c, a):\n            return c._replace(suspect=UNSHOWN,",
      "        if True:\n            return c._replace(suspect=UNSHOWN,"),
    m("m1r3-sync-never-stalls", "        if c.sync_sends >= SYNC_BUDGET:\n            yield \"dispatch sync\"",
      "        if False:\n            yield \"dispatch sync\""),
    m("m1r3-resume-keeps-the-count", 'yield "resume sync", w._replace(client=c._replace(sync_stalled=None, sync_sends=0))',
      'yield "resume sync", w._replace(client=c._replace(sync_stalled=None))'),
    m("m1r3-leave-keeps-the-mark-now", "    return frozenset((left | {shown, synced}) - {mark, None, UNSHOWN})",
      "    return frozenset((left | {shown, synced}) - {None, UNSHOWN})"),
    m("m1r3-strip-stall-never-ends-the-drain", "    if c.sync_stalled and w.strips:\n        return None, None",
      "    if False:\n        return None, None"),
    # Round 4 (the M1r2 review's fourth round).
    m("m1r4-create-recovery-reads-from-no-base", "    if r.base is None:\n        # A create's recovery (the M1r2 review, round 4)",
      "    if False:\n        # A create's recovery (the M1r2 review, round 4)"),
    m("m1r4-create-with-no-node-reviewed", "            if live(s, n) is None and n not in s.purged:\n                return setrec(c, n, r._replace(ph=\"idle\", head=None))",
      "            if False:\n                return setrec(c, n, r._replace(ph=\"idle\", head=None))"),
    m("m1r4-sends-go-while-syncing", "    if w.client.suspect is None:\n        yield from items\n        return",
      "    if True:\n        yield from items\n        return"),
    m("m1r4-earlier-round-decides", "    if c.suspect is None or a.mark is None or a.arg != c.sync_round:",
      "    if c.suspect is None or a.mark is None:"),
    m("m1r4-late-read-after-the-stall-ignored", "    if c.suspect is None or a.mark is None or a.arg != c.sync_round:",
      "    if c.suspect is None or c.sync_stalled or a.mark is None or a.arg != c.sync_round:"),
    m("m1r4-landing-of-the-replaced-database-kept", "        elif any(g.landed is not None for g in r.given):",
      "        elif False:"),
    m("m1r5-resume-while-syncing-swallowed",
      '            yield f"resume {n}", w._replace(client=setrec(c, n, r._replace(ph="out", sends=0)))',
      '            yield f"resume {n}", w'),
    m("m1r4-restore-runs-cover-nothing", "        COVER[(r.ph, step_kind(r))] += 1\n", "        pass\n"),
    m("m1r2-read-shows-ignored", "    if mark is None or mark == c.synced:\n        return None",
      "    if True:\n        return None"),
    m("m1r2-on-answer-takes-now", "def on_answer(c, a):", "def on_answer(c, a, now=None):"),
    m("m1r2-taken-landing-not-held-again", "    if r.took is not None:\n        return r._replace(ph=\"read\", held=True",
      "    if False:\n        return r._replace(ph=\"read\", held=True"),
    # Rule 2: a client that keeps marks never sends a write without one; a create sends the mark of the last sync.
    m("rule2-create-sent-with-no-mark", "                mark=r.mark if r.base is not None else c.synced, was=r.base)",
      "                mark=r.mark if r.base is not None else None, was=r.base)"),
)


# M3e0: re-key and keep-local (D3), each mutant named with the spec of the four it is a mistake against.
REKEY = (
    # 1. N's create carries O's latest save, and lands once whatever is lost or resent.
    m("rekey-from-the-base",
      'save=r.save, status0=r.base.status', 'save=content(r.base), status0=r.base.status',
      'a_rekeyed_create_carries_the_latest_save_and_lands_once'),
    m("rekey-offered-twice",
      'r.base is not None and r.rekeyed is None', 'r.base is not None',
      'a_rekeyed_create_carries_the_latest_save_and_lands_once'),
    # The fix round's review: O left unmarked and N made from the base. The transition check (m) once took an
    # unchanged O for a re-key refused at the command and passed it; the re-key exploration now fails it too.
    m("rekey-unmarked-from-the-base",
      '        c = setrec(c, o, r._replace(rekeyed=n))\n'
      '        c = setrec(c, n, Rec(r.kind, save=r.save, status0=r.base.status, mark=c.synced))',
      '        c = setrec(c, n, Rec(r.kind, save=content(r.base), status0=r.base.status, mark=c.synced))',
      'a_rekeyed_create_carries_the_latest_save_and_lands_once'),
    # 2. Nothing is sent for O after either event. A save on a Dead node is taken and sends nothing; the model's
    # check (k), nothing sent for a node kept or re-keyed, is what kills `kept-save-is-sent`: (l) watches only
    # the two events, and the save comes after keep-local.
    m("dead-save-not-written",
      '            return setrec(c, n, r._replace(save=b))\n', '            return c\n',
      'nothing_is_sent_for_the_old_id_after_keep_or_rekey'),
    m("kept-save-is-sent",
      '            return setrec(c, n, r._replace(save=b))\n',
      '            return with_slot(setrec(c, n, r._replace(save=b, ph="idle")), n)\n',
      'nothing_is_sent_for_the_old_id_after_keep_or_rekey'),
    m("rekey-revives-the-old-node",
      'c = setrec(c, o, r._replace(rekeyed=n))', 'c = setrec(c, o, r._replace(rekeyed=n, ph="idle"))',
      'nothing_is_sent_for_the_old_id_after_keep_or_rekey'),
    m("rekey-drops-the-old-record",
      'c = setrec(c, o, r._replace(rekeyed=n))', 'c = c._replace(recs=put(c.recs, o, None))',
      'nothing_is_sent_for_the_old_id_after_keep_or_rekey'),
    m("keep-sends-the-save",
      'return setrec(c, ev[1], r._replace(kept=True))',
      'return with_slot(setrec(c, ev[1], r._replace(kept=True, ph="idle")), ev[1])',
      'nothing_is_sent_for_the_old_id_after_keep_or_rekey'),
    # 3. A re-key's create under a lost parent is orphaned, never sent.
    m("rekey-at-the-top-level",
      '        parent = r.base.parent\n', '        parent = None\n',
      'a_rekeyed_create_under_a_lost_parent_is_orphaned_never_sent'),
    # 4. A re-key is not offered on a node that is not Dead.
    m("rekey-offered-anywhere",
      'return r is not None and r.ph == "dead" and r.base is not None',
      'return r is not None and r.base is not None',
      'rekey_is_not_offered_on_a_node_that_is_not_dead'),
    m("rekey-offered-on-any-end",
      'return r is not None and r.ph == "dead" and r.base is not None',
      'return r is not None and r.ph in OWN_ENDS and r.base is not None',
      'rekey_is_not_offered_on_a_node_that_is_not_dead'),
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
            Check(MODEL, 'script', (sys.executable, '-B', '{dir}/' + MODEL), timeout=3600)),
    mutants=DEPENDENCIES + QUEUE + ANSWERS + REBASE + FOLDER + CANCEL + LINKS + BULK + RECHECK + SERVER + REVIEW_0D_1
    + MARK + REKEY,
    expected_survivors=SURVIVORS,
)

if __name__ == '__main__':
    main(SUITE)
