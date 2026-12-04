"""Server conformance: our models' servers against the Techo server's traces.

Slice 0c, round 6; slice 0d. The server session's protocol model (its slice
10, layer 1) prints traces whose server steps are the server's real pure
functions: `request-traces/*.json`, format techo-request-traces/1, described
in the header of techo's scripts/request-traces.sps (generated at techo
32cf1a2, whose code is techo main's 2cc2c59, slice 10 merged). What they
show beyond the guide is what that build does. This check drives the server half of
check-note-upload.py and check-note-create.py, and for moves, links and two
nodes check-operations.py's, through the same server-side steps (each copy's
arrival, the peer's acts, the lookups, rule 9's head read) and holds our
answer at each to the trace's: status, code, replayed, echo and the item's
revision; and the nodes at the end, their revision and state. Client steps
only say which request a later arrival carries; the reference client's
beliefs are not ours to match, nor is a request's guessed flag (its If-Match
no answer gave), which is the client's. Without check-operations.py beside
it (a scratch copy of another suite), the operations scenarios are not
compared, and it says so.

Where the operations model's server is driven, the end is compared whole:
each node's parent too, and the edges against the trace's end links. A later
export, from the server session's branch, adds end links, the guessed flag
and two scenarios, both driven through check-operations.py's server:
trash-purge, and create-replace, whose client (pipeline) sends a replace
before its create is answered. Ours never does, so create-replace is server
conformance only: our server answers what this build answers to a client we
are not. The check reads either export. Where a trace has no end links, the
links are counted as not compared, and the summary says so.

Our servers start from the trace's own start: node A at the trace's
revision (1, or not yet made), so revisions compare as they are, with no
offset. A request is its ID, node, create or If-Match, and parent; the body
is not judged, so each carries a body named after its ID.

A wrong server (v1, v3, v4, v6-none, v6-wrong, v7) must disagree with our model
somewhere in each of its traces: that is the check watching itself fail.

Slice M1r1 took the export at the pin, techo 6c2d7a1 (slice 11, the restore
mark): its 21 files above are byte for byte the ones held, and six more show
the mark (MARKED). Our models keep no mark until M1r2. Before a trace's first
restore every copy carries the file's own mark, m0, or none, so the server
judges it as it judged one with no mark: those steps are replayed as above,
and the check fails if a mark other than m0 or none, or a sync, comes before
the restore. The mark on an answer is not compared. At the restore the
replay stops: that and every later step, the end and the stamps are not
compared. M1r2 replays them whole: once a listed file's trace is replayed
past its restore, this check fails until the file leaves MARKED, and a file
that shows a mark and is not listed fails when a trace stops at its restore.
Run with Python 3.10+: python3 -B .plans/check-request-traces.py [TRACES-DIRECTORY]
"""

import json
import sys
from collections import Counter
from dataclasses import replace
from pathlib import Path
from runpy import run_path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
UPLOAD = run_path(str(HERE / "check-note-upload.py"))
CREATE = run_path(str(HERE / "check-note-create.py"))
OPS = run_path(str(HERE / "check-operations.py")) if (HERE / "check-operations.py").exists() else None
# The traces are read-only data: a mutation suite running this check in a scratch
# copy passes the original directory as the first argument.
TRACES = sorted(Path(sys.argv[1] if len(sys.argv) > 1 else HERE / "request-traces").glob("*.json"))

MODEL = {"replace": "upload", "replace-twice": "upload", "create": "create", "create-purged": "create",
         "move": "ops", "link": "ops", "two-nodes": "ops", "trash-purge": "ops", "create-replace": "ops"}
SERVERS = {"right": True, "v2": False}         # v2 is a server before slice 10: our old server
WRONG = ("v1", "v3", "v4", "v6-none", "v6-wrong", "v7")
NO_OPS = "the operations model, check-operations.py, is not beside this check"
OUT_OF_SCOPE = {} if OPS else {s: NO_OPS for s in ("link", "move", "two-nodes", "trash-purge", "create-replace", "v7")}
# Client flags whose requests ours never sends: those runs are server conformance only.
NOT_OUR_CLIENT = {"pipeline": "sends a replace before its create is answered; ours never does"}
FIELDS = ("status", "code", "replayed", "echo", "revision")
PEERS = UPLOAD["Bounds"](peers=10 ** 6)
# Slice 11's restore traces, replayed only up to each trace's first restore until our models keep the
# mark. M1r2 replays them whole and empties this set; the check fails while a listed file replays past
# its restore, and when a file that shows a mark, not listed, stops at one.
MARKED = {"depth-restore-replace", "depth-restore-create", "depth-restore-link", "restore-hole",
          "restore-clients", "restore-limits"}
NO_MARK = "the mark: our models keep none until M1r2 (MARKED), so a restore run is replayed up to its restore"
OWN_MARKS = {"m0", "none"}  # before a restore, the file's own mark, or none: judged as a copy with no mark


class Missing(Exception):
    """A step our server model cannot express."""


def marks_in(value):
    """Every `mark` member's value in VALUE, a step, an answer or a whole file, at any depth."""
    if isinstance(value, dict):
        return ({value["mark"]} if "mark" in value else set()) | {m for v in value.values() for m in marks_in(v)}
    if isinstance(value, list):
        return {m for v in value for m in marks_in(v)}
    return set()


def before_restore(trace):
    """The steps before TRACE's first restore, held to what makes their replay honest: no sync, and no
    mark but the file's own or none. Returns the first restore's index, or None for a trace with none."""
    for i, step in enumerate(trace["steps"]):
        if step["step"] == "restore":
            return i
        assert step["step"] != "sync", f"{trace['name']}: a sync at step {i}, before any restore"
        assert marks_in(step) <= OWN_MARKS, f"{trace['name']}: step {i} shows {marks_in(step) - OWN_MARKS}"
    return None


def start_node(start, name):
    return next(n for n in start["nodes"] if n["node"] == name)


class UploadServer:
    """check-note-upload.py's server, stepped through the model's own edges, so
    the stamps are kept as the model keeps them."""

    def __init__(self, start, modern):
        a = start_node(start, "A")
        assert a["revision"] is not None and a["state"] == "active", "upload: A starts made and active"
        first = UPLOAD["Version"](a["revision"], "-".join(a["content"]))
        self.w = UPLOAD["World"](history=(first,), modern=modern, seen=frozenset({first.revision}))
        self.token = 0

    def arrive(self, request):
        if request["op"] != "put" or request["create"] or request["node"] != "A":
            raise Missing(f"the upload model's server takes a replace of A only, not {request['op']} "
                          f"{'create' if request['create'] else ''} of {request['node']}")
        self.token += 1
        attempt = UPLOAD["Attempt"](0, f"body of {request['id']}", request["if_match"], (), rid=request["id"])
        msg = UPLOAD["Message"]("put", self.token, attempt)
        w = replace(self.w, wire=(msg,))
        after = dict(UPLOAD["edges"](w, PEERS))[f"serve {self.token}"]
        self.w = replace(after, wire=())
        return UPLOAD["answer"](after.wire[-1])

    def peer(self, step):
        if step["node"] != "A":
            raise Missing(f"the upload model's server has node A only, not {step['node']}")
        head = self.w.history[-1]
        if step["act"] == "untrash":
            # Not among the model's peer actions: its peer helper, a revision that keeps no copy.
            up = head._replace(revision=head.revision + 1, state="active")
            self.w = UPLOAD["peer"](self.w, "peer untrash", up, copy=False)[1]
            return
        label = {"write": "peer peer", "trash": "peer trash", "purge": "peer purge"}.get(step["act"])
        actions = dict(UPLOAD["peer_actions"](self.w))
        if label not in actions:
            raise Missing(f"no peer {step['act']} of a {head.state} node on the upload side")
        self.w = actions[label]

    def serve(self, msg):
        return UPLOAD["serve"](self.w.history, msg, self.w.bare, self.w.purged, None, self.w.stamps,
                               self.w.modern, self.w.upgraded)[1]

    def ask(self, rid):
        self.token += 1
        return UPLOAD["answer"](self.serve(UPLOAD["Message"]("lookup", self.token, rid)))

    def read(self, name):
        self.token += 1
        reply = self.serve(UPLOAD["Message"]("get", self.token))
        return None if reply.kind == "404" else {"revision": reply.data.revision, "state": reply.data.state}

    def upgrade(self):
        self.w = dict(UPLOAD["edges"](self.w, PEERS))["upgrade"]

    def end(self):
        head = self.w.history[-1]
        return {"A": (head.revision, head.state)}

    def stamps(self):
        return set(self.w.stamps)


class CreateServer:
    """check-note-create.py's Server, through its own handle. Node A is ours to
    create; P, the parent, is its parent_valid flag: trashed or not."""

    def __init__(self, start, modern):
        a, p = start_node(start, "A"), start_node(start, "P")
        assert a["revision"] is None and p["state"] == "active", "create: A starts unmade, under an active P"
        self.server = CREATE["Server"](modern=modern)
        self.token = 0

    def message(self, kind, **fields):
        self.token += 1
        return CREATE["Message"](kind, self.token, CREATE["NOTE_ID"], **fields)

    def arrive(self, request):
        if request["op"] != "put" or not request["create"] or request["node"] != "A":
            raise Missing("the create model's server takes a create of A only; a replace is the upload "
                          "model's, which does not share its server")
        payload = CREATE["Payload"](body=f"body of {request['id']}", parent=request["parent"])
        self.server, reply = self.server.handle(self.message("create", data=payload, rid=request["id"]))
        return CREATE["answer"](reply)

    def peer(self, step):
        s, act = self.server, step["act"]
        if step["node"] == "P" and act in ("trash", "untrash"):
            self.server = replace(s, parent_valid=act == "untrash")
        elif step["node"] == "A" and act == "create" and s.node is None and not s.reserved:
            node = CREATE["Node"](CREATE["Payload"](body="by the peer", parent=step.get("parent")))
            self.server = replace(s, node=node)
        elif step["node"] == "A" and act in ("trash", "purge") and s.node and not s.reserved:
            actions = dict(CREATE["peer_actions"](CREATE["World"](server=s)))
            if f"peer {act}" not in actions:
                raise Missing(f"no peer {act} of a {s.node.state} node on the create side")
            self.server = actions[f"peer {act}"].server
        else:
            raise Missing(f"no peer {act} of {step['node']} on the create side")

    def ask(self, rid):
        _, reply = self.server.handle(self.message("lookup", rid=rid))
        return CREATE["answer"](reply)

    def upgrade(self):
        w = CREATE["World"](server=self.server, upgraded=False)
        self.server = dict(CREATE["enabled"](w, CREATE["DRAIN"]))["upgrade"].server

    def read(self, name):
        _, reply = self.server.handle(self.message("get"))
        return None if reply.kind == "404" else {"revision": reply.data.revision, "state": reply.data.state}

    def end(self):
        s = self.server
        a = (None, None) if s.node is None else (s.node.revision, s.node.state)
        return {"A": a, "P": (None, "active" if s.parent_valid else "trashed")}

    def stamps(self):
        return set(self.server.stamps)


class OpsServer:
    """check-operations.py's server, slice 0d: every node of the trace, its links, moves, creates,
    replaces, trashes and purges. The body is not judged, so each request carries one named after its ID.
    Its end is compared whole: each node's revision, state and parent, and the edges."""

    full_end = True

    def __init__(self, start, modern):
        self.kinds = {n["node"]: n["kind"] for n in start["nodes"]}
        self.names = tuple(n["node"] for n in start["nodes"])
        nodes = {n["node"]: OPS["Node"](n["kind"], n["revision"], n["state"], n["parent"], "-".join(n["content"]))
                 for n in start["nodes"] if n["revision"] is not None}
        edges = frozenset((x["source"], x["type"], x["target"]) for x in start["links"])
        self.s = OPS["Server"](nodes=tuple(sorted(nodes.items())), edges=edges, modern=modern)
        self.gone = {}  # node: (the revision its purge's change row carries, the parent it had)

    def request(self, r):
        body = (f"body of {r['id']}", frozenset(), frozenset())
        if r["op"] == "put" and r["create"]:
            return OPS["Req"](r["id"], r["node"], "create", None, (self.kinds[r["node"]], r["parent"], body, None))
        if r["op"] == "put":
            return OPS["Req"](r["id"], r["node"], "replace", r["if_match"], body)
        if r["op"] == "move":
            return OPS["Req"](r["id"], r["node"], "move", r["if_match"], r["parent"])
        if r["op"] in ("link", "unlink"):
            return OPS["Req"](r["id"], r["node"], r["op"], None, (r["link"]["type"], r["link"]["target"]))
        if r["op"] in ("trash", "purge"):
            return OPS["Req"](r["id"], r["node"], r["op"], r["if_match"])
        raise Missing(f"no request {r['op']} in the operations model")

    def keep_purged(self, before):
        """Server.purged keeps a purged node's ID only. The trace's end keeps its revision, its purge
        row's, and its parent: take them from the model's own purge of it in BEFORE."""
        for n in self.s.purged - before.purged:
            m = OPS["live"](before, n)
            _, _, row = OPS["work"](before, OPS["Req"](None, n, "purge", m.rev), "peer")
            self.gone[n] = (row[2], m.parent)

    def arrive(self, request):
        before = self.s
        self.s, a = OPS["receive"](self.s, self.request(request))
        self.keep_purged(before)
        # node_revision is a replay's: None on any other answer, as the 0c models' answers give it.
        return {"status": a.status, "code": a.code, "replayed": a.replayed, "echo": a.echo, "revision": a.rev,
                "node_revision": a.now.rev if a.replayed and a.now is not None else None}

    def peer(self, step):
        before = self.s
        self.peer_act(step)
        self.keep_purged(before)

    def peer_act(self, step):
        act, n = step["act"], step["node"]
        if act == "write":
            a = ("edit", n)
        elif act == "move":
            a = ("move", n, step["parent"])
        elif act in ("link", "unlink"):
            a = (act, n, step["type"], step["target"])
        elif act == "create":
            q = OPS["Req"](None, n, "create", None, (self.kinds[n], step["parent"], ("by the peer", frozenset(),
                                                                                    frozenset()), None))
            s2, a2, _ = OPS["work"](self.s, q, "peer")
            assert a2.status == 201, f"the trace's peer made {n}; our server answers {a2.status}"
            self.s = s2
            return
        else:
            a = (act, n)
        s2 = OPS["peer"](self.s, a)
        assert s2 is not None, f"the trace's peer did {act} {n}; our server refuses it"
        self.s = s2

    def ask(self, rid):
        if not self.s.modern:
            return {"status": 404, "code": "not_found", "revision": None}
        found = OPS["lookup"](self.s, rid)
        if found is None:
            return {"status": 404, "code": "unknown_request", "revision": None}
        return {"status": 200, "code": None, "revision": found[0],
                "node_revision": found[1].rev if found[1] is not None else None}

    def read(self, name):
        head = OPS["live"](self.s, name)
        return None if head is None else {"revision": head.rev, "state": head.state}

    def upgrade(self):
        self.s = self.s._replace(modern=True)

    def end(self):
        """Each node's (revision, state, parent); one never made is (None, None, None)."""
        out = {}
        for n in self.names:
            m = OPS["live"](self.s, n)
            if m is not None:
                out[n] = (m.rev, m.state, m.parent)
            elif n in self.s.purged:
                revision, parent = self.gone[n]
                out[n] = (revision, "purged", parent)
            else:
                out[n] = (None, None, None)
        return out

    def edges(self):
        return set(self.s.edges)

    def stamps(self):
        return {(rid, row[0], row[2]) for rid, row in self.s.ids}

    def their_stamps(self, trace):
        return {(c["request"], c["node"], c["revision"]) for c in trace["end"]["changes"] if c["request"] is not None}


def expected_end(trace, names):
    out = {}
    for n in trace["end"]["nodes"]:
        if n["node"] in names:
            out[n["node"]] = (n["revision"], n["state"], n["parent"])
    return out


def compare_end(server, trace, compared, disagreements):
    """The end: each node's revision and state, and where the operations model's server is driven, its
    parent and the edges, the trace's end links. What is not compared is counted, with why."""
    at = len(trace["steps"])
    ours, theirs = server.end(), expected_end(trace, getattr(server, "names", ("A", "P")))
    for name, (revision, state, parent) in theirs.items():
        mine = ours.get(name)
        if mine is None:
            continue
        compared["end nodes"] += 1
        # P is a flag in the create model: its state is compared, its revision is not.
        full = name == "A" or getattr(server, "full_end", False)
        if (mine[0] if full else revision, mine[1]) != (revision, state):
            disagreements.append((at, f"end {name}", (revision, state), mine[:2]))
        if not getattr(server, "full_end", False):
            compared["not compared: end parents, not the operations model's"] += 1
            continue
        compared["end parents"] += 1
        if mine[2] != parent:
            disagreements.append((at, f"end {name}'s parent", parent, mine[2]))
    if not hasattr(server, "edges"):
        compared["not compared: end links, not the operations model's"] += 1
    elif "links" not in trace["end"]:
        compared["not compared: end links absent"] += 1
    else:
        theirs = {(x["source"], x["type"], x["target"]) for x in trace["end"]["links"]}
        compared["end links"] += 1
        if server.edges() != theirs:
            disagreements.append((at, "end links", sorted(theirs), sorted(server.edges())))


def replay(run, trace, modern, marked=False):
    """Drive our server through one trace. Returns (compared, disagreements, missing). MARKED: a trace of
    a file in MARKED, whose restore stops the replay for the mark's sake."""
    modern = modern and run.get("mode", "new") != "old"  # an old build answers as v2 until the upgrade step
    server = {"upload": UploadServer, "create": CreateServer, "ops": OpsServer}[MODEL[run["scenario"]]](
        run["start"], modern)
    names = getattr(server, "names", ("A", "P"))
    requests = {r["id"]: r for r in run["start"]["requests"]}
    reused = {}
    compared, disagreements, missing = Counter(), [], []
    for i, step in enumerate(trace["steps"]):
        kind = step["step"]
        try:
            if kind == "give_up" and step["successor"]:
                requests[step["successor"]["id"]] = step["successor"]
            elif kind in ("next", "merge"):
                requests[step["request"]["id"]] = step["request"]
            elif kind in ("arrive", "arrive_reused"):
                if kind == "arrive":
                    request = requests[step["id"]]
                elif step["how"] == "node":
                    raise Missing("one node a model: a reused ID on another node is the two-node scenario's")
                else:
                    request = reused[step["id"], step["how"]]
                ours = server.arrive(request)
                fields = FIELDS + (("node_revision",) if "node_revision" in step["answer"] else ())
                theirs = {f: step["answer"][f] for f in fields}
                compared["arrivals"] += 1
                if step["answer"]["replayed"] and "node_revision" not in step["answer"]:
                    compared["not compared: node_revision absent"] += 1
                if {f: ours[f] for f in fields} != theirs:
                    disagreements.append((i, f"{kind} {step['id']}", theirs, ours))
            elif kind == "reuse":
                reused[step["id"], step["how"]] = step["request"]
            elif kind == "upgrade":
                server.upgrade()
            elif kind == "probe":
                ours = server.ask(f"probe-{i}")  # a fresh ID no request uses
                theirs = {f: step["answer"][f] for f in ("status", "code", "revision")}
                compared["probes"] += 1
                if {f: ours[f] for f in theirs} != theirs:
                    disagreements.append((i, "probe", theirs, ours))
            elif kind == "peer":
                server.peer(step)
            elif kind == "ask":
                ours = server.ask(step["id"])
                theirs = {f: step["answer"][f] for f in ("status", "code", "revision", "node_revision")
                          if f in step["answer"]}
                compared["lookups"] += 1
                if {f: ours[f] for f in theirs} != theirs:
                    disagreements.append((i, f"ask {step['id']}", theirs, ours))
            elif kind == "read":
                ours, head = server.read(step["node"]), step["head"]
                theirs = head and {"revision": head["revision"], "state": head["state"]}
                compared["reads"] += 1
                if ours != theirs:
                    disagreements.append((i, f"read {step['node']}", theirs, ours))
            elif kind == "restore":
                raise Missing(NO_MARK if marked else "no model server is restored from a backup (rule 7)")
        except Missing as why:
            missing.append((i, kind, str(why)))
            if kind == "ask":
                continue  # a lookup changes nothing: the rest of the trace still compares
            # Followed in part: the rest of the steps, its end nodes and its stamps go uncompared.
            compared["part: steps not followed"] += len(trace["steps"]) - i
            compared["part: end nodes not compared"] += len(expected_end(trace, names))
            compared["part: end links not compared"] += "links" in trace["end"]
            compared["part: stamp sets not compared"] += 1
            return compared, disagreements, missing
    compare_end(server, trace, compared, disagreements)
    # Which request ID is on which change: the server's own record (of A, but for the operations model's
    # every node).
    if hasattr(server, "their_stamps"):
        theirs = server.their_stamps(trace)
    else:
        theirs = {(c["request"], c["revision"]) for c in trace["end"]["changes"]
                  if c["node"] == "A" and c["request"] is not None}
    compared["stamps"] += 1
    if server.stamps() != theirs:
        disagreements.append((len(trace["steps"]), "end stamps", sorted(theirs), sorted(server.stamps())))
    return compared, disagreements, missing


def main():
    totals, skipped, partial, found, findings, agreed = Counter(), Counter(), Counter(), [], [], []
    conformance_only, restores, past, unlisted = Counter(), Counter(), [], []
    files = runs = traces = 0
    absent = MARKED - {path.stem for path in TRACES}
    assert not absent, f"MARKED lists {sorted(absent)}, which the traces directory lacks"
    for path in TRACES:
        doc = json.loads(path.read_text())
        assert doc["format"] == "techo-request-traces/1", f"{path.name}: format {doc['format']}"
        files += 1
        marked, shows_mark = path.stem in MARKED, bool(marks_in(doc))
        restores["files"] += marked
        for run in doc["runs"]:
            runs += 1
            scenario, server = run["scenario"], run["server"]
            reason = OUT_OF_SCOPE.get(scenario) or OUT_OF_SCOPE.get(server)
            if reason or scenario not in MODEL:
                skipped[f"{scenario} on {server}: {reason or 'no model'}"] += len(run["traces"])
                continue
            wrong = server in WRONG
            for flag in set(run["client"]) & set(NOT_OUR_CLIENT):
                conformance_only[f"{scenario} on {server}, whose client ({flag}) {NOT_OUR_CLIENT[flag]}"] += \
                    len(run["traces"])
            for trace in run["traces"]:
                stop = before_restore(trace) if marked or shows_mark else None
                compared, disagreements, missing = replay(run, trace, SERVERS.get(server, True), marked)
                ended = next((i for i, kind, _ in missing if kind != "ask"), None)
                where = f"  {path.name}, {scenario} on {server}, {trace['name']}"
                if marked:
                    restores["traces"] += 1
                    if stop is None:
                        restores["no restore"] += 1
                    elif ended is None or ended > stop:
                        past.append(where)
                    elif ended == stop:
                        restores["to the restore"] += 1
                        restores["steps after"] += len(trace["steps"]) - stop
                    else:
                        restores["stopped before"] += 1
                elif stop is not None and ended == stop:
                    unlisted.append(where)
                totals.update(compared)
                for i, kind, why in missing:
                    (skipped if kind == "ask" else partial)[why] += 1
                if missing and missing[-1][1] != "ask":
                    totals["traces followed in part"] += 1
                else:
                    totals["traces replayed whole"] += 1
                traces += 1
                where = f"{path.name}, {scenario} on {server}, {trace['name']}"
                if wrong and not disagreements:
                    agreed.append(f"  {where}")
                elif wrong:
                    i, what, theirs, ours = disagreements[0]
                    found.append(f"  {server}: {trace['name']}: step {i}, {what}: theirs {theirs}, ours {ours}")
                else:
                    findings += [f"  {where}: step {i}, {what}: theirs {theirs}, ours {ours}"
                                 for i, what, theirs, ours in disagreements]
    if findings:
        print(f"Our model disagrees with {len(findings)} steps of right or v2 traces:")
        print("\n".join(findings[:40] + ([f"  ... and {len(findings) - 40} more"] if len(findings) > 40 else [])))
    assert not findings, "a right or v2 trace disagrees with our model"
    assert not agreed, "a wrong server's trace that our model agrees with:\n" + "\n".join(agreed)
    assert not past, ("traces replayed past their restore: take their files off MARKED (M1r2) and compare "
                      "the mark:\n" + "\n".join(past))
    assert not unlisted, ("traces that show the restore mark stop at their restore, and their files are not "
                          "in MARKED:\n" + "\n".join(unlisted))
    assert TRACES, "no request traces found"
    print("Each wrong server's trace disagrees with our model:")
    print("\n".join(found))
    for why, n in sorted(partial.items()):
        print(f"  Followed in part, {n} traces, up to a step our model cannot take: {why}.")
    for why, n in sorted(skipped.items()):
        print(f"  Not compared, {n}: {why}.")
    for what, n in sorted(conformance_only.items()):
        print(f"  Server conformance only, {n} traces: {what}.")
    print(f"Request traces: {files} files, {runs} runs, {traces} traces replayed "
          f"({totals['traces replayed whole']} whole, {totals['traces followed in part']} in part); "
          f"{totals['arrivals']} arrivals, {totals['lookups']} lookups, {totals['reads']} head reads and "
          f"{totals['end nodes']} end nodes, {totals['end parents']} end parents, {totals['end links']} traces' "
          f"end links, {totals['probes']} probes and {totals['stamps']} traces' stamps compared; every right and "
          f"v2 trace agrees.")
    if totals["traces followed in part"]:
        links = totals["part: end links not compared"]
        links = f", {links} traces' end links" if links else ""
        print(f"  In the {totals['traces followed in part']} traces followed in part, not compared: "
              f"{totals['part: steps not followed']} steps, {totals['part: end nodes not compared']} end nodes"
              f"{links} and {totals['part: stamp sets not compared']} traces' stamps.")
    if totals["not compared: node_revision absent"]:
        print(f"  Not compared, {totals['not compared: node_revision absent']}: a replay's node_revision, absent.")
    parents = totals["not compared: end parents, not the operations model's"]
    links = totals["not compared: end links, not the operations model's"]
    if parents or links:
        print(f"  Not compared, {parents} end parents and {links} traces' end links: the upload and create "
              f"models' traces; parents and links are compared on the operations model's server only.")
    if restores["files"]:
        print(f"  Slice 11's restore traces, {restores['files']} files of MARKED, {restores['traces']} traces: "
              f"{restores['no restore']} with no restore, replayed as above; {restores['to the restore']} up to "
              f"their first restore, every step before it agreeing; {restores['stopped before']} stopped "
              f"earlier, for a reason above. The mark on an answer is not compared. Not replayed until M1r2: "
              f"the restores and the {restores['steps after']} steps from them on, with those traces' ends.")
    if totals["not compared: end links absent"]:
        print(f"  Not compared, {totals['not compared: end links absent']} traces' end links: the operations "
              f"model's traces, from an export without end links.")


if __name__ == "__main__":
    if not __debug__:
        raise SystemExit("Run without -O so assertions are enabled.")
    main()
