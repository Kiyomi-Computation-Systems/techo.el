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
route. `wire` (slice M3a1) answers how many requests the proxy has logged and
each since the entry `since`: method, path, status and the body's bytes, so
the round trip sees from outside the client what reached the server.

    scripts/server-env python3 -B test/check-e2e.py [--transport url|curl|both]
                                                    [--report PATH] [--script FILE] [--kills]
                                                    [--trip 0k|trash|merge|tags|both|all]
                                                    [--sample N [--offset K] [--sampled all|merge]]
                                                    [--prefix /PATH]

--prefix /PATH (`make check-e2e E2E_PREFIX=/techo`) serves the server under a
base path, as a reverse proxy does: Emacs is given the proxy's URL with PATH
after it, and the proxy answers a bare 404 to any request whose path is not
under PATH, and strips PATH from the others before anything else reads them.
The round trip fails if any request came outside PATH. A create's answer
carries `Location` without PATH, as the server sends it, unrewritten: a client
that followed it would be refused. For the round trip and --script; not for
--kills.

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
trash and delete, its file moved each time; a move is a kill point too; and
(slice M3e4) another through a trash, an untrash, a trash and a purge asked
for from here. A
third (TECHO_E2E_KILL_TRIP=merge) crosses two merges after a final 412, one
after a request given up, a settle read after a 410 that writes the other
device's edit, and a restore the next settle read takes; for it the proxy
keeps a node log (`Proxy`) in the run's directory, which the Emacs that
finishes the trip checks: the writes in order, each conditional on a revision
the client had been shown, and each lost answer replayed. A fourth (slice
M4a2, TECHO_E2E_KILL_TRIP=tags) saves a Note with a tag the server folds, then
takes its tags line out: the stored spelling, then the line, is written into the
file, and nothing is sent for either; and (slice M4a8) renames a tag that a save
not sent yet adds: the call, its answer, the mark, the file's line, the feed.
Every trip also has a kill point at each answer to a PUT the server applied, and
to a tag's rename, before the client takes it. Each trip runs for each transport, and its wall time is printed.
--script also keeps the node log, so a script can run a kill trip whole.

--sample N (slice M3c7, a gate-time measure) runs every Nth kill point of a
trip only, from point K + 1, K the --offset (at random from 0 to N - 1, for
each trip, when not given): each trip's lines name KILL_SAMPLE=N and
KILL_OFFSET=K, so a failing sample is run again with the same values.
--sampled merge samples the merge trip alone, the others running whole. The
sweep's end checks hold for a sample too: the whole run passed fewer points
than the first k past them, and no fewer than the last k killed; an N past
a trip's points is refused (`sweep`; test/check-kill-sample.py).
"""

import argparse
import hashlib
import http.client
import http.server
import importlib.util
import io
import json
import os
from pathlib import Path, PurePosixPath
import re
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
    """Forwards to the server on PORT; records each request's size, never its headers' values.

    With `nodes_log` set to a file, each GET and PUT of a node (`/v1/nodes/ID`),
    and each move of one (`POST /v1/nodes/ID/move`, logged `MOVE`, slice M3b4b),
    goes one at a time, and adds a JSON line to that file before its answer
    goes back (`node_entry`): a write's `If-Match`, request ID and body's hash,
    the node's revision the server held just before it, read first with the
    same key, and what the server answered. A lookup of a request ID
    (`/v1/requests/ID`) adds a line `LOOKUP`, and a restore the round trip
    asks for a line `RESTORE`: revisions go back. The file
    outlives an Emacs killed by the kill sweep, so the Emacs that finishes
    the trip checks every write."""

    daemon_threads = True

    def __init__(self, port, techo=None, prefix=''):
        self.upstream = port
        self.techo = techo          # the Server, for the round trip's control requests
        self.prefix = prefix        # a base path the server is served under ('' for none), stripped
        self.outside = []           # with a prefix: each request outside it, refused, (METHOD PATH)
        self.locations = []         # with a prefix: each answer's Location header, as the server sent it
        self.strip = None           # a route whose answers lose their Techo-Mark
        self.fail = None            # the next requests to fail: method (None: any), prefix, count, status,
                                    # retry_after (None: no header)
        self.hold = None            # the next request to hold till `release' (M3a4): method, prefix
        self.lose = None            # the next request whose answer is dropped (M3b1): method, prefix, and
                                    # whether the request after it is then held till `release'
        self.released = threading.Event()
        self.released.set()
        self.ready = threading.Event()
        self.ready.set()            # cleared while a restore stops the server
        self.log = []
        self.lock = threading.Lock()
        self.nodes_log = None       # a Path: the node log, one JSON line a node request
        self.nodes_lock = threading.Lock()
        self.links_log = None       # a Path: the link log, one JSON line a link's PUT or DELETE (M3d4)
        super().__init__(('127.0.0.1', 0), ProxyHandler)


NODE_PATH = re.compile(r'/v1/nodes/([0-9a-f-]{36})')
MOVE_PATH = re.compile(r'/v1/nodes/([0-9a-f-]{36})/move')
# A Task command (slice M3c7), logged as COMMAND: no body.
COMMAND_PATH = re.compile(r'/v1/nodes/([0-9a-f-]{36})/(?:done|wontdo|reopen)')
REQUEST_PATH = re.compile(r'/v1/requests/([0-9a-f-]{36})')
# A link's PUT or DELETE (slice M3d4), logged with its request ID: SOURCE, TYPE, TARGET.
LINK_PATH = re.compile(r'/v1/nodes/([0-9a-f-]{36})/links/(mentions|related|blocks)/([0-9a-f-]{36})')


def if_match_revision(value):
    """The revision an `If-Match` header names, an int; the text as sent when it names none."""
    found = re.fullmatch(r'"(\d+)"', value or '')
    return int(found.group(1)) if found else value


def node_entry(method, node, headers, body, before, status, answer_headers, data):
    """One line of the node log: the request, the node's revision before it, and the answer.
    BODY is the request's bytes, kept only as a SHA-256 hash, a write's: a PUT's or a MOVE's;
    a Task's COMMAND has none (slice M3c7).
    BEFORE is the revision a read just before a write showed: None for no node (404), the
    read's status as text when it showed neither. Never a header's value but these."""
    try:
        json_answer = json.loads(data) if status in (200, 201) else {}
    except ValueError:
        json_answer = {}
    return {'method': method, 'node': node, 'rid': headers.get('Techo-Request-Id'),
            'if_match': if_match_revision(headers.get('If-Match')) if 'If-Match' in headers else None,
            'if_none_match': headers.get('If-None-Match'),
            'body': hashlib.sha256(body).hexdigest() if method in ('PUT', 'MOVE') else None,
            'before': before, 'status': status,
            'replayed': (answer_headers.get('Techo-Replayed') or '').lower() == 'true',
            'revision': json_answer.get('revision'), 'time': time.time()}


class ProxyHandler(http.server.BaseHTTPRequestHandler):
    protocol_version = 'HTTP/1.1'

    def control(self, body):
        """The round trip's own requests under /__e2e/: backup, restore, strip, fail, hold, release, wire."""
        what = self.path.removeprefix('/__e2e/')
        args = json.loads(body or b'{}')
        status, said = 200, ''
        try:
            if what == 'backup':
                said = self.server.techo.backup(args['name'])
            elif what == 'restore':
                self.server.ready.clear()
                try:
                    with self.server.nodes_lock:
                        said = self.server.techo.restore(args['name'])
                        self.server.upstream = self.server.techo.port
                        if self.server.nodes_log:
                            self.node_log({'method': 'RESTORE', 'name': args['name'], 'time': time.time()})
                finally:
                    self.server.ready.set()
            elif what == 'strip':
                self.server.strip = args.get('route')
            elif what == 'fail':
                self.server.fail = {'method': args.get('method'), 'prefix': args['prefix'],
                                    'count': int(args.get('count', 1)), 'status': int(args.get('status', 503)),
                                    'retry_after': args.get('retry_after')}
            elif what == 'hold':
                # Slice M3a4: the next request by method and path prefix waits, unsent, till `release'.
                self.server.released.clear()
                self.server.hold = {'method': args.get('method'), 'prefix': args['prefix']}
            elif what == 'lose':
                # Slice M3b1: the next request by method and path prefix goes to the server, and its
                # answer never comes back: the connection stays open, silent, for `seconds' (past the
                # client's own timeout), then closes; with `hold_next', the request after it is held,
                # unsent, till `release'.
                self.server.lose = {'method': args.get('method'), 'prefix': args['prefix'],
                                    'hold_next': bool(args.get('hold_next')),
                                    'seconds': float(args.get('seconds', 45))}
            elif what == 'release':
                self.server.hold = None
                self.server.released.set()
            elif what == 'wire':
                # The proxy's own log, from entry `since' on (slice M3a1): what reached the wire,
                # each (METHOD PATH STATUS BODY-BYTES), never a header's value.
                with self.server.lock:
                    said = [[r['method'], r['path'], r['status'], r['body_bytes']]
                            for r in self.server.log[int(args.get('since', 0)):]]
                    said = {'count': len(self.server.log), 'entries': said}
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
        if self.server.prefix:
            # Served under a base path, as a reverse proxy serves it: a path outside it is no
            # route of Techo's (a bare 404, no Techo code), and the server sees the rest without it.
            if not self.path.startswith(self.server.prefix + '/'):
                with self.server.lock:
                    self.server.outside.append([self.command, self.path])
                self.wfile.write(b'HTTP/1.1 404 Not Found\r\nContent-Length: 0\r\n\r\n')
                self.wfile.flush()
                return
            self.path = self.path[len(self.server.prefix):]
        if self.path.startswith('/__e2e/'):
            self.control(body)
            return
        self.server.ready.wait(timeout=120)
        with self.server.lock:
            hold = self.server.hold
            if hold and hold['method'] in (None, self.command) and self.path.startswith(hold['prefix']):
                self.server.hold = None
            else:
                hold = None
        if hold:
            # Held, unsent, till the round trip's `release', at most a minute.
            self.server.released.wait(timeout=60)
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
        node = NODE_PATH.fullmatch(self.path.split('?')[0])
        move = MOVE_PATH.fullmatch(self.path.split('?')[0]) if self.command == 'POST' else None
        command = COMMAND_PATH.fullmatch(self.path.split('?')[0]) if self.command == 'POST' else None
        lookup = REQUEST_PATH.fullmatch(self.path.split('?')[0])
        if self.server.nodes_log and lookup and self.command == 'GET':
            with self.server.nodes_lock:
                answer, data = self.upstream(body)
                self.node_log({'method': 'LOOKUP', 'node': None, 'rid': lookup.group(1),
                               'status': answer.status, 'time': time.time()})
        elif self.server.nodes_log and ((node and self.command in ('GET', 'PUT')) or move or command):
            # One node request at a time, so the read before a write is the revision it met.
            with self.server.nodes_lock:
                method, found = (('MOVE', move) if move else ('COMMAND', command) if command
                                 else (self.command, node))
                before = self.revision_before(found.group(1)) if method != 'GET' else None
                answer, data = self.upstream(body)
                entry = node_entry(method, found.group(1), self.headers, body, before, answer.status,
                                   answer.headers, data)
                self.node_log(entry)
        else:
            answer, data = self.upstream(body)
        link = LINK_PATH.fullmatch(self.path.split('?')[0])
        if self.server.links_log and link and self.command in ('PUT', 'DELETE'):
            # Slice M3d4: whether a request ID, the mark and If-Match went, never the mark's value.
            with self.server.lock, open(self.server.links_log, 'a', encoding='utf-8') as out:
                out.write(json.dumps({'method': self.command, 'source': link.group(1),
                                      'type': link.group(2), 'target': link.group(3),
                                      'rid': self.headers.get('Techo-Request-Id'),
                                      'mark': 'Techo-Mark' in self.headers,
                                      'if_match': 'If-Match' in self.headers,
                                      'status': answer.status, 'time': time.time()}) + '\n')
        with self.server.lock:
            lose = self.server.lose
            if lose and lose['method'] in (None, self.command) and self.path.startswith(lose['prefix']):
                self.server.lose = None
                if lose['hold_next']:
                    self.server.released.clear()
                    self.server.hold = {'method': lose['method'], 'prefix': lose['prefix']}
                self.server.log.append({'method': self.command, 'path': self.path.split('?')[0],
                                        'head_bytes': head, 'body_bytes': len(body), 'status': answer.status,
                                        'answer_bytes': 0, 'lost': True,
                                        'agent': (self.headers.get('User-Agent') or '').split('/')[0],
                                        'header_names': sorted(k.lower() for k in self.headers.keys())})
            else:
                lose = None
        if lose:
            # Applied, its answer lost: nothing is written back.  The connection stays open past the
            # client's timeout (a closed one may be retried by the transport on its own), then closes.
            time.sleep(lose['seconds'])
            self.close_connection = True
            return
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
            if self.server.prefix and answer.getheader('Location'):
                self.server.locations.append(answer.getheader('Location'))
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

    def node_log(self, entry):
        """Add ENTRY to the node log, the caller holding the node lock."""
        with open(self.server.nodes_log, 'a', encoding='utf-8') as out:
            out.write(json.dumps(entry) + '\n')

    def upstream(self, body):
        """Send this request on to the server; return its answer and the answer's bytes."""
        connection = http.client.HTTPConnection('127.0.0.1', self.server.upstream, timeout=60)
        headers = {k: v for k, v in self.headers.items() if k.lower() not in ('host', 'connection')}
        connection.request(self.command, self.path, body=body or None, headers=headers)
        answer = connection.getresponse()
        data = answer.read()
        connection.close()
        return answer, data

    def revision_before(self, node):
        """Node NODE's revision on the server now, read with this request's key.
        None when there is no node (404); what the read met, as text, otherwise."""
        try:
            connection = http.client.HTTPConnection('127.0.0.1', self.server.upstream, timeout=60)
            key = self.headers.get('Authorization')
            connection.request('GET', f'/v1/nodes/{node}', headers={'Authorization': key} if key else {})
            answer = connection.getresponse()
            data = answer.read()
            connection.close()
        except OSError as problem:
            return f'not read: {problem}'
        if answer.status == 404:
            return None
        if answer.status == 200:
            return json.loads(data).get('revision')
        return f'the read answered {answer.status}'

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


def one_run(server_dir, transport, script, revision, prefix=''):
    """The round trip (or SCRIPT) with one TRANSPORT; return its result.
    PREFIX, when given, is the base path the proxy serves the server under."""
    with tempfile.TemporaryDirectory(prefix='techo-e2e-') as temp:
        directory = Path(temp)
        with Server(server_dir, revision, directory) as server:
            proxy = Proxy(server.port, server, prefix)
            if script:
                # A script may run a kill trip whole, whose end reads the node log, and the
                # link log (slice M3d4).
                proxy.nodes_log = directory / 'nodes.jsonl'
                proxy.links_log = directory / 'links.jsonl'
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
                env.update(HOME=str(home), TECHO_E2E_URL=f'http://127.0.0.1:{proxy.server_address[1]}{prefix}',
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
        if prefix:
            print('proxy: outside ' + prefix + ': ' + json.dumps(proxy.outside))
        return {'exit': code}
    tail = failure_tail(output, 40)
    assert server.password not in output, f'{transport}: the password is in the output'
    if prefix:
        # Before the key and the round trip's own result: a request outside the base path
        # (the login's, first) is what failed.
        assert not proxy.outside, \
            f'{transport}: {len(proxy.outside)} requests came outside {prefix}: {proxy.outside[:5]}\n{tail}'
    assert keys, f'{transport}: no key was stored in auth-source\n{tail}'
    for key in keys:
        assert key not in output, f'{transport}: a key is in the output'
    assert not any('x-curlrc' in r['header_names'] for r in proxy.log), f'{transport}: ~/.curlrc was read'
    lines = [line for line in output.splitlines() if line.startswith('TECHO_E2E_RESULT ')]
    assert code == 0 and lines, f'{transport}: the round trip failed (exit {code}):\n{tail}'
    result = json.loads(lines[-1].removeprefix('TECHO_E2E_RESULT '))
    assert result.get('ok') is True, f'{transport}: the round trip failed:\n{tail}'
    result['wire'] = proxy.log
    if prefix:
        result['prefix'] = {'path': prefix, 'outside': proxy.outside, 'locations': proxy.locations}
    return result


def new_account(server, name):
    """Add an account named NAME to SERVER's database while it serves; return (email, password)."""
    email, password = f'{name}@example.invalid', secrets.token_urlsafe(24)
    subprocess.run(server.command + ['user', 'add', '--username', name, '--email', email],
                   cwd=server.source, env=server.env, input=password + '\n', text=True, check=True,
                   capture_output=True, timeout=60)
    return email, password


def failure_tail(output, lines):
    """OUTPUT's last LINES lines, after the line that names the failed check, when there is one.
    A failure's context can run to more lines than the tail, which then hides that line."""
    failed = [line[:4000] for line in output.splitlines() if line.startswith('E2E FAILED')]
    return '\n'.join((failed[-1:] + ['...'] if failed else []) + output.splitlines()[-lines:])


def kills_result(output, what):
    """The kill sweep's result line in OUTPUT, checked; WHAT names the run in a failure."""
    tail = failure_tail(output, 30)
    lines = [line for line in output.splitlines() if line.startswith('TECHO_E2E_KILLS ')]
    assert lines, f'{what}: the round trip did not end right:\n{tail}'
    result = json.loads(lines[-1].removeprefix('TECHO_E2E_KILLS '))
    assert result.get('ok') is True, f'{what}: the round trip did not end right:\n{tail}'
    return result


def kill_points(sample=1, offset=0):
    """The kill points a sweep runs, in order: every SAMPLE-th from point OFFSET + 1.

    SAMPLE 1 (OFFSET 0) is every point, 1, 2, 3, ...; SAMPLE 3 at OFFSET 1 is 2, 5, 8,
    .... Endless: the sweep stops at the first past the trip's points (slice M3c7)."""
    if sample < 1 or not 0 <= offset < sample:
        raise ValueError(f'a sample of every {sample}th point from offset {offset}: the offset '
                         'is from 0 to the sample less one')
    k = offset + 1
    while True:
        yield k
        k += sample


def chosen_offset(sample, offset=None):
    """OFFSET, or, not given, one chosen at random from 0 to SAMPLE less one."""
    return secrets.randbelow(sample) if offset is None else offset


def trip_samples(trips, sample, offset=None, sampled='all', chooser=chosen_offset):
    """Each of TRIPS with the (SAMPLE, OFFSET) its sweep runs, in order.

    The trips SAMPLED names, every one (`all`) or the merge trip alone (`merge`), run every
    SAMPLE-th point from OFFSET + 1, OFFSET chosen for each trip (CHOOSER, at random) when
    not given, so a small trip never shares a large one's; the others run every point.
    A trip is named as --trip takes it, None for slice 0k's."""
    return [(trip, *((sample, chooser(sample, offset)) if sampled == 'all' or trip == 'merge'
                     else (1, 0)))
            for trip in trips]


def sample_words(sample, offset):
    """How a sweep's sample is named in its lines: the variables that run it again."""
    return f'KILL_SAMPLE={sample} KILL_OFFSET={offset}'


def sweep(run_at, sample=1, offset=0, what='the sweep'):
    """Run the kill points `kill_points` selects, till one is past the trip's points.

    RUN_AT(k) runs the trip killed right after its k-th point and finishes it, failing
    loudly on anything wrong, and returns None; or, k past every point, runs it whole
    and returns how many points it passed. That count must be below k, and at least
    the last k killed, a point: with SAMPLE 1, k - 1 exactly, the sweep's end check
    since slice M1a. A SAMPLE past the trip's points is refused, in words that say so,
    whether or not a point ran. Return (kill points run, points, the ks killed)."""
    killed = []
    for k in kill_points(sample, offset):
        points = run_at(k)
        if points is None:
            killed.append(k)
            continue
        assert sample <= points, \
            (f'{what}: KILL_SAMPLE={sample} is more than the trip\'s {points} kill points; '
             f'sample this trip with {points} or fewer, or leave it whole (KILL_SAMPLED=merge)')
        assert points < k and (not killed or points >= killed[-1]), \
            f'{what}: {points} kill points, but no kill at {k}'
        break
    assert killed, f'{what}: no kill point ran'
    return len(killed), points, killed


def kill_sweep(server_dir, transport, revision, trip=None, sample=1, offset=0):
    """For k = 1, 2, ...: the round trip killed right after its k-th kill point, then finished.

    TRIP, when given, is the trip TECHO_E2E_KILL_TRIP names: `trash` (slice M2d1),
    `tags` (slice M4a2) or `merge`, whose end checks each write's `If-Match` in the
    proxy's node log, kept in the run's directory across the kill. One server; a new
    account and directory for each k. SAMPLE and OFFSET run every SAMPLE-th k from OFFSET + 1 only (`sweep`,
    slice M3c7). Return (kill points run, points)."""
    what = f'{transport}{" " + trip if trip else ""} ({sample_words(sample, offset)})'
    script = ROOT / 'test' / 'techo-e2e.el'
    with tempfile.TemporaryDirectory(prefix='techo-e2e-kills-') as temp:
        directory = Path(temp)
        with Server(server_dir, revision, directory) as server:
            proxy = Proxy(server.port, server)
            thread = threading.Thread(target=proxy.serve_forever, daemon=True)
            thread.start()
            started = []

            def run_at(k):
                """The trip killed after its k-th point and finished: None; or, k past
                its points, run whole: how many it passed."""
                # The server keeps its login limits (20 tries from one address in 15
                # minutes) in memory, and a restart forgets them (running.md, "Login
                # limits"): each k logs in up to four times.
                if started:
                    server.stop()
                    server.start(server.port)
                started.append(k)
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
                proxy.nodes_log = run / 'nodes.jsonl' if trip == 'merge' else None
                proxy.links_log = run / 'links.jsonl'
                code, output = run_emacs(script, 'techo-e2e-kills-batch',
                                         dict(env, TECHO_E2E_KILL_AT=str(k)), 300)
                assert password not in output, f'{what}: the password is in the output'
                if code == 0:
                    # k is past the run's kill points: it ran whole.
                    return kills_result(output, f'{what}: the whole run')['points']
                tail = failure_tail(output, 30)
                assert code == -9, f'{what}: kill at {k}: Emacs exited {code}, not by the kill:\n{tail}'
                killed = run / 'killed'
                assert killed.exists() and killed.read_text() == str(k), \
                    f'{what}: kill at {k}: not killed at that point'
                code, output = run_emacs(script, 'techo-e2e-kills-batch', env, 300)
                assert password not in output, f'{what}: the password is in the output'
                kills_result(output, f'{what}: after a kill right after point {k}')
                assert code == 0, f'{what}: after a kill right after point {k}: exit {code}'
                return None

            try:
                ran, points, _ = sweep(run_at, sample, offset, what)
            finally:
                proxy.shutdown()
                proxy.server_close()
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
    parser.add_argument('--trip', choices=('0k', 'trash', 'merge', 'tags', 'both', 'all'), default='all',
                        help='with --kills: the kill trip to run, slice 0k\'s, the trash trip (M2d1), the merge '
                             'trip, the tags trip (M4a2), both of the first two, or all four')
    parser.add_argument('--sample', type=int, default=1,
                        help='with --kills: run every SAMPLE-th kill point only (default 1, every one)')
    parser.add_argument('--offset', type=int,
                        help='with --sample: the first point run is OFFSET + 1 (default: at random for '
                             'each trip, from 0 to SAMPLE less one)')
    parser.add_argument('--sampled', choices=('all', 'merge'), default='all',
                        help='with --sample: the trips sampled, every one run (default), or the merge trip '
                             'alone, the others run whole')
    parser.add_argument('--prefix', default='',
                        help='serve the server under this base path, such as /techo, as a reverse proxy '
                             'does (the round trip and --script only)')
    args = parser.parse_args()
    if args.prefix and not re.fullmatch(r'(/[A-Za-z0-9._~-]+)+', args.prefix):
        parser.error('--prefix is a path such as /techo or /a/techo: no slash at its end')
    if args.prefix and args.kills:
        parser.error('--prefix is for the round trip and --script, not --kills')
    if args.sample < 1:
        parser.error('--sample is 1 or more')
    if args.offset is not None and not 0 <= args.offset < args.sample:
        parser.error('--offset is from 0 to --sample less one')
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
        sampled = False
        for transport in transports:
            # Slice M3c7: every SAMPLE-th point from OFFSET + 1, of every trip or of the
            # merge trip alone, each trip its own offset unless one is given; the line
            # names the values that run it again.
            for trip, sample, offset in trip_samples(
                    {'0k': (None,), 'trash': ('trash',), 'merge': ('merge',), 'tags': ('tags',),
                     'both': (None, 'trash'), 'all': (None, 'trash', 'merge', 'tags')}[args.trip],
                    args.sample, args.offset, args.sampled):
                sampled = sampled or sample > 1
                name = trip or '0k'
                print(f'check-e2e: {transport}: kill sweep, {name} trip, starts: {sample_words(sample, offset)}',
                      flush=True)
                start = time.monotonic()
                ran, points = kill_sweep(server, transport, revision, trip, sample, offset)
                kind = (f'{ran} kill points ran, one in {sample} of its {points} commits, file writes '
                        f'and moves, from point {offset + 1}'
                        if sample > 1 else
                        f'{ran} kill points ran, one after each of the {points} commits, file writes '
                        'and moves')
                print(f'check-e2e: {transport}: kill sweep, {name} trip, {sample_words(sample, offset)}: '
                      f'{kind}; each run finished right ({time.monotonic() - start:.0f} s)', flush=True)
        trips = {'0k': "slice 0k's trip", 'trash': 'the trash trip', 'merge': 'the merge trip',
                 'tags': 'the tags trip', 'both': "slice 0k's trip and the trash trip",
                 'all': 'all four trips'}[args.trip]
        print(f'check-e2e: {trips} survived a kill after '
              + ('each sampled' if sampled else 'every')
              + ' commit, file write and move, against Techo '
              + revision[:7] + ' with ' + ' and '.join(transports))
        return
    results = {}
    for transport in transports:
        results[transport] = one_run(server, transport, args.script and args.script.resolve(), revision,
                                     args.prefix)
        if not args.script:
            print(f'check-e2e: {transport}: the round trip passed', flush=True)
        if args.prefix and not args.script:
            locations = results[transport]['prefix']['locations']
            bare = [where for where in locations if not where.startswith(args.prefix + '/')]
            print(f'check-e2e: {transport}: under {args.prefix}: no request came outside it; '
                  f'{len(bare)} of the {len(locations)} answers with a Location named a path outside it '
                  f'(such as {bare[0] if bare else "none"}), and the client asked for none', flush=True)
    if args.script:
        return
    report = {'server_revision': revision, 'source': 'temporary git archive snapshot', 'runs': results}
    if args.report:
        args.report.write_text(json.dumps(report, indent=1, ensure_ascii=False) + '\n')
    for transport, result in results.items():
        summary = result.get('summary', {})
        for gap in summary.get('known-gaps', []):
            print(f'check-e2e: {transport}: KNOWN GAP, not a pass: {gap}')
        # Slice M3a1: what the server answered each request sent raw at a limit, or one past it.
        for name, status, code, echoed in summary.get('server-limits', []):
            print(f'check-e2e: {transport}: the server at {name}: {status} {code}'
                  f'{", request ID echoed" if echoed else ", no echo"}')
        print(f"check-e2e: {transport}: {summary.get('checks')} checks; median request "
              f"{summary.get('median-request-ms', 0):.1f} ms; worst pause while waiting "
              f"{summary.get('worst-gap-while-waiting-ms', 0):.1f} ms, worst answer handler "
              f"{summary.get('worst-handler-ms', 0):.1f} ms, worst save hook {summary.get('worst-save-hook-ms', 0):.1f} ms")
    print('check-e2e: one Note went round trip against Techo ' + revision[:7] + ' with ' + ' and '.join(transports))


if __name__ == '__main__':
    main()
