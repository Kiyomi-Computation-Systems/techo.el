"""Slice 0g: named specifications of the bulk tag command. Python 3.10+.

The model is check-tag-bulk.py; its explorations run in `make check-models`.
These traces name what tags.md, "The bulk command", decides: frozen raw
names, the rewrite with the first live 200, the queue's barrier and final
sweep (operations.md H), lost replies, a growing `left`, the step budget,
the answers, crash, cancel, retries while an old copy is in flight, and
late copies. Each spec is described in a comment, not a docstring: the
mutation runner reads each test's verbose line whole (traps.md).
"""

from pathlib import Path
from runpy import run_path
import unittest

HERE = Path(__file__).resolve().parent
M = run_path(str(HERE / "check-tag-bulk.py"))
OLD, TO = M["OLD"], M["TO"]
EVERY = M["Bounds"](peers=1, drops=2, faults=2, crashes=1, resumes=2, cancels=1, refusals=1, retries=1, races=2)


def go(w, *labels):
    """Step through LABELS, each checked as the explorations check it."""
    for label in labels:
        options = dict(M["edges"](w, EVERY))
        if label not in options:
            raise AssertionError(f"{label!r} is not enabled; enabled: {sorted(options)}")
        M["check"](w, label, options[label])
        w = options[label]
    return w


def calls(w):
    return [m for m in w.wire if m.kind == "call"]


def write(w, name):
    return w.writes[M["write_of"](w, name)]


def olds(w):
    return [i for i, n in enumerate(w.nodes) if OLD in n.tags]


def enabled(w):
    return set(dict(M["edges"](w, EVERY)))


SETTLE_X = ("serve X1", "deliver X1")   # X, sent before the command, lands and is answered


class BulkTests(unittest.TestCase):
    def test_issue_freezes_the_raw_names_and_rewrites_nothing(self):
        w, gone = M["seed"]("rename"), M["seed"]("remove")
        self.assertEqual((w.bulk.names, gone.bulk.names, [x.save for x in w.writes + gone.writes],
                          w.bulk.rewritten), ((OLD, TO), (OLD,), [{OLD}] * 4, False))

    def test_the_first_live_200_rewrites_saves_not_requests(self):
        w = go(M["seed"]("rename"), *SETTLE_X, "dispatch", "serve 1", "deliver 1")
        gone = go(M["seed"]("remove"), *SETTLE_X, "dispatch", "serve 1", "deliver 1")
        self.assertEqual((write(w, "X").save, write(w, "Y").save, write(w, "X").live.tags, write(w, "Y").live.tags,
                          write(gone, "Y").save, w.bulk.rewritten),
                         ({TO}, {TO}, {OLD}, {OLD}, frozenset(), True))

    def test_a_refused_command_rewrites_nothing(self):
        w = go(M["seed"]("rename", refuses=True), *SETTLE_X, "dispatch", "serve 1", "deliver 1", "retry Y",
               "serve Y2", "deliver Y2")
        self.assertEqual((w.bulk.phase, w.bulk.rewritten, [x.save for x in w.writes], w.nodes[2].tags),
                         ("refused", False, [{OLD}, {OLD}], {OLD}))

    def test_the_first_call_waits_for_a_step_sent_before_it(self):
        w = M["seed"]("rename")
        self.assertNotIn("dispatch", enabled(w))
        self.assertNotIn("dispatch", enabled(go(w, "serve X1")))
        self.assertEqual(calls(go(w, *SETTLE_X, "dispatch")), [M["Msg"]("call", 1, (OLD, TO), mark=0)])

    def test_only_the_first_call_waits(self):
        # Y, retried once the loop started, is out; the next call does not wait for it.
        w = go(M["seed"]("rename"), *SETTLE_X, "dispatch", "serve 1 503", "deliver 1", "retry Y")
        self.assertEqual((write(w, "Y").state, w.bulk.phase), ("out", "ready"))
        self.assertIn("dispatch", enabled(w))

    def test_the_loop_does_not_wait_for_a_refused_step(self):
        # Y was refused before the command; X is refused now, and given up.
        w = go(M["seed"]("rename"), "refuse X1", "deliver X1 409", "dispatch")
        self.assertEqual((write(w, "X").state, write(w, "Y").state, w.bulk.phase), ("refused", "refused", "calling"))

    def test_every_call_sends_the_frozen_names(self):
        w = go(M["seed"]("rename"), *SETTLE_X, "dispatch", "drop call 1", "timeout", "crash", "dispatch",
               "timeout", "resume", "dispatch")
        self.assertEqual([(m.token, m.names) for m in calls(w)], [(2, (OLD, TO)), (3, (OLD, TO)), (4, (OLD, TO))])

    def test_a_lost_reply_is_a_call_sent_again(self):
        w = go(M["seed"]("rename"), *SETTLE_X, "dispatch", "serve 1", "drop answer 1")
        self.assertEqual((w.bulk.phase, olds(w)), ("calling", [1]))   # the call ran: node 0 is renamed
        w = go(w, "timeout", "serve 2", "deliver 2")
        self.assertEqual((w.bulk.phase, w.bulk.sends, olds(w)), ("finished", 2, []))

    def test_a_growing_left_keeps_calling(self):
        # Node 2 also carries the name. Between two calls X's late copy lands and a peer adds the
        # name again: left goes from 1 to 2.
        w = M["seed"]("rename", copies=2)
        w = M["replace"](w, nodes=w.nodes[:2] + (M["Node"](frozenset({OLD}), "initial"),))
        w = go(w, "refuse X1", "deliver X1 409", "dispatch", "serve 1", "deliver 1", "serve X1", "deliver X1",
               "peer add", "dispatch", "serve 2")
        self.assertEqual([m.left for m in w.wire if m.kind == "answer"], [2])
        w = M["drain"](go(w, "deliver 2"))
        self.assertEqual((w.bulk.phase, olds(w), M["sound"](w)), ("finished", [], True))

    def test_left_zero_from_a_retired_call_finishes_nothing(self):
        w = go(M["seed"]("rename"), *SETTLE_X, "dispatch", "timeout", "serve 2", "serve 1")
        self.assertEqual([(m.token, m.left) for m in w.wire if m.kind == "answer"], [(1, 0), (2, 1)])
        w = go(w, "deliver 1")
        self.assertEqual((w.bulk.phase, w.bulk.token), ("calling", 2))

    def test_a_carriers_answer_while_a_call_is_out_owes_the_sweep(self):
        # operations.md finding 1: X's first copy is refused, a second still out; X's copy lands
        # after the call ran, and its answer arrives before the call's left 0.
        w = go(M["seed"]("rename", copies=2), "refuse X1", "deliver X1 409", "dispatch", "serve 1", "serve X1",
               "deliver X1")
        self.assertEqual((w.bulk.owed, olds(w)), (True, [1]))
        w = go(w, "deliver 1")
        self.assertEqual(w.bulk.phase, "ready")
        w = go(w, "dispatch", "serve 2", "deliver 2")
        self.assertEqual((w.bulk.phase, olds(w), M["sound"](w)), ("finished", [], True))

    def test_a_call_sent_after_a_carriers_answer_is_the_sweep(self):
        # The sweep owed is one call: a call sent once the landing is known runs after it.
        w = go(M["seed"]("rename", copies=2), "refuse X1", "deliver X1 409", "dispatch", "serve X1", "deliver X1",
               "timeout", "serve 2", "deliver 2")
        self.assertEqual((w.bulk.phase, w.bulk.sends, olds(w)), ("ready", 2, [1]))
        w = go(w, "dispatch", "serve 3", "deliver 3")
        self.assertEqual((w.bulk.phase, w.bulk.sends, olds(w)), ("finished", 3, []))
        w = go(M["seed"]("rename", copies=2), "refuse X1", "deliver X1 409", "dispatch", "serve 1", "serve X1",
               "deliver X1", "timeout", "serve 2", "deliver 2")
        self.assertEqual((w.bulk.phase, w.bulk.sends, olds(w)), ("finished", 2, []))

    def test_a_carrier_learnt_after_the_loop_finished_owes_the_sweep(self):
        w = go(M["seed"]("rename", copies=2), "refuse X1", "deliver X1 409", "dispatch", "serve 1", "deliver 1")
        self.assertEqual((w.bulk.phase, write(w, "X").live.carrier), ("finished", True))
        w = go(w, "serve X1", "drop ack X1", "learn X")       # its answer lost: the give-up rule, a lookup or the feed
        self.assertEqual((w.bulk.phase, olds(w)), ("ready", [1]))
        w = go(w, "dispatch", "serve 2", "deliver 2")
        self.assertEqual((w.bulk.phase, olds(w)), ("finished", []))

    def test_a_retry_while_the_old_copy_is_out_learns_which_landed(self):
        # X1 is refused with a second copy out; X is retried from its save before the first 200
        # (so the new request holds the name too), X1's copy lands, X2 meets a 412 and the give-up rule
        # finds X1. Both were recorded before the loop finished: the sweep takes the name off.
        w = go(M["seed"]("rename", copies=2), "refuse X1", "deliver X1 409", "retry X", "serve X1", "serve X2")
        self.assertEqual(sorted(m.kind for m in w.wire if m.kind != "call"), ["ack", "stale"])
        w = go(w, "drop ack X1", "deliver X2 412")
        self.assertEqual((write(w, "X").known, write(w, "X").landed, olds(w)), (True, 1, [0, 1]))
        w = M["drain"](w)
        self.assertEqual((w.bulk.phase, olds(w), M["sound"](w)), ("finished", [], True))

    def test_a_retry_before_the_first_200_carries_the_name_and_is_a_carrier(self):
        w = go(M["seed"]("rename"), *SETTLE_X, "dispatch", "retry Y", "serve 1", "deliver 1", "dispatch",
               "serve 2", "deliver 2")
        self.assertEqual((write(w, "Y").live.tags, write(w, "Y").save, w.bulk.phase), ({OLD}, {TO}, "finished"))
        self.assertEqual(write(w, "Y").live.carrier, True)
        w = go(w, "serve Y2", "deliver Y2")
        self.assertEqual((w.bulk.phase, olds(w)), ("ready", [2]))
        w = M["drain"](w)
        self.assertEqual((w.bulk.phase, olds(w), M["sound"](w)), ("finished", [], True))

    def test_a_retry_after_the_loop_finished_carries_the_rewritten_save(self):
        w = go(M["seed"]("rename"), *SETTLE_X, "dispatch", "serve 1", "deliver 1", "dispatch", "serve 2",
               "deliver 2")
        self.assertEqual(w.bulk.phase, "finished")
        w = go(w, "retry Y", "serve Y2", "deliver Y2")
        self.assertEqual((w.nodes[2].tags, w.bulk.phase, M["settled"](w), M["sound"](w)),
                         ({"new"}, "finished", True, True))

    def test_the_budget_stalls_and_only_a_resume_resets_it(self):
        w = go(M["seed"]("rename"), *SETTLE_X, "dispatch", "timeout", "timeout")
        self.assertEqual(w.bulk.sends, 3)
        w = go(w, "drop call 1", "timeout")
        self.assertEqual((w.bulk.phase, w.bulk.why, len(calls(w))), ("stalled", "budget", 2))
        self.assertNotIn("dispatch", enabled(w))
        self.assertEqual(go(w, "crash").bulk.phase, "stalled")      # a restart keeps the stall
        w = go(w, "resume", "dispatch")
        self.assertEqual((w.bulk.phase, w.bulk.sends), ("calling", 1))

    def test_a_503_keeps_the_count(self):
        w = go(M["seed"]("rename"), *SETTLE_X, "dispatch", "serve 1 503", "deliver 1")
        self.assertEqual((w.bulk.phase, w.bulk.sends, olds(w)), ("ready", 1, [0, 1]))
        self.assertEqual(go(w, "dispatch").bulk.sends, 2)

    def test_resume_is_from_a_stall_only(self):
        w = go(M["seed"]("rename"), *SETTLE_X, "dispatch", "serve 1 503", "deliver 1")
        self.assertNotIn("resume", enabled(w))
        self.assertNotIn("resume", enabled(go(w, "dispatch")))

    def test_a_crash_keeps_the_record_and_the_count(self):
        w = go(M["seed"]("rename"), *SETTLE_X, "dispatch", "crash")
        self.assertEqual((w.bulk.phase, w.bulk.sends, w.bulk.names, w.bulk.token), ("ready", 1, (OLD, TO), 0))
        w = go(w, "dispatch", "serve 1", "deliver 1")   # the first call's answer: retired
        self.assertEqual((w.bulk.phase, w.bulk.sends, w.bulk.token), ("calling", 2, 2))

    def test_a_400_refuses_and_nothing_more_is_sent(self):
        w = go(M["seed"]("rename", refuses=True), *SETTLE_X, "dispatch", "serve 1", "deliver 1")
        self.assertEqual((w.bulk.phase, w.bulk.why, olds(w)), ("refused", "400", [0, 1]))
        self.assertFalse({"dispatch", "timeout", "resume"} & enabled(w))

    def test_a_401_or_a_404_stalls_until_resumed(self):
        for status in ("401", "404"):
            w = go(M["seed"]("rename"), *SETTLE_X, "dispatch", f"serve 1 {status}", "deliver 1")
            with self.subTest(status=status):
                self.assertEqual((w.bulk.phase, w.bulk.why, olds(w)), ("stalled", status, [0, 1]))
                self.assertFalse({"dispatch", "timeout"} & enabled(w))
                self.assertEqual(go(w, "resume").bulk.phase, "ready")

    def test_a_500_may_have_run_and_a_503_did_not_both_call_again(self):
        w = go(M["seed"]("rename"), *SETTLE_X, "dispatch", "serve 1 500", "deliver 1")
        self.assertEqual((w.bulk.phase, olds(w)), ("ready", [1]))
        w = go(M["seed"]("rename"), *SETTLE_X, "dispatch", "serve 1 503", "deliver 1")
        self.assertEqual((w.bulk.phase, olds(w)), ("ready", [0, 1]))

    def test_cancel_sends_nothing_more_but_a_call_out_may_land(self):
        w = go(M["seed"]("rename"), *SETTLE_X, "dispatch", "cancel", "serve 1", "deliver 1")
        self.assertEqual((w.bulk.phase, olds(w)), ("cancelled", [1]))
        self.assertFalse({"dispatch", "timeout"} & enabled(w))

    def test_a_late_copy_changes_only_the_server(self):
        w = go(M["seed"]("rename"), *SETTLE_X, "dispatch", "timeout", "serve 2", "deliver 2", "dispatch",
               "serve 3", "deliver 3")
        self.assertEqual((w.bulk.phase, olds(w)), ("finished", []))
        before = w.bulk
        w = go(w, "peer add", "serve 1", "deliver 1")
        self.assertEqual((w.bulk, olds(w)), (before, []))

    def test_a_removal_takes_the_name_off(self):
        w = M["drain"](M["seed"]("remove"))
        self.assertEqual([n.tags for n in w.nodes], [frozenset()] * 3)

    def test_a_rename_onto_an_existing_tag_merges_them(self):
        w = M["seed"]("rename")
        w = M["replace"](w, nodes=(M["Node"](frozenset({OLD, "new"}), "initial"),) + w.nodes[1:])
        w = go(w, *SETTLE_X, "dispatch", "serve 1")
        self.assertEqual(w.nodes[0].tags, {"new"})

    def test_a_call_changes_one_node_and_says_how_many_are_left(self):
        w = go(M["seed"]("rename"), *SETTLE_X, "dispatch", "serve 1")
        self.assertEqual(([m.left for m in w.wire if m.kind == "answer"], olds(w), w.nodes[0].tags),
                         ([1], [1], {"new"}))

    def test_every_seed_drains_to_a_sound_end(self):
        for kind, copies, refuses, end in (("rename", 1, False, "finished"), ("remove", 1, False, "finished"),
                                           ("rename", 2, False, "finished"), ("rename", 1, True, "refused")):
            w = M["drain"](M["seed"](kind, copies, refuses))
            with self.subTest(kind=kind, copies=copies, refuses=refuses):
                self.assertEqual((w.bulk.phase, M["sound"](w) or refuses), (end, True))


class RestoreMarkTests(unittest.TestCase):
    # M1r2 (restore-mark.md): a call names no revision, so it carries the mark of the last sync (rule 2).
    def test_a_call_carries_the_mark_of_the_last_sync(self):
        w = go(M["seed"]("rename"), *SETTLE_X, "dispatch")
        self.assertEqual([m.mark for m in calls(w)], [0])

    # The server judges the mark before the work: another is a 412 restored, nothing changed.
    def test_a_call_with_another_mark_is_refused_restored_and_changes_nothing(self):
        w = go(M["seed"]("rename"), *SETTLE_X, "dispatch")
        moved = M["replace"](w, mark=1)
        after = M["serve_call"](moved, calls(moved)[0])
        answer = next(m for m in after.wire if m.kind == "answer")
        self.assertEqual((answer.status, answer.mark, after.nodes), (412, 1, moved.nodes))

    # Rule 3: a restored answer, or one showing another mark, settles nothing: the call goes again, with
    # the new mark; the loop goes on until left is 0 in the database now serving.
    def test_a_restored_answer_calls_again_with_the_new_mark(self):
        w = go(M["seed"]("rename"), *SETTLE_X, "dispatch")
        w = M["replace"](w, mark=1)
        w = go(w, "serve 1", "deliver 1")
        self.assertEqual((w.bulk.phase, w.bulk.synced, w.bulk.rewritten), ("ready", 1, False))
        w = go(w, "dispatch")
        self.assertEqual([m.mark for m in calls(w)], [1])
        w = M["drain"](w)
        self.assertEqual((w.bulk.phase, olds(w)), ("finished", []))

    # A server that shows no mark: the answers are judged as before.
    def test_an_answer_with_no_mark_is_judged_as_before(self):
        w = go(M["seed"]("rename"), *SETTLE_X, "dispatch")
        w = M["replace"](w, mark=None)
        w = go(w, "serve 1", "deliver 1")
        self.assertEqual((w.bulk.phase, w.bulk.synced, w.bulk.rewritten), ("ready", 0, True))


if __name__ == "__main__":
    if not __debug__:
        raise SystemExit("Run without -O so model assertions are enabled.")
    unittest.main()
