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

A named step of the sync (M1d3) keeps its values beside those five, for the
shell's replay (test/techo-sync-trace-test.el); the tables read only the five:

  before   the sync's fields before the step, by the model's names
  after    the same after it
  answer   the data of the answer the step took that its facts read: the mark
           it showed (`shown`); a node's judgement that a 412 restored showing
           none is a sign of a restore (`unmarked`); for the sync's own read,
           the round it carries (`round`) and its status (`status`)

Each leaves out what holds its default (SYNC_DEFAULTS, ANSWER_DEFAULTS), and
is left out when nothing is left. Explored keys keep no values.

A named step of the create (M1d3b) keeps the same three, for its own replay
(test/techo-create-trace-test.el):

  before   the Note's record before the step, by the model's names: every
           field of the create model's client but the callback counter and the
           sync's count, round and stall (`create_values`)
  after    the same after it
  answer   the answer the step took, as the model's message has it: its kind,
           token, request ID, echo, mark and data; whether it was another
           Note's (`other`); and whether the Note judged it a sign of a
           restore with no mark to read (`unmarked`, as its sync step has it)

Each leaves out what holds its default (the client's own, CREATE_ANSWER_DEFAULTS);
a payload or a node inside leaves out its fields at their defaults too, but a
payload keeps its body and a node its revision, so neither is ever empty.

A named step of the upload (M1d3c) keeps the same three, for its own replay
(test/techo-upload-trace-test.el), as the create's do (`upload_values`): every
field of the upload model's client but the sync's count, round and stall; its
answer as the model's message has it, with the Note's judgement `unmarked`; and
for a canonical write, the generation it was asked for (`generation`). A
version or a request inside leaves out its fields at their defaults, but those
with none (a version's revision and text; a request's generation, text and
If-Match); a request's `canonical`, its tags' preview, is left out, being made
from its tags.

A named step of the queue (M3a2) keeps its values too, for the production
queue core's replay (test/techo-queue-trace-test.el), as the model has them
(`queue_values`):

  node           the node's ID
  before         the node's record before the step, left out when it has
                 none (`make`)
  after          the same after it, left out when the step dropped it
  records        every other node's record before the step, by its ID
  client         the client's mark synced to, the marks left, the mark a
                 sync is due on and its step counter (`synced`, `left`,
                 `suspect`, `seq`) before the step; for `restore-learned`,
                 the sync's fields after the read that learnt the restore,
                 as the create's and the upload's
  client_after   the same after the step
  answer         the answer the step took, as the model's message has it
  server         for `read`, `look` and `ask`, what the model's atomic read
                 sees: the node now (`head`, "purged" once purged, left out
                 when there is none), the copies the server keeps of it
                 (`copies`, each [revision, node]), the lookup of each
                 request ID the record holds that the server knows
                 (`lookups`, each [ID, revision, the node now]) and the
                 database's mark (`mark`); for `resolve` the same, of which
                 the person's resolution reads only the head (M3a3)
  command        for a user's event, the script's command as the model has
                 it, its name first: what the step was given (M3a3)
  folder         for `recheck-queued`, the folder whose move-children answer
                 queued the re-check (M3a3)
  old            for `carrier-marked`, the old tag of the tag command whose
                 loop finished (M3a3)

A record, a step, a request, a node and an answer leave out each field at
its NamedTuple's default; a set is a sorted list; `client` and
`client_after` leave out what holds the client's default.

A trace's state jumps only at a `restore`: where the model restored the
record after a crash, or a spec set it by hand. Any other jump fails the
export.

Two of the person's events on a Dead node are not tabled (M3e0, decision
D3): re-key and keep-local (`QUEUE_UNTABLED`). Neither is projected, in a
named trace or an explored key, as an edge's request and the tag command
are not; the steps before and after them are. One sends nothing and leaves
the sync as it was, or the export fails. One step is left to the upload table
by its whole key, a save on a Dead node that sends nothing
(`QUEUE_UPLOAD_SAVE`); any other key is projected. The operations model's untabled
explorations (its `UNTABLED`) are not walked for the explored keys; `--check`
and the export each project them and fail unless the queue keys they meet
outside the named and explored keys are exactly `QUEUE_UNTABLED_GAPS`.

The feed (M2a1b), DIR/feed.json. The incoming core has no machine: each call
of `accept_page` its named specs in check-feed-contract.py make, for pages,
heads and purges, is kept for the shell's pure feed functions
(test/techo-feed-trace-test.el). A spec is excused by name with its reason
(FEED_OUT, FEED_REASONS), and the excuse is checked: the spec makes no call,
or a call the projection cannot hold (an assertion below), or it is named in
FEED_DIFFERS with the comparison in which the shell differs by design; its
calls then go apart, under `differs`, and the ERT shows each difference. An
excused spec whose calls all project fails the export. Every spec not excused
must pass and make a call. Each call keeps:

  cursor, seq  the client's stored cursor and seq before it
  records      the shell's record of each node the model holds a head, a
               body or a tombstone of: its base's revision (the body's
               answer, else the head's) and whether it is gone; a node the
               model holds none of is not enrolled, and not compared
  page         the page as the wire carries it (`feed_page`)
  refused      the class of a refusal, from the model's message; or
  caught_up    whether the page is the feed's end, and
  kept         the cursor and seq kept once it is taken, and
  actions      what the model says of each node's first item that is not a
               link item with a node (`feed_actions`); `fetch` only where
               the model holds a body to judge the read by, else the read
               is not compared

Every answer is the model's output, never the shell's rule. The projection
cannot hold a stale call, a rollback, our own requests on the feed, or a
page that shows one node two ways: its assertion fails the export unless the
spec is excused, and then holds the excuse.
"""

import argparse
from collections import Counter
from concurrent.futures import ProcessPoolExecutor
from dataclasses import MISSING, fields as dataclass_fields, replace
import json
from pathlib import Path
from runpy import run_path
import sys
import unittest

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
GROUPS = run_path(str(HERE / 'machine_tables.py'))['GROUPS']


def one_of_each(machine, facts):
    """A key holds at most one fact of each of MACHINE's exclusive groups: the combinations the tables leave
    without a row for that reason are impossible by construction, and this holds them so (round 5, S2-A)."""
    for g in GROUPS[machine]:
        both = sorted(set(g) & set(facts))
        assert len(both) <= 1, f'{machine}: the facts {both} of one exclusive group hold together'


# ------------------------------------------------------------------ logs


class Log:
    """The named traces of one machine, each a list of steps, in the order run."""

    def __init__(self, machine, twin=None):
        self.machine = machine
        self.traces = []
        self.where = 'unnamed'
        self.moved = Counter()     # steps per named spec
        self.last = None           # the record the trace's last step left
        self.twin = twin           # the sync machine's log, whose traces begin with this one's (M1r2)

    def begin(self, name=None):
        self.traces.append({'name': name or self.where, 'steps': []})
        self.last = None
        if self.twin is not None:
            self.twin.where = self.where
            self.twin.begin(name)

    def jump(self, state, why='crash'):
        """The record set outside any step (a crash rolled it back): a restore entry, if it moved."""
        steps = self.traces[-1]['steps']
        last = next((s.get('next', s.get('restore')) for s in reversed(steps)), None)
        if last is not None and last != state:
            steps.append({'restore': state, 'why': why})
        self.last = None

    def add(self, state, event, facts, nxt, effects, before=None, after=None, crash=False, values=None):
        """One step from BEFORE to AFTER, the record either side. A state that is
        not where the last step left it is a restore: a crash, or a record a
        spec set by hand; anything else is an error of the export. VALUES, a
        dict, or a function that makes one, joins the step beside its five keys
        (`sync_values`, `create_values`, `upload_values`): a function, so
        explored keys, which keep no values, do not pay for them."""
        if callable(values):
            values = values()
        steps = self.traces[-1]['steps']
        last = next((s.get('next', s.get('restore')) for s in reversed(steps)), None)
        if crash:
            steps.append({'restore': state, 'why': 'crash'})
        elif last is not None and last != state:
            assert self.last is not None and before != self.last, \
                f'{self.machine}: {self.traces[-1]["name"]}: a jump from {last} to {state} no step made'
            steps.append({'restore': state, 'why': 'set by hand'})
        one_of_each(self.machine, facts)
        step = {'state': state, 'event': event, 'facts': sorted(facts), 'next': nxt, 'effects': effects}
        assert not set(step) & set(values or {}), f'{self.machine}: a value named as a key: {sorted(values)}'
        steps.append(dict(step, **(values or {})))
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

    def __init__(self, machine, twin=None):
        self.machine = machine
        self.keys = set()
        self.where = 'explored'
        self.moved = Counter()
        self.twin = twin

    def begin(self, name=None):
        pass

    def jump(self, state, why='crash'):
        pass

    def add(self, state, event, facts, nxt, effects, before=None, after=None, crash=False, values=None):
        one_of_each(self.machine, facts)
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


def sends_of(messages, requests):
    names = []
    for m in messages:
        if m is None or m.kind not in requests:
            continue
        names.append(f'send-{m.kind}')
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


# ------------------------------------------------------------------ the sync (M1r2)


# The restore mark's sync is the client's, one for every node: the queue's and the incoming core's models keep
# it on the client, the create and upload models on their one Note's record. Its fields are the sync
# machine's, never a node's: a node machine sees them only as facts (`syncing`, `mark-new`, `mark-old`) and
# takes `restore-learned` when the sync's read shows a restore (the effect `restore-learned`).
SYNC_FIELDS = ('suspect', 'synced', 'left', 'sync_sends', 'sync_stalled', 'sync_round')
SYNC_KINDS = {'suspect': 'optional', 'synced': 'value', 'left': 'value', 'sync_sends': 'value',
              'sync_stalled': 'optional', 'sync_round': 'value'}
SYNC_STEMS = {'suspect': 'sync-due', 'synced': 'synced-mark', 'left': 'marks-left', 'sync_sends': 'sync-count',
              'sync_stalled': 'sync-stalled', 'sync_round': 'sync-round'}
FAN = '*restore*'   # a pseudo-field, written while a step runs a model's restore fan-out (`restore-learned`)


def sync_state(c):
    """The sync machine's state, from the client's record."""
    return 'synced' if c.suspect is None else 'stalled' if c.sync_stalled else 'due'


def sync_part(c):
    return tuple(getattr(c, f) for f in SYNC_FIELDS)


def sync_effects(fields, after, sends=()):
    names = effects_of(set(fields) & set(SYNC_FIELDS), after, SYNC_KINDS, SYNC_STEMS, ())
    return sorted(names + (['restore-learned'] if FAN in fields else [])) + list(sends)


def sync_answer_facts(c, mark, unmarked_restored):
    """An answer's facts for the sync, from the record and the answer alone: its mark synced away from, or
    another (a first while none is held); or a 412 restored showing none, to a copy with the mark synced to."""
    facts = set()
    if unmarked_restored:
        facts.add('unmarked-restored')
    elif mark is not None and mark in c.left:
        facts.add('mark-old')
    elif mark is not None and mark != c.synced:
        facts.add('mark-new')
    return facts


def sync_read_facts(c, mark, read_round, kind):
    """The sync's own read's facts, from the record and the answer alone: a 401; a fault or an answer that
    shows no mark; a read of an earlier sync than the one due (round 4); none was held, so its mark is the
    first; the mark synced to, so the answer that brought the sync was late. Else a restore."""
    if kind == '401':
        return {'unauthorized'}
    if kind not in ('mark', 200) or mark is None:
        return {'mark-none'}
    if read_round != c.sync_round:
        return {'other-round'}
    if c.synced is None:
        return {'mark-first'}
    return {'mark-same'} if mark == c.synced else set()


# The values a named sync step keeps for the shell's replay (M1d3), each left out when it holds its default here:
# the models' own defaults for the fields, and an answer that shows no mark, is no sign of a restore, and is a 200.
SYNC_DEFAULTS = {'suspect': None, 'synced': 0, 'left': frozenset(), 'sync_sends': 0, 'sync_round': 0,
                 'sync_stalled': None}
ANSWER_DEFAULTS = {'shown': None, 'unmarked': False, 'status': 200}


def plain(value):
    """VALUE as JSON keeps it: a set of marks as a sorted list."""
    return sorted(value) if isinstance(value, frozenset) else value


def values_of(record, defaults):
    """RECORD, a dict, less each field that holds its value in DEFAULTS."""
    return {f: plain(v) for f, v in record.items() if f not in defaults or v != defaults[f]}


def sync_values(c, d, answer):
    """A sync step's values, from client C to D (the module's docstring): the sync's fields either side and
    the data of the ANSWER, a dict, that its facts read; each left out when nothing differs from its default."""
    out = {'before': values_of(dict(zip(SYNC_FIELDS, sync_part(c))), SYNC_DEFAULTS),
           'after': values_of(dict(zip(SYNC_FIELDS, sync_part(d))), SYNC_DEFAULTS),
           'answer': values_of(answer or {}, ANSWER_DEFAULTS)}
    return {k: v for k, v in out.items() if v}


def read_status(kind):
    """The status of the sync's own read's answer of KIND: the create and upload models' `mark`, the queue's
    200, is a 200; a fault or a 401, its own."""
    if kind in ('mark', 200):
        return 200
    assert kind in ('401', '500', '503', '504'), f"the sync's read answered {kind!r}"
    return int(kind)


def sync_step(log, event, c, d, facts, fields, sends=(), answer=None):
    """One step of the sync machine, from client C to D; ANSWER, the data of the answer it took."""
    log.add(sync_state(c), event, facts, sync_state(d), sync_effects(fields, d, sends), c, d,
            values=sync_values(c, d, answer))


def sync_answer(log, c, d, mark, unmarked_restored, fields):
    """An answer's step of the sync, from client C to D: its facts and the data it keeps, from the same MARK
    and UNMARKED_RESTORED (`sync_answer_facts`)."""
    sync_step(log, 'answer', c, d, sync_answer_facts(c, mark, unmarked_restored), fields,
              answer={'shown': mark, 'unmarked': unmarked_restored})


def sync_read(log, c, d, mark, read_round, kind, fields):
    """The sync's own read's step, from client C to D: its facts and the data it keeps, from the same MARK,
    READ_ROUND and KIND (`sync_read_facts`). A fault's answer carries no round."""
    answer = {'shown': mark, 'status': read_status(kind)}
    if isinstance(read_round, int) and not isinstance(read_round, bool):
        answer['round'] = read_round
    sync_step(log, 'mark-read', c, d, sync_read_facts(c, mark, read_round, kind), fields, answer=answer)


def node_fields(fields):
    return set(fields) - set(SYNC_FIELDS) - {FAN}


def same_node(c, d):
    """Whether D is C with only the sync's fields changed."""
    return replace(c, **{f: getattr(d, f) for f in SYNC_FIELDS}) == d


def fan_watch(cls, name, watch, when=lambda *a, **k: True):
    """CLS's method NAME, the model's restore fan-out: while the export watches, its call writes FAN."""
    real = getattr(cls, name)

    def fan(self, *args, **kwargs):
        if watch.on and when(*args, **kwargs):
            watch.fields.add(FAN)
        return real(self, *args, **kwargs)
    setattr(cls, name, fan)


# ------------------------------------------------------------------ create


CREATE_NS = None    # the create model's namespace, once loaded

CREATE_ANSWERS = {'201': 'created', 'replay': 'replayed', '412': 'precondition-failed', '400': 'refused',
                  '409': 'refused', '413': 'too-large', '503': 'fault', '500': 'fault', '504': 'fault',
                  '401': 'unauthorized', '404': 'not-found', 'norev': 'not-found', 'read': 'head',
                  'rev': 'revision', 'found': 'found', 'unknown': 'not-so-far', 'restored': 'restored',
                  'mark': 'mark-read'}
CREATE_KINDS = {'uid': 'optional', 'local': 'optional', 'frozen': 'optional', 'rid': 'optional', 'ids': 'value',
                'base': 'optional', 'detail': 'optional', 'tag_ack': 'optional', 'sends': 'value',
                'unresolved': 'flag', 'refused': 'optional', 'error': 'optional', 'result': 'optional',
                'given_up': 'value', 'outcome': 'optional', 'under': 'value', 'stage': 'optional',
                'synced': 'value', 'left': 'value', 'held': 'flag', 'suspect': 'optional'}
# `under` and upload's `tags` are values where None is one: the top level, the property omitted. So are the
# marks (M1r2): None is "none seen".
CREATE_STEMS = {'uid': 'identity', 'local': 'save', 'rid': 'request-id', 'ids': 'request-ids', 'detail': 'head',
                'under': 'maker-parent', 'sends': 'request-count', 'error': 'refusal-code',
                'unresolved': 'may-have-landed', 'synced': 'synced-mark', 'left': 'marks-left',
                'suspect': 'sync-due'}
# The control state, and the callback tokens, which are the shell's, not the record's.
CREATE_TOKENS = ('phase', 'serial', 'live')
CREATE_WORLD = ('connect', 'disconnect', 'parent ready', 'serve', 'busy', 'crash ', 'late',
                'denied', 'drop', 'peer', 'folder made', 'backup', 'restore')
CREATE_ENTRIES = {'receive': None, 'issue': 'dispatch', 'restart': 'restart', 'resume': 'resume', 'apply': 'apply'}


def create_event(label):
    """The machine's event for a create label, or None for the world's."""
    head = label.split()[0]
    if head == 'capture':
        return 'capture'
    if head in ('save', 'title', 'tags') or label in ('parent none', 'parent project'):
        return 'save'
    if label == 'resume sync':
        return 'resume-sync'
    return {'dispatch': 'dispatch', 'restart/timeout': 'restart', 'resume': 'resume',
            'retry': 'retry', 'apply': 'apply', 'deliver': 'deliver', 'sync': 'sync'}.get(head)


def create_facts(event, c, d, msg):
    """The facts for EVENT taking client C to D; MSG is the answer, if one. A mark fact
    comes from the record and the answer alone (M1r2)."""
    C = CREATE_NS
    facts = set()
    if c.held:
        facts.add('held')                    # held back after a sync (M1r2)
    if event == 'save':
        if c.refused is not None and not replace(c, local=d.local).holds(c.refused):
            facts.add('refused-differs')
    elif event in ('dispatch', 'restart'):
        if event == 'dispatch' and c.suspect is not None:
            facts.add('syncing')             # a sync is due: the send waits for it (round 4)
        if c.frozen is not None:
            facts.add('frozen')
            if c.sends >= C['ATTEMPT_BUDGET']:
                facts.add('budget-spent')
        if c.unresolved:
            facts.add('may-have-landed')
    elif event == 'resume':
        facts.add(f'stage-{c.stage}')
    elif event == 'apply':
        merged = C['merge'](C['doc'](c.base.payload), C['doc'](c.local), C['doc'](c.detail.payload), c.tag_ack)
        if isinstance(merged, C['Review']):
            facts.add('merge-conflict')
    elif event == 'restore-learned':
        if c.frozen is not None and c.rid is not None:
            facts.add('frozen')              # a create out, held back after the sync (rule 5)
    elif event in CREATE_ANSWERS.values():
        facts |= create_answer_facts(event, c, msg)
    return facts


def create_answer_facts(event, c, msg):
    """An answer's facts, each wherever its inputs exist, live or not."""
    C = CREATE_NS
    facts = set()
    if msg.uid == c.uid:
        facts |= mark_facts(c, msg)
        if event == 'restored' and msg.mark is None:
            facts.add('mark-none')            # a proxy stripped it: a restore all the same, no mark to take
    if c.held and c.phase == 'looking' and c.outcome is None and not any(g[2] is None for g in c.given_up):
        facts.add('asked-held')              # rule 5: the held create's own lookup
        if c.detail == 'none':
            facts.add('no-node')             # the read after the sync found none, as before the create
    if msg.token == c.live and msg.uid == c.uid:
        facts.add('live')
    if msg.echo:
        facts.add('echo')
    pending = [g for g in c.given_up if g[2] is None]
    if pending:
        facts.add('given-up-open')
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
        if c.outcome is not None and c.outcome[1] is not None and c.base is not None:
            facts.add('base-known')
        if c.frozen is None:
            facts.add('at-rest')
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
    elif event == 'found':
        if msg.data[1] is None:
            facts.add('purged')
    elif event == 'not-so-far' and pending:
        if any(g[2] is None for g in c.given_up if g[0] != pending[0][0]):
            facts.add('other-open')
    return facts


def create_effects(fields, d, sent):
    return effects_of(node_fields(fields), d, CREATE_KINDS, CREATE_STEMS, CREATE_TOKENS,
                      sends_of([m for m in sent if m is None or m.kind != 'sync'], CREATE_NS['REQUESTS']))


# The values a named create step keeps for the shell's replay (M1d3b; the module's docstring). The callback counter
# is the shell's own, and the sync's count, round and stall are the sync's steps' to keep.
CREATE_LEFT_OUT = ('serial', 'sync_sends', 'sync_round', 'sync_stalled')
CREATE_ANSWER_DEFAULTS = {'rid': None, 'echo': False, 'mark': None, 'data': None, 'other': False,
                          'unmarked': False}


def create_plain(value):
    """VALUE, a field of the create model's client or an answer's data, as JSON keeps it: a payload or a node less
    each field at its default, but a payload's body and a node's revision; a review as {'review': reason}; a
    merge's result by its fields; a set of marks sorted; any other tuple as a list."""
    C = CREATE_NS
    if isinstance(value, (C['Payload'], C['Node'])):
        kept = 'body' if isinstance(value, C['Payload']) else 'revision'
        return {f.name: create_plain(getattr(value, f.name)) for f in dataclass_fields(value)
                if f.name == kept or getattr(value, f.name) != f.default}
    if isinstance(value, C['Review']):
        return {'review': value.reason}
    if isinstance(value, C['Doc']):
        return {'text': value.text, 'tags': create_plain(value.tags), 'title': value.title}
    if isinstance(value, frozenset):
        return sorted(value)
    if isinstance(value, tuple):
        return [create_plain(v) for v in value]
    return value


def create_values(c, d, msg=None, unmarked=False):
    """A create step's values, from client C to D, and the data of MSG, the answer it took, if one (the module's
    docstring), with UNMARKED, the Note's judgement that it is a sign of a restore with no mark to read (as its sync
    step keeps it); each left out when nothing differs from its default."""
    defaults = {f.name: f.default for f in dataclass_fields(c) if f.name not in CREATE_LEFT_OUT}

    def record(client):
        return {f: create_plain(getattr(client, f)) for f, default in defaults.items()
                if getattr(client, f) != default}
    out = {'before': record(c), 'after': record(d)}
    if msg is not None:
        answer = {'kind': msg.kind, 'token': msg.token, 'rid': msg.rid, 'echo': msg.echo, 'mark': msg.mark,
                  'data': create_plain(msg.data), 'other': msg.uid != c.uid, 'unmarked': unmarked}
        out['answer'] = {k: v for k, v in answer.items()
                         if k not in CREATE_ANSWER_DEFAULTS or v != CREATE_ANSWER_DEFAULTS[k]}
    return {k: v for k, v in out.items() if v}


def create_take(log, c, d, msg, fields, sent):
    """An answer MSG taking client C to D: a node step and a sync step, or the sync's own read (its token, a
    fault or a 401 to it included)."""
    if msg.token == CREATE_NS['SYNC']:
        sync_read(log.twin, c, d, msg.mark, msg.data, msg.kind, fields)
        if FAN in fields:
            mid = replace(c, **{f: getattr(d, f) for f in SYNC_FIELDS})
            log.add(c.phase, 'restore-learned', create_facts('restore-learned', mid, d, None), d.phase,
                    create_effects(fields, d, sent), c, d, values=lambda: create_values(mid, d))
        else:
            assert same_node(c, d), 'create: a sync read that learnt no restore changed the Note'
        return
    event = CREATE_ANSWERS[msg.kind]
    unmarked = msg.uid == c.uid and msg.kind == 'restored' and msg.mark is None
    log.add(c.phase, event, create_facts(event, c, d, msg), d.phase, create_effects(fields, d, sent), c, d,
            values=lambda: create_values(c, d, msg, unmarked))
    if msg.uid == c.uid:
        sync_answer(log.twin, c, d, msg.mark, unmarked, fields)
    else:
        assert sync_part(c) == sync_part(d), "create: another Note's answer changed the sync"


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
    fan_watch(ns['Client'], 'synced_to', watch)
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
                    create_effects(fields - {'serial'}, d, ()), restored, d, crash=True,
                    values=lambda: create_values(restored, d))
            log.twin.jump(sync_state(d))
            return
        if event is None:
            assert label.startswith(CREATE_WORLD) and d == c, f'create: {label} changed the client'
            return
        sent = list((Counter(v.wire) - Counter(w.wire)).elements())   # a multiset: a second copy is a send
        if event in ('sync', 'resume-sync'):
            assert same_node(c, d), f'create: {label} changed the Note'
            facts = {'budget-spent'} if event == 'sync' and c.sync_sends >= ns['SYNC_BUDGET'] else set()
            sync_step(log.twin, 'dispatch' if event == 'sync' else 'resume', c, d, facts, fields,
                      ['send-sync'] * len(sent))
            return
        if event == 'deliver':
            create_take(log, c, d, delivered(w, v, ns['REQUESTS']), fields, sent)
            return
        assert sync_part(c) == sync_part(d), f'create: {label} changed the sync'
        log.add(c.phase, event, create_facts(event, c, d, None), d.phase, create_effects(fields, d, sent), c, d,
                values=lambda: create_values(c, d))

    def direct(c, name, args, d, sent, fields):
        if name == 'receive':
            create_take(log, c, d, args[0], fields, [sent])
            return
        event = CREATE_ENTRIES[name]
        assert sync_part(c) == sync_part(d), f'create: {name} changed the sync'
        log.add(c.phase, event, create_facts(event, c, d, None), d.phase, create_effects(fields, d, [sent]), c, d,
                values=lambda: create_values(c, d))

    real['step'] = step
    ns['step'] = step
    real['enabled'] = listed
    ns['enabled'] = listed
    entries(ns['Client'], CREATE_ENTRIES, watch, direct)
    boundary(ns, 'trace', log)
    return tags, ns


def create_export():
    log = Log('create', twin=Log('sync'))
    tags, ns = create_watch(log)
    run_tests(tags, log, 'check-tag-nodes.py')
    for name in ('scenarios', 'midflight_seeds', 'late_seeds'):
        log.where = f'check-note-create.py {name}'
        log.begin()
        ns[name]()
    return (log.finished(('check-note-create.py', 'check-tag-nodes.py')), log.twin,
            log.moved + log.twin.moved)


def create_explored():
    keys = Keys('create', twin=Keys('sync'))
    _, ns = create_watch(keys, explored=True)
    for _, depth, bounds, _, seeds in ns['EXPLORATIONS']:
        ns['explore'](depth, bounds, seeds)
    return keys.finished(('check-note-create.py',)), keys.twin.keys


# ------------------------------------------------------------------ upload


UPLOAD_NS = None

UPLOAD_ANSWERS = {'ok': 'applied', 'replay': 'replayed', 'stale': 'precondition-failed', '400': 'refused',
                  '409': 'refused', 'wrong_state': 'refused', '413': 'too-large', 'reused': 'request-id-reused',
                  '404': 'not-found', 'norev': 'not-found', '503': 'fault', '500': 'fault', '504': 'fault',
                  '401': 'unauthorized', 'read': 'head', 'rev': 'revision', 'found': 'found',
                  'unknown': 'not-so-far', 'restored': 'restored', 'mark': 'mark-read'}
UPLOAD_KINDS = {'local': 'value', 'tags': 'value', 'title': 'value', 'generation': 'value', 'base': 'value',
                'attempt': 'optional', 'conflict': 'optional', 'tag_ack': 'optional', 'sends': 'value',
                'unresolved': 'flag', 'refused': 'optional', 'error': 'optional', 'result': 'optional',
                'ids': 'value', 'outcome': 'optional', 'stage': 'optional', 'given_up': 'value', 'kept': 'value',
                'mark': 'value', 'synced': 'value', 'left': 'value', 'held': 'flag', 'suspect': 'optional'}
UPLOAD_STEMS = {'local': 'text', 'ids': 'request-ids', 'conflict': 'head', 'sends': 'request-count',
                'error': 'refusal-code', 'unresolved': 'may-have-landed', 'kept': 'given-up-requests', 'mark': 'base-mark', 'synced': 'synced-mark', 'left': 'marks-left',
                'suspect': 'sync-due'}
UPLOAD_TOKENS = ('phase', 'token')
UPLOAD_WORLD = ('peer', 'loosen', 'duplicate', 'serve', 'busy', 'crash ', 'late', 'denied', 'drop',
                'backup', 'restore')
UPLOAD_ENTRIES = {'receive': None, 'issue': 'dispatch', 'recover': 'recover', 'resume': 'resume',
                  'retry': 'retry', 'apply': 'apply', 'save': 'save', 'save_title': 'save-title',
                  'save_tags': 'save-tags', 'canonical_write': 'canonical-write'}


def upload_event(label):
    head = label.split()[0]
    if head == 'save':
        return 'save'
    if head == 'title':
        return 'save-title'
    if head == 'tags':
        return 'save-tags'
    if label == 'resume sync':
        return 'resume-sync'
    return {'dispatch': 'dispatch', 'recover': 'recover', 'resume': 'resume',
            'retry': 'retry', 'apply': 'apply', 'deliver': 'deliver', 'sync': 'sync'}.get(head)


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


def upload_settle_facts(c, given_up, head):
    """`settle` (the give-up rule), then `judge`, on the record with GIVEN-UP and HEAD."""
    U = UPLOAD_NS
    facts = set()
    if c.attempt is not None and c.sends >= U['ATTEMPT_BUDGET']:
        facts.add('budget-spent')
    if any(r is not None for *_, r in given_up):
        facts.add('given-up-landed')
        return facts
    if given_up:
        facts.add('given-up-open')
        return facts
    if c.held and c.outcome is None:
        facts.add('held-open')                # held back after a sync: its own lookup is next (M1r2)
        return facts
    facts.add('given-up-none')
    if head is None:
        return facts
    if c.held and c.attempt is not None and c.outcome == (c.attempt.rid, None):
        facts.add('held-never')               # rule 5: it never lands
        if c.as_it_was(head):
            facts.add('as-it-was')            # sent again, as it is, with the new mark
            return facts
        return facts | upload_decide_facts(replace(c, held=False, base=c.attempt.was), head)
    return facts | upload_decide_facts(c, head)


def upload_facts(event, c, d, msg):
    """The facts for EVENT taking client C to D; MSG is the answer, if one. A mark fact
    comes from the record and the answer alone (M1r2)."""
    U = UPLOAD_NS
    facts = set()
    budget = c.attempt is not None and c.sends >= U['ATTEMPT_BUDGET']
    if c.mark != c.synced:
        facts.add('base-mark-stale')          # the base was read before the last sync (M1r2, rule 1)
    if c.held:
        facts.add('held')
    if c.suspect is not None and event in ('dispatch', 'recover', 'resume', 'retry'):
        facts.add('syncing')                  # a sync is due: the send waits for it (round 4)
    if event in ('save', 'save-title', 'save-tags'):
        new = replace(c, local=d.local, title=d.title, tags=d.tags)
        if c.refused is not None and not new.holds(c.refused):
            facts.add('refused-differs')
        if event == 'save-tags' and c.tag_ack is not None and U['same_raw'](d.tags, c.tags):
            facts.add('ack-kept')
    elif event in ('dispatch', 'retry'):
        if c.state == 'pending':
            facts.add('pending')
    elif event == 'recover':
        if c.attempt is not None:
            facts.add('frozen')
        if c.phase == 'looking':
            facts |= upload_settle_facts(c, c.given_up, c.conflict)
        elif budget:
            facts.add('budget-spent')
    elif event == 'resume':
        facts.add(f'stage-{c.stage}')
        if c.stage == 'looking':
            facts |= upload_settle_facts(replace(c, sends=0), c.given_up, c.conflict)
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
    elif event == 'canonical-write':
        if msg == c.generation and c.tag_ack is not None and U['same_raw'](c.tags, c.tag_ack[0]):
            facts.add('acknowledged')          # the latest save still holds the raw tags acknowledged
    elif event == 'restore-learned':
        if c.attempt is not None:
            facts.add('frozen')
        if budget:
            facts.add('budget-spent')         # the hold reads the head again, within the budget
    elif msg is not None:
        facts |= upload_answer_facts(event, c, msg, budget)
    return facts


def mark_facts(c, msg):
    """The restore mark's facts for an answer (M1r2), from the record and the answer alone: a mark synced
    away from; another than the one synced to, or a first while none is held (set aside: a sync is due);
    a sync already due. An answer that shows none, or the mark synced to, has none of the first two."""
    facts = set()
    if c.suspect is not None:
        facts.add('syncing')
    if msg.mark is None:
        return facts
    if msg.mark in c.left:
        facts.add('mark-old')
    elif msg.mark != c.synced:
        facts.add('mark-new')
    return facts


def upload_answer_facts(event, c, msg, budget):
    """An answer's facts, each wherever its inputs exist, live or not."""
    facts = upload_answer_facts_1(event, c, msg, budget) | mark_facts(c, msg)
    if event == 'restored' and msg.mark is None:
        facts.add('mark-none')                # a proxy stripped it: a restore all the same, no mark to take
    return facts


def upload_answer_facts_1(event, c, msg, budget):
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
        if r <= c.base.revision or msg.kind == 'replay' and c.outcome == (msg.rid, r):
            facts.add('no-news')
        if node.revision == r:
            facts.add('at-revision')
        if c.attempt is None:
            facts.add('at-rest')
            if msg.kind == 'ok':
                ack = c.acknowledge(msg.data, kept) if kept else None
                after = replace(c, base=msg.data, given_up=(), tag_ack=ack)
                if after.refused is not None and (after.refused.rid == msg.rid or after.at_base()):
                    facts.add('refusal-cleared')
            elif node.revision == r and kept is not None:
                ours = node._replace(text=kept.text)
                recovering = replace(c, attempt=kept, unresolved=False, sends=0, outcome=None, conflict=None,
                                     given_up=())
                if upload_held(recovering, base=ours, tag_ack=recovering.acknowledge(ours), conflict=None,
                               outcome=(kept.rid, ours.revision), given_up=()):
                    facts.add('refusal-stands')
        elif own and 'no-news' not in facts:
            version = msg.data if msg.kind == 'ok' else node._replace(text=c.attempt.text)
            if msg.kind == 'ok' or node.revision == r:
                if upload_held(c, base=version, tag_ack=c.acknowledge(version), conflict=None,
                               outcome=(c.attempt.rid, version.revision), given_up=()):
                    facts.add('refusal-stands')
            elif budget:
                facts.add('budget-spent')
        elif given and c.phase == 'looking':
            marked = tuple((g[0], g[1], r if g[0] == msg.rid else g[2]) for g in c.given_up)
            facts |= upload_settle_facts(c, marked, c.conflict)
        return facts
    if c.attempt is not None and c.holds(c.attempt):
        facts.add('holds-attempt')
    if any(g[2] is not None for g in c.given_up):
        facts.add('given-up-landed')
    if event == 'fault' and c.phase == 'looking':
        facts |= upload_settle_facts(c, c.given_up, c.conflict)
    elif event == 'head':
        facts |= upload_settle_facts(c, c.given_up, msg.data)
    elif event in ('found', 'not-so-far') and c.phase == 'looking' and c.held and c.outcome is None \
            and not any(g[2] is None for g in c.given_up):
        # Rule 5: the held request's own lookup (M1r2).
        facts.add('asked-held')
        if event == 'found':
            if msg.data[1] is None:
                facts.add('purged')
            elif budget:
                facts.add('budget-spent')
        else:
            after = replace(c, outcome=(c.attempt.rid, None))
            facts |= upload_settle_facts(after, after.given_up, c.conflict)
    elif event in ('found', 'not-so-far'):
        asked = next((g for g in c.given_up if g[2] is None), None)
        if asked is None:
            facts |= upload_settle_facts(c, c.given_up, c.conflict)
            return facts
        facts.add('asked')
        if event == 'found':
            if msg.data[1] is None:
                facts.add('purged')
            elif budget:
                facts.add('budget-spent')
        else:
            rest = tuple(g for g in c.given_up if g[0] != asked[0])
            facts |= upload_settle_facts(c, rest, c.conflict)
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
    return effects_of(node_fields(fields), d, UPLOAD_KINDS, UPLOAD_STEMS, UPLOAD_TOKENS,
                      sends_of([m for m in sent if m is None or m.kind != 'sync'], UPLOAD_NS['REQUESTS']))


# The values a named upload step keeps for the shell's replay (M1d3c; the module's docstring). The callback token
# is kept, as the shell keeps the latest send's; the sync's count, round and stall are the sync's steps' to keep.
UPLOAD_LEFT_OUT = ('sync_sends', 'sync_round', 'sync_stalled')
UPLOAD_ANSWER_DEFAULTS = {'rid': None, 'echo': False, 'mark': None, 'data': None, 'unmarked': False}


def upload_plain(value):
    """VALUE, a field of the upload model's client or an answer's data, as JSON keeps it: a version or a request
    less each field at its default (a request less its tags' preview, `canonical`); a review as {'review':
    reason}; a merge's result by its fields; a set of marks sorted; any other tuple as a list."""
    U = UPLOAD_NS
    if isinstance(value, U['Version']):
        defaults = U['Version']._field_defaults
        return {f: upload_plain(getattr(value, f)) for f in value._fields
                if f not in defaults or getattr(value, f) != defaults[f]}
    if isinstance(value, U['Attempt']):
        return {f.name: upload_plain(getattr(value, f.name)) for f in dataclass_fields(value)
                if f.name != 'canonical' and (f.default is MISSING or getattr(value, f.name) != f.default)}
    if isinstance(value, U['Review']):
        return {'review': value.reason}
    if isinstance(value, U['Doc']):
        return {'text': value.text, 'tags': upload_plain(value.tags), 'title': value.title}
    if isinstance(value, frozenset):
        return sorted(value)
    if isinstance(value, tuple):
        return [upload_plain(v) for v in value]
    return value


def upload_values(c, d, msg=None, unmarked=False, generation=None):
    """An upload step's values, from client C to D, and the data of MSG, the answer it took, if one (the module's
    docstring), with UNMARKED, the Note's judgement that it is a sign of a restore with no mark to read (as its sync
    step keeps it), and GENERATION, the one a canonical write was asked for; each left out when nothing differs
    from its default, but a generation."""
    defaults = {f.name: f.default for f in dataclass_fields(c) if f.name not in UPLOAD_LEFT_OUT}

    def record(client):
        return {f: upload_plain(getattr(client, f)) for f, default in defaults.items()
                if getattr(client, f) != default}
    out = {'before': record(c), 'after': record(d)}
    if msg is not None:
        answer = {'kind': msg.kind, 'token': msg.token, 'rid': msg.rid, 'echo': msg.echo, 'mark': msg.mark,
                  'data': upload_plain(msg.data), 'unmarked': unmarked}
        out['answer'] = {k: v for k, v in answer.items()
                         if k not in UPLOAD_ANSWER_DEFAULTS or v != UPLOAD_ANSWER_DEFAULTS[k]}
    out = {k: v for k, v in out.items() if v}
    if generation is not None:
        out['generation'] = generation
    return out


def upload_take(log, c, d, msg, fields, sent):
    """An answer MSG taking client C to D: a node step and a sync step, or the sync's own read."""
    U = UPLOAD_NS
    if msg.token == U['SYNC']:
        sync_read(log.twin, c, d, msg.mark, msg.data, msg.kind, fields)
        if FAN in fields:
            mid = replace(c, **{f: getattr(d, f) for f in SYNC_FIELDS})
            log.add(c.phase, 'restore-learned', upload_facts('restore-learned', mid, d, None), d.phase,
                    upload_effects(fields, d, sent), c, d, values=lambda: upload_values(mid, d))
        else:
            assert same_node(c, d), 'upload: a sync read that learnt no restore changed the Note'
        return
    event = UPLOAD_ANSWERS[msg.kind]
    unmarked = msg.kind == 'restored' and msg.mark is None and c.mark == c.synced
    log.add(c.phase, event, upload_facts(event, c, d, msg), d.phase, upload_effects(fields, d, sent), c, d,
            values=lambda: upload_values(c, d, msg, unmarked))
    sync_answer(log.twin, c, d, msg.mark, unmarked, fields)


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
    fan_watch(ns['Client'], 'synced_to', watch, when=lambda new: new)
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
        sent = list((Counter(v.wire) - Counter(w.wire)).elements())   # a multiset: a second copy is a send
        if label == 'crash':
            # The shell restores the record saved before the request went out, then recovers. The token the
            # model recovers with is past every one sent (`World.issued`), as the shell's latest send set it.
            restored = w.previous
            log.add(restored.phase, 'recover', upload_facts('recover', restored, d, None), d.phase,
                    upload_effects(fields, d, sent), restored, d, crash=True,
                    values=lambda: upload_values(replace(restored, token=max(restored.token, w.issued)), d))
            log.twin.jump(sync_state(d))
            return
        if event is None:
            assert label.startswith(UPLOAD_WORLD) and d == c, f'upload: {label} changed the client'
            return
        if event in ('sync', 'resume-sync'):
            assert same_node(c, d), f'upload: {label} changed the Note'
            facts = {'budget-spent'} if event == 'sync' and c.sync_sends >= ns['SYNC_BUDGET'] else set()
            sync_step(log.twin, 'dispatch' if event == 'sync' else 'resume', c, d, facts, fields,
                      ['send-sync'] * len(sent))
            return
        if event == 'deliver':
            upload_take(log, c, d, delivered(w, v, ns['REQUESTS']), fields, sent)
            return
        assert sync_part(c) == sync_part(d), f'upload: {label} changed the sync'
        log.add(c.phase, event, upload_facts(event, c, d, None), d.phase, upload_effects(fields, d, sent), c, d,
                values=lambda: upload_values(c, d))

    def direct(c, name, args, d, sent, fields):
        if name == 'receive':
            upload_take(log, c, d, args[0], fields, [sent])
            return
        event = UPLOAD_ENTRIES[name]
        msg = args[0] if name == 'canonical_write' else None
        assert sync_part(c) == sync_part(d), f'upload: {name} changed the sync'
        log.add(c.phase, event, upload_facts(event, c, d, msg), d.phase, upload_effects(fields, d, [sent]), c, d,
                values=lambda: upload_values(c, d, generation=msg))

    real['step'] = step
    ns['step'] = step
    real['edges'] = listed
    ns['edges'] = listed
    entries(ns['Client'], UPLOAD_ENTRIES, watch, direct)
    boundary(ns, 'trace', log)
    boundary(ns, 'midflight', log)
    return tags, ns


def upload_export():
    log = Log('upload', twin=Log('sync'))
    tags, ns = upload_watch(log)
    run_tests(tags, log, 'check-tag-nodes.py')
    for name in ('scenarios', 'midflight_seeds', 'given_up_seeds'):
        log.where = f'check-note-upload.py {name}'
        log.begin()
        ns[name]()
    return (log.finished(('check-note-upload.py', 'check-tag-nodes.py')), log.twin,
            log.moved + log.twin.moved)


def upload_explored():
    keys = Keys('upload', twin=Keys('sync'))
    _, ns = upload_watch(keys, explored=True)
    for _, depth, bounds, _, seeds in ns['EXPLORATIONS']:
        ns['explore'](depth, bounds, seeds)
    return keys.finished(('check-note-upload.py',)), keys.twin.keys


# ------------------------------------------------------------------ the queue


QUEUE_NS = None

QUEUE_KINDS = {'kind': 'value', 'base': 'optional', 'save': 'optional', 'queue': 'value', 'frozen': 'optional',
               'sends': 'value', 'given': 'value', 'why': 'optional', 'tb': 'optional', 'head': 'optional',
               'copy': 'optional', 'k': 'value', 'dep': 'optional', 'status0': 'optional', 'cancelled': 'flag',
               'settled': 'flag', 'loops': 'value', 'mark': 'value', 'held': 'flag', 'took': 'optional'}
QUEUE_STEMS = {'given': 'given-up', 'why': 'reason', 'tb': 'true-base', 'k': 'freezes', 'dep': 'dependency',
               'sends': 'request-count', 'status0': 'task-status', 'mark': 'base-mark', 'took': 'landing-taken'}
QUEUE_TOKENS = ('ph',)
# A step queued by a user command: the op is the step's data, not the machine's.
QUEUE_COMMANDS = ('move', 'done', 'wontdo', 'reopen', 'archive', 'unarchive', 'trash', 'untrash', 'purge',
                  'folder-purge')
# Labels of the world, the edge records and the tag command: no node's own step.
QUEUE_WORLD = ('peer', 'serve', 'lose', 'crash', 'backup', 'restore')
# The person's events the tables leave out, as they leave out an edge's and the tag command's (M3e0, D3):
# re-key and keep-local on a Dead node. Neither is projected; the steps before and after them are.
QUEUE_UNTABLED = ('rekey', 'keep')
# One queue step left to another table, by its whole key (M3e0's fix round, the owner's choice): a save on a Dead
# node, taken and sending nothing. A Note's content runs through the upload table, whose `dead save` row takes
# it; the queue table has no row and gets none. Any other key, a save on Dead with another fact or effect
# included, is projected as any step, so a table missing its row still fails `make test`.
QUEUE_UPLOAD_SAVE = ('dead', 'save', (), 'dead', ('set-save',))
# The queue keys the operations model's untabled explorations (its `UNTABLED`) meet outside the tables' corpus,
# held exactly, so that a tenth fails the export (M3e0): eight of a save racing a peer's purge under the faults,
# which no production step reaches today (operations.md, "Re-key and keep-local"); and a save on a Dead record
# that had taken a landing, which QUEUE_UPLOAD_SAVE, a key with no fact, does not excuse. M3e3 decides them.
QUEUE_UNTABLED_GAPS = frozenset({
    ('dead', 'applied', ('applied-for-us', 'took-landing'), 'dead', ()),
    ('dead', 'replayed', ('applied-for-us', 'past-revision', 'took-landing'), 'dead', ()),
    ('dead', 'replayed', ('applied-for-us', 'purged', 'took-landing'), 'dead', ()),
    ('dead', 'replayed', ('applied-for-us', 'took-landing'), 'dead', ()),
    ('read', 'not-found', (), 'read', ()),
    ('read', 'replayed', ('applied-for-us', 'purged', 'took-landing'), 'read', ()),
    ('stalled', 'not-found', ('copy-step', 'live'), 'dead', ('clear-frozen', 'clear-reason', 'write-queue')),
    ('stalled', 'replayed', ('applied-for-us', 'copy-step', 'live', 'purged'), 'dead',
     ('clear-frozen', 'clear-reason', 'write-queue')),
    ('dead', 'save', ('took-landing',), 'dead', ('set-save',)),
})
# What changed a node another node's event touched: the model function that did it.
QUEUE_CAUSES = {'orphan_waiters': 'orphaned', 'orphan': 'orphaned', 'on_children': 'recheck-queued',
                'on_bulk': 'carrier-marked', 'sync': 'restore-learned'}


CLIENT = '*client*'     # the key the client's own writes are credited under: the sync's fields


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
        self.on, self.chains, self.nodes, self.causes, self.client, self.clients = True, {}, {}, {}, set(), {}

    def stop(self):
        self.on = False
        out = {n: (frozenset(f), frozenset(self.causes.get(n, ()))) for n, f in self.nodes.items()}
        # The sync's own fields written (M1r2), per client the `_replace` chain made: only the chain that
        # ends in the step's client is its own (the model may judge a mark it then does not use).
        out[CLIENT] = (frozenset(self.client), dict(self.clients))
        return out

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
            if _name == 'sync' and writes.on:
                writes.client.add(FAN)       # the restore fan-out: every node takes `restore-learned`
            try:
                return _real(*args, **kwargs)
            finally:
                writes.cause.pop()
        real[name] = caused
    Client = ns['Client']
    real_client = Client._replace

    def client_replace(self, **changes):
        out = real_client(self, **changes)
        if writes.on:
            before = writes.clients.get(id(self), (None, frozenset()))[1]
            writes.clients[id(out)] = (out, before | {f for f in changes if f in SYNC_FIELDS})
        return out
    Client._replace = client_replace


def queue_answer_event(a):
    if a.replayed:
        return 'replayed'
    if a.status in QUEUE_NS['APPLIED']:
        return 'applied'
    if a.code == 'restored':
        return 'restored'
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
    if r is not None and r.mark != c.synced:
        facts.add('base-mark-stale')          # its base was read before the last sync (M1r2, rule 1)
    if r is not None and r.held:
        facts.add('held')
    if r is not None and r.took is not None:
        facts.add('took-landing')             # a landing taken, still to settle: a sync holds it again (M1r2)
    if c.suspect is not None and event in ('dispatch', 'timeout', 'resume'):
        facts.add('syncing')                  # a sync is due: the send waits for it (round 4)
    if event in ('read', 'look', 'ask'):
        # An atomic read's answer shows the database's mark, read with its data: set aside when it is not
        # the mark synced to (M1r2).
        if s.mark is not None and s.mark in c.left:
            facts.add('mark-old')
        elif s.mark is not None and s.mark != c.synced:
            facts.add('mark-new')
    # After every user command the model orphans each idle node waiting on a lost one
    # (`orphan_waiters`): a step queued on a lost node orphans its own node at once.
    if event == 'make' and data[0] == 'make':
        parent = data[3]
        if M['make_refused'](c, data[2], parent):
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
    elif event == 'retry':
        # The retried step back at rest, waiting on a node lost: `orphan_waiters` orphans it at once (M3b1).
        if any(M['lost'](c, M['depends'](r, st)) for st in r.queue):
            facts.add('waits-on-lost')
    elif event == 'cancel':
        if r.ph == 'refused' and r.queue and r.queue[0].op != 'create':
            facts.add('refused-step')
        if r.ph == 'review' and r.why == 'orphaned':
            facts.add('orphaned-review')
        if r.base is not None:
            facts.add('has-base')
        if r.k == 0 and r.frozen is None and not r.given:
            facts.add('never-sent')
        if r.ph == 'review' and r.why == 'orphaned' and r.given:
            facts.add('given-up-held')         # an orphaned create holding given-up IDs is watched (F, M3b1)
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
    elif event == 'read' and r.held:
        pass                                    # after a sync: the head, then the lookups (rule 5)
    elif event == 'look' and r.held:
        facts |= queue_held_facts(c, s, r, n)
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
                if M['live'](s, n) is None and n not in s.purged:
                    facts.add('no-node')        # none now, none purged: the create goes again (round 4)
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
                   'request-id-reused', 'restored'):
        facts |= queue_answer_facts(r, data) | mark_facts(c, data)
        if r.frozen is not None and r.frozen.mark != c.synced:
            facts.add('sent-mark-stale')      # its copies carry a mark other than the one synced to
    return facts


def queue_held_facts(c, s, r, n):
    """`look_held` (M1r2, rule 5): one lookup of a request held back after a sync."""
    M = QUEUE_NS
    facts = set()
    pending = [g for g in r.given if g.landed is None and g.rid is not None]
    if pending:
        g = pending[0]
        found = M['lookup'](s, g.rid)
        facts.add('held-given-found' if found is not None else 'held-given-unknown')
        return facts
    sent = r.frozen
    if any(g.landed is not None for g in r.given):
        facts.add('held-given-landed')
        return facts
    found = M['lookup'](s, sent.rid) if sent.rid is not None else None
    if sent.step.op == 'create':
        facts.add('create-step')
    if found is not None:
        facts.add('found' if found[1] is not None else 'found-purged')
        if sent.step.op in M['COPIES']:
            facts.add('copy-step')
        return facts
    head = r.head if r.head != 'gone' else None
    as_it_was = ((head is None and sent.was is None and n not in s.purged) if sent.step.op == 'create'
                 else head == sent.was)
    if as_it_was:
        facts.add('as-it-was')
        return facts
    if sent.step.op != 'create':
        rr = r._replace(held=False, frozen=None, sends=0, queue=(sent.step,) + r.queue)
        facts |= queue_decide_facts(c, s, rr, sent.was, head)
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


def queue_plain(value):
    """VALUE, a field of the queue model's client or server, as JSON keeps it: a record, a step, a request, a
    node or an answer less each field at its NamedTuple's default; a set sorted; any other tuple as a list."""
    M = QUEUE_NS
    if isinstance(value, (M['Rec'], M['Step'], M['Sent'], M['Node'], M['Ans'])):
        defaults = type(value)._field_defaults
        return {f: queue_plain(getattr(value, f)) for f in value._fields
                if f not in defaults or getattr(value, f) != defaults[f]}
    if isinstance(value, frozenset):
        return sorted(value)
    if isinstance(value, tuple):
        return [queue_plain(v) for v in value]
    return value


QUEUE_CLIENT_DEFAULTS = {'synced': 0, 'left': frozenset(), 'suspect': None, 'seq': 0}


def queue_client(c, sync=None):
    """Client C's fields a node's step reads: the sync's three of SYNC, C itself unless given, and C's step
    counter; each left out when it holds its default."""
    sync = c if sync is None else sync
    return values_of({'synced': sync.synced, 'left': sync.left, 'suspect': sync.suspect, 'seq': c.seq},
                     QUEUE_CLIENT_DEFAULTS)


def queue_server(s, n, r):
    """What an atomic read of node N, record R, sees on server S (the module's docstring)."""
    M = QUEUE_NS
    out = {}
    head = M['live'](s, n)
    if head is not None:
        out['head'] = queue_plain(head)
    elif n in s.purged:
        out['head'] = 'purged'
    out['copies'] = [[rev, queue_plain(node)] for (i, rev), node in sorted(s.copies, key=lambda x: x[0])
                     if i == n]
    rids = {g.rid for g in r.given} | {x.rid for x in (r.frozen, r.took) if x is not None}
    out['lookups'] = [[rid, found[0], queue_plain(found[1])] for rid in sorted(rids - {None})
                      for found in [M['lookup'](s, rid)] if found is not None]
    out['mark'] = s.mark
    return out


def queue_values(cb, ca, n, sync=None, answer=None, server=None, command=None, cause=None):
    """A queue step's values on node N, from client CB to CA (the module's docstring): SYNC, the client whose sync
    fields it read, CB unless given; ANSWER, the answer it took; SERVER, the server its read saw; COMMAND, the
    user's script command it took; CAUSE, what another node's event gave it (`folder`, `old`)."""
    M = QUEUE_NS
    rb, ra = M['rec'](cb, n), M['rec'](ca, n)
    out = {'node': n, 'before': queue_plain(rb) if rb is not None else None,
           'after': queue_plain(ra) if ra is not None else None,
           'records': {i: queue_plain(r) for i, r in cb.recs if i != n},
           'client': queue_client(cb, sync), 'client_after': queue_client(ca),
           'answer': queue_plain(answer) if answer is not None else None,
           'server': queue_server(server, n, rb) if server is not None else None,
           'command': queue_plain(command) if command is not None else None}
    out.update(cause or {})
    return {k: v for k, v in out.items() if v}


def queue_cause(event, w, v):
    """What another node's EVENT, from W to V, gave the node it touched (M3a3): the folder whose move-children
    answer queued a re-check; the old tag of the tag command whose loop finished; else nothing."""
    M = QUEUE_NS
    if event == 'recheck-queued':
        return {'folder': next(m for m in (Counter(w.wire) - Counter(v.wire)).elements()
                               if isinstance(m, M['Ans'])).node}
    if event == 'carrier-marked':
        return {'old': w.client.bulk.old}
    return None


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


def queue_watch(log_for, sync_for, explored=False):
    """Load the queue model as check-operations-specs.py drives it, watched:
    each node's steps go to LOG_FOR(node), the client's sync's to SYNC_FOR().
    EXPLORED: every transition of the model's own explorations, its drains
    included, goes there too, and its checks are skipped. Return (the
    specs' namespace, the model's)."""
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
        head = label.split()[0]
        if v == w._replace(decided=None):
            # A step that changes nothing (a send that waits while a sync is due): whatever its code computed
            # and set aside was written nowhere.
            credited = {}
        fan, chains = credited.get(CLIENT, (frozenset(), {}))
        chain = chains.get(id(ca))
        cfields = fan | (chain[1] if chain is not None and chain[0] is ca else frozenset())
        # The wire is a multiset: a resend may be a second copy of one still out.
        sent = [m for m in (Counter(v.wire) - Counter(w.wire)).elements() if isinstance(m, M['Req'])]
        if head == 'user' and cfg.script[cb.script][0] in QUEUE_UNTABLED:
            assert sync_part(cb) == sync_part(ca) and not sent, f'queue: {label} changed the sync or sent'
            return
        if label in ('dispatch sync', 'resume sync'):
            assert cb.recs == ca.recs, f'queue: {label} changed a node'
            facts = {'budget-spent'} if head == 'dispatch' and cb.sync_sends >= M['SYNC_BUDGET'] else set()
            sync_step(sync_for(), 'dispatch' if head == 'dispatch' else 'resume', cb, ca, facts, cfields,
                      ['send-sync' for m in sent if m.op == 'sync'])
            return
        if head == 'deliver':
            a = next(m for m in (Counter(w.wire) - Counter(v.wire)).elements() if isinstance(m, M['Ans']))
            if a.op == 'sync':
                sync_read(sync_for(), cb, ca, a.mark, a.arg, a.status, cfields)
                if FAN in cfields:
                    # A restore: every node takes `restore-learned`, whether its record changes or not.
                    for n, rb in cb.recs:
                        ra = M['rec'](ca, n)
                        facts = {'no-base'} if rb.base is None else set()
                        if rb.took is not None:
                            facts.add('took-landing')    # a landing taken under the old mark: held again (rule 5)
                        if rb.held:
                            facts.add('held')
                        if any(g.landed is not None for g in rb.given):
                            facts.add('given-up-landed')  # a given-up ID's landing learnt: asked anew (round 4)
                        fields = credited.get(n, (frozenset(), frozenset()))[0]
                        log_for(n).add(rb.ph, 'restore-learned', facts, ra.ph, queue_effects(fields, rb, ra, []),
                                       rb, ra, values=lambda: queue_values(cb, ca, n, sync=ca))
                else:
                    assert cb.recs == ca.recs, 'queue: a sync read that learnt no restore changed a node'
                return
            unmarked = a.code == 'restored' and a.mark is None and not M['stale_copy'](cb, a)
            sync_answer(sync_for(), cb, ca, a.mark, unmarked, cfields)
        elif head in ('read', 'look', 'ask', 'lookup'):
            # An atomic read: its answer shows the database's mark, read with its data. None is taken while a
            # sync is due or stalled: the gate the sync table's docstring states.
            assert sync_state(cb) == 'synced', f'queue: {label} taken while the sync is {sync_state(cb)}'
            shown = None if w.strips == 'all' else w.server.mark
            sync_answer(sync_for(), cb, ca, shown, False, cfields)
        else:
            assert sync_part(cb) == sync_part(ca), f'queue: {label} changed the sync'
        subjects = queue_subjects(w, label, v, cfg)
        named = {n for n, _, _ in subjects}
        if head in QUEUE_WORLD:
            assert cb.recs == ca.recs, f'queue: {label} changed a node'
        for n, event, data in subjects:
            rb, ra = M['rec'](cb, n), M['rec'](ca, n)
            fields = credited.get(n, (frozenset(), frozenset()))[0]
            effects = queue_effects(fields, rb, ra,
                                    [m for m in sent if m.node == n and m.op not in ('link', 'unlink', 'rename')])
            facts = queue_facts(event, w, n, cfg, data)
            if (rb.ph if rb else 'none', event, tuple(sorted(facts)), ra.ph if ra else 'none',
                    tuple(effects)) == QUEUE_UPLOAD_SAVE:
                continue                      # the upload table's step, not the queue's (QUEUE_UPLOAD_SAVE)
            log_for(n).add(rb.ph if rb else 'none', event, facts,
                           ra.ph if ra else 'none', effects, rb, ra,
                           values=lambda: queue_values(
                               cb, ca, n, answer=data if head == 'deliver' else None,
                               server=w.server if event in ('read', 'look', 'ask', 'resolve') else None,
                               command=data if head == 'user' else None))
        for n in sorted(set(dict(cb.recs)) | set(dict(ca.recs))):
            rb, ra = M['rec'](cb, n), M['rec'](ca, n)
            # A node another node's event touched: its record stored again (`setrec`) by that event's cause,
            # changed or not (the M1r2 review, round 3, S2-B: a key that changes nothing is evidence too).
            if n in named or n not in credited:
                continue
            fields, causes = credited[n]
            if rb == ra and (not causes or None in causes):
                continue
            events = {QUEUE_CAUSES.get(cause) for cause in causes}
            assert len(events) == 1 and None not in events and 'restore-learned' not in events, \
                f'queue: {label} changed node {n} by {sorted(map(str, causes))}'
            event = events.pop()
            facts = {'took-landing'} if rb.took is not None else set()
            log_for(n).add(rb.ph, event, facts, ra.ph, queue_effects(fields, rb, ra, []), rb, ra,
                           values=lambda: queue_values(cb, ca, n, cause=queue_cause(event, w, v)))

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

    syncs = {}

    def sync_for():
        key = (current[0], current[1])
        if key not in syncs:
            syncs[key] = Log('sync')
            syncs[key].begin(f'{current[0]}' + (f' run {current[1]}' if current[1] > 1 else ''))
            syncs[key].where = current[0]
        return syncs[key]

    specs, _ = queue_watch(log_for, sync_for)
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
    out, sync = Log('queue'), Log('sync')
    moved = Counter()
    for key in order:
        out.traces += logs[key].traces
        moved += logs[key].moved
    for key in sorted(syncs, key=lambda k: list(SPECS).index(k[0]) * 1000 + k[1]):
        sync.traces += syncs[key].traces
        moved += syncs[key].moved
    return out.finished(('check-operations.py', 'check-operations-specs.py')), sync, moved


def queue_explored():
    keys, sync = Keys('queue'), Keys('sync')
    _, M = queue_watch(lambda n: keys, lambda: sync, explored=True)
    for cfg in M['EXPLORATIONS']:
        M['explore'](cfg)
    return keys.finished(('check-operations.py',)), sync.keys


def queue_untabled_gaps(directory):
    """M3e0: the queue keys the operations model's untabled explorations meet that neither DIRECTORY's named
    traces nor its explored keys hold (queue.json, queue-explored.json). Its checks are skipped, as for any
    explored run: `make check-models` runs them."""
    keys = Keys('queue')
    _, M = queue_watch(lambda n: keys, lambda: Keys('sync'), explored=True)
    for cfg in M['UNTABLED']:
        M['explore'](cfg)

    def key(s):
        return s['state'], s['event'], tuple(s['facts']), s['next'], tuple(s['effects'])
    named = json.loads((directory / 'queue.json').read_text())['traces']
    corpus = {key(s) for t in named for s in t['steps'] if 'event' in s}
    corpus |= {key(k) for k in json.loads((directory / 'queue-explored.json').read_text())['keys']}
    return keys.keys - corpus


def check_untabled(directory):
    """Fail unless the untabled explorations meet exactly QUEUE_UNTABLED_GAPS outside DIRECTORY's corpus."""
    gaps = queue_untabled_gaps(directory)
    assert gaps == QUEUE_UNTABLED_GAPS, (
        f'the untabled explorations meet other queue keys than the {len(QUEUE_UNTABLED_GAPS)} recorded: '
        f'new {sorted(gaps - QUEUE_UNTABLED_GAPS)}, gone {sorted(QUEUE_UNTABLED_GAPS - gaps)}')
    return gaps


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
    'source': "a structural check of the model's source, no step",
}
SILENT = {}   # spec name -> reason key


def silent(reason, prefix, *names):
    for name in names:
        SILENT[prefix + name] = reason


silent('eligible', OPS, 'Dependencies.test_a_purge_does_not_pass_a_held_step_with_its_own_loop_ahead')
# M1r2: the restore mark's server order, edge records and the tag command, and the mark's judgement asked
# directly on a hand-made client.
silent('server', TAGS + 'RestoreMarkTests.',
       'test_create_server_judges_the_mark_after_the_request_id',
       'test_server_answers_request_id_reused_whatever_mark_it_sends',
       'test_server_judges_the_mark_before_the_node_and_writes_nothing',
       'test_server_keeps_no_id_on_a_restored_refusal', 'test_server_replays_a_landed_copy_whatever_mark_it_sends')
silent('server', OPS, 'RestoreMark.test_the_server_replays_whatever_mark_and_refuses_another_before_the_node')
silent('pure', OPS, 'RestoreMark.test_a_server_that_shows_no_mark_is_judged_as_before',
       'RestoreMark.test_a_syncs_read_showing_the_mark_synced_to_holds_nothing',
       'RestoreMark.test_a_given_up_landing_of_the_replaced_database_is_asked_anew',
       'RestoreMark.test_a_syncs_read_answered_after_the_stall_decides')
silent('source', TAGS + 'RestoreMarkTests.', 'test_marks_are_judged_from_the_answer_alone')
silent('source', OPS, 'RestoreMark.test_marks_are_judged_from_the_answer_alone')
silent('held', OPS, 'Silent.test_a_task_command_on_a_trashed_task_is_never_sent')
# An edge's or the tag command's answers move the sync (every answer shows a mark): only these move nothing.
silent('links', OPS,
       'Links.test_related_is_born_at_the_save_and_a_self_link_is_refused',
       'Silent.test_a_link_replay_revision_is_not_read')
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


# ------------------------------------------------------------------ the feed (M2a1b)


FEED_SPECS = 'check-feed-contract.py'
FEED_REASONS = {
    'edges': ("links and the edge cache: the shell keeps no links until M3d, so a links read's answer has no "
              'page to replay, and a link item without its link member is not refused'),
    'rollback': 'a rollback proof: not built, by the owner (2026-12-13); a hand-swapped database goes unseen',
    'landings': 'our own writes on the feed, provisional landings: not built, by the owner (2026-12-13)',
    'restart': ("a rebuild and the reads that follow it, with no page to replay: the shell starts again (M2a2) from "
                "`latest' and one read of each Note at rest, held by techo-sync-test.el, with no cache to drop"),
    'settle': ("settling a node after a restart: the shell's settle (M2a2) is one read of each Note and a pure "
               'decision, techo-sync-settle-outcome, held by techo-sync-test.el; it keeps no settle set, and no '
               'lookups, copies or merge after a restore, by the owner (2026-12-13)'),
    'scan': "the scan and its listing: M5a's",
    'mark': "the restore mark's functions: the shell's sync table, held by techo-sync-trace-test.el",
    'heads': ('a node read folded into a head, or the body need asked of a hand-made client: no page to replay, '
              'and the shell keeps one base, head and body at one revision, by the owner (2026-12-13)'),
    'one-gone': ("the shell's one gone mark (M2a1a): a read's 404 marks the Note gone at once, so the purge row that "
                 "confirms it tells the shell nothing, where the model's tombstone waits for it; and a feed "
                 "tombstone the model keeps apart has no second mark to be demoted to"),
    'stale': ('a stale answer, from another epoch or after a cursor no longer stored: the shell keeps no epoch; it '
              'asks one request at a time, a page after its stored cursor, drops an answer to a request no longer '
              'out, and starting again (M2a2) clears the cursor in the commit that marks each Note to settle'),
}
FEED_OUT = {}   # spec name -> reason key
# Excused specs whose every call projects, but whose replay differs from the shell by design: each with the
# comparison it differs in. Their calls are exported apart (`differs`), and the ERT shows each difference.
FEED_DIFFERS = {
    # The shell keeps no links (M3d), so it does not refuse a link item that lacks its link member.
    'Pages.test_a_link_item_without_its_link_is_refused': 'refused',
    # The shell marked the Note gone at the read's 404 (M2a1a); the purge row that confirms it tells the
    # model's node machine, and the shell, gone already, passes it over.
    'Purges.test_a_read_404_stops_reads_until_the_feed_confirms_it': 'action',
}
FEED_REFUSALS = {'cursor missing or too long': 'cursor', 'sequence gap or disorder': 'sequence',
                 'sequence above latest': 'latest', 'node identity, snapshot or revision': 'node',
                 'a link item without its link': 'link'}


def feed_out(reason, cls, *tests):
    """Excuse CLS's TESTS, or every test of CLS when none is named, for REASON."""
    FEED_OUT[(cls, tests)] = reason


feed_out('stale', 'Pages', 'test_a_stale_page_after_commit_is_a_noop', 'test_a_page_from_another_epoch_changes_nothing')
feed_out('edges', 'Pages', 'test_a_link_item_without_its_link_is_refused')
feed_out('heads', 'Heads', 'test_a_body_read_at_the_snapshot_needs_no_read',
         'test_a_body_read_at_the_snapshot_is_appliable', 'test_a_node_read_rechecks_the_latest_snapshot',
         'test_an_older_read_does_not_replace_a_newer_body', 'test_a_node_read_never_moves_a_head_back')
feed_out('heads', 'Purges', 'test_a_body_arriving_after_a_purge_cannot_restore_the_cache')
feed_out('landings', 'Purges', 'test_a_purge_keeps_our_requests_on_the_node')
feed_out('one-gone', 'Purges', 'test_a_read_404_never_demotes_a_feed_tombstone',
         'test_a_read_404_stops_reads_until_the_feed_confirms_it')
feed_out('stale', 'Purges', 'test_a_read_404_from_another_epoch_changes_nothing')
feed_out('rollback', 'Purges', 'test_a_node_the_feed_purged_seen_alive_proves_a_rollback')
feed_out('edges', 'Links', 'test_a_links_answer_replaces_only_its_source', 'test_links_of_another_source_are_refused',
         'test_a_links_answer_never_brings_back_an_edge_to_a_purged_node',
         'test_a_links_answer_for_a_source_a_read_found_gone_changes_nothing',
         'test_a_links_answer_from_another_epoch_changes_nothing')
feed_out('rollback', 'Lineage')
feed_out('landings', 'OwnWrites')
feed_out('restart', 'Rebuilds', 'test_T4_after_a_rebuild_an_old_epoch_read_is_ignored',
         'test_a_rebuild_drops_the_cache_and_keeps_our_requests', 'test_settled_leaves_the_settle_set')
feed_out('settle', 'Settle')
feed_out('scan', 'Scan')
feed_out('mark', 'RestoreMark')
feed_out('heads', 'Drain')


def feed_node(head):
    """HEAD, a model's node, as a page carries it. The model's `meta` is opaque: every node is an active
    Note at the top level, as a clean base is."""
    return {'id': head.id, 'kind': 'note', 'state': 'active', 'parent': None, 'revision': head.revision,
            'updated': head.updated, 'snapshot': head.snapshot}


def feed_page(page, F):
    """PAGE, a model's page, as the wire carries it: an item's link absent where the model's is NO_LINK."""
    def item(i):
        out = {'seq': i.seq, 'op': i.op, 'id': i.id, 'revision': i.revision, 'request': i.request,
               'node': None if i.node is None else feed_node(i.node)}
        if i.link is not F.NO_LINK:
            out['link'] = None if i.link is None else {'type': i.link[0], 'target': i.link[1]}
        return out
    return {'items': [item(i) for i in page.items], 'cursor': page.cursor, 'latest': {'seq': page.latest}}


def feed_records(client):
    """The shell's record of each node CLIENT holds a head, a body or a tombstone of: its base's revision,
    the body's answer, else the head's, else none; and gone when tombstoned, by the feed or a read's 404."""
    heads = {h.id: h for h in client.heads}
    bodies = {b.id: b for b in client.bodies}
    tombs = dict(client.tombs)
    out = {}
    for node in sorted(set(heads) | set(bodies) | set(tombs)):
        base = bodies[node].answer if node in bodies else heads[node].revision if node in heads else None
        out[node] = dict({'base': base}, **({'gone': True} if node in tombs else {}))
    return out


def feed_actions(client, page, after, events, F):
    """What the shell is to do with PAGE's items, from the model's outputs: AFTER, its client once the page
    is taken, and EVENTS. One action per node CLIENT holds, for its first item that is not a link item with
    a node: the shell passes a link item over, and every item of one node carries the node as it is now.

      a node null   `gone` when the model tells the node machine it is purged, else `skip` (gone already)
      a node        `apply` when the model says the node changed, else `skip`; `back` when a read's 404
                    had tombstoned it; and `fetch`, whether its body is needed after the page, only when
                    the model holds a body the base can stand for: no head, or one at the body's revision.
                    No `fetch` means the read is not compared: the model holds no body to judge it by.

    A node whose head and body the model holds at two revisions has no action: no base stands for both."""
    heads = {h.id: h for h in client.heads}
    bodies = {b.id: b for b in client.bodies}
    tombs = dict(client.tombs)
    changed = Counter(e[1] for e in events if e[0] == 'changed')
    purged = {e[1] for e in events if e[0] == 'purged'}
    out = []
    for node in feed_records(client):
        items = [i for i in page.items if i.id == node and (i.node is None or i.op not in F.LINK_OPS)]
        if not items:
            continue
        first = items[0]
        assert len({i.node is None for i in items}) == 1, f'{node}: a null node and a live one in one page'
        if first.node is None:
            out.append({'seq': first.seq, 'action': 'gone' if node in purged else 'skip'})
            continue
        assert len({i.node for i in items}) == 1 and changed[node] <= 1, f'{node}: two nodes in one page'
        assert tombs.get(node) != 'feed', f'{node}: purged, then alive'
        head, body = heads.get(node), bodies.get(node)
        if head is not None and body is not None and head.revision != body.answer:
            continue      # no base stands for a head apart from its body
        # A base from a body alone stands for a head at the body's revision, which the model does not hold.
        assert head is not None or body is None or first.node.revision > body.answer, \
            f'{node}: a node at or below the body held, with no head'
        action = {'seq': first.seq, 'action': 'apply' if changed[node] else 'skip'}
        if node in tombs:
            action['back'] = True
        if body is not None and changed[node]:
            action['fetch'] = node in F.body_needed(after)
        out.append(action)
    return sorted(out, key=lambda a: a['seq'])


def feed_call(spec, number, client, epoch, after, page, outcome, F):
    """One call of `accept_page`, projected: what the shell holds before it, the page, and the model's
    answer, a refusal's class or what is caught up, kept and done with each item."""
    assert epoch == client.epoch and after == client.cursor, f'{spec}: a stale call; excuse the spec'
    assert not client.own and not client.settle, f'{spec}: requests of ours or nodes to settle; excuse it'
    call = {'spec': spec, 'call': number, 'cursor': client.cursor, 'seq': client.seq,
            'records': feed_records(client), 'page': feed_page(page, F)}
    if isinstance(outcome, F.Refused):
        return dict(call, refused=FEED_REFUSALS[str(outcome)])
    out, events = outcome
    assert all(e[0] in ('changed', 'purged') for e in events), f'{spec}: {events}; excuse it'
    return dict(call, caught_up=out.caught_up, kept={'cursor': out.cursor, 'seq': out.seq},
                actions=feed_actions(client, page, out, events, F))


def feed_export():
    """The calls of `accept_page` the incoming core's named specs make, each projected for the shell's pure
    feed functions (test/techo-feed-trace-test.el); the specs excused, each by name with its reason, and
    the calls of those that differ from the shell by design (`differs`). Every spec passes; every spec not
    excused makes a call; every name excused is a spec, and its excuse holds (the module's docstring)."""
    import feed_model as F
    ns = run_path(str(HERE / FEED_SPECS))
    specs = {cls: unittest.TestLoader().getTestCaseNames(value) for cls, value in ns.items()
             if isinstance(value, type) and issubclass(value, unittest.TestCase)}
    out = {}
    for (cls, tests), reason in FEED_OUT.items():
        assert reason in FEED_REASONS, reason
        assert cls in specs and set(tests) <= set(specs[cls]), f'FEED_OUT names no such spec: {cls} {tests}'
        out.update({f'{FEED_SPECS} {cls}.{test}': reason for test in tests or specs[cls]})
    assert len(out) == sum(len(t) or len(specs[c]) for c, t in FEED_OUT), 'FEED_OUT names a spec twice'
    differs = {f'{FEED_SPECS} {name}': how for name, how in FEED_DIFFERS.items()}
    assert set(differs) <= set(out), 'FEED_DIFFERS names a spec not excused'
    real, calls = ns['accept_page'], []

    def recording(client, epoch, after, page, since=frozenset()):
        try:
            result = real(client, epoch, after, page, since)
        except F.Refused as refused:
            calls.append((client, epoch, after, page, refused))
            raise
        calls.append((client, epoch, after, page, result))
        return result
    ns['take'].__globals__['accept_page'] = recording
    projected, shown, replayable = [], [], []
    for cls, tests in specs.items():
        for test in tests:
            spec = f'{FEED_SPECS} {cls}.{test}'
            calls.clear()
            result = unittest.TestResult()
            ns[cls](test).run(result)
            assert result.wasSuccessful(), (test, result.failures, result.errors)
            if spec not in out:
                assert calls, f'{spec} makes no call of accept_page; excuse it'
                projected += [feed_call(spec, k, *call, F) for k, call in enumerate(calls, 1)]
                continue
            # An excuse holds when the spec makes no call, or a call the projection cannot hold.
            try:
                mine = [feed_call(spec, k, *call, F) for k, call in enumerate(calls, 1)]
            except AssertionError:
                assert spec not in differs, f'{spec}: in FEED_DIFFERS, yet a call cannot be projected'
                continue
            if not mine:
                assert spec not in differs, f'{spec}: in FEED_DIFFERS, yet it makes no call'
            elif spec in differs:
                shown.append({'spec': spec, 'comparison': differs[spec], 'calls': mine})
            else:
                replayable.append(spec)
    assert not replayable, ('excused, yet every call projects: replay it, or name how the shell differs '
                            '(FEED_DIFFERS):\n  ' + '\n  '.join(replayable))
    return {'core': 'feed', 'sources': [FEED_SPECS, 'feed_model.py'], 'reasons': FEED_REASONS,
            'out': out, 'calls': projected, 'differs': shown}


# ------------------------------------------------------------------ the files


MACHINES = {'create': create_export, 'upload': upload_export, 'queue': queue_export}
EXPLORED = {'create': create_explored, 'upload': upload_explored, 'queue': queue_explored}


def export():
    """Every machine's named traces, the sync's from each of the three models in turn; the specs that move no
    machine checked against SILENT."""
    out, moved = {}, Counter()
    sync = Log('sync')
    for name, run in MACHINES.items():
        out[name], twin, counts = run()
        sync.traces += twin.traces
        moved += counts
    out['sync'] = sync.finished(tuple(f for name in MACHINES for f in out[name]['sources']
                                      if f.startswith('check-note') or f == 'check-operations.py'))
    assert all(reason in SILENT_REASONS for reason in SILENT.values())
    still = sorted(spec for spec in SPECS if not moved[spec])
    unlisted = [spec for spec in still if spec not in SILENT]
    wrong = [spec for spec in SILENT if moved[spec]]
    unknown = [spec for spec in SILENT if spec not in SPECS]
    assert not unlisted, 'named specs that move no machine and are not in SILENT:\n  ' + '\n  '.join(unlisted)
    assert not wrong, 'named specs in SILENT that move a machine:\n  ' + '\n  '.join(wrong)
    assert not unknown, 'SILENT names no such spec:\n  ' + '\n  '.join(unknown)
    out['feed'] = feed_export()
    return out


def explored_one(name):
    return name, EXPLORED[name]()


def explored_all(names, pool=None):
    """The explored keys of NAMES: {machine: data}. Each model's file keeps the sync's keys its explorations
    reached too (`sync`), so each is checked alone; the sync's own file is their union (`merged_sync`)."""
    runs = pool.map(explored_one, names) if pool is not None else map(explored_one, names)
    out = {}
    for name, (data, keys) in runs:
        merged = Keys('sync')
        merged.keys = keys
        out[name] = dict(data, sync=merged.finished(())['keys'])
    return out


def merged_sync(files):
    """The sync's explored keys: the union of each model's `sync` keys, FILES its three explored files' data."""
    merged = Keys('sync')
    merged.keys = {(k['state'], k['event'], tuple(k['facts']), k['next'], tuple(k['effects']))
                   for data in files for k in data['sync']}
    return merged.finished(tuple(data['sources'][0] for data in files))


def text(data):
    return json.dumps(data, indent=1, sort_keys=True, ensure_ascii=True) + '\n'


def marks_from_answers():
    """The functions that compute mark facts have the record and the answer as their only parameters, and no
    function here has one for the database's mark "now" (the M1r2 review, round 2): a check of names, not
    of what a body reads (round 3, S3-2)."""
    import ast
    tree = ast.parse(Path(__file__).read_text())
    found = {f.name: [a.arg for a in f.args.args] for f in ast.walk(tree) if isinstance(f, ast.FunctionDef)}
    assert (found['mark_facts'], found['sync_answer_facts'], found['sync_read_facts']) == \
        (['c', 'msg'], ['c', 'mark', 'unmarked_restored'], ['c', 'mark', 'read_round', 'kind']), \
        'a mark fact reads more than the answer'
    assert not [f for f, a in found.items() if 'now' in a], 'a function of the export takes the mark now'


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument('directory', type=Path)
    parser.add_argument('machines', nargs='*', help='with --check-explored: these machines only')
    parser.add_argument('--check', action='store_true', help="compare DIRECTORY's named traces instead of writing")
    parser.add_argument('--check-explored', action='store_true', help="compare DIRECTORY's explored keys")
    args = parser.parse_args(argv)
    if not __debug__:
        raise SystemExit('Run without -O so model assertions are enabled.')
    marks_from_answers()
    if args.check_explored:
        names = args.machines or list(EXPLORED)
        got = explored_all(names)
        stale = [f'{n}-explored.json' for n, data in got.items()
                 if (args.directory / f'{n}-explored.json').read_text() != text(data)]
        # The sync's file is the union of the three committed files' sync keys: checked from the files alone.
        files = [json.loads((args.directory / f'{n}-explored.json').read_text()) for n in EXPLORED]
        if (args.directory / 'sync-explored.json').read_text() != text(merged_sync(files)):
            stale.append('sync-explored.json')
        # An assertion, so a mutation runner reads a stale file as a failed check, not a broken one.
        assert not stale, f'explored keys out of date: {", ".join(stale)}; run make machine-traces'
        print(f'explored keys: {", ".join(got)} and the sync\'s union match the models.')
        return
    named = export()
    if args.check:
        stale = [f'{n}.json' for n, data in named.items()
                 if not (args.directory / f'{n}.json').exists()
                 or (args.directory / f'{n}.json').read_text() != text(data)]
        assert not stale, f'machine traces out of date: {", ".join(stale)}; run make machine-traces'
        print(f'machine traces: {", ".join(sorted(named))} match the models.')
        print(f'untabled explorations: the {len(check_untabled(args.directory))} queue keys recorded outside '
              f'the tables, and no other.')
        return
    args.directory.mkdir(parents=True, exist_ok=True)
    for name, data in named.items():
        (args.directory / f'{name}.json').write_text(text(data))
    with ProcessPoolExecutor(len(EXPLORED)) as pool:
        got = explored_all(list(EXPLORED), pool)
    for name, data in got.items():
        (args.directory / f'{name}-explored.json').write_text(text(data))
    (args.directory / 'sync-explored.json').write_text(text(merged_sync([got[n] for n in EXPLORED])))
    check_untabled(args.directory)


if __name__ == '__main__':
    main()
