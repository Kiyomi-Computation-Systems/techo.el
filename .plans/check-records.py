"""Fail when a plan record contradicts what is true today. Python 3.10+.

Each rule names one way the records went stale before the 2026-11-29
review. Run from anywhere; needs no server. `--no-models` skips the rule
that reads the seven state explorations' output. That output is reused from
`make check-models` while the sources a model names are unchanged since
(model_output.py); a model whose sources changed runs again (the seven
take about 45 minutes one after another).
"""

import argparse
import json
from pathlib import Path
import re
import runpy
import sys

import model_output
from server_pin import SERVER_PIN

HERE = Path(__file__).resolve().parent

# The review and the M0 proposal quote stale statements in order to list
# them; neither is a record of the design.
QUOTING = {'m0.md'}

# Server commits that were on a branch once and are on none now.
DANGLING = ('2f0075a', '8db1085', '0ed7dde', '5649072')

DESIGNS = ('sync.md', 'org-format.md', 'tags.md', 'note-create.md', 'note-upload.md',
           'incoming.md', 'bootstrap.md', 'task-promotion.md', 'feed-contract.md',
           'production-worker-and-feed.md', 'm0.md', 'operations.md', 'body-contract.md',
           'identity.md', 'local-boundary.md', 'machines.md', 'one-note.md', 'store.md',
           'restore-mark.md')
STATUS = re.compile(r'^Status: \*\*(\w+)\*\*', re.M)
STATUS_WORDS = {'accepted', 'proposed', 'open', 'historical'}
# A section of choices put to the owner, and the sentence that says all were taken.
CHOICES = re.compile(r'^## (?:Decisions flagged for the owner|Product choices)$', re.M)
DECIDED = re.compile(r'\*\*Decided \d{4}-\d{2}-\d{2}:(?:\*\*)?\s+the\s+owner\s+took\s+every\s+recommendation')
# The plan map's own word for a document: "(slice 0i, accepted)".
MAPPED = re.compile(r'^\| \[([\w-]+\.md)\]\(\1\) \| [^|]*?\(slice [^,()]+, (\w+)\)', re.M)

MODELS = ('check-note-create.py', 'check-note-upload.py', 'check-operations.py', 'check-incoming.py',
          'check-bootstrap.py', 'check-tag-bulk.py', 'check-feed.py')
FIGURE = re.compile(r'\b(\d[\d,]*) (?:distinct )?(?:states|transitions)\b')

failures = []


def bad(rule, where, text):
    failures.append(f'{rule}: {where}: {text}')


def units(path):
    """Yield (line, text) for each paragraph, with a table row as its own unit."""
    start, lines = 0, []
    for number, line in enumerate(path.read_text().splitlines() + [''], 1):
        if line.startswith('|'):
            if lines:
                yield start, ' '.join(lines)
                lines = []
            yield number, line
        elif line.strip():
            if not lines:
                start = number
            lines.append(line.strip())
        elif lines:
            yield start, ' '.join(lines)
            lines = []


def records():
    return [p for p in sorted(HERE.glob('*.md')) if p.name not in QUOTING]


def rule_slice_8_merged():
    """Slice 8 is merged; no record may still wait for it."""
    stale = re.compile(r'in progress|is being built|when slice 8 lands|once slice 8 is built'
                       r'|before slice 8,|no public change-feed route', re.I)
    for path in records():
        for line, text in units(path):
            if stale.search(text) and 'slice' in text.lower() + path.name:
                bad('slice-8-merged', f'{path.name}:{line}', stale.search(text).group(0))


def rule_server_pin():
    """A commit on no branch is named only as history; results carry the pin."""
    for path in records():
        for line, text in units(path):
            for commit in DANGLING:
                if commit in text and 'historical' not in text.lower():
                    bad('server-pin', f'{path.name}:{line}',
                        f'{commit} is on no branch; call it historical or use {SERVER_PIN[:7]}')
    for name in ('incoming-http-results.json', 'tag-normalization-results.json'):
        got = json.loads((HERE / name).read_text()).get('server_revision')
        if got != SERVER_PIN:
            bad('server-pin', name, f'server_revision is {got}, the pin is {SERVER_PIN}')


def rule_versions():
    """A version measured elsewhere is quoted beside the container's."""
    for path in records():
        for line, text in units(path):
            for elsewhere, here in (('3.54.1', '3.39.3'), ('3.15.2', '3.12'), ('17.0.0', '15.0.0')):
                if elsewhere in text and here not in text:
                    bad('versions', f'{path.name}:{line}',
                        f'{elsewhere} was not measured in the container; give {here} beside it')


def rule_status_words():
    """Each design document carries one status word, early."""
    for name in DESIGNS:
        text = (HERE / name).read_text()
        head = '\n'.join(text.splitlines()[:12])
        words = STATUS.findall(head)
        if len(words) != 1:
            bad('status-word', name, f'{len(words)} "Status: **word**" lines in the first 12, expected 1')
        for word in STATUS.findall(text):
            if word not in STATUS_WORDS:
                bad('status-word', name, f'"{word}" is not one of {sorted(STATUS_WORDS)}')
    for name, stale in (('org-format.md', 'Working proposal'), ('incoming.md', 'Draft application'),
                        ('incoming.md', 'this draft')):
        if stale in (HERE / name).read_text():
            bad('status-word', name, f'still says "{stale}"')


def rule_status_agrees():
    """A document's status words agree with the owner's decisions (S4).

    A document that put choices to the owner says `proposed` nowhere once
    the owner took every one, and `accepted` nowhere before. The plan
    map's word for a document is the document's own."""
    for name in DESIGNS:
        text = (HERE / name).read_text()
        words = STATUS.findall(text)
        if CHOICES.search(text):
            if DECIDED.search(text) and 'proposed' in words:
                bad('status-agrees', name, 'says "proposed", but the owner took every recommendation: '
                    'its status is "accepted"')
            if not DECIDED.search(text) and 'accepted' in words:
                bad('status-agrees', name, 'says "accepted", but no sentence says the owner took every '
                    'recommendation of its choices')
    for name, word in MAPPED.findall((HERE / 'README.md').read_text()):
        own = STATUS.findall('\n'.join((HERE / name).read_text().splitlines()[:12]))
        if own and word != own[0]:
            bad('status-agrees', 'README.md', f'calls {name} "{word}"; the document says "{own[0]}"')


def rule_historical_models():
    """The superseded incoming and bootstrap models are cited as history."""
    for path in records():
        # A generated mutation log names the file a mutant edited; that is
        # not a claim about the design.
        if path.name.endswith('-mutations.md'):
            continue
        for line, text in units(path):
            if re.search(r'check-(incoming|bootstrap)\.py', text) and 'historical' not in text.lower():
                bad('historical-models', f'{path.name}:{line}', 'cites a superseded model as current')
    tags = (HERE / 'tags.md').read_text()
    baseline = tags[tags.index('## Baseline run'):]
    if 'historical' not in baseline.lower():
        bad('historical-models', 'tags.md', 'the "Baseline run" counts no longer reproduce; mark them historical')


def rule_not_found_means_purged():
    """The server says a 404 on a node read means purged (docs/api.md)."""
    for name in ('feed-contract.md', 'bootstrap.md', 'production-worker-and-feed.md'):
        for line, text in units(HERE / name):
            if re.search(r'GET (returns )?404|ordinary 404', text) and 'api.md' not in text:
                bad('404-means-purged', f'{name}:{line}',
                    'states the client rule without the server rule it contradicts')


def rule_tag_changes_need_no_fetch():
    """The feed carries current tags; a tag change alone forces no node read."""
    for line, text in units(HERE / 'tags.md'):
        if re.search(r'always fetch', text, re.I):
            bad('tag-fetch', f'tags.md:{line}', '"Always fetch" predates the feed contract')


# U+FE0F, U+FE0E and U+200D: invisible, and a tool can write one where an escape was meant (traps.md).
INVISIBLE = {chr(0xFE0F): 'U+FE0F', chr(0xFE0E): 'U+FE0E', chr(0x200D): 'U+200D'}


def rule_no_invisible_characters():
    """A .el or .py file under .plans/ writes these as escapes, never raw."""
    for path in sorted(list(HERE.glob('*.el')) + list(HERE.glob('*.py'))):
        for line, text in enumerate(path.read_text().splitlines(), 1):
            for char, name in INVISIBLE.items():
                if char in text:
                    bad('invisible-characters', f'{path.name}:{line}', f'a raw {name}; write it as an escape')


def rule_figures(run_models):
    """Every state or transition count a record quotes is printed by a model."""
    if not run_models:
        return
    printed = set()
    for model in MODELS:
        printed.update(FIGURE.findall(model_output.output(model)))
    for path in records():
        for line, text in units(path):
            if 'historical' in text.lower() and 'baseline' in text.lower():
                continue
            for figure in FIGURE.findall(text):
                if figure not in printed:
                    bad('figures', f'{path.name}:{line}', f'{figure} is printed by no model')


MUTATION_RECORDS = {'tag-model-mutations.md': 'check-tag-mutations.py',
                    'tag-bulk-mutations.md': 'check-tag-bulk-mutations.py',
                    'org-tag-mutations.md': 'check-org-tag-mutations.py',
                    'incoming-write-mutations.md': 'check-incoming-write-mutations.py',
                    'feed-contract-mutations.md': 'check-feed-mutations.py',
                    'operations-mutations.md': 'check-operations-mutations.py',
                    'body-contract-mutations.md': 'check-body-contract-mutations.py',
                    'identity-mutations.md': 'check-identity-mutations.py',
                    'local-boundary-mutations.md': 'check-local-boundary-mutations.py',
                    'machine-mutations.md': 'check-machine-mutations.py',
                    'shell-mutations.md': 'check-shell-mutations.py',
                    'store-mutations.md': 'check-store-mutations.py',
                    'queue-mutations.md': 'check-queue-mutations.py'}
# The shell's ERT suites (slice 0k), counted together as "shell".
SHELL_TESTS = ('techo-note-test.el', 'techo-http-test.el', 'techo-sync-test.el', 'techo-sync-trace-test.el',
               'techo-create-trace-test.el', 'techo-upload-trace-test.el', 'techo-feed-trace-test.el')
# The queue core's ERT suites (slice M3a2), counted together as "queue".
QUEUE_TESTS = ('techo-queue-test.el', 'techo-queue-trace-test.el')
SUMMARY = re.compile(r'\d+ mutants: \d+ killed, \d+ survived')


def rule_mutation_counts():
    """A mutant or spec count a record quotes is the one its suite has now."""
    summaries = {}
    for record, script in MUTATION_RECORDS.items():
        suite = runpy.run_path(str(HERE / script))['SUITE']      # read, not run
        total, survived = len(suite.mutants), len(suite.expected_survivors)
        summaries[record] = f'{total} mutants: {total - survived} killed, {survived} survived'
        if summaries[record] + '.' not in (HERE / record).read_text():
            bad('mutation-counts', record, f'the suite has "{summaries[record]}"; run make mutation-records')
    specs = {'org': len(re.findall(r'^\(ert-deftest ', (HERE / 'check-org-tags.el').read_text(), re.M)),
             'incoming': len(re.findall(r'^\((?:ert-deftest|techo-in-crash-spec) ',
                                        (HERE / 'check-incoming-writes.el').read_text(), re.M)),
             'body': len(re.findall(r'^\(ert-deftest ', (HERE / 'check-body-contract.el').read_text(), re.M)),
             'identity': len(re.findall(r'^\(ert-deftest ', (HERE / 'check-identity.el').read_text(), re.M)),
             'local': len(re.findall(r'^\(ert-deftest ', (HERE / 'check-local-boundary.el').read_text(), re.M)),
             'shell': sum(len(re.findall(r'^\(ert-deftest ', (HERE.parent / 'test' / name).read_text(), re.M))
                          for name in SHELL_TESTS),
             'store': len(re.findall(r'^\(ert-deftest ', (HERE.parent / 'test' / 'techo-store-test.el').read_text(),
                                     re.M)),
             'queue': sum(len(re.findall(r'^\(ert-deftest ', (HERE.parent / 'test' / name).read_text(), re.M))
                          for name in QUEUE_TESTS)}
    tags = len(re.findall(r'^    def test_', (HERE / 'check-tag-nodes.py').read_text(), re.M))
    operations = len(re.findall(r'^    def test_', (HERE / 'check-operations-specs.py').read_text(), re.M))
    bulk = len(re.findall(r'^    def test_', (HERE / 'check-tag-bulk-specs.py').read_text(), re.M))
    incoming = len(re.findall(r'^    def test_', (HERE / 'check-feed-contract.py').read_text(), re.M))
    for path in records():
        if path.name in MUTATION_RECORDS:
            continue
        for line, text in units(path):
            where = f'{path.name}:{line}'
            linked = [record for record in MUTATION_RECORDS if record in text]
            for quoted in SUMMARY.findall(text.replace('*', '')):
                if len(linked) != 1:
                    bad('mutation-counts', where, f'"{quoted}" must sit beside a link to exactly one mutation record')
                elif quoted != summaries[linked[0]]:
                    bad('mutation-counts', where, f'"{quoted}", but {linked[0]} has "{summaries[linked[0]]}"')
            if re.search(r'\b\d+ (\w+ )?mutants\b(?!:)', text) and 'historical' not in text.lower():
                bad('mutation-counts', where,
                    'quote a mutant count as "N mutants: K killed, S survived", so it can be checked')
            for count, word in re.findall(r'(\d+) (?:([\w-]+) )?ERT specifications', text):
                # The word before "ERT" names the suite when it can; else the text around it does.
                named = word.lower() in ('body-contract', 'incoming', 'org-tag', 'identity', 'local-boundary',
                                         'shell', 'store', 'queue')
                context = word.lower() if named else (text + ' ' + path.name).lower()
                suite = ('body' if 'body-contract' in context else 'incoming' if 'incoming' in context
                         else 'org' if 'org-tag' in context else 'identity' if 'identity' in context
                         else 'local' if 'local-boundary' in context
                         else 'shell' if 'shell' in context
                         else 'store' if 'store' in context
                         else 'queue' if 'queue' in context
                         else None)
                if suite is None:
                    bad('mutation-counts', where, 'name the suite an ERT count belongs to')
                elif int(count) != specs[suite]:
                    bad('mutation-counts', where, f'{count} ERT specifications; the {suite} suite has {specs[suite]}')
            for count in re.findall(r'(\d+) named tag specifications', text):
                if int(count) != tags:
                    bad('mutation-counts', where, f'{count} named tag specifications; there are {tags}')
            for count in re.findall(r'(\d+) named operations specifications', text):
                if int(count) != operations:
                    bad('mutation-counts', where, f'{count} named operations specifications; there are {operations}')
            for count in re.findall(r'(\d+) named bulk specifications', text):
                if int(count) != bulk:
                    bad('mutation-counts', where, f'{count} named bulk specifications; there are {bulk}')
            for count in re.findall(r'(\d+) named incoming specifications', text):
                if int(count) != incoming:
                    bad('mutation-counts', where, f'{count} named incoming specifications; there are {incoming}')


TWINS = re.compile(r'^### Production twins\b.*$', re.M)
SPEC_NAME = re.compile(r'`(techo-[\w-]+)`')
# The 0i specs of the live-buffer cases (L9, L11, L14, S1 to S3, L3), slice M2c1's plan, section 1.
LIVE_BUFFER_CASES = frozenset((
    'techo-in-live-apply-keeps-the-view', 'techo-in-live-apply-is-no-undo-step',
    'techo-in-symlinked-buffer-defers-every-step', 'techo-in-hard-linked-buffer-defers',
    'techo-in-recovery-sees-a-stale-buffer-through-a-link', 'techo-in-apply-through-a-link-updates-the-linked-buffer',
    'techo-lb-buffers-are-found-under-any-name', 'techo-in-remote-buffer-is-not-looked-at',
    'techo-lb-buffers-unquote-names-and-skip-remote-ones', 'techo-in-buffer-of-a-moved-file-is-not-edited',
    'techo-in-buffer-under-a-quoted-name-is-found', 'techo-in-two-buffers-on-one-file-defer',
    'techo-in-recovery-checks-every-buffer-on-the-file', 'techo-in-persons-save-after-a-racing-sync-is-questioned',
    'techo-lb-write-returns-what-it-wrote', 'techo-in-failed-write-restores-the-buffer',
    'techo-lb-failed-write-restores-the-live-buffer', 'techo-in-live-apply-takes-no-lock-file',
    'techo-in-worker-write-runs-no-hook-and-no-timer', 'techo-lb-a-worker-write-is-never-reentered'))


def ert_names(directory):
    """The names the `ert-deftest` forms of DIRECTORY's .el files define."""
    return {name for path in sorted(directory.glob('*.el'))
            for name in re.findall(r'^\(ert-deftest ([\w-]+)', path.read_text(), re.M)}


def rule_live_buffer_twins(record=None):
    """Each 0i live-buffer case has a production twin, and both are real specs (slice M2c1).

    The "Production twins" table of local-boundary.md has a row per case:
    its 0i specs in the second column, its production specs in the fourth.
    Every case of LIVE_BUFFER_CASES is in it, and no other; a case must be
    an `ert-deftest` under .plans/, and a twin one under test/. A row with
    a blank case or twin cell, or with no spec named in one, fails, and so
    does a missing or empty table: it is not optional."""
    record = record or HERE / 'local-boundary.md'
    text = record.read_text()
    heading = TWINS.search(text)
    if not heading:
        bad('live-buffer-twins', record.name, 'no "### Production twins" table: each 0i live-buffer case '
            'names its production twin there (slice M2c1)')
        return
    prototype, production = ert_names(HERE), ert_names(HERE.parent / 'test')
    start = text.count('\n', 0, heading.start()) + 1
    rows, named = 0, set()
    for number, line in enumerate(text.splitlines()[start:], start + 1):
        if line.startswith('#'):
            break
        cells = [cell.strip() for cell in line.strip().strip('|').split('|')]
        if not line.startswith('|') or cells[0] == '#' or set(cells[0]) <= set('-: '):
            continue
        rows += 1
        where = f'{record.name}:{number}'
        for column, what in ((1, '0i case'), (3, 'production twin')):
            if len(cells) <= column or not cells[column]:
                bad('live-buffer-twins', where, f'row {cells[0]} has a blank {what} cell')
            elif not SPEC_NAME.findall(cells[column]):
                bad('live-buffer-twins', where, f'row {cells[0]} names no {what}')
        cases = SPEC_NAME.findall(cells[1]) if len(cells) > 1 else []
        twins = SPEC_NAME.findall(cells[3]) if len(cells) > 3 else []
        named.update(cases)
        for case in cases:
            if case not in prototype:
                bad('live-buffer-twins', where, f'{case} is no ert-deftest under .plans/')
            elif case not in LIVE_BUFFER_CASES:
                bad('live-buffer-twins', where, f'{case} is not one of the 0i live-buffer cases')
        for twin in twins:
            if twin not in production:
                bad('live-buffer-twins', where, f'{twin} is no ert-deftest under test/')
    if not rows:
        bad('live-buffer-twins', record.name, 'the "Production twins" table has no rows')
    for case in sorted(LIVE_BUFFER_CASES - named):
        bad('live-buffer-twins', record.name, f'the 0i case {case} has no row in the "Production twins" table')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--no-models', action='store_true')
    args = parser.parse_args()
    rule_slice_8_merged()
    rule_server_pin()
    rule_versions()
    rule_status_words()
    rule_status_agrees()
    rule_historical_models()
    rule_not_found_means_purged()
    rule_tag_changes_need_no_fetch()
    rule_mutation_counts()
    rule_no_invisible_characters()
    rule_live_buffer_twins()
    rule_figures(not args.no_models)
    for failure in failures:
        print(f'check-records: FAILED {failure}', file=sys.stderr)
    if failures:
        raise SystemExit(1)
    print('check-records: no record contradicts the pin, the container, the models, the mutation records '
          'or the live-buffer twins.')


if __name__ == '__main__':
    main()
