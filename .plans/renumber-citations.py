"""Renumber the records' line citations of the Techo server when the pin moves.

A record cites the server as `file:line` or `file:first-last`: `api.md:296`,
`node-routes.sls:106-128`, `src/techo/app.sls:78-81`. When the pin moves from
one server commit to another, each cited line is found again in the new
commit and the citation rewritten, but only where the text under it is
unchanged. A citation whose text changed, or whose range no longer holds
together, is printed and left as it is: a person reads the new text and
decides. So is one whose name fits two server files.

Read: the records in .plans (but progress.md, whose close-outs are history)
and the Emacs Lisp files. Not renumbered: a bare range that follows a
citation (`machine.sls:271-288`, `414-431`: the second), and a citation into
a submodule (vendor/circuit); a submodule that moved is named.

Without --apply nothing is written. The exit status is 1 when a citation
needs a person, 0 otherwise. Needs git and the server checkout, so it runs
on the host: make renumber-citations FROM=<commit>.

Run with Python 3.10+:
  python3 -B .plans/renumber-citations.py --from COMMIT [--to COMMIT] [--apply]
  python3 -B .plans/renumber-citations.py --self-test
"""

import argparse
import difflib
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile

from server_pin import SERVER_PIN

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent
# Where the server keeps what a record cites.
SERVER_DIRECTORIES = ('docs/', 'src/', 'tests/', 'scripts/')
HISTORY = {'progress.md'}
CITATION = re.compile(r'(?<![\w/.-])((?:[\w.-]+/)*[\w-]+\.(?:md|sls|sps)):(\d+)(?:-(\d+))?(?![\w-])')


def git(server, *arguments):
    return subprocess.run(['git', '-C', str(server), *arguments], capture_output=True,
                          text=True, check=True).stdout


def server_files(server, revision):
    return [name for name in git(server, 'ls-tree', '-r', '--name-only', revision).splitlines()
            if name.startswith(SERVER_DIRECTORIES)]


def line_map(server, old, new, name):
    """Return {old line: new line} for the lines of NAME that are unchanged."""
    before = git(server, 'show', f'{old}:{name}').splitlines()
    after = git(server, 'show', f'{new}:{name}').splitlines()
    lines = {}
    matcher = difflib.SequenceMatcher(None, before, after, autojunk=False)
    for tag, i1, i2, j1, _ in matcher.get_opcodes():
        if tag == 'equal':
            for k in range(i2 - i1):
                lines[i1 + k + 1] = j1 + k + 1
    return lines


def records(root):
    plans = root / '.plans'
    found = [p for p in sorted(plans.glob('*')) if p.suffix in ('.md', '.py', '.el')
             and p.name not in HISTORY and p.name != Path(__file__).name]
    return found + sorted(root.glob('*.el')) + sorted((root / 'test').glob('*.el'))


def renumber(root, server, old, new, apply, out=print):
    """Renumber ROOT's citations from OLD to NEW; return (moved, for a person)."""
    files = server_files(server, old)
    changed = set(git(server, 'diff', '--name-only', old, new).splitlines())
    own = {p.name for p in records(root)} | {p.name for p in (root / '.plans').glob('*.md')}
    maps = {}
    moved = asked = 0

    def resolve(cited):
        if '/' not in cited and cited in own:
            return []  # One of this repository's own files.
        return [name for name in files if name == cited or name.endswith('/' + cited)]

    for path in records(root):
        text = path.read_text()

        def replace(match):
            nonlocal moved, asked
            cited, first, last = match.group(1), int(match.group(2)), match.group(3)
            names = resolve(cited)
            if len(names) > 1 and changed.intersection(names):
                asked += 1
                out(f'AMBIGUOUS {path.name}: {match.group(0)} fits {", ".join(names)}')
                return match.group(0)
            if len(names) != 1 or names[0] not in changed:
                return match.group(0)
            name = names[0]
            if name not in maps:
                try:
                    maps[name] = line_map(server, old, new, name)
                except subprocess.CalledProcessError:
                    maps[name] = {}  # Gone at the new commit.
            lines = maps[name]
            end = int(last) if last else first
            if any(n not in lines for n in range(first, end + 1)) \
               or lines[end] - lines[first] != end - first:
                asked += 1
                out(f'CHANGED   {path.name}: {match.group(0)}: the text of {name} there '
                    f'is not as it was; read it at {new} and cite it by hand')
                return match.group(0)
            fresh = f'{cited}:{lines[first]}' + (f'-{lines[end]}' if last else '')
            if fresh != match.group(0):
                moved += 1
                out(f'moved     {path.name}: {match.group(0)} -> {fresh}')
            return fresh

        result = CITATION.sub(replace, text)
        if apply and result != text:
            path.write_text(result)
    for line in git(server, 'diff', '--submodule=short', old, new, '--', 'vendor').splitlines():
        if line.startswith('+Subproject commit'):
            out(f'NOTE      a submodule moved ({line[1:]}): citations into it are not renumbered')
    return moved, asked


def self_test():
    """The rules, on a server and a record made for the purpose."""
    with tempfile.TemporaryDirectory() as directory:
        server, root = Path(directory) / 'server', Path(directory) / 'client'
        (server / 'docs').mkdir(parents=True)
        (server / 'src' / 'a').mkdir(parents=True)
        (server / 'src' / 'b').mkdir(parents=True)
        (root / '.plans').mkdir(parents=True)
        (root / 'test').mkdir()
        environment = dict(os.environ, GIT_AUTHOR_NAME='t', GIT_AUTHOR_EMAIL='t@example.invalid',
                           GIT_COMMITTER_NAME='t', GIT_COMMITTER_EMAIL='t@example.invalid')

        def commit(message):
            subprocess.run(['git', '-C', str(server), 'add', '-A'], check=True, env=environment)
            subprocess.run(['git', '-C', str(server), 'commit', '-q', '-m', message],
                           check=True, env=environment)
            return git(server, 'rev-parse', 'HEAD').strip()

        subprocess.run(['git', 'init', '-q', str(server)], check=True)
        guide = server / 'docs' / 'api.md'
        guide.write_text('one\ntwo\nthree\nfour\nfive\n')
        (server / 'src' / 'a' / 'same.sls').write_text('x\ny\n')
        (server / 'src' / 'b' / 'same.sls').write_text('x\ny\n')
        (server / 'docs' / 'notes.md').write_text('n\n')
        (server / 'docs' / 'gap.md').write_text('a\nb\n')
        old = commit('old')
        guide.write_text('zero\none\ntwo\nTHREE\nfour\nfive\n')
        (server / 'src' / 'a' / 'same.sls').write_text('w\nx\ny\n')
        (server / 'docs' / 'notes.md').write_text('m\nn\n')
        # Both lines kept, a line put between them: the range is not whole.
        (server / 'docs' / 'gap.md').write_text('a\nX\nb\n')
        new = commit('new')
        record = root / '.plans' / 'record.md'
        (root / '.plans' / 'notes.md').write_text('ours\n')
        before = ('`api.md:1` `api.md:1-2` `docs/api.md:4-5` `api.md:3` `api.md:2-4` '
                  '`same.sls:1` `notes.md:1` `sapi.md:1` `other.sls:9` `gap.md:1-2`\n')
        record.write_text(before)
        history = root / '.plans' / 'progress.md'
        history.write_text('`api.md:1`\n')

        said = []
        assert renumber(root, server, old, new, False, said.append) == (3, 4), said
        assert record.read_text() == before, 'a dry run wrote'
        assert renumber(root, server, old, new, True, said.append) == (3, 4)
        after = record.read_text()
        assert after == ('`api.md:2` `api.md:2-3` `docs/api.md:5-6` `api.md:3` `api.md:2-4` '
                         '`same.sls:1` `notes.md:1` `sapi.md:1` `other.sls:9` `gap.md:1-2`\n'), after
        assert history.read_text() == '`api.md:1`\n', 'history was renumbered'
        assert sum(line.startswith('CHANGED') for line in said) == 6, said
        assert sum(line.startswith('AMBIGUOUS') for line in said) == 2, said
        # Again from the new commit to itself: nothing moves.
        assert renumber(root, server, new, new, True, said.append) == (0, 0)
    print('renumber-citations: the self-test passed')


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument('--from', dest='old', help='the commit the citations are at now')
    parser.add_argument('--to', dest='new', default=SERVER_PIN, help='default: the pin')
    parser.add_argument('--server', type=Path,
                        default=Path(os.environ.get('TECHO_SERVER') or ROOT.parent / 'techo'))
    parser.add_argument('--apply', action='store_true', help='write the records')
    parser.add_argument('--self-test', action='store_true')
    arguments = parser.parse_args()
    if arguments.self_test:
        self_test()
        return 0
    if not arguments.old:
        parser.error('--from COMMIT is needed: the commit the citations are at now')
    moved, asked = renumber(ROOT, arguments.server, arguments.old, arguments.new, arguments.apply)
    print(f'renumber-citations: {moved} citations {"renumbered" if arguments.apply else "would move"} '
          f'from {arguments.old[:7]} to {arguments.new[:7]}; {asked} need a person'
          + ('' if arguments.apply else '; nothing written (APPLY=1 writes)'))
    return 1 if asked else 0


if __name__ == '__main__':
    sys.exit(main())
