"""Named specs of the operation queue (slice 0d). Run with Python 3.10+.

Each spec drives check-operations.py through a named trace, every step
checked as the explorations check it, and asserts what the server and the
client end with and what was sent. Groups follow operations.md: the answer
rows of the parameter tables (A, B), the queue (C), the rebase (D),
dependencies (E), cancel (F), links (G), tag commands (H), the re-check (I)
and a child waiting on a review (J); and the review's B1, D9 and T3; the
restore mark (M1r2); re-key and keep-local (M3e0).
Every spec is watched failing by a mutant in check-operations-mutations.py.
"""

from pathlib import Path
from runpy import run_path
import unittest

HERE = Path(__file__).resolve().parent
M = run_path(str(HERE / "check-operations.py"))
body, note, folder, seed, Config = M["body"], M["note"], M["folder"], M["seed"], M["Config"]
Node, Req, Ans = M["Node"], M["Req"], M["Ans"]


def task(rev=1, parent=None, status="TODO", text="t0"):
    return Node("task", rev, "active", parent, text, status=status)


class Run:
    """A world stepped by label. A label names one enabled event: exactly, or as the start of one."""

    def __init__(self, nodes, script=(), peer=(), start=None):
        self.cfg = Config("spec", (), script=tuple(script), peer=tuple(peer), peers=len(peer), losses=9,
                          crashes=9, resends=True, precise=False)
        self.w = start or seed(nodes)
        self.sent = []

    def step(self, label):
        found = [(lab, after) for lab, after in M["edges_of"](self.w, self.cfg)
                 if lab == label or lab.startswith(label + " ")]
        exact = [x for x in found if x[0] == label]
        found = exact or found
        if len(found) != 1:
            raise AssertionError(f"{label!r} names {len(found)} enabled events: "
                                 f"{[lab for lab, _ in M['edges_of'](self.w, self.cfg)]}")
        lab, after = found[0]
        M["check"](self.w, lab, after, self.cfg)
        self.note_sent(after)
        self.w = after._replace(decided=None)
        return self

    def do(self, *labels):
        for label in labels:
            self.step(label)
        return self

    def note_sent(self, after):
        for m in dict.fromkeys(after.wire):
            if isinstance(m, Req):
                self.sent += [(m.node, m.op, m.rid)] * max(0, after.wire.count(m) - self.w.wire.count(m))

    def drain(self, resolve=False):
        cfg = self.cfg._replace(resolve=resolve)
        for _ in range(M["DRAIN_BOUND"]):
            label, after = M["drain_events"](self.w, cfg)
            if label is None:
                M["check_end"](self.w, cfg)
                return self
            M["check"](self.w, label, after, cfg)
            self.note_sent(after)
            self.w = after._replace(decided=None)
        raise AssertionError("the drain did not end")

    def rec(self, n):
        return M["rec"](self.w.client, n)

    def node(self, n):
        return M["live"](self.w.server, n)

    def end(self, n):
        return M["node_end"](self.w.client, n)

    def ops(self, n):
        return [op for node, op, _ in self.sent if node == n]


def make(n, kind="note", parent=None, text=None, **kw):
    return ("make", n, kind, parent, body(text or f"{n.lower()}0", **kw), None)


def quirky(nodes, *quirks):
    """A seed whose server behaves, where the guide is silent, the other way from this build."""
    w = seed(nodes)
    return w._replace(server=w.server._replace(quirks=frozenset(quirks)))


class AnswerRows(unittest.TestCase):
    """A and B: each class's applied answer, replay, 412, 404 and refusal, as the tables say."""

    def test_create_201_is_the_base(self):
        r = Run({}, [make("P", "project")]).do("user make P", "dispatch P create", "serve P1 P",
                                               "deliver P1 P 201")
        self.assertEqual((r.rec("P").base, r.rec("P").ph), (r.node("P"), "idle"))

    def test_replace_200_base_is_the_answer_and_the_slot_leaves(self):
        r = Run({"N": note()}, [("save", "N", body("n1"))]).do("user save N", "dispatch N replace",
                                                              "serve N1 N", "deliver N1 N 200")
        self.assertEqual((r.rec("N").base.rev, r.rec("N").base.text, r.rec("N").queue), (2, "n1", ()))

    def test_move_200_takes_parent_and_revision(self):
        r = Run({"N": note(), "P": folder()}, [("move", "N", "P")]).do(
            "user move N P", "dispatch N move", "serve N1 N", "deliver N1 N 200")
        self.assertEqual((r.rec("N").base.parent, r.rec("N").base.rev), ("P", 2))

    def test_task_command_200_takes_status_and_keeps_prose(self):
        r = Run({"T": task()}, [("save", "T", body("t1")), ("done", "T")]).do(
            "user save T", "user done T", "dispatch T replace", "serve T1 T", "deliver T1 T 200",
            "dispatch T done", "serve T2 T", "deliver T2 T 200")
        self.assertEqual((r.rec("T").base.status, r.rec("T").base.text, r.rec("T").base.rev), ("DONE", "t1", 3))

    def test_archived_base_still_takes_writes(self):
        r = Run({"N": note()}, [("archive", "N"), ("save", "N", body("n1"))]).do(
            "user archive N", "user save N", "dispatch N archive", "serve N1 N", "deliver N1 N 200",
            "dispatch N replace", "serve N2 N", "deliver N2 N 200")
        self.assertEqual((r.node("N").state, r.node("N").text), ("archived", "n1"))

    def test_purge_204_ends_purged(self):
        r = Run({"N": note(state="trashed")}, [("purge", "N")]).do(
            "user purge N", "dispatch N purge", "serve N1 N", "deliver N1 N 204")
        self.assertEqual(r.rec("N").ph, "purged")

    def test_purge_replay_of_a_purged_node_ends_purged(self):
        r = Run({"N": note(state="trashed")}, [("purge", "N")]).do(
            "user purge N", "dispatch N purge", "serve N1 N", "lose N1 N", "recover N", "serve N1 N",
            "deliver N1 N 200")
        self.assertEqual(r.rec("N").ph, "purged")

    def test_purge_404_when_a_peer_purged_first_ends_purged_not_dead(self):
        r = Run({"N": note(state="trashed")}, [("purge", "N")], [("purge", "N")]).do(
            "user purge N", "dispatch N purge", "peer purge N", "serve N1 N", "deliver N1 N 404")
        self.assertEqual(r.rec("N").ph, "purged")

    def test_a_replace_404_is_dead(self):
        r = Run({"N": note()}, [("save", "N", body("n1"))], [("trash", "N"), ("purge", "N")]).do(
            "user save N", "dispatch N replace", "peer trash N", "peer purge N", "serve N1 N", "deliver N1 N 404")
        self.assertEqual(r.rec("N").ph, "dead")

    def test_replay_at_its_revision_adopts(self):
        r = Run({"N": note(), "P": folder()}, [("move", "N", "P")]).do(
            "user move N P", "dispatch N move", "serve N1 N", "lose N1 N", "recover N", "serve N1 N",
            "deliver N1 N 200")
        self.assertEqual((r.rec("N").base.parent, r.rec("N").base.rev, r.rec("N").ph), ("P", 2, "idle"))

    def test_task_replay_past_its_revision_reads_the_copy(self):
        r = Run({"T": task()}, [("done", "T")], [("edit", "T")]).do(
            "user done T", "dispatch T done", "serve T1 T", "lose T1 T", "peer edit T", "recover T",
            "serve T1 T", "deliver T1 T 200")
        self.assertEqual((r.rec("T").ph, r.rec("T").copy), ("read", 2))
        r.do("read T")
        self.assertEqual((r.rec("T").base.rev, r.rec("T").base.status, r.rec("T").ph), (3, "DONE", "idle"))

    def test_move_replay_past_its_revision_computes_its_effect(self):
        r = Run({"N": note(), "P": folder()}, [("move", "N", "P")], [("edit", "N")]).do(
            "user move N P", "dispatch N move", "serve N1 N", "lose N1 N", "peer edit N", "recover N",
            "serve N1 N", "deliver N1 N 200")
        tb = r.rec("N").tb
        self.assertEqual((r.rec("N").copy, tb and tb.parent, tb and tb.rev), (None, "P", 2))
        r.do("read N")
        self.assertEqual((r.rec("N").base.rev, r.rec("N").base.parent, r.rec("N").ph), (3, "P", "idle"))

    def test_lifecycle_replay_past_its_revision_computes_its_effect(self):
        r = Run({"N": note()}, [("archive", "N")], [("edit", "N")]).do(
            "user archive N", "dispatch N archive", "serve N1 N", "lose N1 N", "peer edit N", "recover N",
            "serve N1 N", "deliver N1 N 200", "read N")
        self.assertEqual((r.rec("N").base.state, r.rec("N").base.rev, r.rec("N").queue), ("archived", 3, ()))

    def test_echoed_412_is_final_and_rebases(self):
        r = Run({"N": note(), "P": folder()}, [("move", "N", "P")], [("edit", "N")]).do(
            "user move N P", "peer edit N", "dispatch N move", "serve N1 N", "deliver N1 N 412", "read N")
        self.assertEqual((r.rec("N").base.rev, r.rec("N").queue[0].op), (2, "move"))
        r.do("dispatch N move", "serve N2 N", "deliver N2 N 200")
        self.assertEqual((r.node("N").parent, r.node("N").text), ("P", "peer"))

    def test_refusal_gives_its_id_up_and_sends_nothing_on_its_own(self):
        # A peer trashes P after the move is queued: the client's base of P is stale, and the send is
        # refused.
        r = Run({"N": note(), "P": folder()}, [("move", "N", "P")], [("trash", "P")]).do(
            "user move N P", "peer trash P")
        r.do("dispatch N move", "serve N1 N", "deliver N1 N 409")
        self.assertEqual((r.rec("N").ph, [g.rid for g in r.rec("N").given]), ("refused", ["N1"]))
        r.drain()
        self.assertEqual(r.ops("N"), ["move"])

    def test_request_id_reused_stops(self):
        r = Run({"N": note()}, [("save", "N", body("n1"))]).do("user save N", "dispatch N replace")
        r.w = r.w._replace(server=r.w.server._replace(ids=(("N1", ("N", "update", 9, None, None)),)))
        r.do("serve N1 N", "deliver N1 N 409")
        self.assertEqual(r.rec("N").ph, "stopped")

    def test_budget_stalls_and_resume_sends_the_same_request(self):
        r = Run({"N": note()}, [("save", "N", body("n1"))]).do("user save N", "dispatch N replace")
        for _ in range(M["BUDGET"] - 1):
            r.do("lose N1 N", "recover N")
        r.do("lose N1 N", "stall N")
        self.assertEqual(r.rec("N").ph, "stalled")
        r.do("resume N", "serve N1 N", "deliver N1 N 200")
        self.assertEqual((r.rec("N").base.text, {rid for _, _, rid in r.sent}), ("n1", {"N1"}))

    def test_create_kinds_and_their_parents(self):
        r = Run({"J": folder(kind="journal")}, [make("T", "task", "J"), make("C", "contact", "J"),
                                                 make("N", "note", "J")])
        r.do("user make T", "user make C", "user make N")
        self.assertEqual((r.rec("T"), r.rec("C"), r.rec("N").kind), (None, None, "note"))

    def test_a_task_made_done(self):
        r = Run({}, [("make", "T", "task", None, body("t0"), "DONE")]).drain()
        r.do("user make T").drain()
        self.assertEqual((r.node("T").status, r.rec("T").base.status), ("DONE", "DONE"))


class GivenUp(unittest.TestCase):
    """D1, D2, E1, E2 and the give-up rule, for a move refused while its parent is trashed."""

    REFUSED = ("user move N P", "peer trash P", "dispatch N move", "recover N", "serve N1 N", "deliver N1 N 409")

    def run_(self, *more, peer=(("trash", "P"), ("untrash", "P"))):
        return Run({"N": note(), "P": folder()}, [("move", "N", "P"), ("retry", "N")], peer).do(
            *self.REFUSED, *more)

    def test_late_copy_lands_after_untrash_and_ends_the_refusal(self):
        r = self.run_("peer untrash P", "serve N1 N", "deliver N1 N 200")
        self.assertEqual((r.rec("N").ph, r.rec("N").base.parent, r.rec("N").given, r.rec("N").queue),
                         ("idle", "P", (), ()))

    def test_a_retry_takes_a_new_id_and_its_200_drops_the_given_up_one(self):
        r = Run({"N": note(), "P": folder()}, [("move", "N", "P"), ("retry", "N")],
                (("trash", "P"), ("untrash", "P"))).do(
            "user move N P", "peer trash P", "dispatch N move", "serve N1 N", "deliver N1 N 409",
            "peer untrash P", "user retry N", "dispatch N move", "serve N2 N", "deliver N2 N 200")
        self.assertEqual((r.rec("N").given, r.rec("N").base.parent), ((), "P"))

    def test_a_late_200_while_the_retry_is_out_is_marked_and_rule_9_uses_it(self):
        r = self.run_("peer untrash P", "user retry N", "dispatch N move", "serve N1 N", "deliver N1 N 200")
        self.assertEqual(r.rec("N").given[0].landed.parent, "P")
        r.do("serve N2 N", "deliver N2 N 412", "read N", "look N")
        self.assertEqual((r.rec("N").base.parent, r.rec("N").queue, r.ops("N")), ("P", (), ["move", "move", "move"]))

    def test_rule_9_asks_the_lookup_after_the_head_read(self):
        r = self.run_("peer untrash P", "serve N1 N", "user retry N", "dispatch N move", "serve N2 N",
                      "deliver N2 N 412", "read N")
        self.assertEqual(r.rec("N").ph, "look")
        r.do("look N")
        self.assertEqual((r.rec("N").base.parent, r.rec("N").given, r.rec("N").queue), ("P", (), ()))

    def test_rule_9_unknown_request_is_never_after_the_head_read(self):
        r = Run({"N": note(), "P": folder()}, [("move", "N", "P"), ("retry", "N")],
                (("trash", "P"), ("untrash", "P"), ("edit", "N"))).do(
            "user move N P", "peer trash P", "dispatch N move", "serve N1 N", "deliver N1 N 409",
            "peer untrash P", "peer edit N", "user retry N", "dispatch N move", "serve N2 N",
            "deliver N2 N 412", "read N", "look N")
        self.assertEqual((r.rec("N").given, r.rec("N").base.rev, r.rec("N").queue[0].op), ((), 2, "move"))


class Queue(unittest.TestCase):
    """C: one queue per node, a content slot, pre-checks, held steps, If-Match from the last answer."""

    def test_the_slot_takes_its_place_when_the_difference_appears(self):
        r = Run({"N": note(), "P": folder()}, [("move", "N", "P"), ("save", "N", body("n1"))]).do(
            "user move N P", "user save N")
        self.assertEqual([st.op for st in r.rec("N").queue], ["move", "replace"])

    def test_the_slot_leaves_when_the_save_is_the_base_again(self):
        r = Run({"N": note()}, [("save", "N", body("n1")), ("save", "N", body("n0"))]).do(
            "user save N", "user save N")
        self.assertEqual(r.rec("N").queue, ())

    def test_a_save_while_a_replace_is_out_freezes_the_latest_at_its_own_dispatch(self):
        r = Run({"N": note()}, [("save", "N", body("n1")), ("save", "N", body("n2"))]).do(
            "user save N", "dispatch N replace", "user save N", "serve N1 N", "deliver N1 N 200",
            "dispatch N replace", "serve N2 N", "deliver N2 N 200")
        self.assertEqual((r.node("N").text, r.node("N").rev), ("n2", 3))

    def test_each_if_match_is_the_previous_answer_revision(self):
        r = Run({"N": note(), "P": folder()}, [("move", "N", "P"), ("archive", "N")]).do(
            "user move N P", "user archive N", "dispatch N move", "serve N1 N", "deliver N1 N 200",
            "dispatch N archive")
        self.assertEqual([m.pre for m in r.w.wire if isinstance(m, Req)], [2])

    def test_precheck_refuses_a_move_after_a_queued_trash(self):
        r = Run({"N": note(), "P": folder()}, [("trash", "N"), ("move", "N", "P")]).do("user trash N", "user move N")
        self.assertEqual([st.op for st in r.rec("N").queue], ["trash"])

    def test_precheck_refuses_a_command_on_a_non_task_or_one_its_status_forbids(self):
        r = Run({"N": note(), "T": task(status="DONE")}, [("done", "N"), ("done", "T")]).do("user done N", "user done T")
        self.assertEqual((r.rec("N").queue, r.rec("T").queue), ((), ()))

    def test_precheck_refuses_a_loop_in_the_projected_tree(self):
        r = Run({"A": folder(), "B": folder()}, [("move", "B", "A"), ("move", "A", "B")]).do(
            "user move B A", "user move A B")
        self.assertEqual((r.rec("A").queue, len(r.rec("B").queue)), ((), 1))

    def test_precheck_refuses_a_parent_that_cannot_hold_the_kind(self):
        r = Run({"T": task(), "J": folder(kind="journal")}, [("move", "T", "J")]).do("user move T J")
        self.assertEqual(r.rec("T").queue, ())

    def test_nothing_is_queued_after_a_purge(self):
        r = Run({"N": note(state="trashed"), "P": folder()}, [("purge", "N"), ("move", "N", "P")]).do(
            "user purge N", "user move N P")
        self.assertEqual([st.op for st in r.rec("N").queue], ["purge"])

    def test_a_step_on_a_trashed_base_is_held_and_untrash_releases_it(self):
        r = Run({"N": note()}, [("save", "N", body("n1")), ("untrash", "N")], [("trash", "N")]).do(
            "user save N", "peer trash N", "dispatch N replace", "serve N1 N", "deliver N1 N 412", "read N")
        self.assertEqual((r.rec("N").base.state, r.end("N")), ("trashed", "held"))
        r.drain()
        self.assertEqual(r.ops("N"), ["replace"])
        r.do("user untrash N").drain()
        self.assertEqual((r.ops("N"), r.node("N").text, r.node("N").state), (["replace", "untrash", "replace"], "n1", "active"))

    def test_a_refused_step_blocks_its_node_until_retry(self):
        t = GivenUp()
        r = t.run_()
        r.drain()
        self.assertEqual((r.end("N"), r.ops("N")), ("refused", ["move", "move"]))


class Rebase(unittest.TestCase):
    """D: after a final 412, each field by its three cases."""

    def test_remote_equal_to_base_keeps_the_steps(self):
        r = Run({"T": task()}, [("done", "T")], [("edit", "T")]).do(
            "user done T", "peer edit T", "dispatch T done", "serve T1 T", "deliver T1 T 412", "read T")
        self.assertEqual(([st.op for st in r.rec("T").queue], r.rec("T").base.text), (["done"], "peer"))

    def test_remote_equal_to_local_drops_the_satisfied_steps(self):
        r = Run({"T": task()}, [("done", "T")], [("done", "T")]).do(
            "user done T", "peer done T", "dispatch T done", "serve T1 T", "deliver T1 T 412", "read T")
        self.assertEqual((r.rec("T").queue, r.rec("T").base.status, r.rec("T").ph), ((), "DONE", "idle"))

    def test_both_changed_reviews_with_the_field_as_reason(self):
        r = Run({"T": task()}, [("done", "T")], [("wontdo", "T")]).do(
            "user done T", "peer wontdo T", "dispatch T done", "serve T1 T", "deliver T1 T 412", "read T")
        self.assertEqual((r.rec("T").ph, r.rec("T").why), ("review", "status"))

    def test_a_parent_changed_on_both_sides_reviews(self):
        r = Run({"N": note(), "P": folder(), "Q": folder()}, [("move", "N", "P")], [("move", "N", "Q")]).do(
            "user move N P", "peer move N Q", "dispatch N move", "serve N1 N", "deliver N1 N 412", "read N")
        self.assertEqual((r.rec("N").ph, r.rec("N").why), ("review", "parent"))

    def test_a_field_with_no_step_adopts_the_head(self):
        r = Run({"N": note(), "Q": folder()}, [("save", "N", body("n1"))], [("move", "N", "Q")]).do(
            "user save N", "peer move N Q", "dispatch N replace", "serve N1 N", "deliver N1 N 412", "read N")
        self.assertEqual((r.rec("N").base.parent, [st.op for st in r.rec("N").queue]), ("Q", ["replace"]))

    def test_an_archived_head_is_adopted_and_writes_proceed(self):
        r = Run({"N": note()}, [("save", "N", body("n1"))], [("archive", "N")]).do(
            "user save N", "peer archive N", "dispatch N replace", "serve N1 N", "deliver N1 N 412", "read N")
        r.drain()
        self.assertEqual((r.node("N").state, r.node("N").text, r.end("N")), ("archived", "n1", "done"))

    def test_purged_elsewhere_is_dead(self):
        r = Run({"N": note()}, [("save", "N", body("n1"))], [("trash", "N"), ("purge", "N")]).do(
            "user save N", "peer trash N", "dispatch N replace", "serve N1 N", "deliver N1 N 412",
            "peer purge N", "read N")
        self.assertEqual(r.rec("N").ph, "dead")

    def test_purged_elsewhere_with_our_purge_queued_is_purged(self):
        r = Run({"N": note(state="trashed")}, [("purge", "N")], [("untrash", "N"), ("trash", "N"), ("purge", "N")]).do(
            "user purge N", "peer untrash N", "peer trash N", "dispatch N purge", "serve N1 N",
            "deliver N1 N 412", "peer purge N", "read N")
        self.assertEqual(r.rec("N").ph, "purged")

    def test_a_prose_conflict_reviews(self):
        r = Run({"N": note()}, [("save", "N", body("n1"))], [("edit", "N")]).do(
            "user save N", "peer edit N", "dispatch N replace", "serve N1 N", "deliver N1 N 412", "read N")
        self.assertEqual((r.rec("N").ph, r.rec("N").why), ("review", "prose"))


class Dependencies(unittest.TestCase):
    """E: conditions on another node's base, checked at dispatch; B1 and D9."""

    def test_b1_a_note_filed_into_a_new_project_is_created_after_it(self):
        r = Run({}, [make("P", "project"), make("C", "note", "P")]).do("user make P", "user make C")
        self.assertEqual(M["eligible"](r.w.client, "C"), (None, "P"))
        r.drain()
        self.assertEqual([(n, op) for n, op, _ in r.sent], [("P", "create"), ("C", "create")])
        self.assertEqual((r.node("C").parent, r.end("C"), r.end("P")), ("P", "done", "done"))

    def test_b1_the_child_never_waits_while_its_parent_can_be_created(self):
        r = Run({}, [make("P", "project"), make("C", "note", "P")]).do(
            "user make P", "user make C", "dispatch P create", "serve P1 P", "lose P1 P").drain()
        self.assertEqual((r.end("C"), r.node("C").parent), ("done", "P"))

    def test_a_child_queued_before_its_parent_was_trashed_waits_and_names_it(self):
        # O2 refuses a create into a folder in the trash at the command; one queued before the client
        # learnt the trash (here, the 412 of P's own save, its head adopted trashed) still waits (E).
        r = Run({"P": folder()}, [make("C", "note", "P"), ("save", "P", body("p1"))], [("trash", "P")]).do(
            "user make C", "peer trash P", "user save P", "dispatch P replace", "serve P1 P", "deliver P1 P 412",
            "read P").drain()
        self.assertEqual((M["eligible"](r.w.client, "C"), r.end("C"), r.ops("C")), ((None, "P"), "waiting", []))

    def test_a_child_waits_while_our_trash_of_its_parent_is_queued_or_out(self):
        # Found by the model: G's trash out, its base still active, T's create raced it and was refused.
        # With the untrash queued behind the trash, G's projected state is active: T is taken (O2) and the
        # window is still there.
        r = Run({"G": folder()}, [("trash", "G"), ("untrash", "G"), ("make", "T", "task", "G", body("t0"), "TODO")]).do(
            "user trash G", "user untrash G", "user make T", "dispatch G trash")
        self.assertEqual(M["eligible"](r.w.client, "T"), (None, "G"))
        r.drain()
        self.assertEqual((r.ops("T"), r.end("T"), r.node("T").parent), (["create"], "done", "G"))

    def test_a_folder_trash_waits_for_our_create_into_it(self):
        r = Run({"G": folder()}, [make("C", "note", "G"), ("trash", "G")]).do(
            "user make C", "dispatch C create", "user trash G")
        self.assertEqual(M["eligible"](r.w.client, "G"), (None, "C"))
        r.drain()
        self.assertEqual((r.end("C"), r.node("C").parent, r.node("G").state), ("done", "G", "trashed"))

    def test_a_move_waiting_on_its_parent_lets_a_replace_pass(self):
        r = Run({"N": note()}, [make("P", "project"), ("move", "N", "P"), ("save", "N", body("n1"))]).do(
            "user make P", "user move N P", "user save N", "dispatch N replace")
        self.assertEqual(r.rec("N").frozen.step.op, "replace")

    def test_a_move_waiting_on_its_parent_lets_a_task_command_pass(self):
        r = Run({"T": task()}, [make("P", "project"), ("move", "T", "P"), ("done", "T")]).do(
            "user make P", "user move T P", "user done T", "dispatch T done")
        self.assertEqual(r.rec("T").frozen.step.op, "done")

    def test_nothing_else_passes_a_waiting_move(self):
        r = Run({"N": note()}, [make("P", "project"), ("move", "N", "P"), ("trash", "N")]).do(
            "user make P", "user move N P", "user trash N")
        self.assertEqual(M["eligible"](r.w.client, "N"), (None, "P"))
        r.drain()
        self.assertEqual((r.ops("N"), r.node("N").parent, r.node("N").state), (["move", "trash"], "P", "trashed"))

    def test_d9_a_refused_task_create_keeps_the_note_unsent(self):
        r = Run({"S": note(text="s0"), "Q": folder()},
                [("promote", "S", "T", "Q", body("s1", mentions=("T",)), body("t0"))], [("trash", "Q")]).do(
            "peer trash Q", "user promote S").drain()
        self.assertEqual((r.end("T"), r.end("S"), r.ops("S"), r.node("S").text), ("refused", "waiting", [], "s0"))

    def test_promotion_sends_the_note_once_the_task_exists(self):
        r = Run({"S": note(text="s0"), "Q": folder()},
                [("promote", "S", "T", "Q", body("s1", mentions=("T",)), body("t0"))]).do("user promote S")
        self.assertEqual(M["eligible"](r.w.client, "S"), (None, "T"))
        r.drain()
        self.assertEqual(([(n, op) for n, op, _ in r.sent][:2], r.node("S").text), ([("T", "create"), ("S", "replace")], "s1"))

    def test_a_refusal_never_strands_a_node_that_does_not_depend_on_it(self):
        r = Run({"N": note(), "Q": folder()}, [make("X", "note", "Q"), ("save", "N", body("n1"))],
                [("trash", "Q")]).do("user make X", "user save N", "peer trash Q")
        r.w = r.w._replace(client=M["setrec"](r.w.client, "Q", r.rec("Q")))
        r.drain()
        self.assertEqual((r.end("N"), r.node("N").text), ("done", "n1"))

    def test_the_folder_purge_moves_every_child_out_before_the_delete(self):
        r = Run({"F": folder(), "C1": note(parent="F"), "C2": note(parent="F")}, [("folder-purge", "F")]).do(
            "user folder-purge F").drain()
        self.assertEqual(r.ops("F"), ["children", "children", "children", "trash", "purge"])
        self.assertEqual((r.rec("F").ph, r.node("C1").parent, r.rec("C1").base.parent, r.rec("C2").base.rev),
                         ("purged", None, None, 2))

    def test_the_folder_purge_reviews_has_children_when_a_trashed_child_is_left(self):
        r = Run({"F": folder(), "C1": note(parent="F", state="trashed")}, [("folder-purge", "F")]).do(
            "user folder-purge F").drain()
        self.assertEqual((r.rec("F").ph, r.rec("F").why, "purge" in r.ops("F")), ("review", "has_children", False))

    def test_the_folder_purge_waits_while_the_folder_parent_is_trashed(self):
        r = Run({"G": folder(state="trashed"), "F": folder(parent="G"), "C1": note(parent="F")},
                [("folder-purge", "F")]).do("user folder-purge F").drain()
        self.assertEqual((r.ops("F"), r.end("F"), M["eligible"](r.w.client, "F")), ([], "waiting", (None, "G")))

    def test_t1_a_folder_purge_on_a_trashed_folder_untrashes_first_and_its_held_save_goes_in_order(self):
        # Review 0d-1, T1: F trashed by the user, then saved (held), then purged as a folder. The DELETE
        # passed the held save and skipped its own loop. Now the untrash goes first, the save in its order,
        # then the loop, the trash and the DELETE.
        r = Run({"F": folder(), "C1": note(parent="F")}, [("trash", "F"), ("save", "F", body("f1")), ("folder-purge", "F")])
        r.do("user trash F", "dispatch F trash", "serve F1 F", "deliver F1 F 200", "user save F", "user folder-purge F")
        self.assertEqual((M["eligible"](r.w.client, "F")[0].op, [st.op for st in r.rec("F").queue]),
                         ("untrash", ["replace", "untrash", "children", "trash", "purge"]))
        r.drain()
        self.assertEqual((r.ops("F"), r.rec("F").ph, r.node("C1").parent, r.rec("C1").base.parent),
                         (["trash", "untrash", "replace", "children", "children", "trash", "purge"], "purged", None, None))

    def test_t1_a_peer_trash_under_a_queued_save_then_a_folder_purge(self):
        # Review 0d-1, T1's variant: the rebase takes a peer's trash, the save is held, the user purges.
        r = Run({"F": folder(), "C1": note(parent="F")}, [("save", "F", body("f1")), ("folder-purge", "F")], [("trash", "F")])
        r.do("user save F", "peer trash F", "dispatch F replace", "serve F1 F", "deliver F1 F 412", "read F",
             "user folder-purge F").drain()
        self.assertEqual((r.ops("F"), r.rec("F").ph), (["replace", "untrash", "replace", "children", "children",
                                                         "trash", "purge"], "purged"))

    def test_t2_a_folder_purge_is_refused_while_a_create_into_it_waits(self):
        # Review 0d-1, T2a: C queued into F, then F purged as a folder: C waited for ever on a Purged F.
        r = Run({"G": folder(), "F": folder(parent="G")}, [make("C", "note", "F", text="my unsent note"),
                                                            ("folder-purge", "F")]).do("user make C", "user folder-purge F")
        self.assertEqual((r.rec("F").queue, M["precheck"](r.w.client, "F", "folder-purge")), ((), "depended on"))
        r.drain()
        self.assertEqual((r.end("C"), r.node("C").parent, r.node("C").text), ("done", "F", "my unsent note"))

    def test_t2_a_folder_purge_is_refused_while_a_move_into_it_waits(self):
        # Review 0d-1, T2b: N's move into F queued, a save behind it, then F purged as a folder.
        r = Run({"G": folder(), "F": folder(parent="G"), "N": note(text="n0")},
                [("move", "N", "F"), ("save", "N", body("n1")), ("folder-purge", "F")]).do(
            "user move N", "user save N", "user folder-purge F").drain()
        self.assertEqual((r.rec("F").queue, r.end("N"), r.node("N").parent, r.node("N").text), ((), "done", "F", "n1"))

    def test_a_purge_does_not_pass_a_held_step_with_its_own_loop_ahead(self):
        # A guard: were a folder purge's loop ever behind a held step, its DELETE must not pass the step and
        # skip the loop (review 0d-1, T1). The untrash-first order keeps the queue from reaching this.
        r = Run({"F": folder(state="trashed"), "C1": note(parent="F")}, [])
        q = (M["Step"]("replace"), M["Step"]("children", None, grp=0), M["Step"]("trash", grp=0), M["Step"]("purge", None, grp=0))
        r.w = r.w._replace(client=M["setrec"](r.w.client, "F", r.rec("F")._replace(queue=q, save=body("f1"))))
        self.assertEqual(M["eligible"](r.w.client, "F"), (None, "held"))

    def test_a_waiter_on_a_parent_purged_elsewhere_is_orphaned(self):
        # C made in P and N moved into P, then P put in our trash before either goes; a peer purges P; our
        # untrash finds it gone: P is Dead, and each node waiting on it becomes an orphaned review the user
        # can cancel.
        r = Run({"P": folder(), "N": note()}, [make("C", "note", "P"), ("move", "N", "P"), ("trash", "P"),
                                                ("untrash", "P"), ("cancel", "C"), ("cancel", "N")], [("purge", "P")])
        r.do("user make C", "user move N P", "user trash P", "dispatch P trash", "serve P1 P", "deliver P1 P 200",
             "peer purge P", "user untrash P", "dispatch P untrash", "serve P2 P", "deliver P2 P 404")
        self.assertEqual((r.rec("P").ph, r.rec("C").why, r.rec("N").why), ("dead", "orphaned", "orphaned"))
        r.drain()
        r.do("user cancel C", "user cancel N").drain()
        self.assertEqual((r.rec("C"), r.end("N"), r.rec("N").queue), (None, "done", ()))

    def test_waiting_on_a_lost_node_is_stranded_not_an_end(self):
        r = Run({"P": folder()}, [make("C", "note", "P")]).do("user make C")
        r.w = r.w._replace(client=M["setrec"](r.w.client, "P", r.rec("P")._replace(ph="purged")))
        self.assertEqual((M["eligible"](r.w.client, "C"), r.end("C")), ((None, "P"), None))
        with self.assertRaises(AssertionError):
            M["check_end"](r.w, r.cfg)

    def test_a_delete_refused_has_children_runs_the_loop_again(self):
        # A child arrives after the loop, before the trash: the DELETE's has_children puts the loop back
        # ahead of it, untrash first; the node never rests Refused.
        r = Run({"F": folder(), "C1": note(parent="F"), "X": note()}, [("folder-purge", "F")], [("move", "X", "F")])
        r.do("user folder-purge F", "dispatch F children", "serve children F", "deliver children F 200",
             "dispatch F children", "serve children F", "deliver children F 200", "peer move X F",
             "dispatch F trash", "serve F1 F", "deliver F1 F 200", "dispatch F purge", "serve F2 F", "deliver F2 F 409")
        self.assertEqual((r.rec("F").ph, [st.op for st in r.rec("F").queue], r.rec("F").loops),
                         ("idle", ["untrash", "children", "trash", "purge"], 1))
        r.drain()
        self.assertEqual((r.rec("F").ph, r.node("X").parent), ("purged", None))

    def test_cancelling_a_refused_folder_loop_drops_the_rest_of_its_purge(self):
        # The loop's target G is trashed by a peer: move-children is refused. Cancelled, the folder purge's
        # loop, trash and DELETE go; nothing trashes F on its own; F stays active where the user sees it.
        # Which 409 this build answers (invalid_parent) is the build's, not the guide's: any 409 is Refused.
        r = Run({"G": folder(), "F": folder(parent="G"), "C1": note(parent="F")}, [("folder-purge", "F"), ("cancel", "F")],
                [("trash", "G")]).do("user folder-purge F", "peer trash G", "dispatch F children", "serve children F",
                                     "deliver children F 409")
        self.assertEqual(r.rec("F").ph, "refused")
        r.do("user cancel F").drain()
        self.assertEqual((r.rec("F").ph, r.rec("F").queue, r.node("F").state, r.ops("F")), ("idle", (), "active", ["children"]))

    def test_a_waiting_create_holds_every_later_step_of_its_node(self):
        r = Run({}, [make("P", "project"), ("make", "T", "task", "P", body("t0"), "TODO"), ("done", "T")]).do(
            "user make P", "user make T", "user done T")
        self.assertEqual(M["eligible"](r.w.client, "T"), (None, "P"))

    def test_a_lost_move_children_answer_still_re_checks_the_child(self):
        r = Run({"F": folder(), "C1": note(parent="F"), "C2": note(parent="F", state="trashed")},
                [("folder-purge", "F")]).do(
            "user folder-purge F", "dispatch F children", "serve children F", "lose children F").drain()
        self.assertEqual((r.rec("F").why, r.rec("C1").base.parent, r.rec("C1").base.rev), ("has_children", None, 2))

    def test_a_link_waits_for_both_ends(self):
        r = Run({"A": note()}, [make("B"), ("save", "A", body("a1", mentions=("B",)))]).do(
            "user make B", "user save A", "dispatch A replace", "serve A1 A", "deliver A1 A 200")
        e = M["get"](r.w.client.edges, ("A", "mentions", "B"))
        self.assertIsNotNone(e)
        self.assertEqual(M["edge_next"](r.w.client, ("A", "mentions", "B"), e), None)
        r.drain()
        self.assertEqual(([(n, op) for n, op, _ in r.sent][-1], ("A", "mentions", "B") in r.w.server.edges),
                         (("A", "link"), True))


class Cancel(unittest.TestCase):
    """F: cancelling a create that never left, may have landed, or was refused."""

    def test_a_create_that_never_left_is_dropped_with_nothing_owed(self):
        r = Run({}, [make("X"), ("cancel", "X")]).do("user make X", "user cancel X").drain()
        self.assertEqual((r.rec("X"), r.node("X"), r.sent), (None, None, []))

    def test_a_create_with_a_copy_out_runs_to_its_answer_then_trashes(self):
        r = Run({}, [make("X"), ("cancel", "X")]).do("user make X", "dispatch X create", "user cancel X").drain()
        self.assertEqual((r.ops("X"), r.node("X").state), (["create", "trash"], "trashed"))
        # The person's own trash already queued when the create's answer comes: no second trash is owed.
        r = Run({}, [make("X"), ("trash", "X"), ("cancel", "X")]).do(
            "user make X", "dispatch X create", "user trash X", "user cancel X").drain()
        self.assertEqual((r.ops("X"), r.node("X").state, r.end("X")), (["create", "trash"], "trashed", "done"))

    def test_a_refused_create_is_watched_and_a_late_201_trashes_it(self):
        r = Run({"Q": folder()}, [make("X", "note", "Q"), ("cancel", "X")], [("trash", "Q"), ("untrash", "Q")]).do(
            "user make X", "peer trash Q", "dispatch X create", "recover X", "serve X1 X", "deliver X1 X 409",
            "user cancel X")
        self.assertEqual(r.rec("X").ph, "watch")
        r.do("peer untrash Q").drain()
        self.assertEqual((r.node("X").state, r.end("X")), ("trashed", "done"))

    def test_a_watched_create_with_nothing_landed_stays_watched(self):
        r = Run({"Q": folder()}, [make("X", "note", "Q"), ("cancel", "X")], [("trash", "Q")]).do(
            "user make X", "peer trash Q", "dispatch X create", "serve X1 X", "deliver X1 X 409",
            "user cancel X").drain()
        self.assertEqual((r.end("X"), r.node("X")), ("watch", None))

    def test_a_watched_create_asks_the_lookup_and_unknown_is_not_final(self):
        r = Run({"Q": folder()}, [make("X", "note", "Q"), ("cancel", "X")], [("trash", "Q"), ("untrash", "Q")]).do(
            "user make X", "peer trash Q", "dispatch X create", "recover X", "serve X1 X", "deliver X1 X 409",
            "user cancel X")
        self.assertNotIn("ask X", [lab for lab, _ in M["edges_of"](r.w, r.cfg)])
        r.do("peer untrash Q", "serve X1 X", "lose X1 X", "ask X").drain()
        self.assertEqual((r.node("X").state, r.end("X")), ("trashed", "done"))

    def test_a_create_others_depend_on_cannot_be_cancelled(self):
        r = Run({}, [make("P", "project"), make("C", "note", "P"), ("cancel", "P")]).do(
            "user make P", "user make C", "user cancel P")
        self.assertIsNotNone(r.rec("P"))
        self.assertEqual([st.op for st in r.rec("P").queue], ["create"])

    def test_t3_cancelling_an_unresolved_create_watches_it_and_orphans_its_dependant(self):
        # Review 0d-1, T3a: P's create landed uncovered (no answer on the wire), its review unresolved; C waits
        # on P. Cancelled, P was dropped, a node of ours forgotten. Now P is watched with its IDs, and C is
        # orphaned; the drain holds check (f).
        w = M["review_seeds"]()[2]
        r = Run({}, [("cancel", "P")], start=w).do("user cancel P")
        self.assertEqual((r.rec("P") and r.rec("P").ph, [g.rid for g in r.rec("P").given] if r.rec("P") else None,
                          r.rec("C").ph, r.rec("C").why), ("watch", ["P1"], "review", "orphaned"))
        r.drain()
        self.assertEqual(r.end("P"), "watch")

    def test_t3_cancelling_an_unresolved_create_with_its_201_on_the_wire_trashes_it(self):
        # Review 0d-1, T3b: P's create landed uncovered, its 201 still on the wire; C (never left) and P are
        # cancelled. P was dropped. Now P is watched; its 201 makes it known and the trash follows.
        r = Run({}, [("cancel", "C"), ("cancel", "P")], start=M["review_seeds"]()[1]).do("user cancel C", "user cancel P")
        self.assertEqual((r.rec("C"), r.rec("P") and r.rec("P").ph), (None, "watch"))
        r.drain()
        self.assertEqual((r.node("P").state, r.end("P")), ("trashed", "done"))

    def test_t3_cancelling_a_settled_create_rechecks_then_trashes_it(self):
        # Review 0d-1, T3': the late 201 settled P's review; the user cancels C, then P, before the re-check.
        r = Run({}, [("cancel", "C"), ("cancel", "P")], start=M["review_seeds"]()[1]).do("deliver P1 P 201")
        self.assertTrue(r.rec("P").settled)
        r.do("user cancel C", "user cancel P")
        self.assertEqual((r.rec("P") and r.rec("P").ph, r.rec("P") and r.rec("P").cancelled), ("review", True))
        r.drain()
        self.assertEqual((r.node("P").state, r.end("P")), ("trashed", "done"))

    def test_cancelling_a_settled_create_orphans_a_child_still_waiting(self):
        # P is ours (settled) and will be trashed: C, still waiting to be made in it, is orphaned at once.
        r = Run({}, [("cancel", "P")], start=M["review_seeds"]()[1]).do("deliver P1 P 201", "user cancel P")
        self.assertEqual((r.rec("C").ph, r.rec("C").why), ("review", "orphaned"))

    def test_cancelling_an_identity_review_drops_it(self):
        # Our create's echoed 412 with no given-up ID: the node under our ID is not ours. Cancelled, dropped.
        w = seed({})
        w = w._replace(server=w.server._replace(nodes=(("X", Node("note", 1, "active", None, "theirs")),)))
        r = Run({}, [make("X"), ("cancel", "X")], start=w).do("user make X", "dispatch X create", "serve X1 X",
                                                               "deliver X1 X 412")
        self.assertEqual((r.rec("X").ph, r.rec("X").why), ("review", "identity"))
        r.do("user cancel X").drain()
        self.assertEqual((r.rec("X"), r.node("X").text), (None, "theirs"))

    def test_a_cancelled_move_with_a_given_up_id_takes_its_late_landing(self):
        r = GivenUp().run_()
        r.w = r.w._replace(client=M["setrec"](r.w.client, "N", r.rec("N")._replace(ph="idle", queue=())))
        r.do("peer untrash P", "serve N1 N", "deliver N1 N 200")
        self.assertEqual((r.rec("N").base.parent, r.rec("N").given), ("P", ()))


    def test_a_late_landing_of_a_cancelled_step_leaves_another_refusal_standing(self):
        # N's move was refused and given up; the user cancelled it, and another step, standing in here for
        # any, was refused in its place. The move's copy lands late: the base takes it, the other refusal
        # stands, and nothing is sent on its own (H2).
        r = GivenUp().run_()
        r.w = r.w._replace(client=M["setrec"](r.w.client, "N", r.rec("N")._replace(queue=(M["Step"]("archive"),))))
        r.do("peer untrash P", "serve N1 N", "deliver N1 N 200").drain()
        self.assertEqual((r.rec("N").ph, r.rec("N").base.parent, r.ops("N")), ("refused", "P", ["move", "move"]))


class QueueRows(unittest.TestCase):
    """M3b1: a row for each save, cancel and command operations.md's list "Before any node runs on the queue"
    names; O2, a create or a move into a folder in the server's trash refused at the command."""

    def test_a_save_while_stalled_is_kept_and_goes_at_the_resume(self):
        r = Run({"N": note()}, [("save", "N", body("n1")), ("save", "N", body("n2"))]).do(
            "user save N", "dispatch N replace")
        for _ in range(M["BUDGET"] - 1):
            r.do("lose N1 N", "recover N")
        r.do("lose N1 N", "stall N", "user save N")
        self.assertEqual((r.rec("N").ph, r.rec("N").save, [st.op for st in r.rec("N").queue]),
                         ("stalled", body("n2"), ["replace"]))
        r.do("resume N").drain()
        self.assertEqual((r.node("N").text, r.end("N")), ("n2", "done"))

    def test_a_save_while_looking_is_kept_and_decided_on(self):
        r = Run({"N": note(), "P": folder()}, [("move", "N", "P"), ("retry", "N"), ("save", "N", body("n1"))],
                (("trash", "P"), ("untrash", "P"))).do(
            *GivenUp.REFUSED, "peer untrash P", "serve N1 N", "user retry N", "dispatch N move", "serve N2 N",
            "deliver N2 N 412", "read N", "user save N")
        self.assertEqual((r.rec("N").ph, r.rec("N").save), ("look", body("n1")))
        # A cancel while the give-up rule reads is refused before the table: nothing to cancel yet.
        self.assertIsNone(M["user"](r.w.client, ("cancel", "N")))
        r.drain()
        self.assertEqual((r.node("N").parent, r.node("N").text, r.end("N")), ("P", "n1", "done"))

    def test_a_save_in_review_is_kept_and_the_review_stays(self):
        r = Run({"N": note()}, [("save", "N", body("n1")), ("save", "N", body("n2"))], [("edit", "N")]).do(
            "user save N", "peer edit N", "dispatch N replace", "serve N1 N", "deliver N1 N 412", "read N",
            "user save N")
        self.assertEqual((r.rec("N").ph, r.rec("N").why, r.rec("N").save), ("review", "prose", body("n2")))

    def test_a_watched_create_keeps_a_save_and_refuses_a_command(self):
        r = Run({"Q": folder()}, [make("X", "note", "Q"), ("cancel", "X"), ("save", "X", body("x1")),
                                  ("archive", "X")], [("trash", "Q")]).do(
            "user make X", "peer trash Q", "dispatch X create", "serve X1 X", "deliver X1 X 409", "user cancel X")
        watched = r.rec("X")
        self.assertEqual(watched.ph, "watch")
        # Cancelled already: a second cancel is refused before the table.
        self.assertIsNone(M["user"](r.w.client, ("cancel", "X")))
        r.do("user save X", "user archive X").drain()
        self.assertEqual((r.rec("X"), r.ops("X"), r.end("X")), (watched, ["create"], "watch"))

    def create_looking(self, script, *more):
        # X's first copy refused while Q is in a peer's trash, a second copy still out; retried once Q is back;
        # the second copy lands, so the retry meets a 412 and the give-up rule looks X1 up.
        return Run({"Q": folder()}, script, [("trash", "Q"), ("untrash", "Q")]).do(
            *more, "peer trash Q", "dispatch X create", "recover X", "serve X1 X", "deliver X1 X 409",
            "peer untrash Q", "user retry X", "dispatch X create", "serve X1 X", "serve X2 X", "deliver X2 X 412")

    def test_a_create_cancelled_while_looking_runs_its_recovery_then_trashes(self):
        r = self.create_looking([make("X", "note", "Q"), ("retry", "X"), ("cancel", "X")], "user make X")
        self.assertEqual(r.rec("X").ph, "look")
        r.do("user cancel X")
        self.assertEqual((r.rec("X").ph, r.rec("X").cancelled), ("look", True))
        r.drain()
        self.assertEqual((r.node("X").state, r.end("X"), r.ops("X")), ("trashed", "done", ["create", "create", "create",
                                                                                           "trash"]))

    def test_a_create_depended_on_is_not_cancelled_while_looking(self):
        r = self.create_looking([make("X", "project", "Q"), make("C", "note", "X"), ("retry", "X"), ("cancel", "X")],
                                "user make X", "user make C")
        before = r.rec("X")
        r.do("user cancel X")
        self.assertEqual(r.rec("X"), before)
        r.drain()
        self.assertEqual((r.end("X"), r.end("C"), r.node("C").parent), ("done", "done", "X"))

    def test_a_refused_move_that_was_sent_is_cancelled_and_its_late_copy_taken(self):
        r = Run({"N": note(), "P": folder()}, [("move", "N", "P"), ("cancel", "N")],
                (("trash", "P"), ("untrash", "P"))).do(*GivenUp.REFUSED, "user cancel N")
        self.assertEqual((r.rec("N").ph, r.rec("N").queue, [g.rid for g in r.rec("N").given]), ("idle", (), ["N1"]))
        r.do("peer untrash P", "serve N1 N", "deliver N1 N 200").drain()
        self.assertEqual((r.rec("N").base.parent, r.rec("N").given, r.ops("N")), ("P", (), ["move", "move"]))

    def test_an_orphaned_move_on_a_node_that_has_sent_is_cancelled(self):
        r = Run({"N": note(), "P": folder()}, [("save", "N", body("n1")), ("move", "N", "P"), ("trash", "P"),
                                                ("untrash", "P"), ("cancel", "N")], [("purge", "P")]).do(
            "user save N", "dispatch N replace", "serve N1 N", "deliver N1 N 200", "user move N P", "user trash P",
            "dispatch P trash", "serve P1 P", "deliver P1 P 200", "peer purge P", "user untrash P",
            "dispatch P untrash", "serve P2 P", "deliver P2 P 404")
        self.assertEqual((r.rec("N").ph, r.rec("N").why, r.rec("N").k), ("review", "orphaned", 1))
        r.do("user cancel N").drain()
        self.assertEqual((r.rec("N").ph, r.rec("N").queue, r.ops("N"), r.node("N").parent),
                         ("idle", (), ["replace"], None))

    def test_an_identity_review_holds_no_id_a_late_answer_could_settle(self):
        # Row 9, a settled identity review, is unreachable: the review is entered with the frozen request
        # retired by its echoed 412 and every given-up ID settled as never by its lookup (the guide, "Giving a
        # request up", 4), so no late answer names an ID it holds (`on_late` needs a given-up ID,
        # `learn_review` the frozen one), and a restore's sync touches only a request out or a recovery.
        w = seed({})
        w = w._replace(server=w.server._replace(nodes=(("X", Node("note", 1, "active", None, "theirs")),)))
        r = Run({}, [make("X")], start=w).do("user make X", "dispatch X create", "recover X", "serve X1 X",
                                              "deliver X1 X 412")
        self.assertEqual((r.rec("X").ph, r.rec("X").why, r.rec("X").frozen, r.rec("X").given),
                         ("review", "identity", None, ()))
        r.do("serve X1 X", "deliver X1 X 412").drain()
        self.assertEqual((r.rec("X").ph, r.rec("X").settled), ("review", False))

    def orphan_that_sent(self, script):
        # C's create refused while a peer has P in the trash; the peer purges P, and our save of P learns it;
        # C's retry puts it back at rest, waiting on P, now lost: orphaned, holding C1.
        r = Run({"P": folder()}, script, [("trash", "P"), ("purge", "P")]).do(
            "user make C", "peer trash P", "dispatch C create", "serve C1 C", "deliver C1 C 409", "peer purge P",
            "user save P", "dispatch P replace", "serve P1 P", "deliver P1 P 404", "user retry C")
        self.assertEqual((r.rec("P").ph, r.rec("C").ph, r.rec("C").why, [g.rid for g in r.rec("C").given]),
                         ("dead", "review", "orphaned", ["C1"]))
        return r

    def test_an_orphaned_create_holding_a_given_up_id_is_watched_when_cancelled(self):
        r = self.orphan_that_sent([make("C", "note", "P"), ("save", "P", body("p1")), ("retry", "C"),
                                   ("cancel", "C")])
        r.do("user cancel C").drain()
        self.assertEqual((r.rec("C").ph, r.rec("C").cancelled, [g.rid for g in r.rec("C").given], r.end("C")),
                         ("watch", True, ["C1"], "watch"))

    def test_an_orphaned_create_holding_no_given_up_id_is_dropped_when_cancelled(self):
        r = self.orphan_that_sent([make("C", "note", "P"), ("save", "P", body("p1")), ("retry", "C"),
                                   ("cancel", "C")])
        # By hand: C1 settled as never landing (it did not), as a lookup's unknown_request settles it.
        r.w = r.w._replace(client=M["setrec"](r.w.client, "C", r.rec("C")._replace(given=())))
        r.do("user cancel C").drain()
        self.assertEqual((r.rec("C"), r.node("C"), r.ops("C")), (None, None, ["create"]))

    def test_o2_a_create_into_a_folder_in_the_trash_is_refused_at_the_command(self):
        r = Run({"P": folder(state="trashed")}, [make("C", "note", "P")]).do("user make C").drain()
        self.assertEqual((r.rec("C"), r.sent), (None, []))
        # Our trash of P queued: refused too.
        r = Run({"P": folder()}, [("trash", "P"), make("C", "note", "P")]).do("user trash P", "user make C")
        self.assertIsNone(r.rec("C"))
        # Our untrash of P queued: P is active as the client knows it, and C goes once the untrash is answered.
        r = Run({"P": folder(state="trashed")}, [("untrash", "P"), make("C", "note", "P")]).do(
            "user untrash P", "user make C").drain()
        self.assertEqual((r.ops("P"), r.ops("C"), r.node("C").parent), (["untrash"], ["create"], "P"))

    def test_o2_a_move_into_a_folder_in_the_trash_is_refused_at_the_command(self):
        r = Run({"N": note(), "P": folder(state="trashed")}, [("move", "N", "P")]).do("user move N P").drain()
        self.assertEqual((M["precheck"](r.w.client, "N", "move", "P"), r.rec("N").queue, r.sent),
                         ("parent trashed", (), []))


class Silent(unittest.TestCase):
    """Where the guide is silent, the client is correct whichever way the server behaves: each spec runs
    against a server with a quirk, the other way from this build."""

    def test_any_409_on_a_move_is_refused_whatever_its_code(self):
        # P is trashed and under N: this build answers invalid_parent, a loop-first server would_loop.
        for quirks in ((), ("loop-first",)):
            w = quirky({"N": folder(), "P": folder(parent="N", state="trashed")}, *quirks)
            w = w._replace(client=M["setrec"](w.client, "P", M["rec"](w.client, "P")._replace(base=folder(parent="N"))))
            r = Run({}, [("move", "N", "P")], start=w)
            r.w = r.w._replace(client=M["setrec"](r.w.client, "N", r.rec("N")._replace(queue=(M["Step"]("move", "P"),))))
            r.do("dispatch N move", "serve N1 N", "deliver N1 N 409")
            self.assertEqual((r.rec("N").ph, [g.rid for g in r.rec("N").given]), ("refused", ["N1"]))

    def test_a_link_to_a_trashed_end_is_held_or_present_whichever_is_judged_first(self):
        # The edge is there and B is trashed: this build keeps it (200, present); a state-first server
        # refuses it (409, held). Either is a named end, and nothing is sent again on its own.
        ends = []
        for quirks in ((), ("link-state-first",)):
            w = quirky({"A": note(), "B": note(state="trashed")}, *quirks)
            w = w._replace(server=w.server._replace(edges=frozenset({("A", "related", "B")})),
                           client=M["setrec"](w.client, "B", M["rec"](w.client, "B")._replace(base=note())))
            r = Run({}, [("relate", "A", "B", "present")], start=w).do("user relate A").drain()
            e = M["get"](r.w.client.edges, ("A", "related", "B"))
            ends.append((e.ack, e.ph, r.ops("A")))
        self.assertEqual(ends, [("present", "idle", ["link"]), (None, "held", ["link"])])

    def test_move_children_never_goes_to_a_trashed_folder(self):
        # T1 against a server that refuses move-children on a trashed folder: the same end, since the client
        # untrashes first.
        r = Run({}, [("trash", "F"), ("save", "F", body("f1")), ("folder-purge", "F")],
                start=quirky({"F": folder(), "C1": note(parent="F")}, "no-trashed-children"))
        r.do("user trash F", "dispatch F trash", "serve F1 F", "deliver F1 F 200", "user save F",
             "user folder-purge F").drain()
        self.assertEqual((r.rec("F").ph, r.node("C1").parent), ("purged", None))

    def test_a_link_replay_revision_is_not_read(self):
        # A link's replay names some revision; the client reads only that it was replayed.
        for rev in (1, 999):
            r = Run({"A": note(), "B": note()}, [("relate", "A", "B", "present")]).do("user relate A", "dispatch A>B link")
            a = Ans("A>B1", "A", "link", 200, replayed=True, rev=rev, now=note(), arg=("related", "B"))
            c = M["on_answer"](r.w.client, a)
            self.assertEqual(M["get"](c.edges, ("A", "related", "B")).ack, "present")

    def test_an_echoed_404_to_a_delete_ends_purged_final_or_not(self):
        # Whether the guide makes this 404 final or not, the purge's effect is reached: Purged.
        r = Run({"N": note(state="trashed")}, [("purge", "N")], [("purge", "N")]).do(
            "user purge N", "dispatch N purge", "peer purge N", "serve N1 N")
        a = [m for m in r.w.wire if isinstance(m, Ans)][0]
        for echo in (True, False):
            c = M["on_answer"](r.w.client, a._replace(echo=echo))
            self.assertEqual(M["rec"](c, "N").ph, "purged")

    def test_a_task_command_on_a_trashed_task_is_never_sent(self):
        # This build answers wrong_state first, a kind-first server wrong_status: the client never asks, since
        # nothing but untrash and purge goes to a trashed base; any 409 would be Refused.
        r = Run({}, [("done", "T")], start=quirky({"T": task(status="DONE")}, "task-kind-first"))
        r.w = r.w._replace(client=M["setrec"](r.w.client, "T", r.rec("T")._replace(base=task(status="TODO")._replace(state="trashed"),
                                                                                   queue=(M["Step"]("done"),))))
        r.drain()
        self.assertEqual((r.ops("T"), r.end("T")), ([], "held"))


class Links(unittest.TestCase):
    """G: edge records, intents born from our writes, answers, the late-copy limit."""

    def test_mentions_are_born_from_our_create(self):
        r = Run({"B": note()}, [make("A", mentions=("B",))]).do("user make A").drain()
        e = M["get"](r.w.client.edges, ("A", "mentions", "B"))
        self.assertEqual((e and e.ack, ("A", "mentions", "B") in r.w.server.edges), ("present", True))

    def test_a_replace_that_drops_a_link_queues_the_unlink(self):
        r = Run({"A": note(mentions=("B",)), "B": note()}, [("save", "A", body("a1"))]).do("user save A").drain()
        self.assertEqual((r.ops("A"), M["get"](r.w.client.edges, ("A", "mentions", "B")).ack), (["replace", "unlink"], "absent"))

    def test_a_head_adopted_from_another_client_gives_no_intents(self):
        w = seed({"A": note(), "B": note()})
        s = w.server._replace(nodes=M["put"](w.server.nodes, "A", note(rev=2, text="peer", mentions=("B",))))
        r = Run({}, [("archive", "A")], start=w._replace(server=s)).do(
            "user archive A", "dispatch A archive", "serve A1 A", "deliver A1 A 412", "read A")
        self.assertEqual((r.w.client.edges, r.rec("A").ph, r.rec("A").base.mentions), ((), "idle", frozenset({"B"})))

    def test_a_link_already_there_is_present_and_an_unlink_404_is_absent(self):
        w = seed({"A": note(), "B": note()})
        w = w._replace(server=w.server._replace(edges=frozenset({("A", "related", "B")})))
        r = Run({}, [("relate", "A", "B", "present"), ("relate", "A", "B", "absent")],
                [("unlink", "A", "related", "B")], start=w).do("user relate A", "dispatch A>B link", "serve A>B1 A",
                                                               "deliver A>B1 A 200")
        self.assertEqual(M["get"](r.w.client.edges, ("A", "related", "B")).ack, "present")
        r.do("user relate A", "peer unlink A", "dispatch A>B unlink", "serve A>B2 A", "deliver A>B2 A 404")
        self.assertEqual(M["get"](r.w.client.edges, ("A", "related", "B")).ack, "absent")

    def test_a_link_refused_wrong_state_is_held_until_an_end_changes(self):
        r = Run({"A": note(), "B": note()}, [("relate", "A", "B", "present")], [("trash", "B")]).do(
            "user relate A", "peer trash B", "dispatch A>B link", "serve A>B1 A", "deliver A>B1 A 409")
        e = M["get"](r.w.client.edges, ("A", "related", "B"))
        self.assertEqual((e.ph, M["edge_next"](r.w.client, ("A", "related", "B"), e)), ("held", None))
        c = M["setrec"](r.w.client, "B", r.rec("B")._replace(base=note(rev=4)))
        self.assertEqual(M["edge_next"](c, ("A", "related", "B"), e), "link")

    def test_a_new_link_to_a_trashed_base_is_held(self):
        r = Run({"A": note(), "B": note()}, [("trash", "B"), ("relate", "A", "B", "present")]).do(
            "user trash B", "dispatch B trash", "serve B1 B", "deliver B1 B 200", "user relate A").drain()
        self.assertEqual((r.ops("A"), M["edge_end"](r.w.client, ("A", "related", "B"),
                                                    M["get"](r.w.client.edges, ("A", "related", "B")))), ([], "held"))

    def test_an_edge_to_a_lost_end_is_moot(self):
        # B's create was cancelled from its unresolved review: B is watched, and A's link to it is moot,
        # not waiting for ever.
        w = M["review_seeds"]()[1]
        w = w._replace(server=w.server._replace(nodes=M["put"](w.server.nodes, "A", note())),
                       client=M["setrec"](w.client, "A", M["Rec"]("note", base=note(), save=M["content"](note()))))
        r = Run({}, [("cancel", "C"), ("relate", "A", "P", "present"), ("cancel", "P")], start=w).do(
            "user cancel C", "user relate A", "user cancel P")
        self.assertEqual((r.rec("P").ph, M["get"](r.w.client.edges, ("A", "related", "P")).ph), ("watch", "moot"))
        r.do("lose P1 P").drain()

    def test_a_link_404_makes_the_edge_moot(self):
        r = Run({"A": note(), "B": note(state="trashed")}, [("relate", "A", "B", "present")], [("purge", "B")])
        r.w = r.w._replace(client=M["setrec"](r.w.client, "B", r.rec("B")._replace(base=note())))
        r.do("user relate A", "peer purge B", "dispatch A>B link", "serve A>B1 A", "deliver A>B1 A 404")
        self.assertEqual(M["get"](r.w.client.edges, ("A", "related", "B")).ph, "moot")

    def test_the_opposite_request_waits_for_the_answer(self):
        r = Run({"A": note(), "B": note()}, [("relate", "A", "B", "present"), ("relate", "A", "B", "absent")]).do(
            "user relate A", "dispatch A>B link", "user relate A")
        self.assertEqual([lab for lab, _ in M["edges_of"](r.w, r.cfg) if lab.startswith("dispatch")], [])
        r.drain()
        self.assertEqual(r.ops("A"), ["link", "unlink"])

    def test_a_late_copy_can_undo_a_later_request_and_its_id_is_recorded(self):
        r = Run({"A": note(), "B": note()}, [("relate", "A", "B", "present"), ("relate", "A", "B", "absent")],
                [("link", "A", "related", "B"), ("unlink", "A", "related", "B")]).do(
            "user relate A", "peer link A", "dispatch A>B link", "recover A>B", "serve A>B1 A",
            "deliver A>B1 A 200", "user relate A", "dispatch A>B unlink", "serve A>B2 A", "deliver A>B2 A 204")
        r.drain()
        e = M["get"](r.w.client.edges, ("A", "related", "B"))
        self.assertEqual((("A", "related", "B") in r.w.server.edges, M["get"](r.w.server.edge_by, ("A", "related", "B")), e.rids),
                         (True, "A>B1", ("A>B1", "A>B2")))

    def test_related_is_born_at_the_save_and_a_self_link_is_refused(self):
        r = Run({"A": note()}, [("relate", "A", "A", "present")]).do("user relate A")
        self.assertEqual(r.w.client.edges, ())


class Bulk(unittest.TestCase):
    """H: a tag command queued behind node steps; carriers and the final sweep; T3."""

    T3 = ("user make X", "user rename old", "peer trash Q", "dispatch X create", "recover X", "serve X1 X",
          "peer untrash Q", "deliver X1 X 409", "dispatch rename", "serve rename *", "serve X1 X")

    def bulk(self, peer=(("trash", "Q"), ("untrash", "Q"))):
        return Run({"Q": folder(), "Y": note(tags=("old",))},
                   [("make", "X", "note", "Q", body("x0", tags=("old",)), None), ("rename", "old", "new"),
                    ("retry", "X")], peer)

    def test_t3_an_offline_create_with_the_old_tag_lands_after_the_loop_and_a_sweep_is_sent(self):
        r = self.bulk().do(*self.T3, "deliver X1 X 201")
        self.assertTrue(r.w.client.bulk.owed)
        r.drain()
        self.assertEqual(([op for n, op, _ in r.sent if n == "*"], r.node("X").tags), (["rename", "rename"], frozenset({"new"})))

    def test_t3_the_carrier_answer_after_the_loop_finished_owes_the_sweep(self):
        r = self.bulk().do(*self.T3, "deliver rename *")
        self.assertTrue(r.w.client.bulk.finished)
        r.do("deliver X1 X 201")
        self.assertEqual((r.w.client.bulk.owed, r.w.client.bulk.finished), (True, False))
        r.drain()
        self.assertEqual(r.node("X").tags, frozenset({"new"}))

    def test_the_loop_waits_for_a_step_queued_before_it_that_can_move(self):
        r = self.bulk(peer=()).do("user make X", "user rename old")
        self.assertEqual([lab for lab, _ in M["edges_of"](r.w, r.cfg) if lab.startswith("dispatch")], ["dispatch X create"])
        r.drain()
        self.assertEqual(([(n, op) for n, op, _ in r.sent][0], r.node("X").tags), (("X", "create"), frozenset({"new"})))

    def test_the_loop_does_not_wait_for_a_blocked_step(self):
        r = self.bulk().do("user make X", "user rename old", "peer trash Q", "dispatch X create", "serve X1 X",
                           "deliver X1 X 409")
        self.assertIn("dispatch rename", [lab for lab, _ in M["edges_of"](r.w, r.cfg)])

    def test_steps_queued_after_the_command_do_not_wait(self):
        r = Run({"Y": note(tags=("old",))}, [("rename", "old", "new"), ("save", "Y", body("y1", tags=("old",)))]).do(
            "user rename old", "user save Y", "dispatch Y replace", "dispatch rename")
        self.assertEqual((r.rec("Y").frozen.step.op, r.w.client.bulk.out), ("replace", True))

    def test_a_given_up_carrier_learnt_by_rule_9_owes_the_sweep(self):
        r = self.bulk().do(*self.T3, "lose X1 X", "deliver rename *", "user retry X")
        self.assertEqual(r.w.client.bulk.finished, True)
        r.do("dispatch X create", "serve X2 X", "deliver X2 X 412", "look X")
        self.assertTrue(r.w.client.bulk.owed)


class Recheck(unittest.TestCase):
    """I and J: the queue re-checks a settled review itself; a child waits on its parent's review."""

    def test_a_settled_review_is_re_checked_with_no_user_event(self):
        # N1 landed at 2, uncovered, and a peer wrote on top of it at 3: once N1's late 200 settles the
        # review, the re-check rebases onto 3 with no conflict.
        r = Run({}, start=M["review_seeds"]()[0]).do("deliver N1 N 200")
        self.assertEqual((r.rec("N").ph, r.rec("N").settled), ("review", True))
        self.assertEqual(r.end("N"), None)
        r.drain()
        # The re-check ends the review: nothing settled is left to re-check a later review on its own (I).
        self.assertEqual((r.rec("N").ph, r.rec("N").base.rev, r.rec("N").save[0], r.sent, r.rec("N").settled),
                         ("idle", 3, "peer", [], False))

    def test_the_re_check_decides_on_the_learnt_true_base(self):
        # N1 landed at 2, uncovered, and nothing was written after it: the re-check adopts our write.
        w = seed({"N": note()})
        sent = M["Sent"]("N1", M["Step"]("replace"), 1, body("n1"))
        s, a = M["receive"](w.server, M["req_of"]("N", M["rec"](w.client, "N"), sent))
        rn = M["rec"](w.client, "N")._replace(ph="review", why="unresolved", frozen=sent, save=body("n1"), k=1)
        r = Run({}, start=M["World"](s, M["setrec"](w.client, "N", rn), wire=(a,))).do("deliver N1 N 200").drain()
        self.assertEqual((r.rec("N").ph, r.rec("N").base.rev, r.rec("N").base.text, r.sent), ("idle", 2, "n1", []))

    def test_j_a_child_waiting_on_a_parent_in_review_is_done_after_the_resolution(self):
        r = Run({}, [("resolve", "P")], start=M["review_seeds"]()[2]).drain()
        self.assertEqual((r.end("C"), r.end("P")), ("waiting", "review"))
        r.do("user resolve P").drain()
        self.assertEqual((r.end("C"), r.node("C").parent), ("done", "P"))


class Rekey(unittest.TestCase):
    """M3e0 (D3): a node purged elsewhere with its save unsent. The person re-keys it, publishing it as a new
    node N made as a `make` is, or keeps it here only; from keep-local a re-key stays possible."""

    PURGED = ("peer trash O", "peer purge O", "user save O", "dispatch O replace", "serve O1 O", "deliver O1 O 404")

    def offers(self, r, o):
        return (M["user"](r.w.client, ("rekey", o, "Z")) is not None, M["user"](r.w.client, ("keep", o)) is not None)

    def test_a_rekeyed_create_carries_the_latest_save_and_lands_once(self):
        # O, in P, purged by a peer while its save o1 was unsent: Dead. N's create carries o1, kind and parent,
        # and lands once whatever is lost or resent: an answer lost, a crash, a resend, a replay.
        r = Run({"P": folder(), "O": note(parent="P")}, [("save", "O", body("o1")), ("rekey", "O", "N")],
                [("trash", "O"), ("purge", "O")]).do(*self.PURGED)
        self.assertEqual((r.rec("O").ph, self.offers(r, "O")), ("dead", (True, True)))
        r.do("user rekey O", "dispatch N create", "serve N1 N", "lose N1 N", "recover N", "serve N1 N", "crash",
             "recover N", "serve N1 N", "deliver N1 N 200").drain()
        n, o = r.node("N"), r.rec("O")
        self.assertEqual((n and (n.kind, n.parent, n.text), r.end("N"), [rid for _, op, rid in r.sent if op == "create"]),
                         (("note", "P", "o1"), "done", ["N1", "N1", "N1"]))
        self.assertEqual(sorted(rid for rid, row in r.w.server.ids if row[0] == "N"), ["N1"])
        # O is re-keyed once: a second re-key is not offered.
        self.assertEqual((o and o.rekeyed, self.offers(r, "O")), ("N", (False, False)))

    def test_nothing_is_sent_for_the_old_id_after_keep_or_rekey(self):
        # O's save goes twice (a resend); the first copy's 404 makes it Dead. A related edge to O, asked for then,
        # is moot (D2(a)). Kept here only: the other copy's late 404 changes nothing; a save after it, o2, is
        # taken as the latest save, and nothing goes. Then re-keyed: N is made from o2; O keeps its record and
        # request IDs; the edge stays moot, and no edge names N.
        r = Run({"O": note(), "A": note()}, [("save", "O", body("o1")), ("relate", "A", "O", "present"), ("keep", "O"),
                                             ("save", "O", body("o2")), ("rekey", "O", "N")],
                [("trash", "O"), ("purge", "O")])
        r.do("peer trash O", "peer purge O", "user save O", "dispatch O replace", "recover O", "serve O1 O",
             "deliver O1 O 404", "user relate A", "user keep O", "user save O").drain()
        kept = r.rec("O")
        self.assertEqual((kept and (kept.ph, kept.kept, kept.save), r.ops("O"), r.w.wire),
                         (("dead", True, body("o2")), ["replace", "replace"], ()))
        r.do("user rekey O").drain()
        o, e = r.rec("O"), M["get"](r.w.client.edges, ("A", "related", "O"))
        self.assertEqual((o and (o.ph, o.rekeyed, o.k, o.given), r.ops("O"), r.ops("A"), r.node("N") and r.node("N").text),
                         (("dead", "N", 1, ()), ["replace", "replace"], [], "o2"))
        self.assertEqual((e and e.ph, [edge for edge, _ in r.w.client.edges if "N" in (edge[0], edge[2])]), ("moot", []))

    def test_a_rekeyed_create_under_a_lost_parent_is_orphaned_never_sent(self):
        # O and its Project P both purged by a peer, each learnt Dead by its own save's 404. N's create waits on
        # P, which is lost: N is orphaned at once and never sent; cancelled, it goes, owing nothing.
        r = Run({"P": folder(), "O": note(parent="P")},
                [("save", "O", body("o1")), ("save", "P", body("p1")), ("rekey", "O", "N"), ("cancel", "N")],
                [("trash", "O"), ("purge", "O"), ("trash", "P"), ("purge", "P")])
        r.do(*self.PURGED, "peer trash P", "peer purge P", "user save P", "dispatch P replace", "serve P1 P",
             "deliver P1 P 404", "user rekey O")
        n = r.rec("N")
        self.assertEqual((r.rec("P").ph, n and (n.ph, n.why, [(st.op, st.arg) for st in n.queue])),
                         ("dead", ("review", "orphaned", [("create", "P")])))
        r.drain()
        self.assertEqual((r.end("N"), r.ops("N")), ("review", []))
        r.do("user cancel N").drain()
        self.assertEqual((r.rec("N"), r.node("N"), r.ops("N")), (None, None, []))

    def test_rekey_is_not_offered_on_a_node_that_is_not_dead(self):
        # D4: offered on Dead alone. Not on O purged on the server and not yet known so, nor while its save's 404
        # is on its way; not on B, gone only by a link's 404 (the edge is moot, B is not Dead); not on T, purged
        # by us. Then O's 404 is taken: Dead, and both are offered.
        r = Run({"O": note(), "A": note(), "B": note(), "T": note(state="trashed")},
                [("relate", "A", "B", "present"), ("purge", "T"), ("save", "O", body("o1"))],
                [("trash", "B"), ("purge", "B"), ("trash", "O"), ("purge", "O")])
        r.do("peer trash B", "peer purge B", "user relate A", "dispatch A>B link", "serve A>B1 A", "deliver A>B1 A 404",
             "user purge T", "dispatch T purge", "serve T1 T", "deliver T1 T 204", "peer trash O", "peer purge O")
        idle = self.offers(r, "O")
        r.do("user save O", "dispatch O replace", "serve O1 O")
        out = self.offers(r, "O")
        e = M["get"](r.w.client.edges, ("A", "related", "B"))
        self.assertEqual((idle, out, self.offers(r, "B"), self.offers(r, "T"), r.rec("B").ph, e and e.ph, r.rec("T").ph),
                         ((False, False), (False, False), (False, False), (False, False), "idle", "moot", "purged"))
        r.do("deliver O1 O 404")
        self.assertEqual((r.rec("O").ph, self.offers(r, "O")), ("dead", (True, True)))


class RestoreMark(unittest.TestCase):
    """Slice M1r2: the restore mark in the queue (restore-mark.md): every request carries it (rule 2), an
    answer of the replaced database settles nothing (rule 4), another mark holds every request back until
    the lookup settles it (rules 3 and 5)."""

    SYNC = ("dispatch sync", "serve sync", "deliver sync")   # the sync's own read, after a new mark

    def run_(self, nodes, script=(), peer=()):
        r = Run(nodes, script, peer)
        r.cfg = r.cfg._replace(restores=1)
        return r

    def test_a_write_carries_its_base_mark_and_a_link_the_mark_of_the_last_sync(self):
        r = self.run_({"A": note(), "B": note()}, [("save", "A", body("a1")), ("relate", "A", "B", "present")])
        r.do("user save A", "user relate A", "dispatch A replace", "dispatch A>B link")
        marks = sorted((m.op, m.mark) for m in r.w.wire)
        self.assertEqual(marks, [("link", 0), ("replace", 0)])
        c = r.w.client._replace(synced=1, left=frozenset({0}))
        edge = ("A", "related", "B")
        _, q = M["freeze_edge"](c._replace(edges=M["put"](c.edges, edge, M["Edge"](want="present"))), edge, "link")
        self.assertEqual(q.mark, 1)

    def test_the_server_replays_whatever_mark_and_refuses_another_before_the_node(self):
        w = seed({"A": note()})
        q = Req("A1", "A", "replace", 1, body("a1"), 0)
        s, a = M["receive"](w.server, q)
        s = M["restored"](s, s)
        _, again = M["receive"](s, q)
        self.assertEqual((again.replayed, again.mark), (True, 1))
        _, refused = M["receive"](s, Req("A2", "A", "replace", 7, body("a2"), 0))
        self.assertEqual((refused.status, refused.code, refused.echo, refused.mark), (412, "restored", True, 1))

    def test_another_mark_holds_the_request_reads_and_looks_it_up(self):
        r = self.run_({"A": note()}, [("save", "A", body("a1"))])
        r.do("user save A", "backup", "dispatch A replace", "restore", "serve A1 A", "deliver A1 A 412")
        # The refusal's mark is not taken: a sync is due; its own read shows the restore.
        self.assertEqual((r.rec("A").ph, r.rec("A").held, r.w.client.synced, r.w.client.suspect), ("out", False, 0, 1))
        r.do(*self.SYNC)
        self.assertEqual((r.rec("A").ph, r.rec("A").held, r.w.client.synced), ("read", True, 1))
        r.do("read A")
        self.assertEqual(r.rec("A").ph, "look")
        r.do("look A")
        self.assertEqual((r.rec("A").ph, r.rec("A").held, r.rec("A").frozen.mark), ("out", False, 1))
        r.drain()
        self.assertEqual((r.end("A"), r.node("A").text, r.node("A").rev), ("done", "a1", 2))

    def test_a_held_request_on_a_node_not_as_it_was_rebases_as_after_a_412(self):
        r = self.run_({"A": note()}, [("save", "A", body("a1"))], [("tag", "A", "t")])
        r.cfg = r.cfg._replace(peers=1)
        r.do("user save A", "backup", "dispatch A replace", "restore", "peer tag A t", "serve A1 A",
             "deliver A1 A 412", *self.SYNC, "read A", "look A")
        self.assertEqual((r.rec("A").ph, r.rec("A").base.rev, r.rec("A").held), ("idle", 2, False))
        r.drain()
        self.assertEqual((r.node("A").text, r.node("A").tags), ("a1", frozenset({"t"})))
        self.assertEqual([rid for _, op, rid in r.sent if op == "replace"], ["A1", "A2"])

    def test_the_backup_holding_our_write_is_neither_lost_nor_applied_twice(self):
        r = self.run_({"A": note()}, [("save", "A", body("a1"))])
        r.do("user save A", "dispatch A replace", "serve A1 A", "lose A1 A", "backup", "restore",
             "recover A", "serve A1 A", "deliver A1 A 200")
        self.assertEqual(r.w.client.suspect, 1)   # the replay shows the new mark: a sync, then the lookup
        r.drain()
        self.assertEqual((r.end("A"), r.rec("A").base.rev, r.node("A").rev), ("done", 2, 2))
        self.assertEqual([rid for _, op, rid in r.sent if op == "replace"], ["A1", "A1"])

    def test_an_answer_of_the_replaced_database_settles_nothing(self):
        r = self.run_({"A": note()}, [("save", "A", body("a1"))])
        r.do("user save A", "dispatch A replace", "serve A1 A", "backup", "restore")
        late = next(m for m in r.w.wire if isinstance(m, Ans))
        c = r.w.client._replace(synced=1, left=frozenset({0}))
        self.assertEqual((late.mark, M["on_answer"](c, late)), (0, c))

    # While a sync is due no answer settles anything (the M1r2 review, round 3, S1-A).
    def test_an_answer_showing_the_mark_synced_to_is_set_aside_while_a_sync_is_due(self):
        # A's write lands after the backup; its 200 is delayed; the restore refuses a copy: a sync is due.
        # The delayed 200 shows the mark still synced to: set aside, the request still out. The sync's read
        # shows the restore: A is held, looked up, and sent again as it was.
        r = self.run_({"A": note()}, [("save", "A", body("a1"))])
        r.do("backup", "user save A", "dispatch A replace", "serve A1 A", "recover A", "restore", "serve A1 A",
             "deliver A1 A 412")
        before = r.w.client
        r.do("deliver A1 A 200")
        self.assertEqual((r.w.client, before.suspect), (before, 1))
        r.do(*self.SYNC)
        self.assertEqual((r.rec("A").ph, r.rec("A").held), ("read", True))
        r.drain()
        self.assertEqual((r.end("A"), r.rec("A").base.rev, r.node("A").rev, r.node("A").text), ("done", 2, 2, "a1"))

    def test_a_restored_refusal_showing_no_mark_brings_a_sync(self):
        # Round 3, S3-3: a proxy stripped the mark from a 412 restored to a copy with the mark synced to: a
        # sign of a restore with no mark to read. A sync falls due and the answer is set aside.
        r = self.run_({"A": note()}, [("save", "A", body("a1"))])
        r.do("user save A", "backup", "dispatch A replace", "restore", "serve A1 A")
        a = next(m for m in r.w.wire if isinstance(m, Ans))._replace(mark=None)
        c = r.w.client
        self.assertEqual(M["on_answer"](c, a), c._replace(suspect=M["UNSHOWN"], sync_round=1))
        # To a copy of a base read before the sync, it is the 412 restored of the mark synced to: held.
        stale = c._replace(synced=1, left=frozenset({0}))
        self.assertEqual(M["rec"](M["on_answer"](stale, a), "A").held, True)

    def test_a_sync_whose_read_shows_no_mark_stalls_after_its_budget(self):
        # Round 3, S2-C: a proxy strips the mark from the sync's read only. The read goes again within its
        # budget; then the sync stalls, for the person to see and resume, and the drain ends there.
        r = self.run_({"A": note()}, [("save", "A", body("a1"))])
        r.w = r.w._replace(strips="sync")
        r.do("user save A", "backup", "dispatch A replace", "restore", "serve A1 A", "deliver A1 A 412")
        for _ in range(M["SYNC_BUDGET"]):
            r.do(*self.SYNC)
            self.assertEqual((r.w.client.suspect, r.w.client.sync_stalled), (1, None))
        r.do("dispatch sync")
        self.assertEqual((r.w.client.sync_stalled, any(m.op == "sync" for m in r.w.wire)), ("unanswered", False))
        r.drain()
        self.assertEqual((r.w.client.sync_stalled, r.rec("A").ph, r.rec("A").held), ("unanswered", "out", False))
        r.do("resume sync")
        self.assertEqual((r.w.client.sync_stalled, r.w.client.sync_sends), (None, 0))

    def test_a_proxy_that_strips_every_mark_stalls_the_sync_rather_than_rebase_without_end(self):
        # Round 3, S3-3: every mark stripped after one was learnt. The restored refusal brings a sync whose
        # read shows none; the sync stalls after its budget, and A is not rebased and sent again without end.
        r = self.run_({"A": note()}, [("save", "A", body("a1"))])
        r.w = r.w._replace(strips="all")
        r.do("user save A", "backup", "dispatch A replace", "restore", "serve A1 A", "deliver A1 A 412")
        self.assertEqual(r.w.client.suspect, M["UNSHOWN"])
        r.drain()
        self.assertEqual((r.w.client.sync_stalled, r.rec("A").ph, r.node("A").rev), ("unanswered", "out", 1))
        self.assertLessEqual(len(r.ops("A")), M["BUDGET"])

    # The give-up rule's recovery of a create across a restore (the M1r2 review, round 4, S1).
    CREATE_LOOK = ("user make P", "dispatch P create", "recover P", "peer trash F", "serve P1 P", "deliver P1 P 409",
                   "peer untrash F", "serve P1 P")
    AFTER_LOOK = ("user retry P", "dispatch P create", "serve P2 P", "deliver P2 P 412", "restore", "user save B",
                  "dispatch B replace", "serve B1 B", "deliver B1 B", "dispatch sync", "serve sync *", "deliver sync *")

    def create_look(self, backup_after_landing):
        r = self.run_({"F": folder(), "B": note()},
                      [("make", "P", "note", "F", body("p0"), None), ("retry", "P"), ("save", "B", body("b1"))],
                      [("trash", "F"), ("untrash", "F")])
        r.cfg = r.cfg._replace(peers=2)
        r.do(*(() if backup_after_landing else ("backup",)), *self.CREATE_LOOK,
             *(("backup",) if backup_after_landing else ()), *self.AFTER_LOOK)
        return r

    def test_a_create_in_rule_9s_look_the_restore_undid_is_asked_anew_and_sent_again(self):
        # The backup before P1 landed: the 412 that sent P to the give-up rule was the replaced database's. P1 is asked
        # anew: unknown, and every copy carried the mark, so it never lands; no node now: P goes again.
        r = self.create_look(False)
        self.assertEqual((r.rec("P").ph, r.rec("P").base, [g.rid for g in r.rec("P").given]), ("look", None, ["P1"]))
        r.drain()
        self.assertEqual((r.end("P"), r.ops("P").count("create")), ("done", 4))
        self.assertEqual(([rid for n, op, rid in r.sent if n == "P"][-1], r.node("P").rev), ("P3", 1))

    def test_a_create_in_rule_9s_look_the_backup_held_is_found_ours(self):
        # The backup after P1 landed: asked anew, P1 is found: our create made the node; revision 1 is read.
        r = self.create_look(True)
        r.drain()
        self.assertEqual(r.end("P"), "done")
        self.assertEqual((r.node("P").rev, r.rec("P").base.rev), (1, 1))
        self.assertNotIn("P3", [rid for n, op, rid in r.sent if n == "P"])

    # While a sync is due nothing but its read is sent (round 4, S2-1).
    def test_sends_wait_while_a_sync_is_due(self):
        r = self.run_({"A": note()}, [("save", "A", body("a1"))])
        r.do("user save A", "backup", "dispatch A replace", "restore", "serve A1 A", "deliver A1 A 412")
        before = r.w
        r.do("recover A")
        self.assertEqual((r.w, r.rec("A").sends), (before, 1))
        r.do(*self.SYNC)
        self.assertEqual((r.rec("A").ph, r.rec("A").held), ("read", True))
        r.drain()
        self.assertEqual((r.end("A"), r.node("A").text), ("done", "a1"))

    def test_a_resume_while_a_sync_is_due_is_kept(self):
        # Round 5, S3-3: A stalled; a sync is due; the person resumes: the stall is left at once and the request
        # waits; once the sync decides (the same mark: the answer that brought it was late), A's timer sends it.
        seeded = seed({"A": note()})
        sent = M["Sent"]("A1", M["Step"]("replace"), 1, body("a1"), mark=0, was=note())
        rec = M["rec"](seeded.client, "A")._replace(ph="stalled", frozen=sent, sends=4, k=1, save=body("a1"))
        r = Run({}, [], [], start=M["World"](seeded.server, M["setrec"](seeded.client, "A", rec)._replace(
            suspect=1, sync_round=1)))
        r.do("resume A")
        self.assertEqual((r.rec("A").ph, r.rec("A").sends, r.w.wire), ("out", 0, ()))
        r.do(*self.SYNC)
        self.assertEqual((r.w.client.suspect, r.rec("A").ph), (None, "out"))
        r.drain()
        self.assertEqual((r.end("A"), r.node("A").text), ("done", "a1"))

    def test_a_syncs_read_answered_after_the_stall_decides(self):
        c = seed({"A": note()}).client._replace(suspect=1, sync_sends=4, sync_stalled="unanswered")
        after = M["on_answer"](c, Ans(None, "*", "sync", 200, arg=c.sync_round, mark=1))
        self.assertEqual((after.suspect, after.synced, after.sync_stalled, after.sync_sends), (None, 1, None, 0))
        # A read of an earlier sync, served before the answer that brought this one, decides nothing.
        self.assertEqual(M["on_answer"](c._replace(sync_round=2), Ans(None, "*", "sync", 200, arg=1, mark=0)),
                         c._replace(sync_round=2))

    def test_a_given_up_landing_of_the_replaced_database_is_asked_anew(self):
        # Round 4, S3-3: a refused record's given-up ID, marked landed by the replaced database's late answer:
        # the restore forgets that landing, so the give-up rule asks it anew under the new mark.
        c = seed({"A": note()}).client
        g = M["Sent"]("A1", M["Step"]("move", "P"), 1, landed=note(rev=2), mark=0)
        c = M["setrec"](c, "A", M["rec"](c, "A")._replace(ph="refused", why="invalid_parent", given=(g,),
                                                          queue=(M["Step"]("move", "Q"),)))
        after = M["rec"](M["sync"](c._replace(synced=1, left=frozenset({0})), 1), "A")
        self.assertEqual((after.ph, [x.landed for x in after.given]), ("refused", [None]))

    def test_a_held_edge_is_looked_up_then_sent_again(self):
        r = self.run_({"A": note(), "B": note()}, [("relate", "A", "B", "present")])
        r.do("user relate A", "backup", "dispatch A>B link", "restore", "serve A>B1 A", "deliver A>B1 A 412",
             *self.SYNC)
        edge = M["get"](r.w.client.edges, ("A", "related", "B"))
        self.assertEqual((edge.kept, edge.out), (True, ("link", "A>B1")))
        r.do("lookup A>B").drain()
        self.assertIn(("A", "related", "B"), r.w.server.edges)
        self.assertEqual([m for m in r.sent if m[1] == "link"], [("A", "link", "A>B1")] * 2)

    def test_a_restored_tag_command_calls_again_with_the_new_mark(self):
        r = self.run_({"Y": note(tags=("old",))}, [("rename", "old", "new")])
        r.do("user rename", "backup", "dispatch rename", "restore", "serve rename *")
        a = next(m for m in r.w.wire if isinstance(m, Ans))
        self.assertEqual((a.status, a.code), (412, "restored"))
        r.do("deliver rename * 412", *self.SYNC, "recover rename")
        q = next(m for m in r.w.wire if isinstance(m, Req))
        self.assertEqual((q.op, q.mark), ("rename", 1))
        r.drain()
        self.assertEqual(r.node("Y").tags, frozenset({"new"}))

    def test_a_held_request_the_backup_held_is_found_not_reviewed(self):
        # Our write landed before the backup, its answer lost; a peer wrote after it in the restored database.
        r = self.run_({"A": note()}, [("save", "A", body("a1"))], [("tag", "A", "t")])
        r.cfg = r.cfg._replace(peers=1)
        r.do("user save A", "dispatch A replace", "serve A1 A", "lose A1 A", "backup", "restore", "peer tag A t",
             "recover A", "serve A1 A", "deliver A1 A 200", *self.SYNC, "read A", "look A")
        self.assertEqual((r.rec("A").ph, r.rec("A").held), ("read", False))
        r.drain()
        self.assertEqual((r.end("A"), r.rec("A").base.rev, r.node("A").text), ("done", 3, "a1"))

    def test_a_write_from_a_base_read_before_the_sync_is_held_and_sent_again(self):
        # B's answer shows the new mark; A's base was read before it: A's write carries the old mark, is
        # refused restored by the database synced to, and is held: the same request goes again.
        r = self.run_({"A": note(), "B": note()}, [("save", "B", body("b1")), ("save", "A", body("a1"))])
        r.do("user save B", "backup", "dispatch B replace", "restore", "serve B1 B", "deliver B1 B 412", *self.SYNC,
             "read B", "look B", "user save A", "dispatch A replace", "serve A1 A")
        a = next(m for m in r.w.wire if isinstance(m, Ans) and m.rid == "A1")
        self.assertEqual((a.code, a.mark, r.w.client.synced), ("restored", 1, 1))
        r.do("deliver A1 A 412")
        self.assertEqual((r.rec("A").ph, r.rec("A").held), ("read", True))
        r.do("read A", "look A").drain()
        self.assertEqual([rid for n, op, rid in r.sent if n == "A"], ["A1", "A1"])
        self.assertEqual((r.end("A"), r.node("A").text), ("done", "a1"))

    def test_a_held_request_on_the_same_revision_with_other_content_is_not_sent_again(self):
        # A1 landed at 2 after the backup; the restore lost it; a peer wrote other text at 2. A2, made from
        # our 2, is refused restored, held, not found: the head is at its revision but not as it was.
        r = self.run_({"A": note()}, [("save", "A", body("a1")), ("save", "A", body("a2"))], [("edit", "A")])
        r.cfg = r.cfg._replace(peers=1)
        r.do("backup", "user save A", "dispatch A replace", "serve A1 A", "deliver A1 A 200", "restore",
             "peer edit A", "user save A", "dispatch A replace", "serve A2 A", "deliver A2 A 412", *self.SYNC,
             "read A")
        self.assertEqual((r.rec("A").head.rev, r.rec("A").frozen.was.rev, r.rec("A").head.text), (2, 2, "peer"))
        r.do("look A")
        self.assertEqual((r.rec("A").ph, r.rec("A").why), ("review", "prose"))
        self.assertEqual([rid for _, op, rid in r.sent if op == "replace"], ["A1", "A2"])

    def test_a_record_in_look_living_through_a_sync_reads_the_head_again(self):
        # The M1r2 review's S1 path: A's move is refused twice (412, then a peer edit), its head read under
        # the old mark; the restore undoes the edit; B's answer shows the new mark while A is in the give-up rule's look.
        # Nothing read under the old mark is kept: A reads its head again, under the new one, before Decide.
        r = self.run_({"A": note(), "P": folder(), "B": note()},
                      [("move", "A", "P"), ("retry", "A"), ("save", "B", body("b1"))],
                      [("trash", "P"), ("edit", "A"), ("tag", "A", "t")])
        r.cfg = r.cfg._replace(peers=3)
        r.do("backup", "peer trash P", "user move A", "dispatch A move", "serve A1 A", "deliver A1 A 409",
             "peer edit A", "user retry A", "dispatch A move", "serve A2 A", "deliver A2 A 412", "read A")
        self.assertEqual((r.rec("A").ph, r.rec("A").head.text), ("look", "peer"))
        r.do("restore", "user save B", "dispatch B replace", "serve B1 B", "deliver B1 B", *self.SYNC)
        self.assertEqual((r.w.client.synced, r.rec("A").ph, r.rec("A").head), (1, "read", None))
        r.do("read A")
        self.assertEqual((r.rec("A").head.text, r.rec("A").head.rev), ("n0", 1))
        r.do("peer tag A t").drain()
        # The restore undid P's trash: the move lands, on the node as the new mark shows it.
        a = r.node("A")
        self.assertEqual((a.text, a.tags, a.parent, r.end("A")), ("n0", frozenset({"t"}), "P", "done"))

    # The hold forgets what the database the restore replaced settled (M1r2 review, S2-3).
    def test_the_hold_asks_every_given_up_id_anew(self):
        r = self.run_({"A": note()}, [("save", "A", body("a1"))])
        r.do("user save A", "dispatch A replace")
        c = r.w.client
        ra = M["rec"](c, "A")
        g = M["Sent"]("A0", M["Step"]("replace"), 1, body("a0"), landed=note(rev=2, text="a0"), mark=0, was=ra.base)
        c = M["setrec"](c, "A", ra._replace(given=(g,)))
        after = M["rec"](M["sync"](c, 1), "A")
        self.assertEqual((after.held, after.ph, [x.landed for x in after.given]), (True, "read", [None]))

    # The round-2 review's S1-B: a landing taken under the old mark, its read not done when the sync comes.
    def test_a_create_whose_landing_the_restore_lost_is_held_and_sent_again(self):
        r = self.run_({"B": note()}, [("make", "P", "project", None, body("p0"), None), ("save", "B", body("b1"))],
                      [("edit", "P")])
        r.cfg = r.cfg._replace(peers=1)
        r.do("backup", "user make P", "dispatch P create", "serve P1 P", "lose P1 P", "peer edit P", "recover P",
             "serve P1 P", "deliver P1 P 200", "restore", "user save B", "dispatch B replace", "serve B1 B",
             "deliver B1 B", *self.SYNC)
        p = r.rec("P")
        self.assertEqual((p.ph, p.held, p.frozen.rid, p.copy), ("read", True, "P1", None))
        r.drain()
        self.assertEqual((r.end("P"), r.node("P").text), ("done", "p0"))
        self.assertEqual([rid for n, op, rid in r.sent if n == "P"], ["P1", "P1", "P1"])

    def test_a_move_whose_landing_the_restore_lost_is_held_and_sent_again(self):
        r = self.run_({"A": note(), "P": folder(), "B": note()}, [("move", "A", "P"), ("save", "B", body("b1"))],
                      [("edit", "A")])
        r.cfg = r.cfg._replace(peers=1)
        r.do("backup", "user move A", "dispatch A move", "serve A1 A", "lose A1 A", "peer edit A", "recover A",
             "serve A1 A", "deliver A1 A 200", "restore", "user save B", "dispatch B replace", "serve B1 B",
             "deliver B1 B", *self.SYNC)
        a = r.rec("A")
        self.assertEqual((a.ph, a.held, a.frozen.rid), ("read", True, "A1"))
        r.drain()
        self.assertEqual((r.end("A"), r.node("A").parent), ("done", "P"))

    def test_marks_are_judged_from_the_answer_alone(self):
        # The M1r2 review, round 2: the functions the queue judges marks with have the client and the answer
        # (or the mark a read's answer shows) as their only parameters, and no function has a parameter for
        # the database's mark "now". A check of names, not of what a body reads (round 3, S3-2): that each
        # delivery passes the client and the answer only is the evidence, in the model's own code.
        import ast
        tree = ast.parse((Path(__file__).resolve().parent / "check-operations.py").read_text())
        found = {f.name: [a.arg for a in f.args.args] for f in ast.walk(tree) if isinstance(f, ast.FunctionDef)}
        self.assertEqual([found.get(f) for f in ("on_answer", "judge_mark", "synced_read", "unjudged", "read_shows")],
                         [["c", "a"]] * 4 + [["c", "mark"]])
        self.assertFalse([f for f, a in found.items() if "now" in a])

    def test_a_server_that_shows_no_mark_is_judged_as_before(self):
        c = seed({"A": note()}).client
        a = Ans("A1", "A", "replace", 412, "precondition_failed", mark=None)
        self.assertIsNone(M["judge_mark"](c, a))

    def test_a_syncs_read_showing_the_mark_synced_to_holds_nothing(self):
        # Rule 3: the sync's read shows the mark synced to, so the answer that brought the sync was late (here a
        # 412 restored whose mark a proxy stripped): no restore, nothing held, no edge's request kept back.
        edge = ("A", "related", "B")
        c = seed({"A": note(), "B": note()}).client._replace(
            edges=((edge, M["Edge"](want="present", out=("link", "A>B1"), rids=("A>B1",))),),
            suspect=M["UNSHOWN"], sync_round=1)
        after = M["on_answer"](c, Ans(None, "*", "sync", 200, arg=1, mark=0))
        self.assertEqual(after, c._replace(suspect=None))


if __name__ == "__main__":
    if not __debug__:
        raise SystemExit("Run without -O so model assertions are enabled.")
    unittest.main()
