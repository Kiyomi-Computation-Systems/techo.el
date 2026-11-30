"""Show that surviving mutants are real behavioural bugs (scratch copies only)."""
import importlib.util
from pathlib import Path
import tempfile

HERE = Path(__file__).resolve().parent
SOURCE = (HERE / "feed_model.py").read_text()


def mutant(old, new):
    assert SOURCE.count(old) == 1, old
    d = Path(tempfile.mkdtemp(dir=HERE, prefix="mt-"))
    p = d / "feed_model.py"
    p.write_text(SOURCE.replace(old, new, 1))
    spec = importlib.util.spec_from_file_location("fm_" + d.name, p)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


C1, C2 = "1" * 48, "2" * 48

# M1: body freshness boundary ">" -> ">=" (survives all 24 cases).
m = mutant("if body.id in heads and heads[body.id].snapshot > body.answer_revision:",
           "if body.id in heads and heads[body.id].snapshot >= body.answer_revision:")
c = m.accept_page(m.Client(), None, m.Page(C1, 1, (m.Item(1, "create", "a", 1, m.Head("a", 1, 1)),)))
for attempt in range(3):
    c = m.accept_body(c, m.Body("a", 1, "current body"))  # GET answers revision 1, snapshot 1
    print(f"M1 >= : GET #{attempt + 1} answered rev 1 for snapshot 1 -> body_needed={set(c.body_needed)}")

# M2: rebuild keeps the old epoch's purged set (survives all 24 cases).
m = mutant("return Client(local=client.local, quarantine=client.quarantine + (recovery,),",
           "return Client(local=client.local, purged=client.purged, quarantine=client.quarantine + (recovery,),")
c = m.accept_page(m.Client(), None, m.Page(C1, 2, (m.Item(1, "create", "a", 1, None), m.Item(2, "purge", "a", 3, None))))
r = m.rebuild(c)  # 410 after restore from a backup taken before the purge: 'a' exists again
try:
    m.accept_page(r, None, m.Page(C2, 1, (m.Item(1, "create", "a", 1, m.Head("a", 1, 1)),)))
    print("M2 accepted")
except ValueError as e:
    print("M2 rebuild-keeps-purged: replay after 410 raises", repr(e), "-> cursor never advances")

# M3: purge does not retire the body obligation (survives all 24 cases).
m = mutant("body_needed.discard(item.id)\n            links_needed.discard(item.id)",
           "links_needed.discard(item.id)")
c = m.Client(heads=(m.Head("a", 1, 1),), body_needed=frozenset({"a"}))
c = m.accept_page(c, None, m.Page(C1, 1, (m.Item(1, "trash", "a", 2, None),)))
c = m.accept_body(c, m.Body("a", 9, "x"))  # ignored: purged; GET would 404 anyway
print("M3 purge-keeps-body-need: body_needed after purge and a body callback =", set(c.body_needed))

# M4: catch-up declared two items early (survives all 24 cases).
m = mutant("caught_up=not page.items or seq >= page.latest_seq",
           "caught_up=not page.items or seq + 2 >= page.latest_seq")
c = m.accept_page(m.Client(), None, m.Page(C1, 3, (m.Item(1, "create", "a", 1, m.Head("a", 1, 1)),)))
print("M4 off-by-two: seq", c.seq, "latest 3 caught_up =", c.caught_up)
