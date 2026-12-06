"""Mutants of the bulk tag command's model, each against the whole suite.

Slice 0g. Run directly with Python 3.10+; --report PATH writes the evidence.
The suite is the named specifications in check-tag-bulk-specs.py, then the
explorations in check-tag-bulk.py. See mutation_runner.py for what counts
as killed. The mutants are written from the model's code, one plain mistake
in each rule tags.md's "The bulk command" decides.
"""

from pathlib import Path
import sys

from mutation_runner import Check, Mutant, Suite, main

ROOT = Path(__file__).resolve().parent
FILES = ("check-tag-bulk.py", "check-tag-bulk-specs.py")
M = "check-tag-bulk.py"

MUTANTS = (
    # Issue: names frozen raw. The rewrite: with the first live 200, saves not requests.
    ('client-folds-the-new-name', M, 'names = (OLD, TO) if kind', 'names = (OLD, TO.lower()) if kind'),
    ('no-rewrite-at-the-first-200', M, '        if not b.rewritten:\n            w = rewrite(w)',
     '        if False:\n            w = rewrite(w)'),
    ('rewrite-at-issue', M, '    w = issue(kind, nodes, (x, y), refuses)', '    w = rewrite(issue(kind, nodes, (x, y), refuses))'),
    ('a-400-rewrites', M, 'return replace(w, bulk=replace(b, phase="refused", why="400"))',
     'return replace(rewrite(w), bulk=replace(b, phase="refused", why="400"))'),
    ('rewrite-touches-frozen-requests', M,
     'replace(x, save=(x.save - {OLD}) | new) if',
     'replace(x, save=(x.save - {OLD}) | new, reqs=tuple(q._replace(tags=(q.tags - {OLD}) | new) for q in x.reqs)) if'),
    ('retry-resends-the-old-request', M,
     'y = replace(x, reqs=x.reqs + (Req(len(x.reqs) + 1, x.save),), state="out")',
     'y = replace(x, reqs=x.reqs + (Req(len(x.reqs) + 1, x.live.tags),), state="out")'),
    # The queue's barrier (operations.md H).
    ('no-barrier', M, '    return any(x.state == "out" for x in w.writes)', '    return False'),
    ('barrier-waits-for-a-refused-step', M,
     '    return any(x.state == "out" for x in w.writes)', '    return any(x.state in ("out", "refused") for x in w.writes)'),
    ('refusal-not-given-up', M, 'live = int(m.token[1:]) == x.live.rid and not x.known', 'live = False'),
    # The final sweep (H).
    ('no-sweep-while-a-call-is-out', M,
     '    if OLD in q.tags and b.phase == "calling":\n        b = replace(b, owed=True)',
     '    if False:\n        b = replace(b, owed=True)'),
    ('no-sweep-after-the-loop-finished', M,
     'elif OLD in q.tags and b.phase == "finished" and q.carrier:', 'elif False:'),
    ('carriers-never-marked', M, 'q._replace(carrier=True) if OLD in q.tags else q', 'q'),
    ('a-call-sent-after-a-landing-still-owes', M, 'sends=b.sends + 1, owed=False)', 'sends=b.sends + 1)'),
    # Answers.
    ('finish-on-any-left', M, '        if m.left > 0 or b.owed:\n', '        if b.owed:\n'),
    ('finish-ignores-the-sweep-owed', M, '        if m.left > 0 or b.owed:\n', '        if m.left > 0:\n'),
    ('retired-answer-taken', M, 'if b.phase != "calling" or m.token != b.token:', 'if b.phase != "calling":'),
    ('answers-after-the-end-taken', M, 'if b.phase != "calling" or m.token != b.token:', 'if m.token > b.token:'),
    ('a-400-called-again', M, 'return replace(w, bulk=replace(b, phase="refused", why="400"))',
     'return replace(w, bulk=replace(b, phase="ready"))'),
    ('a-401-or-404-called-again', M, 'return replace(w, bulk=replace(b, phase="stalled", why=str(m.status)))',
     'return replace(w, bulk=replace(b, phase="ready"))'),
    ('a-503-final', M, 'return replace(w, bulk=replace(b, phase="ready"))   # 500 may have run',
     'return replace(w, bulk=replace(b, phase="refused", why="400"))   # 500 may have run'),
    # Lost replies, the budget, crash, cancel.
    ('lost-reply-never-sent-again', M, '    if w.bulk.phase == "calling":\n        return call(',
     '    if False:\n        return call('),
    ('budget-off-by-one', M, 'if b.sends >= BUDGET:', 'if b.sends > BUDGET:'),
    ('resume-keeps-the-count', M, 'yield "resume", replace(w, bulk=replace(b, phase="ready", sends=0, why="")',
     'yield "resume", replace(w, bulk=replace(b, phase="ready", why="")'),
    ('crash-resets-the-count', M, 'else b.phase, token=0),', 'else b.phase, token=0, sends=0),'),
    ('crash-keeps-the-live-call', M, 'phase="ready" if b.phase == "calling" else b.phase, token=0',
     'phase=b.phase, token=b.token'),
    ('cancel-still-calls', M, 'if b.phase == "ready" or b.phase == "waiting" and not barrier(w):',
     'if b.phase in ("ready", "cancelled") or b.phase == "waiting" and not barrier(w):'),
    ('learn-never', M, '        if x.landed and not x.known and not answered:\n', '        if False:\n'),
    # The server, as the guide describes it.
    ('server-changes-nothing', M, 'for i in carriers[:CAP]:', 'for i in carriers[:0]:'),
    ('server-left-counts-the-changed', M, 'left = len(carriers) - min(CAP, len(carriers))', 'left = len(carriers)'),
    ('server-rename-drops-the-new-name', M, '({new} if new else set())', 'set()'),
    ('server-removal-renames', M, 'if len(m.names) == 2 else None)', 'if len(m.names) == 2 else "new")'),
    ('server-applies-every-copy', M,
     '    if x.landed == rid:\n        return replace(w, wire=w.wire + (Msg("ack", m.token),))\n    if x.landed:\n',
     '    if False:\n        return replace(w, wire=w.wire + (Msg("ack", m.token),))\n    if False:\n'),
)

# The read-only review of slice 0g: its blind mutants that the suite missed. Its fifth,
# bulk-restart-forgets-the-sweep, is left out: it is equivalent (tags.md, "The record": a
# restart retires the live call, and the next call is the sweep).
REVIEW_0G = (
    ('bulk-restart-clears-a-stall', M,
     'phase="ready" if b.phase == "calling" else b.phase, token=0',
     'phase="ready" if b.phase in ("calling", "stalled") else b.phase, token=0'),
    ('bulk-503-backoff-resets-the-count', M,
     'return replace(w, bulk=replace(b, phase="ready"))   # 500 may have run',
     'return replace(w, bulk=replace(b, phase="ready", sends=0 if m.status == 503 else b.sends))   # 500 may have run'),
    ('bulk-resume-from-ready', M,
     'if b.phase == "stalled" and w.resumes < bounds.resumes:',
     'if b.phase in ("stalled", "ready") and w.resumes < bounds.resumes:'),
    ('bulk-barrier-on-every-call', M,
     'if b.phase == "ready" or b.phase == "waiting" and not barrier(w):',
     'if b.phase in ("ready", "waiting") and not barrier(w):'),
)

# Slice M1r2: the restore mark on the command's call (restore-mark.md).
MARK = (
    ('m1r2-call-sends-no-mark', M, 'wire=w.wire + (Msg("call", t, b.names, mark=b.synced),))',
     'wire=w.wire + (Msg("call", t, b.names),))'),
    ('m1r2-restored-answer-settles', M,
     '    if m.mark is not None and b.synced is not None and (m.mark != b.synced or m.status == 412):',
     '    if False:'),
    ('m1r2-call-again-keeps-the-old-mark', M, "return replace(w, bulk=replace(b, phase=\"ready\", synced=m.mark))",
     "return replace(w, bulk=replace(b, phase=\"ready\"))"),
    ('m1r2-no-mark-is-a-restore', M,
     '    if m.mark is not None and b.synced is not None and (m.mark != b.synced or m.status == 412):',
     '    if b.synced is not None and (m.mark != b.synced or m.status == 412):'),
    ('m1r2-server-ignores-the-mark', M, '    if w.mark is not None and m.mark is not None and m.mark != w.mark:',
     '    if False:'),
)

SUITE = Suite(
    title='Bulk tag command mutation evidence',
    intro=('Mutants of the bulk tag command\'s model, [check-tag-bulk.py](check-tag-bulk.py), against the\n'
           'named specifications in [check-tag-bulk-specs.py](check-tag-bulk-specs.py), then the model\'s\n'
           'explorations. Slice 0g; the design is [tags.md](tags.md), "The bulk command". The blind\n'
           'mutants the read-only review of slice 0g found surviving are here too, but one, left out as\n'
           'equivalent: bulk-restart-forgets-the-sweep. A restart retires the live call, and the next\n'
           'call, sent after every landing the client knew of, is the sweep.'),
    max_jobs=8,  # the exploration takes over 2 GB
    files=FILES,
    checks=(Check('check-tag-bulk-specs.py', 'unittest', (sys.executable, '-B', '{dir}/check-tag-bulk-specs.py'),
                  prefix='test_'),
            Check('check-tag-bulk.py', 'script', (sys.executable, '-B', '{dir}/check-tag-bulk.py'), timeout=3600)),
    mutants=tuple(Mutant(*row) for row in MUTANTS + REVIEW_0G + MARK),
)

if __name__ == '__main__':
    main(SUITE)
