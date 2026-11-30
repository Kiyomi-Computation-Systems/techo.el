"""Probe the candidate against Techo's actual library; report Unicode drift."""

import argparse
import hashlib
import io
import json
from pathlib import Path
import random
import shutil
import subprocess
import tarfile
import tempfile
import unicodedata

from server_pin import SERVER_PIN

HERE = Path(__file__).resolve().parent


def snapshot(server, revision, destination):
    """Extract src/ as committed at REVISION, so an edited checkout cannot leak in."""
    archive = subprocess.run(['git', '-C', str(server), 'archive', revision, 'src'],
                             check=True, capture_output=True).stdout
    with tarfile.open(fileobj=io.BytesIO(archive)) as tree:
        for member in tree:
            if member.isfile() and member.name.startswith('src/') and '..' not in member.name.split('/'):
                target = destination / member.name
                target.parent.mkdir(parents=True, exist_ok=True)
                target.write_bytes(tree.extractfile(member).read())


def corpus():
    values = ['Work Space', ' work  space ', 'ＷＯＲＫ', 'a––b', 'Straße', 'STRASSE',
              'ΟΣ', 'ΟΣΑ', 'İ', 'I\u0307', 'e\u0301', '日本', '❤', '❤️',
              '', ' ', '\t', 'a\nb', '\u0301', 'कः', 'c++', 'a:b', 'ﷺ' * 4]
    values += [chr(n) for n in range(128)]
    values += [chr(a) + chr(b) for a in range(128) for b in range(128)]
    values += ['A' + chr(n) + ' B' for n in range(128)]
    values += ['x' * n for n in (64, 65, 256, 257)]
    values += [' ' * n + 'work' for n in (252, 253)]
    ranges = [(0xad, 0xad), (0x34f, 0x34f), (0x61c, 0x61c), (0x115f, 0x1160),
              (0x17b4, 0x17b5), (0x180b, 0x180f), (0x2000, 0x2015),
              (0x2028, 0x202e), (0x2060, 0x206f), (0x2800, 0x2800),
              (0x3164, 0x3164), (0xfe00, 0xfe0f), (0xfeff, 0xfeff),
              (0xffa0, 0xffa0), (0xfff0, 0xfffb), (0x13430, 0x1343f),
              (0x16fe4, 0x16fe4), (0x1bca0, 0x1bca3), (0x1d159, 0x1d159),
              (0x1d173, 0x1d17a), (0xe0000, 0xe0fff), (0xe000, 0xf8ff)]
    for start, end in ranges:
        for n in {start - 1, start, end, end + 1}:
            values += [chr(n), 'a' + chr(n) + 'b']
    # All scalar categories are scanned using the generator's own Unicode tables.
    for n in range(0x110000):
        if 0xd800 <= n <= 0xdfff:
            continue
        c = chr(n)
        if unicodedata.category(c) in ('Lu', 'Lt', 'Mn', 'Mc', 'Me'):
            values += [c, 'A' + c, c + '\u0301']
    # Include newer Unicode blocks regardless of the generator's category tables.
    values += [chr(n) for start, end in ((0x1c80, 0x1cff), (0x1e000, 0x1e0ff),
               (0x1cc00, 0x1ceff), (0x11b00, 0x11bff), (0x1fa00, 0x1faff))
               for n in range(start, end + 1)]
    rng = random.Random(20261128)
    alphabet = ['a', 'B', 'Σ', 'I', 'İ', '\u0301', '\u0307', '\u0323',
                ' ', '\u1680', '—', '日', '\u200d', '\ufe0f']
    values += [''.join(rng.choices(alphabet, k=rng.randrange(1, 13))) for _ in range(2000)]
    return [s for s in dict.fromkeys(values) if not any(0xd800 <= ord(c) <= 0xdfff for c in s)]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--server', type=Path, default=HERE.parent.parent / 'techo')
    parser.add_argument('--revision', default=SERVER_PIN)
    parser.add_argument('--report', type=Path)
    args = parser.parse_args()
    server = args.server.resolve()
    revision = subprocess.run(['git', '-C', str(server), 'rev-parse', args.revision],
                              check=True, capture_output=True, text=True).stdout.strip()
    chez = shutil.which('chez') or shutil.which('scheme')
    emacs = shutil.which('emacs')
    if not chez or not emacs:
        raise SystemExit('Chez and Emacs are required for this probe.')
    values = corpus()
    with tempfile.TemporaryDirectory(prefix='techo-tag-normalization-') as temp:
        directory = Path(temp)
        source = directory / 'server-source'
        snapshot(server, revision, source)
        pins = {name: hashlib.sha256((source / name).read_bytes()).hexdigest()
                for name in ('src/techo/tags.sls', 'src/techo/chars.sls')}
        input_path = directory / 'input.json'
        input_path.write_text(json.dumps(values, ensure_ascii=True))
        libdirs = ':'.join([str(source / 'src')] + [str(server / p) for p in
                           ('vendor/akku-trees/jsonparse/src', 'vendor/akku-trees/byte-machine/src')])
        subprocess.run([chez, '--libdirs', libdirs, '--program', str(HERE / 'tag-oracle.sps'),
                        str(input_path), str(directory / 'chez.json')], check=True, timeout=60)
        expression = f'(techo-tag-normalization-batch {json.dumps(str(input_path))} {json.dumps(str(directory / "emacs.json"))})'
        subprocess.run([emacs, '-Q', '--batch', '-l', str(HERE / 'tag-normalize.el'),
                        '--eval', expression], check=True, timeout=60)
        oracle = json.loads((directory / 'chez.json').read_text())
        candidate = json.loads((directory / 'emacs.json').read_text())
    if any(len(rows) != len(values) for rows in (oracle['results'], candidate['results'], candidate['safe_results'])):
        raise SystemExit('Oracle or candidate lost corpus rows.')
    # Independent known outputs hold both the invocation and direction of comparison.
    for sent, expected in [('Work Space', ['ok', 'work-space']), ('ＷＯＲＫ', ['ok', 'work']),
                           ('c++', ['ok', 'c++']), ('\t', ['invalid', ''])]:
        if oracle['results'][values.index(sent)] != expected:
            raise SystemExit(f'The actual server oracle disagrees with its pinned fixture: {sent!r}')
    differences = [(s, a, b) for s, a, b in zip(values, oracle['results'], candidate['results']) if a != b]
    ascii_differences = [row for row in differences if row[0].isascii()]
    safe_ascii_differences = [(s, a, b) for s, a, b in zip(values, oracle['results'], candidate['safe_results'])
                              if s.isascii() and a != b]
    unsafe_claims = [(s, b) for s, b in zip(values, candidate['safe_results'])
                     if not s.isascii() and b != ['unverified', '']]
    kinds = {}
    for _, a, b in differences:
        key = f'{a[0]} -> {b[0]}'
        kinds[key] = kinds.get(key, 0) + 1
    summary = {'server_revision': revision, 'rows': len(values), 'generator_unicode': unicodedata.unidata_version,
               'corpus_sha256': hashlib.sha256(json.dumps(values, ensure_ascii=True).encode()).hexdigest(),
               'server_runtime': oracle['runtime'], 'emacs_runtime': candidate['runtime'],
               'candidate_sha256': hashlib.sha256((HERE / 'tag-normalize.el').read_bytes()).hexdigest(),
               'source_sha256': pins, 'ascii_mismatches': len(ascii_differences),
               'ascii_rows': sum(s.isascii() for s in values),
               'safe_ascii_mismatches': len(safe_ascii_differences),
               'unsafe_nonascii_claims': len(unsafe_claims),
               'unicode_mismatches': len(differences), 'mismatch_kinds': kinds,
               'examples': differences[:30],
               'different_spellings': [row for row in differences if row[1][0] == row[2][0] == 'ok'][:10]}
    if args.report:
        args.report.write_text(json.dumps(summary, ensure_ascii=True, indent=2) + '\n')
    print(json.dumps({k: v for k, v in summary.items() if k not in ('examples', 'different_spellings')}, indent=2))
    if ascii_differences or safe_ascii_differences or unsafe_claims:
        raise SystemExit('ASCII preview disagrees with the actual server; do not enable it.')


if __name__ == '__main__':
    main()
