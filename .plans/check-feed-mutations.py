"""Mutants of the incoming core and its shell, each against the whole suite.

Slice 0h. Run directly with Python 3.10+; --report PATH writes the evidence.
The suite is the named specifications in check-feed-contract.py, then the
explorations in check-feed.py. See mutation_runner.py for what counts as
killed. The design is incoming.md.
"""

from pathlib import Path
import sys

from mutation_runner import Check, Mutant, Suite, main

ROOT = Path(__file__).resolve().parent
FILES = ("feed_model.py", "check-feed-contract.py", "check-feed.py")
F = "feed_model.py"
X = "check-feed.py"

# The 2026-11-29 review's twenty feed mutants (reviews/2026-11-29/incoming/mutate.py),
# written blind against the old model. Each keeps its name and its mistake,
# moved to where the corrected core makes that decision. One is turned round:
# the old model checked a 48-digit shape and the review removed the check;
# the corrected core checks none (I2), so its mutant adds a shape check.
REVIEW = (
    ("snapshot-ge-on-page", F, "h.snapshot > bodies[h.id].answer", "h.snapshot >= bodies[h.id].answer"),
    ("snapshot-ge-on-body", F, "held.snapshot <= body.answer", "held.snapshot < body.answer"),
    ("older-body-overwrites-newer", F, "if node.id not in bodies or node.revision > bodies[node.id].answer:",
     "if True:"),
    ("purged-reappear-allowed", F, "        if item.id in feed_tombs:\n            return True",
     "        if False:\n            return True"),
    ("cursor-shape-checked", F, "or len(page.cursor.encode()) > CURSOR_MAX:",
     'or len(page.cursor.encode()) > CURSOR_MAX or len(page.cursor) != 64 or page.cursor.strip("0123456789abcdef"):'),
    ("seq-above-latest-accepted", F, "if last > page.latest or (not sequences and page.latest > client.seq):",
     "if False:"),
    ("empty-page-cursor-change-accepted", F, "cursor = page.cursor if client.cursor is None else client.cursor",
     "cursor = page.cursor"),
    ("purge-keeps-body-need", F, "for h in client.heads if h.id not in tombs\n",
     "for h in client.heads if True\n"),
    ("purge-keeps-links-need", F, "            links.pop(item.id, None)\n            touched =", "            touched ="),
    ("refresh-reintroduces-purged-target", F,
     "taken = {e for e in edges if e[2] not in feed_tombs and e not in mine}",
     "taken = {e for e in edges if e not in mine}"),
    ("refresh-revives-purged-source", F, "    if source in dict(client.tombs):\n        return client\n",
     "    if False:\n        return client\n"),
    ("refresh-wrong-source-accepted", F, "if any(edge[0] != source for edge in edges):", "if False:"),
    ("rebuild-keeps-purged", F, "settle=frozenset(bases),\n", "settle=frozenset(bases), tombs=client.tombs,\n"),
    ("rebuild-keeps-obligations", F, "settle=frozenset(bases),\n", "settle=frozenset(bases), links=client.links,\n"),
    ("caught-up-off-by-two", F, "caught_up = last >= page.latest", "caught_up = last + 2 >= page.latest"),
    ("stale-need-not-cleared", F, "        bodies[node.id] = Body(node.id, node.revision, text)", "        pass"),
    ("snapshot-identity-unchecked", F,
     "if node is not None and (node.id != item.id or not 0 < node.snapshot <= node.revision",
     "if False and (node.id != item.id or not 0 < node.snapshot <= node.revision"),
    ("first-meeting-includes-create", F, 'if held is None and item.op != "create":', "if held is None:"),
    ("null-node-drops-only-out-edges", F, "edges = {e for e in edges if item.id not in (e[0], e[2])}",
     "edges = {e for e in edges if item.id != e[0]}"),
    ("purge-target-edge-kept-in-page", F, 'if item.op == "link" and tombs.get(target) != "feed":',
     'if item.op == "link":'),
)

# The review's five traces (output/incoming-traces.txt): each mutant puts the
# old behaviour back, and the trace's named spec fails on it.
TRACES = (
    ("read-metadata-not-folded-T1", F,
     "    if held is None or node.revision > held.revision:\n        heads[node.id] =",
     "    if held is None:\n        heads[node.id] ="),
    ("links-fence-starves-T2", F, "if epoch != client.epoch or dict(client.links).get(source, -1) != fence:",
     "if epoch != client.epoch or dict(client.links).get(source, -1) != fence or fence != client.seq:"),
    ("no-lineage-check-T3", F, '    on another revision."""\n    node = item.node',
     '    on another revision."""\n    return False\n    node = item.node'),
    ("old-epoch-read-taken-T4", F, "    if epoch != client.epoch or node.id in dict(client.tombs):\n        return client, ()",
     "    if node.id in dict(client.tombs):\n        return client, ()"),
    ("purge-keeps-touched-T5", F, "            touched = {e for e in touched if e[0] != item.id}\n", ""),
)

# Pages, cursors and catch-up.
PAGES = (
    ("never-caught-up", F, "caught_up = last >= page.latest", "caught_up = False"),
    ("empty-poll-never-caught-up", F, "        caught_up = True\n    if caught_up:", "        caught_up = False\n    if caught_up:"),
    ("short-page-finishes", F, "caught_up = last >= page.latest", "caught_up = last >= len(page.items)"),
    ("cursor-not-checkpointed", F, "        cursor = page.cursor\n        caught_up", "        cursor = client.cursor\n        caught_up"),
    ("cursor-unbounded", F,
     "if not isinstance(page.cursor, str) or not page.cursor or len(page.cursor.encode()) > CURSOR_MAX:",
     "if not isinstance(page.cursor, str) or not page.cursor:"),
    ("cursor-bound-in-characters", F, "len(page.cursor.encode()) > CURSOR_MAX", "len(page.cursor) > CURSOR_MAX"),
    ("cursor-empty-taken", F, "or not page.cursor or", "or"),
    ("stale-page-mutates", F, "if epoch != client.epoch or after != client.cursor:\n        return client, ()",
     "if epoch != client.epoch or after != client.cursor:\n        return replace(client, caught_up=False), ()"),
    ("page-epoch-unchecked", F, "if epoch != client.epoch or after != client.cursor:", "if after != client.cursor:"),
    ("sequence-gap-accepted", F,
     "if sequences != tuple(range(client.seq + 1, client.seq + 1 + len(sequences))):", "if False:"),
    ("link-item-without-link-taken", F, "if item.op in LINK_OPS and item.link is NO_LINK:", "if False:"),
    ("checkpoint-loses-obligation", F,
     "links=tuple(sorted(links.items(), key=lambda kv: kv[0])),\n                   touched=frozenset(touched)",
     "links=client.links,\n                   touched=frozenset(touched)"),
)

# Heads and bodies.
HEADS = (
    ("event-revision-guards-head", F, "if held is None or node.revision > held.revision:\n            heads[item.id]",
     "if held is None or item.revision > held.revision:\n            heads[item.id]"),
    ("head-regresses", F, "if held is None or node.revision > held.revision:\n            heads[item.id]",
     "if True:\n            heads[item.id]"),
    ("page-head-snapshot-not-kept", F,
     "            heads[item.id] = replace(held, snapshot=max(held.snapshot, node.snapshot))", "            pass"),
    ("revision-not-snapshot", F, "h.snapshot > bodies[h.id].answer", "h.revision > bodies[h.id].answer"),
    ("snapshot-never-refreshes", F, "h.snapshot > bodies[h.id].answer", "h.snapshot > h.snapshot"),
    ("body-response-clears-newer-need", F, "        bodies[node.id] = Body(node.id, node.revision, text)",
     "        bodies[node.id] = Body(node.id, node.revision + 9, text)"),
    ("late-body-revives-purge", F, "if epoch != client.epoch or node.id in dict(client.tombs):\n        return client, ()",
     "if epoch != client.epoch:\n        return client, ()"),
    ("fold-loses-snapshot", F,
     "        heads[node.id] = replace(node, snapshot=held.snapshot if held else 0)\n        events =",
     "        heads[node.id] = node\n        events ="),
    ("read-moves-head-back", F,
     "    if held is None or node.revision > held.revision:\n        heads[node.id] =",
     "    if True:\n        heads[node.id] ="),
    ("unknown-operation-lost", F, "    for item in page.items:\n        feed_tombs =",
     '    for item in page.items:\n        if item.op == "future-op":\n            continue\n        feed_tombs ='),
)

# Links and the per-source fence.
LINKS = (
    ("reverse-edge-order", F, "    for item in page.items:\n        feed_tombs =",
     "    for item in reversed(page.items):\n        feed_tombs ="),
    ("unlink-ignored", F, "                else:\n                    edges.discard(edge)",
     '                elif item.op == "link":\n                    edges.discard(edge)'),
    ("first-meeting-links-lost", F, 'if held is None and item.op != "create":', "if False:"),
    ("legacy-link-lost", F, "            if item.link is None:\n                links.setdefault(item.id, None)",
     "            if item.link is None:\n                pass"),
    ("links-wipe-other-source", F, "kept = {e for e in client.edges if e[0] != source or e in mine}",
     "kept = set(mine)"),
    ("links-touched-ignored", F, "mine = {e for e in client.touched if e[0] == source}", "mine = set()"),
    ("touched-not-recorded", F, "                if links.get(item.id) is not None:\n                    touched.add(edge)",
     "                if False:\n                    touched.add(edge)"),
    ("links-sent-keeps-touched", F, "touched=frozenset(e for e in client.touched if e[0] != source))",
     "touched=client.touched)"),
    ("links-fence-not-recorded", F, "    links[source] = client.seq", "    links[source] = 0"),
    ("links-answer-keeps-obligation", F, "    del links[source]\n", "    pass\n"),
    ("links-answer-keeps-touched", F, "touched=frozenset(client.touched - mine))", "touched=client.touched)"),
    ("links-answer-epoch-unchecked", F, "if epoch != client.epoch or dict(client.links).get(source, -1) != fence:",
     "if dict(client.links).get(source, -1) != fence:"),
    ("links-needed-reads-the-gone", F, "return frozenset(s for s, _ in client.links if s not in tombs)",
     "return frozenset(s for s, _ in client.links)"),
)

# Purges and a read's 404.
PURGES = (
    ("null-head-link-reapplied", F, "            touched = {e for e in touched if e[0] != item.id}\n            continue",
     "            touched = {e for e in touched if e[0] != item.id}\n            if item.link not in (None, NO_LINK):\n"
     "                edges.add((item.id, *item.link))\n            continue"),
    ("purge-retires-our-requests", F, "            touched = {e for e in touched if e[0] != item.id}\n            continue",
     "            touched = {e for e in touched if e[0] != item.id}\n            own = [o for o in own if o.id != item.id]\n"
     "            continue"),
    ("purge-told-every-time", F, '            if tombs.get(item.id) != "feed":\n                events.append(("purged", item.id))',
     '            if True:\n                events.append(("purged", item.id))'),
    ("purge-never-told", F, '            if tombs.get(item.id) != "feed":\n                events.append(("purged", item.id))',
     '            if False:\n                events.append(("purged", item.id))'),
    ("feed-purge-keeps-read-tomb", F, '            tombs[item.id] = "feed"', '            tombs.setdefault(item.id, "feed")'),
    ("read-404-ignored", F, '    tombs[node] = "read"\n    return replace(client, tombs=tuple(sorted(tombs.items())), caught_up=False)',
     "    return client"),
    ("read-404-asks-no-poll", F, "return replace(client, tombs=tuple(sorted(tombs.items())), caught_up=False)",
     "return replace(client, tombs=tuple(sorted(tombs.items())))"),
    ("read-404-epoch-unchecked", F, "    if epoch != client.epoch or node in dict(client.tombs):\n        return client\n",
     "    if node in dict(client.tombs):\n        return client\n"),
    ("read-404-final", F, '        tombs = {k: how for k, how in tombs.items() if how != "read"}\n', ""),
    ("read-404-not-lifted-by-page", F, '        if tombs.get(item.id) == "read":\n', "        if False:\n"),
)

# Lineage: rollback detection.
LINEAGE = (
    ("fingerprint-unchecked-on-page", F,
     "        if _two_updated(heads.get(item.id), node.revision, node.updated):\n            return True",
     "        if False:\n            return True"),
    ("own-revision-by-another-unchecked", F,
     "if o.id == item.id and o.revision == item.revision and o.request != item.request:", "if False:"),
    ("own-request-elsewhere-unchecked", F, "if o.request == item.request and o.revision != item.revision:", "if False:"),
    ("unanswered-request-judged", F, "            if not o.revision:\n                continue",
     "            if False:\n                continue"),
    ("link-row-judged-as-maker", F, "    if item.op in REVISION_OPS:\n        for o in own:", "    if True:\n        for o in own:"),
    ("unknown-op-judged-as-maker", F, "    if item.op in REVISION_OPS:\n        for o in own:",
     "    if item.op not in LINK_OPS:\n        for o in own:"),
    ("latest-below-seq-unchecked", F, "    if page.latest < client.seq:\n", "    if False:\n"),
    ("read-floor-unchecked", F, "    if node.revision < floor:", "    if False:"),
    ("read-floor-off-by-one", F, "    if node.revision < floor:", "    if node.revision < floor - 1:"),
    ("read-fingerprint-unchecked", F,
     "    if _two_updated(held, node.revision, node.updated):\n        return client, ((",
     "    if False:\n        return client, (("),
    ("answer-fingerprint-unchecked", F, "    if _two_updated(head_of(client, mine.id), revision, updated):",
     "    if False:"),
)

# Our own writes in the feed.
OWN = (
    ("landing-not-recognised", F,
     "mine = next((o for o in own if o.request is not None and o.request == item.request), None)", "mine = None"),
    ("landing-kept-provisional", F, "            own.remove(mine)\n", "            pass\n"),
    ("unconfirmed-landing-ignored", F, "if any(o.revision and o.request in since for o in own):", "if False:"),
    ("unconfirmed-landing-judged-by-any-page", F, "if any(o.revision and o.request in since for o in own):",
     "if any(o.revision for o in own):"),
    ("unconfirmed-landing-judged-before-caught-up", F, "    if caught_up:\n        # Caught up past",
     "    if True:\n        # Caught up past"),
    ("old-answer-provisional", F, "    if epoch != client.epoch:\n        return replace(client, settle=client.settle | {mine.id}), ()",
     "    if False:\n        return replace(client, settle=client.settle | {mine.id}), ()"),
    ("answer-asks-no-poll", F, "return replace(client, own=tuple(own), caught_up=False), ()",
     "return replace(client, own=tuple(own)), ()"),
    ("apply-before-landing-carried", F, "            and not any(o.id == node and o.revision for o in client.own))",
     "            and True)"),
    ("apply-while-settling", F, "and node not in dict(client.tombs) and node not in client.settle",
     "and node not in dict(client.tombs)"),
    ("apply-on-a-gone-node", F, "and node not in dict(client.tombs) and node not in client.settle",
     "and node not in client.settle"),
    ("provisional-counts-unanswered", F, "return frozenset(o.request for o in client.own if o.revision)",
     "return frozenset(o.request for o in client.own)"),
    ("link-answer-provisional", F, "    if mine is None or mine.link:\n        return client, ()",
     "    if mine is None:\n        return client, ()"),
    ("link-200-kept", F, "status not in (200, 404)", "status not in (404,)"),
    ("link-201-retired", F, "status not in (200, 404)", "status not in (200, 201, 204, 404)"),
    ("no-echo-provisional", F, "    if not echoes:\n        return forget(client, request), ()",
     "    if False:\n        return forget(client, request), ()"),
    ("freeze-duplicates", F, "    if any(o.request == request for o in client.own):\n        return client",
     "    if False:\n        return client"),
    ("forget-keeps", F, "return replace(client, own=tuple(o for o in client.own if o.request != request))",
     "return client"),
)

# The rebuild, the scan and drained.
REBUILD = (
    ("rebuild-keeps-epoch", F, "return Client(epoch=client.epoch + 1,", "return Client(epoch=client.epoch,"),
    ("rebuild-keeps-cursor", F, "settle=frozenset(bases),\n",
     "settle=frozenset(bases), cursor=client.cursor, seq=client.seq,\n"),
    ("rebuild-keeps-answers", F, "own = tuple(Own(o.request, o.id) for o in client.own)", "own = client.own"),
    ("rebuild-forgets-requests", F, "own = tuple(Own(o.request, o.id) for o in client.own)", "own = ()"),
    ("rebuild-settles-nothing", F, "settle=frozenset(bases),\n", "settle=frozenset(),\n"),
    ("settled-keeps", F, "return replace(client, settle=client.settle - {node})", "return client"),
    ("scan-restarts-midway", F, "if epoch != client.epoch or client.cursor is not None or client.seq:",
     "if epoch != client.epoch:"),
    ("listing-epoch-unchecked", F, "    if epoch != client.epoch:\n        return client, ()\n    heads = {h.id: h for h in client.heads}\n    links",
     "    heads = {h.id: h for h in client.heads}\n    links"),
    ("listing-brings-back-the-purged", F, "        if node.id in tombs:\n            continue\n", ""),
    ("listing-regresses-head", F,
     "        if held is None or node.revision > held.revision:\n            heads[node.id] = replace(node, snapshot=held.snapshot if held else 0)\n        links",
     "        if True:\n            heads[node.id] = replace(node, snapshot=held.snapshot if held else 0)\n        links"),
    ("listing-owes-no-links", F, "        links.setdefault(node.id, None)\n    return replace(client, heads=_sorted(heads),\n",
     "    return replace(client, heads=_sorted(heads),\n"),
    ("listing-fingerprint-unchecked", F,
     "        if _two_updated(held, node.revision, node.updated):\n            return client, ((",
     "        if False:\n            return client, (("),
    ("drained-ignores-caught-up", F, "return (client.caught_up and not body_needed(client)",
     "return (True and not body_needed(client)"),
    ("drained-ignores-bodies", F, "not body_needed(client) and not client.links", "not client.links"),
    ("drained-ignores-links", F, "not body_needed(client) and not client.links", "not body_needed(client)"),
    ("drained-ignores-reads", F, 'and not any(how == "read" for _, how in client.tombs)', "and True"),
    ("drained-ignores-settle", F, "and not client.settle and not provisional(client))", "and not provisional(client))"),
    ("drained-ignores-landings", F, "and not client.settle and not provisional(client))", "and not client.settle)"),
)

# Settle (I1).
SETTLE = (
    ("settle-fingerprint-ignored", F,
     "if head.revision == base.revision and base.updated and head.updated == base.updated and frozen not in held:",
     "if False:"),
    ("settle-head-holding-the-save-merged", F, '    if frozen is None and latest == current:\n        return "adopt"',
     '    if False:\n        return "adopt"'),
    ("settle-no-dead", F, '    if head is None:\n        return "dead"', '    if head is None:\n        return "review"'),
    ("settle-fingerprint-ignores-updated", F,
     "if head.revision == base.revision and base.updated and head.updated == base.updated and frozen not in held:",
     "if head.revision == base.revision and frozen not in held:"),
    ("settle-assumes-unknown", F, '            return ("lookup", request)',
     "            found = {**found, request: (None, head.revision)}"),
    ("settle-asks-once", F, "        if answer is None or (answer[0] is None and answer[1] != head.revision):",
     "        if answer is None:"),
    ("settle-kept-not-asked", F, "(frozen, base.request, *kept)", "(frozen, base.request)"),
    ("settle-landings-ignored", F, "    if landings:\n", "    if False:\n"),
    ("settle-oldest-landing", F, "        revision, request = max(landings)", "        revision, request = min(landings)"),
    ("settle-own-base-found-ignored", F,
     '        if request == base.request and revision == base.revision:\n            return "confirmed"',
     '        if False:\n            return "confirmed"'),
    ("settle-place-ignored", F, "    if head.revision == base.revision and current == whole:\n        return \"confirmed\"\n    if frozen is not None and head",
     "    if head.revision == base.revision and current[:2] == whole[:2]:\n        return \"confirmed\"\n    if frozen is not None and head"),
    ("settle-place-needs-no-proof", F, "    place = latest[2] == base.place or current[2] == base.place",
     "    place = True"),
    ("settle-same-revision-content-ignored", F,
     '    if head.revision == base.revision and current == whole:\n        return "confirmed"',
     '    if False:\n        return "confirmed"'),
    ("settle-frozen-never-retired", F, "    if frozen is not None and head.revision > base.revision:\n",
     "    if False:\n"),
    ("settle-frozen-retired-at-its-revision", F, "    if frozen is not None and head.revision > base.revision:\n",
     "    if frozen is not None and head.revision >= base.revision:\n"),
    ("settle-adopt-over-frozen", F, '    if frozen is None and latest == current:\n        return "adopt"',
     '    if latest == current:\n        return "adopt"'),
    ("settle-lost-own-base-adopted", F, '        return "review"      # our write, and this lineage does not hold it',
     "        pass"),
    ("settle-frozen-may-apply-merged", F, '        return "review"      # it may still apply with If-Match base.revision',
     "        pass"),
    ("settle-nothing-local-reviews", F, '    if latest == whole:\n        return "adopt"', '    if False:\n        return "adopt"'),
    ("settle-unchanged-field-needs-proof", F, "    body = latest[0] == base.body or current[0] == base.body",
     "    body = current[0] == base.body"),
    ("settle-remote-unchanged-not-proof", F, "    body = latest[0] == base.body or current[0] == base.body",
     "    body = latest[0] == base.body"),
    ("settle-unchanged-tags-need-proof", F, "    tags = latest[1] == base.tags or current[1] == base.tags",
     "    tags = current[1] == base.tags"),
    ("settle-copy-proves-nothing", F, "            body = body or copy[0] == base.body", "            body = body"),
    ("settle-copy-tags-of-a-metadata-revision", F, "            tags = tags or (kept_copy and copy[1] == base.tags)",
     "            tags = tags or copy[1] == base.tags"),
    ("settle-copy-of-the-base-revision", F, '            return ("copy", base.snapshot)',
     '            return ("copy", base.revision)'),
    ("settle-unknown-snapshot-reads", F, "    if not (body and tags) and base.snapshot:", "    if not (body and tags):"),
)

# The shell's rules in the model (check-feed.py): only the explorations see them.
SHELL = (
    ("shell-floor-after-a-412-is-the-base", X,
     'l.base.revision + 1 if n == "a" and l.stale else 0', 'l.base.revision if n == "a" and l.stale else 0'),
    ("shell-read-floor-ignored", X, 'yield f"read {n}", send(w, "get", (n, floor))',
     'yield f"read {n}", send(w, "get", (n, 0))'),
    ("shell-page-asked-with-no-landings", X, 'send(w, "page", (c.cursor, F["provisional"](c)))',
     'send(w, "page", (c.cursor, frozenset()))'),
    ("shell-no-poll-for-a-landing", X, 'return (not c.caught_up or F["provisional"](c) or c.seq != len(s.rows)',
     "return (not c.caught_up or c.seq != len(s.rows)"),
    ("shell-dead-not-settled", X, 'bases = {"a"} if w.local.end in ("", "dead") else set()',
     'bases = {"a"} if w.local.end == "" else set()'),
    ("shell-dead-retires-ids", X,
     "    kept = l.kept + (((l.frozen, l.sent, l.expected),) if l.frozen else ())\n    return l._replace(end=\"dead\"",
     "    kept = l.kept\n    return l._replace(end=\"dead\""),
    ("shell-lookup-head-not-recorded", X, "            asked = F[\"head_of\"](c, \"a\").revision",
     "            asked = 0"),
    ("shell-answer-place-from-what-was-sent", X,
     "        updated, tags, place = node.updated, node.meta[0], node.meta[1]",
     "        updated, tags, place = node.updated, node.meta[0], sent[2]"),
)

# The review of slice 0h (2026-12-02): its blind mutants, written against the
# core as first handed back, moved to the corrected code under their names.
REVIEW_0H = (
    ("first-meet-update-owes-nothing", F,
     '        if held is None and item.op != "create":\n            links.setdefault(item.id, None)',
     '        if held is None and item.op not in ("create", "update"):\n            links.setdefault(item.id, None)'),
    ("link-to-read-tombed-target-dropped", F, 'if item.op == "link" and tombs.get(target) != "feed":',
     'if item.op == "link" and target not in tombs:'),
    ("settle-same-content-any-revision", F,
     '    if head.revision == base.revision and current == whole:\n        return "confirmed"',
     '    if current == whole:\n        return "confirmed"'),
    ("answer-fingerprint-with-unknown-updated", F,
     "    return held is not None and updated and held.revision == revision and held.updated != updated",
     "    return held is not None and held.revision == revision and held.updated != updated"),
    ("read-tomb-lifted-by-any-page", F, "    if caught_up:\n        # Caught up past a read's 404",
     '    tombs = {k: how for k, how in tombs.items() if how != "read"}\n    if caught_up:\n'
     "        # Caught up past a read's 404"),
    ("own-landing-only-for-revision-ops", F,
     "        mine = next((o for o in own if o.request is not None and o.request == item.request), None)",
     "        mine = next((o for o in own if o.request is not None and o.request == item.request"
     " and item.op in REVISION_OPS), None)"),
    ("own-row-skips-the-head", F,
     '            events.append(("landed", item.request, item.id, item.revision, item.node))\n',
     '            events.append(("landed", item.request, item.id, item.revision, item.node))\n'
     "            if item.node is not None and item.op not in LINK_OPS:\n                continue\n"),
    ("target-waits-on-unanswered-requests", F, "and not any(o.id == node and o.revision for o in client.own))",
     "and not any(o.id == node for o in client.own))"),
    ("settle-landed-at-head-revision", F, '            return ("landed", request, revision)',
     '            return ("landed", request, head.revision)'),
    ("links-answer-clears-every-touched", F, "                   touched=frozenset(client.touched - mine))",
     "                   touched=frozenset())"),
    ("fingerprint-skipped-for-unknown-snapshot", F,
     "    return held is not None and updated and held.revision == revision and held.updated != updated",
     "    return held is not None and held.snapshot and updated and held.revision == revision"
     " and held.updated != updated"),
    ("node-gone-demotes-feed-tomb", F,
     '    if epoch != client.epoch or node in dict(client.tombs):\n        return client\n    tombs = dict(client.tombs)\n'
     '    tombs[node] = "read"',
     '    if epoch != client.epoch or dict(client.tombs).get(node) == "read":\n        return client\n'
     '    tombs = dict(client.tombs)\n    tombs[node] = "read"'),
    ("landing-retires-every-request-on-the-node", F, "            own.remove(mine)",
     "            own = [o for o in own if o.id != mine.id]"),
    ("landing-confirmed-by-a-row-at-its-revision", F,
     "        mine = next((o for o in own if o.request is not None and o.request == item.request), None)",
     "        mine = next((o for o in own if (o.request is not None and o.request == item.request)"
     " or (o.revision and o.id == item.id and o.revision == item.revision)), None)"),
    ("since-judges-every-landing", F, "        if any(o.revision and o.request in since for o in own):",
     "        if since and any(o.revision for o in own):"),
)

# Killed by the explorations alone (the fix round's item 4): the fingerprint
# gone everywhere, and the old behaviour of the review's T2 and T3.
ALONE = ("check-feed.py",)
EXPLORATION = (
    ("no-fingerprint", F,
     "    return held is not None and updated and held.revision == revision and held.updated != updated",
     "    return False", (), ALONE),
    ("global-links-fence", F, "if epoch != client.epoch or dict(client.links).get(source, -1) != fence:",
     "if epoch != client.epoch or dict(client.links).get(source, -1) != fence or fence != client.seq:", (), ALONE),
    ("no-page-fingerprint", F,
     "        if _two_updated(heads.get(item.id), node.revision, node.updated):\n            return True",
     "        if False:\n            return True", (), ALONE),
)

# Slice M1r2: the restore mark (restore-mark.md), one mutant a rule.
MARK = (
    ("m1r2-mark-ignored", F, '    if mark != client.mark:\n        return replace(client, suspect=mark), "sync"',
     '    if False:\n        return replace(client, suspect=mark), "sync"'),
    ("m1r2-wrong-mark-answer-settles", F, '    if mark in client.left:\n        return client, "drop"',
     '    if mark in client.left:\n        return client, "take"'),
    ("m1r2-rebuild-keeps-no-old-mark", F,
     "left = client.left | ({client.mark} if mark is not None and client.mark not in (None, mark) else set())",
     "left = client.left"),
    ("m1r2-no-mark-held-as-covered", F,
     "return frozenset(request for request, mark in marks if mark is not None and mark in client.left)",
     "return frozenset(request for request, mark in marks if mark is None or mark in client.left)"),
    ("m1r2-hold-skipped-lookup-skipped", F,
     "head.updated == base.updated and frozen not in held:", "head.updated == base.updated:"),
    ("m1r2-held-unknown-not-final", F, "    if frozen is not None and frozen in held:\n", "    if False:\n"),
    ("m1r2-resend-without-comparing", F,
     '        if head.revision == base.revision and current == whole:\n            return "confirmed"   # the node',
     '        if True:\n            return "confirmed"   # the node'),
    ("m1r2-resend-on-revision-only", F,
     '        if head.revision == base.revision and current == whole:\n            return "confirmed"   # the node',
     '        if head.revision == base.revision:\n            return "confirmed"   # the node'),
    ("m1r2-server-ignores-the-mark", X, "        if s.shows and mark is not None and mark != s.mark:",
     "        if False:"),
    ("m1r2-no-mark-is-a-restore", F, '    if mark is None:\n        return client, "take"',
     '    if mark is None:\n        return client, "restored"'),
    ("m1r2-first-mark-kept-from-the-answer", F, '    if mark != client.mark:\n        return replace(client, suspect=mark), "sync"',
     '    if client.mark is None:\n        return replace(client, mark=mark), "take"\n'
     '    if mark != client.mark:\n        return replace(client, suspect=mark), "sync"'),
    ("m1r2-late-mark-taken-as-a-restore", F, '    if mark == client.mark:\n        return c, "late"',
     '    if False:\n        return c, "late"'),
    ("m1r2-sync-read-never-sent", X, '        elif room and wkey("mark", ("mark",)) not in w.waiting:', '        elif False:'),
    # Round 3 (the M1r2 review's third round).
    ("m1r3-seen-mark-takes-while-syncing", F, '    if client.suspect is not None:\n        return client, "drop"\n', ''),
    ("m1r3-stripped-restored-ignored", F, '    if client.suspect is None and sent == client.mark:', '    if False:'),
    ("m1r3-stripped-restored-of-an-older-mark-syncs", F, '    if client.suspect is None and sent == client.mark:',
     '    if client.suspect is None:'),
    ("m1r3-sync-never-stalls", F, '    if client.sync_sends >= SYNC_BUDGET:\n        return replace(client, sync_stalled=True), False',
     '    if False:\n        return replace(client, sync_stalled=True), False'),
    ("m1r3-resume-keeps-the-count", F, '    return replace(client, sync_stalled=False, sync_sends=0)',
     '    return replace(client, sync_stalled=False)'),
    ("m1r3-leave-keeps-the-mark-now", F, '    return frozenset((left | {shown, synced}) - {mark, None, UNSHOWN})',
     '    return frozenset((left | {shown, synced}) - {None, UNSHOWN})'),
    ("m1r3-strip-stall-never-ends-the-drain", X, '    if not (w.client.sync_stalled and w.strips):', '    if True:'),
    ("m1r2-seen-mark-takes-now", F, "def seen_mark(client, mark):", "def seen_mark(client, mark, now=None):"),
    ("m1r2-stripped-restored-ignored", X, '        if m.epoch == c.epoch and m.session == w.session and m.mark is None:',
     '        if False:'),
    ("m1r2-held-found-called-lost", F, "    if landings:\n", "    if landings and frozen not in held:\n"),
    ("m1r2-held-request-never-resent", F, '            return "confirmed"   # the node as it was',
     '            return "review"   # the node as it was'),
    ("m1r2-confirmed-keeps-the-old-mark", X,
     "local=l._replace(base=replace(l.base, mark=c.mark)))", "local=l)"),
    # The M1r2 review's round. A restored refusal never meets the live epoch (the reviewer's probe counted
    # 6,086 reaching put_answer, none live): `put_answer` now asserts it, and the mutant that took one as a
    # plain 412 there, unreachable, is gone. Settle forgets a held kept request, which never lands.
    ("m1r2-settle-keeps-held-kept-requests", X,
     '        c = F["forget"](c, request)    # its lookup said unknown_request, final: every copy carried a mark',
     '        pass    # its lookup said unknown_request, final: every copy carried a mark'),
)

SURVIVORS = {}

SUITE = Suite(
    title="Incoming core mutation evidence",
    intro=("Mutants of the incoming core, [feed_model.py](feed_model.py), and of the shell rules in its\n"
           "model, [check-feed.py](check-feed.py), against the named specifications in\n"
           "[check-feed-contract.py](check-feed-contract.py), then the model's explorations. Slice 0h; the\n"
           "design is [incoming.md](incoming.md). The 2026-11-29 review's twenty feed mutants keep their\n"
           "names, each moved to where the corrected core makes that decision; one is turned round:\n"
           "cursor-shape-checked adds the shape check whose removal the review mutated, since the core\n"
           "now checks no shape (I2). The `-T1` to `-T5` mutants put back the old behaviour of the\n"
           "review's five traces. The blind mutants of the review of slice 0h itself are here under their\n"
           "names; three mutants (no-fingerprint, global-links-fence, no-page-fingerprint) run against the\n"
           "explorations alone, to show the model by itself catches them."),
    files=FILES,
    checks=(Check("check-feed-contract.py", "unittest", (sys.executable, "-B", "{dir}/check-feed-contract.py"),
                  prefix="test_"),
            Check("check-feed.py", "script", (sys.executable, "-B", "{dir}/check-feed.py"), timeout=3600)),
    mutants=tuple(Mutant(*row) for row in REVIEW + TRACES + PAGES + HEADS + LINKS + PURGES + LINEAGE + OWN
                  + REBUILD + SETTLE + SHELL + REVIEW_0H + EXPLORATION + MARK),
    expected_survivors=SURVIVORS,
)

if __name__ == "__main__":
    main(SUITE)
