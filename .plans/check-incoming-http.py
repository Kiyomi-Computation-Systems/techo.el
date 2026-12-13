"""Exercise incoming persistence with a real, isolated Techo HTTP server."""

import argparse
import io
import json
import os
from pathlib import Path, PurePosixPath
import re
import secrets
import selectors
import shutil
import subprocess
import sys
import tarfile
import tempfile
import time
import urllib.error
import urllib.request

from server_pin import SERVER_PIN

HERE = Path(__file__).resolve().parent
NODE_ID = '019ae000-0000-7000-8000-000000000003'


def snapshot(server, revision, destination):
    archive = subprocess.run(['git', '-C', str(server), 'archive', revision], check=True, capture_output=True).stdout
    with tarfile.open(fileobj=io.BytesIO(archive)) as tree:
        for member in tree:
            path = PurePosixPath(member.name)
            if path.is_absolute() or '..' in path.parts:
                raise RuntimeError('Archive contains a path outside its root')
            if member.isfile() and (member.name == 'techo.sps' or member.name.startswith('src/')):
                target = destination / member.name
                target.parent.mkdir(parents=True, exist_ok=True)
                target.write_bytes(tree.extractfile(member).read())


def listening(process):
    lines = []
    deadline = time.monotonic() + 20
    with selectors.DefaultSelector() as ready:
        ready.register(process.stdout, selectors.EVENT_READ)
        while time.monotonic() < deadline:
            if not ready.select(timeout=min(1, max(0, deadline - time.monotonic()))):
                continue
            line = process.stdout.readline()
            if not line:
                break
            lines.append(line)
            match = re.search(r'listening\s+127\.0\.0\.1[ :]+(\d+)', line)
            if match:
                return int(match.group(1))
    raise RuntimeError('Techo did not announce its loopback port:\n' + ''.join(lines))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--server', type=Path, default=Path(os.environ.get('TECHO_SERVER') or HERE.parent.parent / 'techo'))
    parser.add_argument('--revision', default=SERVER_PIN)
    parser.add_argument('--report', type=Path)
    args = parser.parse_args()
    server = args.server.resolve()
    revision = subprocess.run(['git', '-C', str(server), 'rev-parse', args.revision],
                              check=True, capture_output=True, text=True).stdout.strip()
    chez = shutil.which('chez') or shutil.which('scheme')
    if not chez or not shutil.which('emacs'):
        raise SystemExit('This probe requires Chez and Emacs, with Techo dependencies already present.')
    paths = subprocess.run(['make', '-s', 'libdirs'], cwd=server, check=True,
                           capture_output=True, text=True).stdout.strip().split(':')
    with tempfile.TemporaryDirectory(prefix='techo-incoming-http-') as temp:
        directory = Path(temp)
        source = directory / 'server-source'
        snapshot(server, revision, source)
        libdirs = ':'.join(str(source / 'src') if p == 'src' else str(server / p) for p in paths)
        env = dict(os.environ, TECHO_DB_PATH=str(directory / 'server.db'),
                   CHEZ_HTTP_HOST='127.0.0.1', CHEZ_HTTP_PORT='0')
        if sys.platform == 'darwin':
            for variable, path in (('CHEZ_SQLITE3_LIBRARY', '/opt/homebrew/opt/sqlite/lib/libsqlite3.dylib'),
                                   ('CHEZ_SODIUM_LIBRARY', '/opt/homebrew/opt/libsodium/lib/libsodium.dylib')):
                if variable not in env and Path(path).is_file():
                    env[variable] = path
        command = [chez, '--libdirs', libdirs, '--program', str(source / 'techo.sps')]
        subprocess.run(command + ['migrate'], cwd=source, env=env, check=True, capture_output=True, timeout=40)
        password = secrets.token_urlsafe(24)
        subprocess.run(command + ['user', 'add', '--username', 'incoming-probe', '--email', 'incoming@example.invalid'],
                       cwd=source, env=env, input=password + '\n', text=True, check=True, capture_output=True, timeout=40)
        process = subprocess.Popen(command + ['serve'], cwd=source, env=env, text=True,
                                   stdout=subprocess.PIPE, stderr=subprocess.STDOUT, bufsize=1)
        try:
            port = listening(process)
            client = urllib.request.build_opener(urllib.request.ProxyHandler({}))

            def request(method, path, expected, data=None, key=None, extra=None):
                headers = {'Content-Type': 'application/json'}
                if key:
                    headers['Authorization'] = 'Bearer ' + key
                if extra:
                    headers.update(extra)
                req = urllib.request.Request(f'http://127.0.0.1:{port}{path}',
                                             data=json.dumps(data).encode() if data is not None else None,
                                             headers=headers, method=method)
                try:
                    response = client.open(req, timeout=15)
                except urllib.error.HTTPError as error:
                    response = error
                with response:
                    status, body = response.code, response.read()
                if status != expected:
                    raise RuntimeError(f'{method} {path}: expected HTTP {expected}, received {status}')
                return json.loads(body) if body else None

            login = request('POST', '/v1/login', 201,
                            {'email': 'incoming@example.invalid', 'password': password, 'name': 'probe'})
            key = login['key']
            request('PUT', '/v1/nodes/' + NODE_ID, 201,
                    {'kind': 'note', 'title': 'Incoming fixture', 'body': '* Details\nNote prose.\n',
                     'content_type': 'text/org', 'props': {}, 'tags': ['work']}, key, {'If-None-Match': '*'})
            before = request('GET', '/v1/nodes/' + NODE_ID, 200, key=key)
            renamed = request('POST', '/v1/tags/rename', 200, {'from': 'work', 'to': 'office'}, key)
            after = request('GET', '/v1/nodes/' + NODE_ID, 200, key=key)
            request('GET', f'/v1/nodes/{NODE_ID}/revisions/{after["revision"]}', 404, key=key)
            same_fields = ('id', 'kind', 'title', 'body', 'content_type', 'props', 'parent', 'state', 'created')
            if (renamed != {'renamed': 1, 'left': 0} or before['tags'] != ['work'] or after['tags'] != ['office']
                    or before['revision'] != 1 or after['revision'] != 2
                    or any(before[field] != after[field] for field in same_fields)):
                raise RuntimeError('Live fixture did not produce precisely a tag-only revision')
            for name, value in (('before', before), ('after', after)):
                (directory / f'{name}.json').write_text(json.dumps(value, ensure_ascii=False))
            form = f'(techo-in-http-case {json.dumps(str(directory / "before.json"))} {json.dumps(str(directory / "after.json"))})'
            applied = subprocess.run(['emacs', '-Q', '--batch', '-l', str(HERE / 'incoming-write.el'), '--eval', form],
                                     check=True, capture_output=True, text=True, timeout=30)
            output = next((line.removeprefix('INCOMING_HTTP_RESULT ') for line in applied.stdout.splitlines()
                           if line.startswith('INCOMING_HTTP_RESULT ')), None)
            if output is None or json.loads(output) != {'status': 'confirmed', 'revision': 2, 'tags': ['office']}:
                raise RuntimeError('Emacs did not confirm the fetched target and recovered acknowledgment')
            report = {'server_revision': revision, 'source': 'temporary git archive snapshot',
                      'base_revision': 1, 'target_revision': 2, 'tags': ['office'],
                      'historical_target_status': 404, 'body_unchanged': True,
                      'file_saved_crash_recovered': True, 'full_wire_base_retained': True,
                      'feed': 'not exercised; current-node GET supplies the observation'}
        finally:
            if process.poll() is None:
                process.terminate()
            try:
                process.communicate(timeout=20)
            except subprocess.TimeoutExpired:
                process.kill()
                process.communicate(timeout=5)
        if args.report:
            args.report.write_text(json.dumps(report, indent=2) + '\n')
        print(json.dumps(report, indent=2))


if __name__ == '__main__':
    main()
