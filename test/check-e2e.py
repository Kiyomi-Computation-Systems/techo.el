"""One Note, end to end, against a real and disposable Techo server (host).

Starts the server at the pin in .plans/server_pin.py from a `git archive`
snapshot in a temporary directory (the sibling checkout is only read), with a
temporary database and account on a loopback port, and a small proxy in
front of it that measures each request and renames one feed item's `op` to a
word no guide lists. Then runs Emacs in batch through test/techo-e2e.el, once
per transport (url.el, and curl when it is installed), and fails loudly.
The server stops, and the temporary directory goes, even on a failure.

The proxy also answers the round trip's own control requests, under
`/__e2e/`, never forwarded (slice M1r3, the restore mark): `backup` runs
`techo backup` while the server serves; `restore` stops the server, runs a
real `techo restore` from such a backup and starts the server again on the
same port, holding every request meanwhile; `strip` makes the proxy drop
`Techo-Mark` from every answer on one route, as a proxy that drops custom
headers would; `fail` (slice M1r4) answers the next `count` requests (1 by
default) on a path prefix, of one method or any, with a `status` of the
proxy's own (503 by default), unforwarded, and a `Retry-After` of
`retry_after` seconds when given (slice M2c2); the prefix `/` is every
route.

    scripts/server-env python3 -B test/check-e2e.py [--transport url|curl|both]
                                                    [--report PATH] [--script FILE] [--kills]
                                                    [--trip 0k|trash|both]

--script runs FILE, an Emacs Lisp file, instead of the round trip, with the
same environment: for reproducing what a transport does.

--kills runs the kill sweep instead (slice M1a, `make check-e2e-kills`): for
k = 1, 2, ..., a fresh account and directory; Emacs runs slice 0k's round trip
and kills itself with SIGKILL right after its k-th kill point (advice
test/techo-e2e.el installs): a commit that writes, or a worker's write of a
Note file (slice M1c1), which comes just before its acknowledgement's commit;
a second Emacs on the same store, files and key finishes it and checks the
end. It stops at the first k past the run's points, prints how many kill
points ran, and fails on none. A second trip (slice M2d1,
TECHO_E2E_KILL_TRIP=trash) takes one Note through a trash, an untrash, and a
trash and delete, its file moved each time; a move is a kill point too. Each
trip runs for each transport, and its wall time is printed.
"""

import argparse
import http.client
import http.server
import importlib.util
import io
import json
import os
from pathlib import Path, PurePosixPath
import secrets
import shutil
import subprocess
import sys
import tarfile
import tempfile
import threading
import time

ROOT = Path(__file__).resolve().parent.parent
PLANS = ROOT / '.plans'
sys.path.insert(0, str(PLANS))
from server_pin import SERVER_PIN  # noqa: E402

# A request ID the round trip's "other device" puts on one write; the proxy
# renames the op of that write's feed item, since no real server sends an
# op the guide does not list. The client takes it as "this node changed".
CANARY = '0c0c0c0c-0000-4000-8000-00000000000f'
UNKNOWN_OP = 'frobnicate'


def probe_helpers():
    """`snapshot` and `listening` from the existing HTTP probe, reused."""
    spec = importlib.util.spec_from_file_location('check_incoming_http', PLANS / 'check-incoming-http.py')
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module.snapshot, module.listening


def libraries(server, revision, source):
    """The server's library path at REVISION, built from the pin where git has it.

    The path is the pin's Makefile's `libdirs`. `src` is the snapshot's;
    each vendored git submodule is archived at the commit the pin records
    into the snapshot; `tests` is not needed to serve. The rest, the
    fetched trees under vendor/akku-trees and vendor/akku and the built
    libraries under build/, are not in git (`make deps` fetches them by the
    lock's SHA-256 and builds them), so they come from the live checkout."""
    makefile = subprocess.run(['git', '-C', str(server), 'show', f'{revision}:Makefile'],
                              check=True, capture_output=True).stdout
    paths = subprocess.run(['make', '-s', '-f', '-', 'libdirs'], cwd=server, input=makefile,
                           check=True, capture_output=True).stdout.decode().strip().split(':')
    tree = subprocess.run(['git', '-C', str(server), 'ls-tree', revision, 'vendor/'],
                          check=True, capture_output=True, text=True).stdout
    submodules = {line.split()[3]: line.split()[2] for line in tree.splitlines()
                  if line.split()[1] == 'commit'}
    out = []
    for path in paths:
        top = '/'.join(path.split('/')[:2])
        if path == 'src':
            out.append(str(source / 'src'))
        elif path == 'tests':
            continue
        elif top in submodules:
            target = source / top
            if not target.exists():
                archive = subprocess.run(['git', '-C', str(server / top), 'archive', submodules[top]],
                                         check=True, capture_output=True).stdout
                with tarfile.open(fileobj=io.BytesIO(archive)) as members:
                    for member in members:
                        name = PurePosixPath(member.name)
                        if name.is_absolute() or '..' in name.parts:
                            raise RuntimeError('Archive contains a path outside its root')
                        if member.isfile():
                            (target / member.name).parent.mkdir(parents=True, exist_ok=True)
                            (target / member.name).write_bytes(members.extractfile(member).read())
            out.append(str(source / path))
        else:
            out.append(str(server / path))
    return ':'.join(out)


class Server:
    """A Techo server at REVISION of the checkout SERVER, in DIRECTORY."""

    def __init__(self, server, revision, directory):
        self.server, self.revision, self.directory = server, revision, directory
        self.process = None

    def __enter__(self):
        snapshot, self.listening = probe_helpers()
        chez = shutil.which('chez') or shutil.which('scheme')
        if not chez:
            raise SystemExit('check-e2e: no Chez on PATH; run it through scripts/server-env')
        source = self.directory / 'server-source'
        snapshot(self.server, self.revision, source)
        libdirs = libraries(self.server, self.revision, source)
        self.env = dict(os.environ, TECHO_DB_PATH=str(self.directory / 'server.db'),
                        CHEZ_HTTP_HOST='127.0.0.1', CHEZ_HTTP_PORT='0')
        self.source = source
        self.command = [chez, '--libdirs', libdirs, '--program', str(source / 'techo.sps')]
        self.run('migrate')
        self.email = 'one-note@example.invalid'
        self.password = secrets.token_urlsafe(24)
        subprocess.run(self.command + ['user', 'add', '--username', 'one-note', '--email', self.email],
                       cwd=source, env=self.env, input=self.password + '\n', text=True, check=True,
                       capture_output=True, timeout=60)
        self.start(0)
        return self

    def start(self, port):
        """Serve on PORT (0: any free one), and note the port it took."""
        env = dict(self.env, CHEZ_HTTP_PORT=str(port))
        self.process = subprocess.Popen(self.command + ['serve'], cwd=self.source, env=env, text=True,
                                        stdout=subprocess.PIPE, stderr=subprocess.STDOUT, bufsize=1)
        try:
            self.port = self.listening(self.process)
        except BaseException:
            self.stop()
            raise
        # Keep reading what the server prints, or a full pipe stops it.
        process = self.process
        threading.Thread(target=lambda: process.stdout.read(), daemon=True).start()

    def run(self, *args):
        """Run one `techo` command on the database; return what it printed. Fail if it fails."""
        done = subprocess.run(self.command + list(args), cwd=self.source, env=self.env, text=True,
                              capture_output=True, timeout=120)
        if done.returncode != 0:
            raise RuntimeError(f'techo {args[0]} exited {done.returncode}: {done.stdout}{done.stderr}')
        return done.stdout + done.stderr

    def backup(self, name):
        """`techo backup` to NAME in the run's directory, while the server serves."""
        return self.run('backup', str(self.directory / f'{name}.db'))

    def restore(self, name):
        """Stop the server, `techo restore` the backup NAME, and serve again on the same port."""
        port = self.port
        self.stop()
        said = self.run('restore', str(self.directory / f'{name}.db'))
        self.start(port)
        return said

    def stop(self):
        if self.process and self.process.poll() is None:
            self.process.terminate()
            try:
                self.process.wait(timeout=20)
            except subprocess.TimeoutExpired:
                self.process.kill()
                self.process.wait(timeout=5)

    def __exit__(self, *_):
        self.stop()


class Proxy(http.server.ThreadingHTTPServer):
    """Forwards to the server on PORT; records each request's size, never its headers' values."""

    daemon_threads = True

    def __init__(self, port, techo=None):
        self.upstream = port
        self.techo = techo          # the Server, for the round trip's control requests
        self.strip = None           # a route whose answers lose their Techo-Mark
        self.fail = None            # the next requests to fail: method (None: any), prefix, count, status,
                                    # retry_after (None: no header)
        self.ready = threading.Event()
        self.ready.set()            # cleared while a restore stops the server
        self.log = []
        self.lock = threading.Lock()
        super().__init__(('127.0.0.1', 0), ProxyHandler)


class ProxyHandler(http.server.BaseHTTPRequestHandler):
    protocol_version = 'HTTP/1.1'

    def control(self, body):
        """The round trip's own requests under /__e2e/: backup, restore, strip."""
        what = self.path.removeprefix('/__e2e/')
        args = json.loads(body or b'{}')
        status, said = 200, ''
        try:
            if what == 'backup':
                said = self.server.techo.backup(args['name'])
            elif what == 'restore':
                self.server.ready.clear()
                try:
                    said = self.server.techo.restore(args['name'])
                    self.server.upstream = self.server.techo.port
                finally:
                    self.server.ready.set()
            elif what == 'strip':
                self.server.strip = args.get('route')
            elif what == 'fail':
                self.server.fail = {'method': args.get('method'), 'prefix': args['prefix'],
                                    'count': int(args.get('count', 1)), 'status': int(args.get('status', 503)),
                                    'retry_after': args.get('retry_after')}
            else:
                status, said = 404, f'no control {what}'
        except Exception as problem:    # the round trip names it; the harness goes on
            status, said = 500, str(problem)
        data = json.dumps({'said': said}).encode()
        self.wfile.write(f'HTTP/1.1 {status} E2E\r\nContent-Type: application/json\r\n'
                         f'Content-Length: {len(data)}\r\n\r\n'.encode('latin-1') + data)
        self.wfile.flush()

    def forward(self):
        length = int(self.headers.get('Content-Length') or 0)
        body = self.rfile.read(length) if length else b''
        if self.path.startswith('/__e2e/'):
            self.control(body)
            return
        self.server.ready.wait(timeout=120)
        head = len(self.requestline) + 2 + len(bytes(self.headers))
        with self.server.lock:
            fail = self.server.fail
            if not (fail and fail['method'] in (None, self.command) and self.path.startswith(fail['prefix'])):
                fail = None
            elif fail['count'] <= 1:
                self.server.fail = None
            else:
                self.server.fail = dict(fail, count=fail['count'] - 1)
        if fail:
            status = fail['status']
            code = {429: 'rate_limited', 500: 'internal', 503: 'unavailable', 504: 'timeout'}.get(status, 'error')
            data = json.dumps({'code': code, 'detail': 'the e2e proxy failed this request'}).encode()
            with self.server.lock:
                self.server.log.append({'method': self.command, 'path': self.path.split('?')[0],
                                        'head_bytes': head, 'body_bytes': len(body), 'status': status,
                                        'answer_bytes': len(data),
                                        'agent': (self.headers.get('User-Agent') or '').split('/')[0],
                                        'header_names': sorted(k.lower() for k in self.headers.keys())})
            wait = '' if fail['retry_after'] is None else f"Retry-After: {fail['retry_after']}\r\n"
            self.wfile.write(f'HTTP/1.1 {status} {http.HTTPStatus(status).phrase}\r\n'
                             f'Content-Type: application/json\r\n{wait}'
                             f'Content-Length: {len(data)}\r\n\r\n'.encode('latin-1') + data)
            self.wfile.flush()
            return
        connection = http.client.HTTPConnection('127.0.0.1', self.server.upstream, timeout=60)
        headers = {k: v for k, v in self.headers.items() if k.lower() not in ('host', 'connection')}
        connection.request(self.command, self.path, body=body or None, headers=headers)
        answer = connection.getresponse()
        data = answer.read()
        if self.path.startswith('/v1/changes?') and answer.status == 200:
            page = json.loads(data)
            renamed = False
            for item in page.get('items', []):
                if item.get('request') == CANARY:
                    item['op'] = UNKNOWN_OP
                    renamed = True
            if renamed:
                data = json.dumps(page, ensure_ascii=False, separators=(',', ':')).encode()
        with self.server.lock:
            self.server.log.append({'method': self.command, 'path': self.path.split('?')[0],
                                    'head_bytes': head, 'body_bytes': len(body),
                                    'status': answer.status, 'answer_bytes': len(data),
                                    'agent': (self.headers.get('User-Agent') or '').split('/')[0],
                                    'header_names': sorted(k.lower() for k in self.headers.keys())})
        # One write for the whole answer: two (headers, then body) make a
        # client on a reused connection wait for a delayed ACK, about 40 ms,
        # which is the proxy's cost, not the transport's.
        dropped = ('content-length', 'connection', 'transfer-encoding', 'date', 'server')
        if self.server.strip and self.path.split('?')[0] == self.server.strip:
            dropped += ('techo-mark',)
        lines = [f'HTTP/1.1 {answer.status} {answer.reason}']
        lines += [f'{key}: {value}' for key, value in answer.getheaders()
                  if key.lower() not in dropped]
        lines += [f'Content-Length: {len(data)}', '', '']
        self.wfile.write('\r\n'.join(lines).encode('latin-1') + data)
        self.wfile.flush()
        connection.close()

    do_GET = do_PUT = do_POST = do_DELETE = forward

    def log_message(self, *_):
        pass


def run_emacs(script, function, env, timeout):
    """Run Emacs in batch on SCRIPT's FUNCTION; return (exit code, output)."""
    argv = [os.environ.get('EMACS', 'emacs'), '-Q', '--batch', '-L', str(ROOT), '-l', str(script)]
    if function:
        argv += ['-f', function]
    try:
        done = subprocess.run(argv, env=env, capture_output=True, text=True, timeout=timeout,
                              stdin=subprocess.DEVNULL)
    except subprocess.TimeoutExpired as hung:
        raise AssertionError(f'Emacs did not finish in {timeout} seconds') from hung
    return done.returncode, done.stdout + done.stderr


def one_run(server_dir, transport, script, revision):
    """The round trip (or SCRIPT) with one TRANSPORT; return its result."""
    with tempfile.TemporaryDirectory(prefix='techo-e2e-') as temp:
        directory = Path(temp)
        with Server(server_dir, revision, directory) as server:
            proxy = Proxy(server.port, server)
            thread = threading.Thread(target=proxy.serve_forever, daemon=True)
            thread.start()
            try:
                home = directory / 'home'
                home.mkdir()
                # A hostile ~/.curlrc: curl must not read it (`-q`).
                (home / '.curlrc').write_text('proxy = "http://127.0.0.1:9"\n'
                                              'header = "X-Curlrc: read"\n')
                secret = directory / 'password'
                secret.write_text(server.password)
                secret.chmod(0o600)
                env = {k: v for k, v in os.environ.items() if 'proxy' not in k.lower()}
                env.update(HOME=str(home), TECHO_E2E_URL=f'http://127.0.0.1:{proxy.server_address[1]}',
                           TECHO_E2E_DIRECT=f'http://127.0.0.1:{server.port}',
                           TECHO_E2E_EMAIL=server.email, TECHO_E2E_PASSWORD_FILE=str(secret),
                           TECHO_E2E_DIR=str(directory), TECHO_E2E_TRANSPORT=transport,
                           TECHO_E2E_CANARY=CANARY, TECHO_E2E_UNKNOWN_OP=UNKNOWN_OP)
                code, output = run_emacs(script or ROOT / 'test' / 'techo-e2e.el',
                                         None if script else 'techo-e2e-batch', env, 900)
                authinfo = directory / 'authinfo'
                keys = [word for word in (authinfo.read_text().split() if authinfo.exists() else [])
                        if word.startswith('techo_')]
            finally:
                proxy.shutdown()
                proxy.server_close()
    if script:
        print(output)
        print('proxy: ' + json.dumps([(r['method'], r['path'], r['status'], r['header_names']) for r in proxy.log]))
        return {'exit': code}
    tail = '\n'.join(output.splitlines()[-40:])
    assert server.password not in output, f'{transport}: the password is in the output'
    assert keys, f'{transport}: no key was stored in auth-source\n{tail}'
    for key in keys:
        assert key not in output, f'{transport}: a key is in the output'
    assert not any('x-curlrc' in r['header_names'] for r in proxy.log), f'{transport}: ~/.curlrc was read'
    lines = [line for line in output.splitlines() if line.startswith('TECHO_E2E_RESULT ')]
    assert code == 0 and lines, f'{transport}: the round trip failed (exit {code}):\n{tail}'
    result = json.loads(lines[-1].removeprefix('TECHO_E2E_RESULT '))
    assert result.get('ok') is True, f'{transport}: the round trip failed:\n{tail}'
    result['wire'] = proxy.log
    return result


def new_account(server, name):
    """Add an account named NAME to SERVER's database while it serves; return (email, password)."""
    email, password = f'{name}@example.invalid', secrets.token_urlsafe(24)
    subprocess.run(server.command + ['user', 'add', '--username', name, '--email', email],
                   cwd=server.source, env=server.env, input=password + '\n', text=True, check=True,
                   capture_output=True, timeout=60)
    return email, password


def kills_result(output, what):
    """The kill sweep's result line in OUTPUT, checked; WHAT names the run in a failure."""
    tail = '\n'.join(output.splitlines()[-30:])
    lines = [line for line in output.splitlines() if line.startswith('TECHO_E2E_KILLS ')]
    assert lines, f'{what}: the round trip did not end right:\n{tail}'
    result = json.loads(lines[-1].removeprefix('TECHO_E2E_KILLS '))
    assert result.get('ok') is True, f'{what}: the round trip did not end right:\n{tail}'
    return result


def kill_sweep(server_dir, transport, revision, trip=None):
    """For k = 1, 2, ...: the round trip killed right after its k-th kill point, then finished.

    TRIP, when given, is the trip TECHO_E2E_KILL_TRIP names: `trash` (slice M2d1).
    One server; a new account and directory for each k. Return (kill points run, points)."""
    what = f'{transport}{" " + trip if trip else ""}'
    script = ROOT / 'test' / 'techo-e2e.el'
    with tempfile.TemporaryDirectory(prefix='techo-e2e-kills-') as temp:
        directory = Path(temp)
        with Server(server_dir, revision, directory) as server:
            proxy = Proxy(server.port, server)
            thread = threading.Thread(target=proxy.serve_forever, daemon=True)
            thread.start()
            try:
                ran, k = 0, 1
                while True:
                    # The server keeps its login limits (20 tries from one address in 15
                    # minutes) in memory, and a restart forgets them (running.md, "Login
                    # limits"): each k logs in up to four times.
                    if k > 1:
                        server.stop()
                        server.start(server.port)
                    run = directory / f'k{k}'
                    (run / 'home').mkdir(parents=True)
                    email, password = new_account(server, f'k{k}')
                    secret = run / 'password'
                    secret.write_text(password)
                    secret.chmod(0o600)
                    env = {key: value for key, value in os.environ.items() if 'proxy' not in key.lower()}
                    env.update(HOME=str(run / 'home'),
                               TECHO_E2E_URL=f'http://127.0.0.1:{proxy.server_address[1]}',
                               TECHO_E2E_DIRECT=f'http://127.0.0.1:{server.port}',
                               TECHO_E2E_EMAIL=email, TECHO_E2E_PASSWORD_FILE=str(secret),
                               TECHO_E2E_DIR=str(run), TECHO_E2E_TRANSPORT=transport)
                    if trip:
                        env['TECHO_E2E_KILL_TRIP'] = trip
                    code, output = run_emacs(script, 'techo-e2e-kills-batch',
                                             dict(env, TECHO_E2E_KILL_AT=str(k)), 300)
                    assert password not in output, f'{what}: the password is in the output'
                    if code == 0:
                        # k is past the run's kill points: it ran whole.
                        points = kills_result(output, f'{what}: the whole run')['points']
                        assert points == k - 1, f'{what}: {points} kill points, but no kill at {k}'
                        break
                    tail = '\n'.join(output.splitlines()[-30:])
                    assert code == -9, f'{what}: kill at {k}: Emacs exited {code}, not by the kill:\n{tail}'
                    killed = run / 'killed'
                    assert killed.exists() and killed.read_text() == str(k), \
                        f'{what}: kill at {k}: not killed at that point'
                    code, output = run_emacs(script, 'techo-e2e-kills-batch', env, 300)
                    assert password not in output, f'{what}: the password is in the output'
                    kills_result(output, f'{what}: after a kill right after point {k}')
                    assert code == 0, f'{what}: after a kill right after point {k}: exit {code}'
                    ran += 1
                    k += 1
            finally:
                proxy.shutdown()
                proxy.server_close()
    assert ran > 0, f'{what}: no kill point ran'
    return ran, points


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('--server', type=Path,
                        default=Path(os.environ.get('TECHO_SERVER') or ROOT.parent / 'techo'))
    parser.add_argument('--revision', default=SERVER_PIN)
    parser.add_argument('--transport', choices=('url', 'curl', 'both'), default='both')
    parser.add_argument('--report', type=Path)
    parser.add_argument('--script', type=Path)
    parser.add_argument('--kills', action='store_true')
    parser.add_argument('--trip', choices=('0k', 'trash', 'both'), default='both',
                        help='with --kills: the kill trip to run, slice 0k\'s, the trash trip (M2d1), or both')
    args = parser.parse_args()
    server = args.server.resolve()
    revision = subprocess.run(['git', '-C', str(server), 'rev-parse', args.revision],
                              check=True, capture_output=True, text=True).stdout.strip()
    transports = ['url', 'curl'] if args.transport == 'both' else [args.transport]
    if 'curl' in transports and not shutil.which('curl'):
        if args.transport == 'curl':
            raise SystemExit('check-e2e: no curl on PATH')
        print('check-e2e: no curl on PATH; the curl transport is not run')
        transports.remove('curl')
    if args.kills:
        for transport in transports:
            for trip in {'0k': (None,), 'trash': ('trash',), 'both': (None, 'trash')}[args.trip]:
                start = time.monotonic()
                ran, points = kill_sweep(server, transport, revision, trip)
                print(f'check-e2e: {transport}: kill sweep{", trash trip" if trip else ""}: {ran} kill points '
                      f'ran, one after each of the {points} commits, file writes and moves; each run finished '
                      f'right ({time.monotonic() - start:.0f} s)', flush=True)
        trips = {'0k': "slice 0k's trip", 'trash': 'the trash trip', 'both': 'both trips'}[args.trip]
        print(f'check-e2e: {trips} survived a kill after every commit, file write and move, against Techo '
              + revision[:7] + ' with ' + ' and '.join(transports))
        return
    results = {}
    for transport in transports:
        results[transport] = one_run(server, transport, args.script and args.script.resolve(), revision)
        if not args.script:
            print(f'check-e2e: {transport}: the round trip passed', flush=True)
    if args.script:
        return
    report = {'server_revision': revision, 'source': 'temporary git archive snapshot', 'runs': results}
    if args.report:
        args.report.write_text(json.dumps(report, indent=1, ensure_ascii=False) + '\n')
    for transport, result in results.items():
        summary = result.get('summary', {})
        for gap in summary.get('known-gaps', []):
            print(f'check-e2e: {transport}: KNOWN GAP, not a pass: {gap}')
        print(f"check-e2e: {transport}: {summary.get('checks')} checks; median request "
              f"{summary.get('median-request-ms', 0):.1f} ms; worst pause while waiting "
              f"{summary.get('worst-gap-while-waiting-ms', 0):.1f} ms, worst answer handler "
              f"{summary.get('worst-handler-ms', 0):.1f} ms, worst save hook {summary.get('worst-save-hook-ms', 0):.1f} ms")
    print('check-e2e: one Note went round trip against Techo ' + revision[:7] + ' with ' + ' and '.join(transports))


if __name__ == '__main__':
    main()
