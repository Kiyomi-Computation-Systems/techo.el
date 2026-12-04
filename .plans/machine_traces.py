"""Slice 0j: the models' named traces and explored keys, exported as data for techo-machine.el.

  python3 -B machine_traces.py DIR                         write every file under DIR
  python3 -B machine_traces.py --check DIR                 fail unless DIR's named traces are current
  python3 -B machine_traces.py --check-explored DIR [M...] the same for the explored keys (minutes)

Each model runs as it always does, unchanged, while the export watches it.

Named traces, DIR/<machine>.json. The create and upload models' `scenarios()`
and named seeds, the specs in check-tag-nodes.py that drive them, and the
operation queue's specs in check-operations-specs.py. A spec drives a model
through its steps or by calling a client's entry methods (`receive`,
`issue`, `save`...) itself: both are watched. A named spec that moves no
machine is listed in SILENT with its reason, and the export fails on a spec
that moves none and is not listed, or is listed and moves one.

Explored keys, DIR/<machine>-explored.json. Every transition of the model's
own explorations (`explore`, its recovery or drains included), projected the
same way and kept once: the evidence for the rows' guards and for what no
row covers. The models' checks are skipped here; `make check-models` runs
them.

Each step is projected to the machine's vocabulary (machines.md):

  state    the model's control state before the step
  event    what happened, by name
  facts    the named guard predicates that hold, from the record before the
           step and the event's own data, never from the outcome
  next     the control state after
  effects  one per durable field the step writes on its code path: set-F or
           clear-F where the value written is a flag or None against a value,
           write-F otherwise; then the requests it sends

A trace's state jumps only at a `restore`: where the model restored the
record after a crash, or a spec set it by hand. Any other jump fails the
export.
"""

import argparse
from collections import Counter
from concurrent.futures import ProcessPoolExecutor
from dataclasses import replace
import json
from pathlib import Path
from runpy import run_path
import sys
import unittest

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))


# ------------------------------------------------------------------ logs


class Log:
    """The named traces of one machine, each a list of steps, in the order run."""

    def __init__(self, machine):
        self.machine = machine
        self.traces = []
        self.where = 'unnamed'
        self.moved = Counter()     # steps per named spec
        self.last = None           # the record the trace's last step left

    def begin(self, name=None):
        self.traces.append({'name': name or self.where, 'steps': []})
        self.last = None

    def add(self, state, event, facts, nxt, effects, before=None, after=None, crash=False):
        """One step from BEFORE to AFTER, the record either side. A state that is
        not where the last step left it is a restore: a crash, or a record a
        spec set by hand; anything else is an error of the export."""
        steps = self.traces[-1]['steps']
        last = next((s.get('next', s.get('restore')) for s in reversed(steps)), None)
        if crash:
            steps.append({'restore': state, 'why': 'crash'})
        elif last is not None and last != state:
            assert self.last is not None and before != self.last, \
                f'{self.machine}: {self.traces[-1]["name"]}: a jump from {last} to {state} no step made'
            steps.append({'restore': state, 'why': 'set by hand'})
        steps.append({'state': state, 'event': event, 'facts': sorted(facts), 'next': nxt,
                      'effects': effects})
        self.last = after
        self.moved[self.where] += 1

    def finished(self, sources):
        """The traces with a step, each named once: a name used twice is numbered."""
        kept = [t for t in self.traces if any('event' in s for s in t['steps'])]
        count = Counter(t['name'] for t in kept)
        seen = Counter()
        for t in kept:
            if count[t['name']] > 1:
                seen[t['name']] += 1
                t['name'] = f"{t['name']} #{seen[t['name']]}"
        return {'machine': self.machine, 'sources': list(sources), 'traces': kept}


class Keys:
    """The explored keys of one machine, each kept once."""

    def __init__(self, machine):
        self.machine = machine
        self.keys = set()
        self.where = 'explored'
        self.moved = Counter()

    def begin(self, name=None):
        pass

    def add(self, state, event, facts, nxt, effects, before=None, after=None, crash=False):
        self.keys.add((state, event, tuple(sorted(facts)), nxt, tuple(effects)))

    def finished(self, sources):
        keys = [{'state': s, 'event': e, 'facts': list(f), 'next': n, 'effects': list(x)}
                for s, e, f, n, x in sorted(self.keys)]
        return {'machine': self.machine, 'sources': list(sources), 'keys': keys}


# ------------------------------------------------------------------ watching a model


class Watch:
    """What the export knows while a model runs: whether the export itself is
    driving it (its own steps, enumerations and explorations, whose inner calls
    are no separate steps), and the fields of the client written meanwhile."""

    def __init__(self, record_type):
        self.type = record_type
        self.driving = 0
        self.on = False
        self.fields = set()

    def start(self):
        self.on, self.fields = True, set()

    def stop(self):
        self.on = False
        return frozenset(self.fields)


def recorded(generator, watch):
    """GENERATOR, a model's enabled-events function, driven by the export, with
    each item's writes: yields (label, world, fields written computing it)."""
    def wrapped(*args, **kwargs):
        items = generator(*args, **kwargs)
        while True:
            watch.driving += 1
            watch.start()
            try:
                label, world = next(items)
            except StopIteration:
                return
            finally:
                fields = watch.stop()
                watch.driving -= 1
            yield label, world, fields
    return wrapped


def quiet(namespace, name, watch):
    """The world's own bookkeeping, NAME in a model's NAMESPACE, writes nothing of
    the client's: it copies the client for a crash to restore, no machine step."""
    real = namespace[name]

    def call(*args, **kwargs):
        was, watch.on = watch.on, False
        try:
            return real(*args, **kwargs)
        finally:
            watch.on = was
    real.__globals__[name] = call


def recording_replace(real, watch):
    def rep(obj, /, **changes):
        if watch.on and isinstance(obj, watch.type):
            watch.fields.update(changes)
        return real(obj, **changes)
    return rep


def effects_of(fields, after, kinds, stems, tokens, sends=()):
    """One effect per durable field written, named for the value AFTER holds:
    set-/clear- for a flag or an optional value, write- for any other. Then the
    requests sent."""
    unknown = set(fields) - set(kinds) - set(tokens)
    assert not unknown, f'fields with no kind: {sorted(unknown)}'
    names = set()
    for f in fields:
        if f in tokens:
            continue
        stem, value = stems.get(f, f.replace('_', '-')), getattr(after, f)
        if kinds[f] == 'flag':
            names.add(('set-' if value else 'clear-') + stem)
        elif kinds[f] == 'optional':
            names.add(('clear-' if value is None else 'set-') + stem)
        else:
            names.add('write-' + stem)
    return sorted(names) + list(sends)


def sends_of(messages, after_phase, requests):
    names = []
    for m in messages:
        if m is None or m.kind not in requests:
            continue
        probe = m.kind == 'lookup' and after_phase == 'probing'
        names.append('send-probe' if probe else f'send-{m.kind}')
    return names


def delivered(w, v, requests):
    """The answer a delivery took: the one that left the wire. Two answers can share
    a label (a proxy's copy); the wire's difference never confuses them."""
    gone = [m for m in (Counter(w.wire) - Counter(v.wire)).elements() if m.kind not in requests]
    assert len(gone) == 1, f'a delivery took {len(gone)} answers'
    return gone[0]


def entries(Client, methods, watch, project):
    """Each entry method of the client, called by a spec rather than by the export:
    one machine step, projected from the client it was called on."""
    for name in methods:
        real = getattr(Client, name)

        def method(self, *args, _real=real, _name=name, **kwargs):
            if watch.driving:
                return _real(self, *args, **kwargs)
            watch.driving += 1
            watch.start()
            try:
                out = _real(self, *args, **kwargs)
            finally:
                fields = watch.stop()
                watch.driving -= 1
            after, sent = out if isinstance(out, tuple) else (out, None)
            project(self, _name, args, after, sent, fields)
            return out
        setattr(Client, name, method)


def boundary(namespace, name, log):
    """Each call of NAMESPACE's function NAME begins a trace, named for the test running."""
    real = namespace[name]

    def begin(*args, **kwargs):
        log.begin()
        return real(*args, **kwargs)
    real.__globals__[name] = begin
    namespace[name] = begin


SPECS = Counter()   # every named spec run, by name


def run_tests(namespace, log, source):
    """Run every unittest test in NAMESPACE, in order, each its own trace."""
    loader = unittest.TestLoader()
    for cls_name, cls in list(namespace.items()):
        if not (isinstance(cls, type) and issubclass(cls, unittest.TestCase)):
            continue
        for test in loader.getTestCaseNames(cls):
            log.where = f'{source} {cls_name}.{test}'
            SPECS[log.where] += 0
            log.begin()
            result = unittest.TestResult()
            cls(test).run(result)
            assert result.wasSuccessful(), (test, result.failures, result.errors)


def no_checks(real):
    """The model's checks, skipped while its explorations are only being projected."""
    for name in ('check', 'check_end', 'observe'):
        if name in real:
            real[name] = lambda *args, **kwargs: None


# ------------------------------------------------------------------ create


CREATE_NS = None    # the create model's namespace, once loaded

CREATE_ANSWERS = {'201': 'created', 'replay': 'replayed', '412': 'precondition-failed', '400': 'refused',
                  '409': 'refused', '413': 'too-large', '503': 'fault', '500': 'fault', '504': 'fault',
                  '401': 'unauthorized', '404': 'not-found', 'norev': 'not-found', 'read': 'head',
                  'rev': 'revision', 'found': 'found', 'unknown': 'not-so-far'}
CREATE_KINDS = {'uid': 'optional', 'local': 'optional', 'frozen': 'optional', 'rid': 'optional', 'ids': 'value',
                'base': 'optional', 'detail': 'optional', 'tag_ack': 'optional', 'sends': 'value',
                'unresolved': 'flag', 'refused': 'optional', 'error': 'optional', 'result': 'optional',
                'given_up': 'value', 'outcome': 'optional', 'under': 'value', 'stage': 'optional',
                'keeps': 'flag', 'fresh': 'flag', 'covered': 'flag'}
# `under` and upload's `tags` are values where None is one: the top level, the property omitted.
CREATE_STEMS = {'uid': 'identity', 'local': 'save', 'rid': 'request-id', 'ids': 'request-ids', 'detail': 'head',
                'under': 'maker-parent', 'sends': 'request-count', 'error': 'refusal-code',
                'unresolved': 'may-have-landed', 'keeps': 'flag', 'fresh': 'flag-fresh'}
# The control state, and the callback tokens, which are the shell's, not the record's.
CREATE_TOKENS = ('phase', 'serial', 'live')
CREATE_WORLD = ('connect', 'disconnect', 'parent ready', 'upgrade', 'serve', 'busy', 'crash ', 'late',
                'denied', 'drop', 'peer', 'folder made')
CREATE_ENTRIES = {'receive': None, 'issue': 'dispatch', 'restart': 'restart', 'resume': 'resume',
                  'recheck': 'recheck', 'apply': 'apply'}


def create_event(label):
    """The machine's event for a create label, or None for the world's."""
    head = label.split()[0]
    if head == 'capture':
        return 'capture'
    if head in ('save', 'title', 'tags') or label in ('parent none', 'parent project'):
        return 'save'
    return {'dispatch': 'dispatch', 'restart/timeout': 'restart', 'elsewhere': 'flag-set', 'resume': 'resume',
            'retry': 'retry', 'apply': 'apply', 'recheck': 'recheck', 'deliver': 'deliver'}.get(head)


def create_facts(event, c, d, msg):
    """The facts for EVENT taking client C to D; MSG is the answer, if one."""
    C = CREATE_NS
    facts = set()
    if event == 'save':
        if c.refused is not None and not replace(c, local=d.local).holds(c.refused):
            facts.add('refused-differs')
    elif event in ('dispatch', 'restart'):
        if c.frozen is not None:
            facts.add('frozen')
            if c.sends >= C['ATTEMPT_BUDGET']:
                facts.add('budget-spent')
        if c.fresh:
            facts.add('fresh')
        if c.keeps:
            facts.add('flag-set')
        if c.covered:
            facts.add('covered')
        if c.unresolved:
            facts.add('may-have-landed')
    elif event == 'resume':
        facts.add(f'stage-{c.stage}')
    elif event == 'apply':
        merged = C['merge'](C['doc'](c.base.payload), C['doc'](c.local), C['doc'](c.detail.payload), c.tag_ack)
        if isinstance(merged, C['Review']):
            facts.add('merge-conflict')
    elif event == 'recheck':
        if c.base is not None:
            facts.add('base-known')
    elif event in CREATE_ANSWERS.values():
        facts |= create_answer_facts(event, c, msg)
    return facts


def create_answer_facts(event, c, msg):
    """An answer's facts, each wherever its inputs exist, live or not."""
    C = CREATE_NS
    facts = set()
    if msg.token == c.live and msg.uid == c.uid:
        facts.add('live')
    if msg.echo:
        facts.add('echo')
    pending = [g for g in c.given_up if g[3] is None]
    if pending:
        facts.add('given-up-open')
    if c.covered:
        facts.add('covered')
    if c.frozen is not None and c.holds(c.frozen):
        facts.add('holds-frozen')
    if c.sends < C['ATTEMPT_BUDGET'] - 1:
        facts.add('budget-left')
    if c.unresolved:
        facts.add('may-have-landed')
    if msg.kind in C['UNKNOWN']:
        facts.add('may-have-applied')
    if c.outcome is not None and c.rid is not None and c.outcome[0] == c.rid:
        facts.add('own-write')               # the node's maker is this create
    node = {'created': msg.data, 'head': msg.data, 'revision': msg.data}.get(event) or \
        (msg.data[1] if event == 'replayed' else None)
    if node is not None and c.frozen is not None and c.local is not None and c.acknowledge(node) is not None:
        facts.add('tags-acknowledged')       # the server stored the raw tags in another form
    if event in ('created', 'replayed'):
        if c.frozen is not None and c.rid is not None and msg.rid == c.rid:
            facts.add('own')
        if any(g[0] == msg.rid for g in c.given_up):
            facts.add('given-up')
        if c.phase == 'review' and c.outcome is not None and c.outcome[0] == msg.rid:
            facts.add('maker')
        if c.outcome is not None and c.outcome[1] is not None and c.base is not None:
            facts.add('base-known')
        if c.frozen is None:
            facts.add('at-rest')
        if c.result in (C['Review']('identity'), C['Review']('unresolved')):
            facts.add('uncertain-review')
        if event == 'replayed':
            r, node = msg.data
            if node is None:
                facts.add('purged')
            elif node.revision == r:
                facts.add('at-revision')
        elif msg.data.payload.parent == (c.frozen or c.local).parent:
            facts.add('parent-intended')
    elif event == 'head' and c.frozen is not None:
        head = msg.data
        if c.outcome is not None:
            facts.add('outcome-known')
            if (head.state, head.payload.parent) != ('active', c.frozen.parent):
                facts.add('life-changed')
            elif not c.same_meta(head.payload):
                facts.add('meta-changed')
            elif c.base is not None:
                merged = C['merge'](C['doc'](c.base.payload), C['doc'](c.local), C['doc'](head.payload), c.tag_ack)
                kept = C['Doc'](c.local.body, C['effective_tags'](c.local.tags, head.payload.tags, c.tag_ack),
                                c.local.title)
                if isinstance(merged, C['Review']):
                    facts.add('merge-conflict')
                elif merged == kept:
                    facts.add('merge-kept')
        elif c.unresolved and c.holds(c.frozen) and c.agrees(head):
            facts.add('adoptable')
    elif event == 'found':
        if msg.data[1] is None:
            facts.add('purged')
    elif event == 'not-so-far' and pending:
        if any(g[3] is None for g in c.given_up if g[0] != pending[0][0]):
            facts.add('other-open')
    return facts


def create_effects(fields, d, sent):
    return effects_of(fields, d, CREATE_KINDS, CREATE_STEMS, CREATE_TOKENS,
                      sends_of(sent, d.phase, CREATE_NS['REQUESTS']))


def create_watch(log, explored=False):
    """Load the create model as check-tag-nodes.py drives it, watched: each step
    goes to LOG. EXPLORED: every item the model enumerates goes there too, and
    the model's checks are skipped. Return (the specs' namespace, the model's)."""
    global CREATE_NS
    tags = run_path(str(HERE / 'check-tag-nodes.py'), run_name='machine_traces_tags')
    ns = tags['CREATE']
    CREATE_NS = ns
    real = ns['step'].__globals__
    watch = Watch(ns['Client'])
    real['replace'] = recording_replace(real['replace'], watch)
    quiet(real, 'send', watch)
    enabled = recorded(real['enabled'], watch)
    if explored:
        no_checks(real)

    def listed(w, bounds=ns['FULL']):
        for label, v, fields in enabled(w, bounds):
            if explored:
                project(w, label, v, fields)
            yield label, v

    def step(w, event, bounds=ns['FULL']):
        watch.driving += 1
        try:
            for label, v, fields in enabled(w, bounds):
                if label == event:
                    if explored:
                        project(w, label, v, fields)
                    else:
                        ns['check'](w, event, v)
                        project(w, label, v, fields)
                    return v
        finally:
            watch.driving -= 1
        raise AssertionError(f'Unavailable {event} in {w}')

    def project(w, label, v, fields):
        c, d = w.client, v.client
        event = create_event(label)
        if label == 'crash':
            # The shell restores the record saved before the request went out, then restarts.
            restored = w.previous
            log.add(restored.phase, 'restart', create_facts('restart', restored, d, None), d.phase,
                    create_effects(fields - {'serial'}, d, ()), restored, d, crash=True)
            return
        if event is None:
            assert label.startswith(CREATE_WORLD) and d == c, f'create: {label} changed the client'
            return
        msg = delivered(w, v, ns['REQUESTS']) if event == 'deliver' else None
        if msg is not None:
            event = CREATE_ANSWERS[msg.kind]
        sent = [m for m in v.wire if m not in w.wire]
        log.add(c.phase, event, create_facts(event, c, d, msg), d.phase, create_effects(fields, d, sent), c, d)

    def direct(c, name, args, d, sent, fields):
        event = CREATE_ENTRIES[name] or CREATE_ANSWERS[args[0].kind]
        msg = args[0] if name == 'receive' else None
        log.add(c.phase, event, create_facts(event, c, d, msg), d.phase, create_effects(fields, d, [sent]), c, d)

    real['step'] = step
    ns['step'] = step
    real['enabled'] = listed
    ns['enabled'] = listed
    entries(ns['Client'], CREATE_ENTRIES, watch, direct)
    boundary(ns, 'trace', log)
    return tags, ns


def create_export():
    log = Log('create')
    tags, ns = create_watch(log)
    run_tests(tags, log, 'check-tag-nodes.py')
    for name in ('scenarios', 'midflight_seeds', 'late_seeds'):
        log.where = f'check-note-create.py {name}'
        log.begin()
        ns[name]()
    return log.finished(('check-note-create.py', 'check-tag-nodes.py')), log.moved


def create_explored():
    keys = Keys('create')
    _, ns = create_watch(keys, explored=True)
    for _, depth, bounds, _, seeds in ns['EXPLORATIONS']:
        ns['explore'](depth, bounds, seeds)
    return keys.finished(('check-note-create.py',))


# ------------------------------------------------------------------ upload


UPLOAD_NS = None

UPLOAD_ANSWERS = {'ok': 'applied', 'replay': 'replayed', 'stale': 'precondition-failed', '400': 'refused',
                  '409': 'refused', 'wrong_state': 'refused', '413': 'too-large', 'reused': 'request-id-reused',
                  '404': 'not-found', 'norev': 'not-found', '503': 'fault', '500': 'fault', '504': 'fault',
                  '401': 'unauthorized', 'read': 'head', 'rev': 'revision', 'found': 'found',
                  'unknown': 'not-so-far'}
UPLOAD_KINDS = {'local': 'value', 'tags': 'value', 'title': 'value', 'generation': 'value', 'base': 'value',
                'attempt': 'optional', 'conflict': 'optional', 'tag_ack': 'optional', 'sends': 'value',
                'unresolved': 'flag', 'refused': 'optional', 'error': 'optional', 'result': 'optional',
                'ids': 'value', 'outcome': 'optional', 'stage': 'optional', 'keeps': 'flag', 'fresh': 'flag',
                'covered': 'flag', 'given_up': 'value', 'kept': 'value'}
UPLOAD_STEMS = {'local': 'text', 'ids': 'request-ids', 'conflict': 'head', 'sends': 'request-count',
                'error': 'refusal-code', 'unresolved': 'may-have-landed', 'keeps': 'flag', 'fresh': 'flag-fresh',
                'kept': 'given-up-requests'}
UPLOAD_TOKENS = ('phase', 'token')
UPLOAD_WORLD = ('peer', 'upgrade', 'loosen', 'duplicate', 'serve', 'busy', 'crash ', 'late', 'denied', 'drop')
UPLOAD_ENTRIES = {'receive': None, 'issue': 'dispatch', 'recover': 'recover', 'resume': 'resume',
                  'retry': 'retry', 'apply': 'apply', 'recheck': 'recheck', 'save': 'save', 'save_title': 'save-title',
                  'save_tags': 'save-tags', 'canonical_write': 'canonical-write'}


def upload_event(label):
    head = label.split()[0]
    if head == 'save':
        return 'save'
    if head == 'title':
        return 'save-title'
    if head == 'tags':
        return 'save-tags'
    return {'dispatch': 'dispatch', 'recover': 'recover', 'elsewhere': 'flag-set', 'resume': 'resume',
            'retry': 'retry', 'apply': 'apply', 'recheck': 'recheck', 'deliver': 'deliver'}.get(head)


def upload_held(c, **changes):
    """`resting`'s test on the record as CHANGES leave it: the latest save is
    still the refused request, which did not land, and it is not the base."""
    c = replace(c, attempt=None, sends=0, **changes)
    applied = c.outcome is not None and c.refused is not None and c.outcome[0] == c.refused.rid
    return c.refused is not None and c.holds(c.refused) and not applied and not c.at_base()


def upload_decide_facts(c, head):
    """`decide` on HEAD, the true base known."""
    U = UPLOAD_NS
    facts = set()
    if not c.same_life(head):
        facts.add('life-changed')
        return facts
    merged = U['merge'](c.base, c.doc(), head, c.tag_ack)
    if isinstance(merged, U['Review']):
        facts.add('merge-conflict')
        return facts
    kept = U['Content'](c.local, U['effective_tags'](c.tags, head.tags, c.tag_ack))
    if merged == U['Doc'](kept.text, kept.tags, c.title):
        facts.add('merge-kept')
        if upload_held(c, base=head, conflict=None):
            facts.add('refusal-stands')
    else:
        facts.add('merge-changes')
    return facts


def upload_settle_facts(c, given_up, head, unresolved):
    """`settle` (rule 9), then `judge`, on the record with GIVEN-UP and HEAD."""
    U = UPLOAD_NS
    facts = set()
    if c.attempt is not None and c.sends >= U['ATTEMPT_BUDGET']:
        facts.add('budget-spent')
    if any(isinstance(r, int) for *_, r in given_up):
        facts.add('given-up-landed')
        return facts
    if any(r is None for *_, r in given_up):
        facts.add('given-up-open')
        return facts
    if given_up:
        facts.add('given-up-unknown')
        return facts
    facts.add('given-up-none')
    if head is None:
        return facts
    if c.outcome is not None or not unresolved:
        facts.add('true-base-known')
        return facts | upload_decide_facts(c, head)
    if c.attempt is not None and c.holds(c.attempt) and c.agrees(head) and c.same_life(head):
        facts.add('adoptable')
        if upload_held(c, base=head, tag_ack=c.acknowledge(head), conflict=None, outcome=None):
            facts.add('refusal-stands')
    return facts


def upload_facts(event, c, d, msg):
    """The facts for EVENT taking client C to D; MSG is the answer, if one."""
    U = UPLOAD_NS
    facts = set()
    budget = c.attempt is not None and c.sends >= U['ATTEMPT_BUDGET']
    if c.keeps:
        facts.add('flag-set')
    if c.covered:
        facts.add('covered')
    if event in ('save', 'save-title', 'save-tags'):
        new = replace(c, local=d.local, title=d.title, tags=d.tags)
        if c.refused is not None and not new.holds(c.refused):
            facts.add('refused-differs')
        if event == 'save-tags' and c.tag_ack is not None and U['same_raw'](d.tags, c.tags):
            facts.add('ack-kept')
    elif event in ('dispatch', 'retry'):
        if c.state == 'pending':
            facts.add('pending')
        if c.fresh:
            facts.add('fresh')
    elif event == 'recover':
        if c.attempt is not None:
            facts.add('frozen')
        if c.phase == 'looking':
            facts |= upload_settle_facts(c, c.given_up, c.conflict, True)
        elif budget:
            facts.add('budget-spent')
    elif event == 'resume':
        facts.add(f'stage-{c.stage}')
        if c.stage == 'looking':
            facts |= upload_settle_facts(replace(c, sends=0), c.given_up, c.conflict, c.unresolved)
    elif event == 'apply':
        merged = U['merge'](c.base, c.doc(), c.conflict, c.tag_ack)
        if isinstance(merged, U['Review']):
            facts.add('merge-conflict')
        else:
            tags = None if c.tags is None else merged.tags
            refused = c.refused
            if refused is not None and c.holds(refused):
                refused = replace(refused, text=merged.text, title=merged.title, tags=tags)
            merged_save = replace(c, local=merged.text, title=merged.title, tags=tags, tag_ack=None,
                                  refused=refused)
            if upload_held(merged_save, base=c.conflict, conflict=None):
                facts.add('refusal-stands')
    elif event == 'recheck':
        if c.base.revision == c.outcome[1]:
            facts.add('base-is-write')
    elif event == 'canonical-write':
        if msg == c.generation and c.tag_ack is not None and U['same_raw'](c.tags, c.tag_ack[0]):
            facts.add('acknowledged')          # the latest save still holds the raw tags acknowledged
    elif msg is not None:
        facts |= upload_answer_facts(event, c, msg, budget)
    return facts


def upload_answer_facts(event, c, msg, budget):
    """An answer's facts, each wherever its inputs exist, live or not."""
    U = UPLOAD_NS
    facts = set()
    if c.attempt is not None and msg.token == c.token and c.phase in U['LIVE']:
        facts.add('live')
    if msg.echo:
        facts.add('echo')
    if c.unresolved:
        facts.add('may-have-landed')
    if msg.kind in U['UNKNOWN']:
        facts.add('may-have-applied')
    if c.outcome is not None and c.attempt is not None and c.outcome[0] == c.attempt.rid:
        facts.add('own-write')               # the write a read of /revisions/{r} is for is this request's
    if event in ('applied', 'replayed', 'revision', 'head'):
        version = upload_version(event, c, msg)
        sender = c.attempt
        if event in ('applied', 'replayed') and (c.attempt is None or msg.rid != c.attempt.rid):
            sender = next((x for x in c.kept if x.rid == msg.rid), None)
        if version is not None and sender is not None and c.acknowledge(version, sender) is not None:
            facts.add('tags-acknowledged')   # the server stored the raw tags in another form
    if event in ('applied', 'replayed'):
        r, node = (msg.data.revision, msg.data) if msg.kind == 'ok' else msg.data
        own = c.attempt is not None and msg.rid == c.attempt.rid
        given = next((g for g in c.given_up if g[0] == msg.rid), None)
        kept = next((x for x in c.kept if x.rid == msg.rid), None)
        if node is None:
            facts.add('purged')
            return facts
        if own:
            facts.add('own')
        if given:
            facts.add('given-up')
            if given[2]:
                facts.add('given-up-covered')
        if c.phase in U['RECORDS'] and c.outcome is not None and msg.rid == c.outcome[0]:
            facts.add('maker')
        if r <= c.base.revision or msg.kind == 'replay' and c.outcome == (msg.rid, r):
            facts.add('no-news')
        if node.revision == r:
            facts.add('at-revision')
        if c.result == U['Review']('unresolved'):
            facts.add('unresolved-review')
        if c.attempt is None:
            facts.add('at-rest')
            if msg.kind == 'ok':
                ack = c.acknowledge(msg.data, kept) if kept else None
                after = replace(c, base=msg.data, given_up=(), tag_ack=ack)
                if after.refused is not None and (after.refused.rid == msg.rid or after.at_base()):
                    facts.add('refusal-cleared')
            elif node.revision == r and kept is not None:
                ours = node._replace(text=kept.text)
                recovering = replace(c, attempt=kept, covered=given[2], unresolved=False, sends=0, outcome=None,
                                     conflict=None, given_up=())
                if upload_held(recovering, base=ours, tag_ack=recovering.acknowledge(ours), conflict=None,
                               outcome=(kept.rid, ours.revision), given_up=()):
                    facts.add('refusal-stands')
        elif own and 'no-news' not in facts and c.phase not in U['RECORDS']:
            version = msg.data if msg.kind == 'ok' else node._replace(text=c.attempt.text)
            if msg.kind == 'ok' or node.revision == r:
                if upload_held(c, base=version, tag_ack=c.acknowledge(version), conflict=None,
                               outcome=(c.attempt.rid, version.revision), given_up=()):
                    facts.add('refusal-stands')
            elif budget:
                facts.add('budget-spent')
        elif given and c.phase == 'looking':
            marked = tuple((g[0], g[1], g[2], r if g[0] == msg.rid else g[3]) for g in c.given_up)
            facts |= upload_settle_facts(c, marked, c.conflict, c.unresolved)
        return facts
    if c.attempt is not None and c.holds(c.attempt):
        facts.add('holds-attempt')
    landed = next((g for g in c.given_up if isinstance(g[3], int)), None)
    if landed is not None:
        facts.add('given-up-landed')
        if landed[2]:
            facts.add('landed-covered')      # the write a refusal's rest recovers kept its covered mark
    if event == 'fault' and c.phase == 'looking':
        facts |= upload_settle_facts(c, c.given_up, c.conflict, c.unresolved)
    elif event == 'fault' and c.phase == 'probing' and c.sends < U['ATTEMPT_BUDGET'] - 1:
        facts.add('budget-left')
        if c.fresh:
            facts.add('fresh')                  # asked again only while no answer set the flag
    elif event == 'head':
        facts |= upload_settle_facts(c, c.given_up, msg.data, c.unresolved)
    elif event in ('found', 'not-so-far') and c.phase != 'probing':
        asked = next((g for g in c.given_up if g[3] is None), None)
        if asked is None:
            facts |= upload_settle_facts(c, c.given_up, c.conflict, c.unresolved)
            return facts
        facts.add('asked')
        if event == 'found':
            if msg.data[1] is None:
                facts.add('purged')
            elif budget:
                facts.add('budget-spent')
        else:
            rest = tuple(g if g[0] != asked[0] else g[:3] + ('unknown',) for g in c.given_up
                         if g[0] != asked[0] or not asked[2])
            facts |= upload_settle_facts(c, rest, c.conflict, c.unresolved)
    elif budget:
        facts.add('budget-spent')
    return facts


def upload_version(event, c, msg):
    """The version an answer would make the base, as the model builds it, or None."""
    if event == 'applied':
        return msg.data
    if event == 'replayed':
        r, node = msg.data
        if node is None or node.revision != r:
            return None
        return node._replace(text=c.attempt.text) if c.attempt is not None and msg.rid == c.attempt.rid else node
    if event == 'revision':
        copy = msg.data
        return c.base._replace(revision=copy.revision, text=copy.text, tags=copy.tags, title=copy.title)
    return msg.data                          # a head


def upload_effects(fields, d, sent):
    return effects_of(fields, d, UPLOAD_KINDS, UPLOAD_STEMS, UPLOAD_TOKENS,
                      sends_of(sent, d.phase, UPLOAD_NS['REQUESTS']))


def upload_watch(log, explored=False):
    """Load the upload model as check-tag-nodes.py drives it, watched, as
    `create_watch` does."""
    global UPLOAD_NS
    tags = run_path(str(HERE / 'check-tag-nodes.py'), run_name='machine_traces_tags')
    ns = tags['UPLOAD']
    UPLOAD_NS = ns
    real = ns['step'].__globals__
    watch = Watch(ns['Client'])
    real['replace'] = recording_replace(real['replace'], watch)
    quiet(real, 'post', watch)
    edges = recorded(real['edges'], watch)
    if explored:
        no_checks(real)

    def listed(w, bounds=ns['FULL']):
        for name, after, fields in edges(w, bounds):
            if explored:
                project(w, name, after, fields)
            yield name, after

    def step(w, event, bounds=ns['FULL']):
        watch.driving += 1
        try:
            for name, after, fields in edges(w, bounds):
                if name == event:
                    if explored:
                        project(w, name, after, fields)
                    else:
                        ns['check'](w, name, after)
                        project(w, name, after, fields)
                    return after
        finally:
            watch.driving -= 1
        raise AssertionError(f'Unavailable event {event} in {w}')

    def project(w, label, v, fields):
        c, d = w.client, v.client
        event = upload_event(label)
        sent = [m for m in v.wire if m not in w.wire]
        if label == 'crash':
            # The shell restores the record saved before the request went out, then recovers.
            restored = w.previous
            log.add(restored.phase, 'recover', upload_facts('recover', restored, d, None), d.phase,
                    upload_effects(fields, d, sent), restored, d, crash=True)
            return
        if event is None:
            assert label.startswith(UPLOAD_WORLD) and d == c, f'upload: {label} changed the client'
            return
        msg = delivered(w, v, ns['REQUESTS']) if event == 'deliver' else None
        if msg is not None:
            event = UPLOAD_ANSWERS[msg.kind]
        log.add(c.phase, event, upload_facts(event, c, d, msg), d.phase, upload_effects(fields, d, sent), c, d)

    def direct(c, name, args, d, sent, fields):
        event = UPLOAD_ENTRIES[name] or UPLOAD_ANSWERS[args[0].kind]
        msg = args[0] if name in ('receive', 'canonical_write') else None
        log.add(c.phase, event, upload_facts(event, c, d, msg), d.phase, upload_effects(fields, d, [sent]), c, d)

    real['step'] = step
    ns['step'] = step
    real['edges'] = listed
    ns['edges'] = listed
    entries(ns['Client'], UPLOAD_ENTRIES, watch, direct)
    boundary(ns, 'trace', log)
    boundary(ns, 'midflight', log)
    return tags, ns


def upload_export():
    log = Log('upload')
    tags, ns = upload_watch(log)
    run_tests(tags, log, 'check-tag-nodes.py')
    for name in ('scenarios', 'midflight_seeds', 'given_up_seeds'):
        log.where = f'check-note-upload.py {name}'
        log.begin()
        ns[name]()
    return log.finished(('check-note-upload.py', 'check-tag-nodes.py')), log.moved


def upload_explored():
    keys = Keys('upload')
    _, ns = upload_watch(keys, explored=True)
    for _, depth, bounds, _, seeds in ns['EXPLORATIONS']:
        ns['explore'](depth, bounds, seeds)
    return keys.finished(('check-note-upload.py',))


# ------------------------------------------------------------------ the queue


QUEUE_NS = None

QUEUE_KINDS = {'kind': 'value', 'base': 'optional', 'save': 'optional', 'queue': 'value', 'frozen': 'optional',
               'sends': 'value', 'given': 'value', 'why': 'optional', 'tb': 'optional', 'head': 'optional',
               'copy': 'optional', 'k': 'value', 'dep': 'optional', 'status0': 'optional', 'cancelled': 'flag',
               'settled': 'flag', 'loops': 'value'}
QUEUE_STEMS = {'given': 'given-up', 'why': 'reason', 'tb': 'true-base', 'k': 'freezes', 'dep': 'dependency',
               'sends': 'request-count', 'status0': 'task-status'}
QUEUE_TOKENS = ('ph',)
# A step queued by a user command: the op is the step's data, not the machine's.
QUEUE_COMMANDS = ('move', 'done', 'wontdo', 'reopen', 'archive', 'unarchive', 'trash', 'untrash', 'purge',
                  'folder-purge')
# Labels of the world, the edge records and the tag command: no node's own step.
QUEUE_WORLD = ('peer', 'serve', 'lose', 'crash')
# What changed a node another node's event touched: the model function that did it.
QUEUE_CAUSES = {'orphan_waiters': 'orphaned', 'orphan': 'orphaned', 'on_children': 'recheck-queued',
                'on_bulk': 'carrier-marked'}


class NodeWrites:
    """Writes to each node's record while one event is computed: the fields each
    `_replace` chain set, credited to the node `setrec` stores it under with the
    model function that stored it, and each `with_slot` call, which keeps the
    content slot (operations.md C)."""

    def __init__(self):
        self.on = False
        self.driving = 0
        self.chains = {}
        self.nodes = {}
        self.causes = {}
        self.cause = []

    def start(self):
        self.on, self.chains, self.nodes, self.causes = True, {}, {}, {}

    def stop(self):
        self.on = False
        return {n: (frozenset(f), frozenset(self.causes.get(n, ()))) for n, f in self.nodes.items()}

    def credit(self, node, fields):
        if self.on:
            self.nodes.setdefault(node, set()).update(fields)
            self.causes.setdefault(node, set()).add(self.cause[-1] if self.cause else None)


def queue_record(ns, writes):
    """Patch the queue model's record type, its setter and its cross-node
    functions to credit writes and say what caused them."""
    Rec = ns['Rec']
    real_replace = Rec._replace

    def chained(self, **changes):
        out = real_replace(self, **changes)
        if writes.on:
            before = writes.chains.get(id(self), (None, frozenset()))[1]
            writes.chains[id(out)] = (out, before | set(changes))
        return out
    Rec._replace = chained
    real = ns['setrec'].__globals__
    real_setrec = real['setrec']

    def setrec(c, n, r):
        if writes.on:
            old = real['rec'](c, n)
            chain = writes.chains.get(id(r))
            writes.credit(n, chain[1] if chain else {'new-record'} if old is None or old != r else set())
        return real_setrec(c, n, r)
    real['setrec'] = setrec
    real_slot = real['with_slot']

    def with_slot(c, n):
        writes.credit(n, {'with-slot'})
        was, writes.on = writes.on, False
        try:
            return real_slot(c, n)
        finally:
            writes.on = was
    real['with_slot'] = with_slot
    for name in QUEUE_CAUSES:
        def caused(*args, _real=real[name], _name=name, **kwargs):
            writes.cause.append(_name)
            try:
                return _real(*args, **kwargs)
            finally:
                writes.cause.pop()
        real[name] = caused


def queue_answer_event(a):
    if a.replayed:
        return 'replayed'
    if a.status in QUEUE_NS['APPLIED']:
        return 'applied'
    return {412: 'precondition-failed', 404: 'not-found'}.get(a.status) or {
        'request_id_reused': 'request-id-reused', 'has_children': 'has-children'}.get(a.code, 'refused')


def queue_decide_facts(c, s, r, tb, head):
    """`decide`: the rebase of the node's queue onto HEAD from the true base TB."""
    M = QUEUE_NS
    facts = set()
    if head is None:
        facts.add('head-gone')
        if any(st.op == 'purge' for st in M['steps'](r)):
            facts.add('purge-queued')
        return facts
    keep = list(r.queue)
    for f in ('state', 'parent', 'status'):
        on = [st for st in keep if M['FIELD'].get(st.op) == f]
        if not on or getattr(head, f) == getattr(tb, f):
            continue
        if getattr(head, f) == M['project_field'](tb, on, f):
            keep = [st for st in keep if st not in on]
            continue
        facts.add('field-changed-both')
        return facts
    if r.save is not None and M['scalar']((tb.text, tb.mentions), r.save[:2], (head.text, head.mentions)) is None:
        facts.add('prose-conflict')
        return facts
    if r.cancelled and head.state != 'trashed' and not any(st.op in ('trash', 'purge') for st in keep):
        facts.add('trash-owed')
    return facts


def queue_facts(event, w, n, cfg, data):
    """The facts for EVENT on node N in world W; DATA is the script event or the answer."""
    M = QUEUE_NS
    c, s = w.client, w.server
    r = M['rec'](c, n)
    facts = set()
    # After every user command the model orphans each idle node waiting on a lost one
    # (`orphan_waiters`): a step queued on a lost node orphans its own node at once.
    if event == 'make' and data[0] == 'make':
        parent = data[3]
        pr = M['rec'](c, parent) if parent is not None else None
        if parent is not None and (pr is None or data[2] not in M['HOLDS'][pr.kind] or M['holds_purge'](pr)):
            facts.add('refused-at-command')
        elif M['lost'](c, parent):
            facts.add('waits-on-lost')
    elif event == 'make':
        # A promotion's Task: made with its create queued, its parent unchecked (operations.md E).
        if M['lost'](c, data[3]):
            facts.add('waits-on-lost')
    elif event == 'command':
        op = data[0]
        arg = data[2] if op == 'move' else None
        if M['precheck'](c, n, op, arg) is not None:
            facts.add('refused-at-command')
        elif M['lost'](c, arg if op == 'move' else M['projected'](c, n).parent if op == 'folder-purge' else None):
            facts.add('waits-on-lost')
    elif event == 'cancel':
        if r.ph == 'refused' and r.queue and r.queue[0].op != 'create':
            facts.add('refused-step')
        if r.ph == 'review' and r.why == 'orphaned' and r.base is not None:
            facts.add('orphaned-review')
        if r.base is not None:
            facts.add('has-base')
        if r.k == 0 and r.frozen is None and not r.given:
            facts.add('never-sent')
        if r.why == 'identity' and not r.settled:
            facts.add('identity-review')
        if r.why == 'unresolved' and not r.settled:
            facts.add('unresolved-review')
        if M['dependants'](c, n):
            facts.add('depended-on')
        if r.frozen is not None:
            facts.add('frozen')
    elif event == 'resolve':
        if M['live'](s, n) is None:
            facts.add('head-gone')
            if any(st.op == 'purge' for st in M['steps'](r)):
                facts.add('purge-queued')
        elif r.why == 'has_children':
            facts.add('has-children-review')
    elif event == 'recheck':
        if r.tb is not None or r.copy is not None:
            facts.add('true-base-held')
    elif event == 'timeout':
        if r.sends >= M['BUDGET']:
            facts.add('budget-spent')
    elif event == 'read':
        tb = r.tb
        if r.copy is not None:
            facts.add('copy-due')
            got = M['get'](s.copies, (n, r.copy)) if M['live'](s, n) is not None else None
            if got is None:
                facts.add('copy-missing')
                return facts
            tb = got
        head = M['live'](s, n)
        rr = r._replace(tb=tb, copy=None, head=head if head is not None else 'gone')
        if head is not None and tb is not None and M['unsettled'](rr) and tb.rev == (r.base.rev if r.base else 0):
            facts.add('rule-9-due')
            return facts
        facts |= queue_decide_facts(c, s, rr, tb, head)
    elif event == 'look':
        g = M['unsettled'](r)[0]
        found = (g.landed.rev if g.landed is not None else 1, None) if g.landed is not None \
            else M['lookup'](s, g.rid)
        head = None if r.head == 'gone' else r.head          # Decide takes the head the read stored
        if found is None:
            rest = r._replace(given=tuple(x for x in r.given if x.rid != g.rid))
            if M['unsettled'](rest):
                facts.add('others-unsettled')
            elif r.base is None:
                facts.add('no-base')
            else:
                facts |= queue_decide_facts(c, s, rest, rest.tb, head)
            return facts
        facts.add('found')
        r = r._replace(queue=r.queue[1:] if r.queue and r.queue[0] == g.step else r.queue)
        if r.base is None:
            facts.add('no-base')
        elif g.step.op in M['COPIES']:
            got = M['get'](s.copies, (n, found[0]))
            if got is None:
                facts.add('copy-missing')
            else:
                facts |= queue_decide_facts(c, s, r, got, head)
        else:
            tb = M['effect'](r.base, g.step)._replace(rev=found[0])
            facts |= queue_decide_facts(c, s, r, tb, head)
    elif event == 'ask':
        for g in r.given:
            found = M['lookup'](s, g.rid)
            if found is not None:
                facts.add('found' if found[1] is not None else 'found-purged')
                break
    elif event in ('applied', 'replayed', 'precondition-failed', 'not-found', 'refused', 'has-children',
                   'request-id-reused'):
        facts |= queue_answer_facts(r, data)
    return facts


def queue_answer_facts(r, a):
    """An answer's facts, each wherever its inputs exist, live or not."""
    M = QUEUE_NS
    facts = set()
    if r.frozen is not None and r.frozen.rid == a.rid and r.ph in ('out', 'stalled'):
        facts.add('live')
    if (a.status in M['APPLIED'] or a.replayed) and a.rid is not None:
        facts.add('applied-for-us')
    if a.replayed and a.now is None:
        facts.add('purged')
    elif a.replayed and a.now.rev != a.rev:
        facts.add('past-revision')
    if any(st.op == 'purge' for st in M['steps'](r)):
        facts.add('purge-queued')
    if r.base is None:
        facts.add('no-base')
    if r.given:
        facts.add('given-up-held')
    if r.frozen is not None:
        op = r.frozen.step.op
        if op == 'children':
            facts.add('move-children')
            if a.status == 200 and a.extra is not None:
                moved, left = a.extra
                facts.add('moved' if moved > 0 else 'left' if left > 0 else 'emptied')
        if op == 'purge':
            facts.add('purge-step')
        if op in M['COPIES']:
            facts.add('copy-step')           # its write keeps a copy at /revisions/{r}
        if op == 'create':
            facts.add('create-step')
        if a.code == 'has_children' and r.frozen.step.grp is not None and r.loops < M['BUDGET']:
            facts.add('loop-again')
        if r.ph == 'review' and r.frozen.rid == a.rid:
            facts.add('review-own')
    if r.cancelled and (a.status in M['APPLIED'] or a.replayed) and a.now is not None \
            and a.now.state != 'trashed' and not any(st.op in ('trash', 'purge') for st in r.queue):
        facts.add('trash-owed')
    g = next((x for x in r.given if x.rid == a.rid), None)
    if g is not None:
        facts.add('given-up')
        if g.step.op in M['COPIES']:
            facts.add('given-up-copy-step')
        if r.queue and r.queue[0] == g.step:
            facts.add('step-own')
    return facts


def queue_subjects(w, label, v, cfg):
    """[(node, event, data)]: the nodes LABEL, from W to V, is about, and what it is for each."""
    M = QUEUE_NS
    c = w.client
    head, *rest = label.split()
    if head == 'user':
        ev = cfg.script[c.script]
        what = ev[0]
        if what == 'make':
            return [(ev[1], 'make', ev)]
        if what == 'promote':
            return [(ev[2], 'make', ev), (ev[1], 'promote', ev)]
        if what in QUEUE_COMMANDS:
            return [(ev[1], 'command', ev)]
        if what in ('save', 'cancel', 'retry', 'resolve'):
            return [(ev[1], what, ev)]
        return []                                   # relate, rename: edges and the tag command
    if head in ('read', 'look', 'ask', 'recheck', 'resume', 'resolve'):
        return [(rest[0], head, None)]
    if head in ('stall', 'recover') and rest[0] in dict(c.recs):
        return [(rest[0], 'timeout', None)]
    if head == 'dispatch' and rest and rest[0] in dict(c.recs):
        return [(rest[0], 'dispatch', None)]
    if head == 'deliver':
        gone = [m for m in (Counter(w.wire) - Counter(v.wire)).elements() if isinstance(m, M['Ans'])]
        assert len(gone) == 1, f'a delivery took {len(gone)} answers'
        a = gone[0]
        if a.node in dict(c.recs) and a.op not in ('link', 'unlink', 'rename'):
            return [(a.node, queue_answer_event(a), a)]
        return []
    return []


def queue_effects(fields, rb, ra, sent):
    if rb is not None and ra is None:
        return ['drop-record'] + ['send-request'] * len(sent)
    names = set()
    for f in fields:
        if f == 'with-slot':
            names.add('keep-content-slot')
        elif f in ('new-record',):
            names.add('new-record')
        elif f in QUEUE_TOKENS:
            continue
        else:
            assert f in QUEUE_KINDS, f'queue: field {f} has no kind'
            names |= set(effects_of({f}, ra, QUEUE_KINDS, QUEUE_STEMS, QUEUE_TOKENS))
    return sorted(names) + ['send-request'] * len(sent)


def queue_watch(log_for, explored=False):
    """Load the queue model as check-operations-specs.py drives it, watched:
    each node's steps go to LOG_FOR(node). EXPLORED: every transition of the
    model's own explorations, its drains included, goes there too, and its
    checks are skipped. Return (the specs' namespace, the model's)."""
    global QUEUE_NS
    specs = run_path(str(HERE / 'check-operations-specs.py'), run_name='machine_traces_operations')
    M = specs['M']
    QUEUE_NS = M
    real = M['edges_of'].__globals__
    writes = NodeWrites()
    queue_record(M, writes)
    stash = {}
    real_edges, real_drain = real['edges_of'], real['drain_events']
    edges = recorded(real_edges, writes)
    if explored:
        no_checks(real)

    def edges_of(w, cfg):
        stash.clear()
        for label, after, credited in edges(w, cfg):
            stash[label] = credited
            if explored:
                project(w, label, after, credited, cfg)
            yield label, after

    def drain_events(w, cfg):
        writes.start()
        try:
            label, after = real_drain(w, cfg)
        finally:
            stash['drain'] = writes.stop()
        if explored and label is not None:
            project(w, label, after, stash['drain'], cfg)
        return label, after

    def project(w, label, v, credited, cfg):
        cb, ca = w.client, v.client
        subjects = queue_subjects(w, label, v, cfg)
        named = {n for n, _, _ in subjects}
        if label.split()[0] in QUEUE_WORLD:
            assert cb.recs == ca.recs, f'queue: {label} changed a node'
        # The wire is a multiset: a resend may be a second copy of one still out.
        sent = [m for m in (Counter(v.wire) - Counter(w.wire)).elements() if isinstance(m, M['Req'])]
        for n, event, data in subjects:
            rb, ra = M['rec'](cb, n), M['rec'](ca, n)
            fields = credited.get(n, (frozenset(), frozenset()))[0]
            effects = queue_effects(fields, rb, ra,
                                    [m for m in sent if m.node == n and m.op not in ('link', 'unlink', 'rename')])
            log_for(n).add(rb.ph if rb else 'none', event, queue_facts(event, w, n, cfg, data),
                           ra.ph if ra else 'none', effects, rb, ra)
        for n in sorted(set(dict(cb.recs)) | set(dict(ca.recs))):
            rb, ra = M['rec'](cb, n), M['rec'](ca, n)
            if n in named or rb == ra:
                continue
            fields, causes = credited.get(n, (frozenset(), frozenset()))
            events = {QUEUE_CAUSES.get(cause) for cause in causes}
            assert len(events) == 1 and None not in events, \
                f'queue: {label} changed node {n} by {sorted(map(str, causes))}'
            log_for(n).add(rb.ph, events.pop(), set(), ra.ph, queue_effects(fields, rb, ra, []), rb, ra)

    Run = specs['Run']
    real_step = Run.step

    def step(self, label):
        before = self.w
        real_step(self, label)
        labels = [lab for lab in stash if lab == label or lab.startswith(label + ' ')]
        lab = ([lab for lab in labels if lab == label] or labels)[0]
        project(before, lab, self.w, stash[lab], self.cfg)
        return self

    def drain(self, resolve=False):
        """Run.drain, each step projected."""
        cfg = self.cfg._replace(resolve=resolve)
        for _ in range(M['DRAIN_BOUND']):
            before = self.w
            label, after = M['drain_events'](self.w, cfg)
            if label is None:
                M['check_end'](self.w, cfg)
                return self
            M['check'](self.w, label, after, cfg)
            self.note_sent(after)
            project(before, label, after, stash['drain'], cfg)
            self.w = after._replace(decided=None)
        raise AssertionError('the drain did not end')

    if explored:
        real['edges_of'], real['drain_events'] = edges_of, drain_events
    M['edges_of'], M['drain_events'] = edges_of, drain_events
    Run.step, Run.drain = step, drain
    return specs, M


def queue_export():
    logs = {}
    current = ['', 0]

    def log_for(n):
        key = (current[0], current[1], n)
        if key not in logs:
            logs[key] = Log('queue')
            logs[key].begin(f'{current[0]} node {n}' + (f' run {current[1]}' if current[1] > 1 else ''))
            logs[key].where = current[0]
        return logs[key]

    specs, _ = queue_watch(log_for)
    Run = specs['Run']
    real_init = Run.__init__

    def init(self, *args, **kwargs):
        current[1] += 1
        real_init(self, *args, **kwargs)
    Run.__init__ = init
    loader = unittest.TestLoader()
    order = []
    for cls_name, cls in list(specs.items()):
        if not (isinstance(cls, type) and issubclass(cls, unittest.TestCase)):
            continue
        for test in loader.getTestCaseNames(cls):
            current[0], current[1] = f'check-operations-specs.py {cls_name}.{test}', 0
            SPECS[current[0]] += 0
            before = set(logs)
            result = unittest.TestResult()
            cls(test).run(result)
            assert result.wasSuccessful(), (test, result.failures, result.errors)
            order += sorted(set(logs) - before, key=lambda k: (k[1], k[2]))
    out = Log('queue')
    moved = Counter()
    for key in order:
        out.traces += logs[key].traces
        moved += logs[key].moved
    return out.finished(('check-operations.py', 'check-operations-specs.py')), moved


def queue_explored():
    keys = Keys('queue')
    _, M = queue_watch(lambda n: keys, explored=True)
    for cfg in M['EXPLORATIONS']:
        M['explore'](cfg)
    return keys.finished(('check-operations.py',))


# ------------------------------------------------------------------ the specs that move no machine


TAGS = 'check-tag-nodes.py '
OPS = 'check-operations-specs.py '
SILENT_REASONS = {
    'pure': 'a pure function of the tag model or a server, no machine step',
    'historical': "the historical incoming or bootstrap model (check-incoming.py, check-bootstrap.py)",
    'server': "the model's server answering a request, no client step",
    'links': 'an edge record or the tag command: machines not tabled here (machines.md)',
    'eligible': "the queue's dispatch rule asked directly, no step taken",
    'held': 'a held step: the drain sends nothing and the node does not move',
    'view': "reads a hand-made client's derived state (clean or pending), no step",
}
SILENT = {}   # spec name -> reason key


def silent(reason, prefix, *names):
    for name in names:
        SILENT[prefix + name] = reason


silent('eligible', OPS, 'Dependencies.test_a_purge_does_not_pass_a_held_step_with_its_own_loop_ahead')
silent('held', OPS, 'Silent.test_a_task_command_on_a_trashed_task_is_never_sent')
silent('links', OPS,
       'Links.test_a_late_copy_can_undo_a_later_request_and_its_id_is_recorded',
       'Links.test_a_link_404_makes_the_edge_moot',
       'Links.test_a_link_already_there_is_present_and_an_unlink_404_is_absent',
       'Links.test_a_link_refused_wrong_state_is_held_until_an_end_changes',
       'Links.test_related_is_born_at_the_save_and_a_self_link_is_refused',
       'Links.test_the_opposite_request_waits_for_the_answer',
       'Silent.test_a_link_replay_revision_is_not_read',
       'Silent.test_a_link_to_a_trashed_end_is_held_or_present_whichever_is_judged_first')
silent('historical', TAGS + 'NodeTagTests.',
       'test_bootstrap_fetches_current_tags_not_snapshot', 'test_bootstrap_tag_download_survives_staged_restart',
       'test_bootstrap_uncommitted_tag_target_is_discarded', 'test_incoming_ack_carries_tags_without_own_snapshot',
       'test_incoming_prepared_target_keeps_agreed_base_pinned', 'test_incoming_restart_preserves_tag_target',
       'test_incoming_saved_tag_divergence_keeps_review_inputs',
       'test_incoming_tag_only_change_requires_property_write', 'test_incoming_written_file_does_not_ack_base_early')
silent('server', TAGS + 'NodeTagTests.',
       'test_create_omitted_tags_default_empty', 'test_create_response_normalizes_tags',
       'test_create_response_tags_are_sorted_and_distinct', 'test_upload_omitted_tags_are_preserved')
silent('server', TAGS + 'OutgoingTests.',
       'test_create_replay_of_a_purged_node_shows_no_node', 'test_upload_lookup_of_a_purged_node_shows_no_node',
       'test_upload_server_answers_wrong_state_before_kind_fixed',
       'test_upload_server_refuses_an_id_reused_with_another_if_match')
silent('view', TAGS + 'NodeTagTests.', 'test_upload_tag_only_save_is_pending', 'test_upload_unknown_base_is_not_clean')
silent('pure', TAGS + 'NodeTagTests.',
       'test_effective_tags_proves_words_stored_in_the_base', 'test_merge_accepts_exactly_fifty',
       'test_merge_cap_counts_the_result_not_the_inputs', 'test_merge_divergent_renames_keeps_both_names',
       'test_merge_membership_truth_table', 'test_merge_over_fifty_requires_review',
       'test_merge_removes_from_both_sides_and_keeps_additions', 'test_merge_shared_addition_is_one_tag',
       'test_preview_compares_sets', 'test_preview_is_unverified_wherever_the_unprovable_name_sits',
       'test_preview_keeps_omitted_apart_from_empty', 'test_preview_proves_a_word_equal_to_a_stored_tag',
       'test_preview_unknown_is_unverified', 'test_reconcile_competing_prose_requires_review',
       'test_reconcile_is_sound_and_precise_over_small_sets', 'test_reconcile_local_prose_with_remote_rename',
       'test_reconcile_matching_prose_edits_agree', 'test_reconcile_nihon_added_offline_with_remote_prose_is_sent_raw',
       'test_reconcile_omitted_property_keeps_remote_tags', 'test_reconcile_propagates_tag_cap_review',
       'test_reconcile_raw_words_count_as_sent_against_the_cap', 'test_reconcile_remote_prose_with_local_tags',
       'test_reconcile_restored_old_tag_is_remote_change', 'test_reconcile_sends_a_proven_word_as_its_stored_form',
       'test_reconcile_unknown_base_with_local_tags_reviews',
       'test_reconcile_unknown_base_with_omitted_tags_keeps_the_remote',
       'test_reconcile_unproven_word_with_remote_additions_keeps_both',
       'test_reconcile_unproven_word_with_remote_removal_reviews',
       'test_reconcile_unproven_word_with_unchanged_remote_tags_is_sent_raw',
       'test_reconcile_unverified_tags_requires_review', 'test_reconcile_uses_acknowledged_raw_spelling',
       'test_reconcile_uses_an_acknowledgment_only_for_its_own_raw_set',
       'test_reconcile_word_equal_to_a_stored_tag_is_proven')


# ------------------------------------------------------------------ the files


MACHINES = {'create': create_export, 'upload': upload_export, 'queue': queue_export}
EXPLORED = {'create': create_explored, 'upload': upload_explored, 'queue': queue_explored}


def export():
    """Every machine's named traces; the specs that move no machine checked against SILENT."""
    out, moved = {}, Counter()
    for name, run in MACHINES.items():
        out[name], counts = run()
        moved += counts
    assert all(reason in SILENT_REASONS for reason in SILENT.values())
    still = sorted(spec for spec in SPECS if not moved[spec])
    unlisted = [spec for spec in still if spec not in SILENT]
    wrong = [spec for spec in SILENT if moved[spec]]
    unknown = [spec for spec in SILENT if spec not in SPECS]
    assert not unlisted, 'named specs that move no machine and are not in SILENT:\n  ' + '\n  '.join(unlisted)
    assert not wrong, 'named specs in SILENT that move a machine:\n  ' + '\n  '.join(wrong)
    assert not unknown, 'SILENT names no such spec:\n  ' + '\n  '.join(unknown)
    return out


def explored_one(name):
    return name, EXPLORED[name]()


def text(data):
    return json.dumps(data, indent=1, sort_keys=True, ensure_ascii=True) + '\n'


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument('directory', type=Path)
    parser.add_argument('machines', nargs='*', help='with --check-explored: these machines only')
    parser.add_argument('--check', action='store_true', help="compare DIRECTORY's named traces instead of writing")
    parser.add_argument('--check-explored', action='store_true', help="compare DIRECTORY's explored keys")
    args = parser.parse_args(argv)
    if not __debug__:
        raise SystemExit('Run without -O so model assertions are enabled.')
    if args.check_explored:
        names = args.machines or list(EXPLORED)
        stale = [f'{n}-explored.json' for n in names
                 if (args.directory / f'{n}-explored.json').read_text() != text(EXPLORED[n]())]
        # An assertion, so a mutation runner reads a stale file as a failed check, not a broken one.
        assert not stale, f'explored keys out of date: {", ".join(stale)}; run make machine-traces'
        print(f'explored keys: {", ".join(names)} match the models.')
        return
    named = export()
    if args.check:
        stale = [f'{n}.json' for n, data in named.items()
                 if not (args.directory / f'{n}.json').exists()
                 or (args.directory / f'{n}.json').read_text() != text(data)]
        assert not stale, f'machine traces out of date: {", ".join(stale)}; run make machine-traces'
        print(f'machine traces: {", ".join(sorted(MACHINES))} match the models.')
        return
    args.directory.mkdir(parents=True, exist_ok=True)
    for name, data in named.items():
        (args.directory / f'{name}.json').write_text(text(data))
    with ProcessPoolExecutor(len(EXPLORED)) as pool:
        for name, data in pool.map(explored_one, EXPLORED):
            (args.directory / f'{name}-explored.json').write_text(text(data))


if __name__ == '__main__':
    main()
