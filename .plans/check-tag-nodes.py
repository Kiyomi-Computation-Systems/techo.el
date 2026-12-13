"""Named tag and outgoing protocol specifications; run directly with Python 3.10+."""

from dataclasses import replace
from pathlib import Path
from runpy import run_path
import unittest
from tag_model import UNVERIFIED, Content, Review, effective_tags, merge_tags, preview, reconcile

HERE = Path(__file__).resolve().parent
CREATE = run_path(str(HERE / "check-note-create.py"))
UPLOAD = run_path(str(HERE / "check-note-upload.py"))
INCOMING = run_path(str(HERE / "check-incoming.py"))
BOOTSTRAP = run_path(str(HERE / "check-bootstrap.py"))


def mark_functions(case, path, wanted):
    """Assert each function in WANTED has those arguments in PATH, and that no function there takes `now`."""
    import ast
    tree = ast.parse(path.read_text())
    found = {f.name: [a.arg for a in f.args.args] for f in ast.walk(tree) if isinstance(f, ast.FunctionDef)}
    for function, args in wanted.items():
        case.assertEqual(found.get(function), args, f"{path.name}: {function}")
    case.assertFalse([f for f, a in found.items() if "now" in a], f"{path.name}: a function takes now")


def subsets(xs):
    """Every sub-tuple of XS, in order."""
    return [tuple(x for i, x in enumerate(xs) if bits >> i & 1) for bits in range(1 << len(xs))]


class NodeTagTests(unittest.TestCase):
    def test_incoming_tag_only_change_requires_property_write(self):
        state = INCOMING["trace"]("page 1", "prepare 0@2")
        target = dict(INCOMING["edges"](state)).get("write 0")
        actual = target.disk[0] if target else "no-property-write"
        self.assertEqual(actual, Content("node-0", ("office",)))

    def test_incoming_ack_carries_tags_without_own_snapshot(self):
        state = INCOMING["trace"]("page 1", "prepare 0@2", "write 0", "ack 0")
        self.assertEqual((state.base[0].revision, state.base[0].snapshot,
                          state.base[0].content, state.inbox[0]),
                         (2, 1, Content("node-0", ("office",)), 0))

    def test_incoming_prepared_target_keeps_agreed_base_pinned(self):
        state = INCOMING["trace"]("page 1", "prepare 0@2")
        self.assertEqual((state.base[0].content, state.base[0].revision,
                          state.intent[0].content, state.intent[0].revision),
                         (Content("node-0", ("work",)), 1, Content("node-0", ("office",)), 2))

    def test_incoming_written_file_does_not_ack_base_early(self):
        state = INCOMING["trace"]("page 1", "prepare 0@2", "write 0")
        self.assertEqual((state.disk[0].tags, state.base[0].content.tags,
                          state.base[0].revision, state.inbox[0], state.intent[0].revision),
                         (("office",), ("work",), 1, 2, 2))

    def test_incoming_restart_preserves_tag_target(self):
        state = INCOMING["trace"]("page 1", "prepare 0@2", "write 0", "restart")
        target = state.intent[0]
        actual = target.content.tags if target else "no-target"
        self.assertEqual((actual, state.ready[0], state.disk[0].tags),
                         (("office",), False, ("office",)))

    def test_incoming_saved_tag_divergence_keeps_review_inputs(self):
        state = INCOMING["trace"]("edit 0", "save tags", "page 1")
        reviewed = dict(INCOMING["edges"](state)).get("review 0@2")
        remote = reviewed.review_nodes[0] if reviewed else None
        actual = remote.content.tags if remote else "no-remote"
        self.assertEqual((state.disk[0].tags, state.base[0].revision, actual),
                         (("local",), 1, ("office",)))

    def test_bootstrap_fetches_current_tags_not_snapshot(self):
        client = BOOTSTRAP["Client"](phase="live", cursor=4, fence=4, needed=(1, 2, 0, 1))
        state = BOOTSTRAP["State"](client=client, seq=4)
        after = BOOTSTRAP["fetch_body"](state, 1)
        head = after.copies[1]
        self.assertEqual((head.revision, head.snapshot, head.body, head.tags, after.cursor),
                         (2, 1, "one", ("office",), 4))

    def test_bootstrap_tag_download_survives_staged_restart(self):
        client = BOOTSTRAP["Client"](phase="live", cursor=4, fence=4, needed=(1, 2, 0, 1))
        state = BOOTSTRAP["State"](client=client, seq=4)
        for action in ("body 1", "crash", "body 1", "commit"):
            state = BOOTSTRAP["step"](state, action)
        self.assertEqual((state.client.copies[1].tags, state.client.cursor), (("office",), 4))

    def test_bootstrap_uncommitted_tag_target_is_discarded(self):
        client = BOOTSTRAP["Client"](phase="live", cursor=4, fence=4, needed=(1, 2, 0, 1))
        state = BOOTSTRAP["State"](client=client, seq=4)
        prepared = BOOTSTRAP["step"](state, "body 1")
        after = dict(BOOTSTRAP["edges"](prepared))["crash"]
        self.assertEqual((prepared.staged.copies[1].tags, after.client.copies[1]),
                         (("office",), BOOTSTRAP["ABSENT"]))


    def accepted_upload(self, tags=("Server Future",)):
        client, request = UPLOAD["Client"](tags=tags).issue("put")
        _, reply = UPLOAD["serve"]((UPLOAD["INITIAL"],), request)
        return client.receive(reply)[0]

    def test_upload_tag_only_save_is_pending(self):
        client = replace(UPLOAD["Client"](), tags=())
        self.assertEqual(client.state, "pending")

    def test_upload_recovery_checks_tags(self):
        attempt = UPLOAD["Attempt"](1, "A", 7, ("home",))
        client = UPLOAD["Client"](local="A", tags=("home",), attempt=attempt,
                                  phase="checking", token=1, unresolved=True)
        remote = UPLOAD["Version"](8, "A", ("office",))
        after, _ = client.receive(UPLOAD["Message"]("read", 1, remote))
        self.assertEqual((after.base, after.attempt), (UPLOAD["INITIAL"], attempt))

    def test_upload_omitted_tags_are_preserved(self):
        head = UPLOAD["Version"](7, "original", ("work",))
        attempt = UPLOAD["Attempt"](1, "A", 7, None)
        history, _ = UPLOAD["serve"]((head,), UPLOAD["Message"]("put", 1, attempt))
        self.assertEqual(history[-1].tags, ("work",))

    def test_create_response_normalizes_tags(self):
        payload = CREATE["Payload"](tags=("Work Space",))
        msg = CREATE["Message"]("create", 1, CREATE["NOTE_ID"], payload)
        server, _ = CREATE["Server"]().handle(msg)
        self.assertEqual(server.node.payload.tags, ("work-space",))

    def test_create_response_tags_are_sorted_and_distinct(self):
        payload = CREATE["Payload"](tags=("work", "Work Space", "WORK", "office"))
        msg = CREATE["Message"]("create", 1, CREATE["NOTE_ID"], payload)
        _, reply = CREATE["Server"]().handle(msg)
        self.assertEqual(reply.data.payload.tags, ("office", "work", "work-space"))

    def test_preview_compares_sets(self):
        self.assertEqual(preview(("work-space", "WORK", "work")), ("work", "work-space"))

    def test_preview_unknown_is_unverified(self):
        self.assertEqual(preview(("Server Future",)), UNVERIFIED)

    def test_preview_is_unverified_wherever_the_unprovable_name_sits(self):
        for raw in (("Server Future", "work"), ("work", "Server Future"),
                    ("work", "Server Future", "office")):
            with self.subTest(raw=raw):
                self.assertEqual(preview(raw), UNVERIFIED)

    def test_preview_keeps_omitted_apart_from_empty(self):
        self.assertIsNone(preview(None))
        self.assertEqual(preview(()), ())

    def test_create_omitted_tags_default_empty(self):
        payload = CREATE["Payload"](tags=None)
        request = CREATE["Message"]("create", 1, CREATE["NOTE_ID"], payload)
        server, _ = CREATE["Server"]().handle(request)
        self.assertEqual(server.node.payload.tags, ())

    def test_create_tag_save_updates_local_content(self):
        world = CREATE["trace"]("capture", "tags home")
        self.assertEqual(world.client.local.tags, ("Work Space",))

    def test_upload_tag_save_keeps_frozen_attempt(self):
        world = UPLOAD["trace"]("save A", "dispatch", "tags clear")
        self.assertEqual((world.client.tags, world.client.attempt.tags), ((), ("work",)))

    def test_upload_clean_includes_tag_agreement(self):
        world = UPLOAD["trace"]("tags home")
        self.assertEqual(world.client.state, "pending")

    def test_create_tag_only_collision_requires_review(self):
        remote = CREATE["Node"](CREATE["Payload"](tags=("office",)), 3)
        first = CREATE["Node"](CREATE["Payload"](tags=("office",)))
        world = CREATE["trace"]("capture", "connect", "dispatch", "serve 1", "deliver 1",
                                server=CREATE["Server"](node=remote, older=(first,)))
        self.assertEqual((world.client.phase, world.client.result), ("review", Review("identity")))

    def test_create_normalized_recovery_establishes(self):
        world = CREATE["trace"]("capture", "tags home", "connect", "dispatch", "serve 1", "drop 1",
                                "restart/timeout", "dispatch", "serve 2", "deliver 2")
        self.assertEqual((world.client.phase, world.client.base.payload.tags, world.client.tag_ack),
                         ("established", ("work-space",), (("Work Space",), ("work-space",))))

    def test_create_unknown_recovery_requires_review(self):
        world = CREATE["trace"]("capture", "tags future", "connect", "dispatch", "serve 1", "drop 1",
                                "restart/timeout", "dispatch", "serve 2", "deliver 2", "dispatch", "serve 3",
                                "deliver 3", server=CREATE["Server"](modern=False))
        self.assertEqual((world.client.phase, world.client.detail, world.client.result),
                         ("review", world.server.node, Review("identity")))

    def test_create_success_is_authoritative(self):
        payload = CREATE["Payload"](tags=("Server Future",))
        client, request = CREATE["Client"](uid=CREATE["NOTE_ID"], phase="queued", local=payload).issue()
        _, reply = CREATE["Server"]().handle(request)
        after = client.receive(reply)
        tags = after.base.payload.tags if after.base else "no-base"
        self.assertEqual((after.phase, tags), ("established", ("server-future",)))

    def test_create_retry_freezes_original_tags(self):
        payload = CREATE["Payload"](tags=("work",))
        client, _ = CREATE["Client"](uid=CREATE["NOTE_ID"], phase="queued", local=payload).issue()
        client = replace(client, local=replace(payload, tags=("office",)), live=None)
        _, retry = client.issue()
        self.assertEqual(retry.data.tags, ("work",))

    def test_create_handoff_keeps_later_tag_edit_pending(self):
        payload = CREATE["Payload"](tags=("work",))
        client, request = CREATE["Client"](uid=CREATE["NOTE_ID"], phase="queued", local=payload).issue()
        client = replace(client, local=replace(payload, tags=("office",)))
        _, reply = CREATE["Server"]().handle(request)
        world = CREATE["upload_handoff"](client.receive(reply))
        self.assertEqual((world.client.state, world.client.tags, world.client.base.tags),
                         ("pending", ("office",), ("work",)))

    def test_create_handoff_carries_normalization_ack(self):
        payload = CREATE["Payload"](tags=("Server Future",))
        client, request = CREATE["Client"](uid=CREATE["NOTE_ID"], phase="queued", local=payload).issue()
        _, reply = CREATE["Server"]().handle(request)
        world = CREATE["upload_handoff"](client.receive(reply))
        self.assertEqual((world.client.state, world.client.tags, world.client.base.tags),
                         ("clean", ("Server Future",), ("server-future",)))

    def test_create_canonical_tags_need_no_correspondence(self):
        payload = CREATE["Payload"](tags=("work",))
        client, request = CREATE["Client"](uid=CREATE["NOTE_ID"], phase="queued", local=payload).issue()
        _, reply = CREATE["Server"]().handle(request)
        after = client.receive(reply)
        self.assertEqual((after.phase, after.base, after.tag_ack), ("established", reply.data, None))

    def test_upload_retry_freezes_tags_and_preview(self):
        client, first = UPLOAD["Client"](tags=("Work Space",)).issue("put")
        client = client.save_tags(("office",))
        _, retry = client.issue("put")
        self.assertEqual((retry.data, retry.data.canonical), (first.data, ("work-space",)))

    def test_upload_ack_keeps_newer_tag_edit_pending(self):
        client, request = UPLOAD["Client"](tags=("Work Space",)).issue("put")
        client = client.save_tags(("office",))
        _, reply = UPLOAD["serve"]((UPLOAD["INITIAL"],), request)
        after, _ = client.receive(reply)
        self.assertEqual((after.tags, after.base.tags, after.state, after.tag_ack),
                         (("office",), ("work-space",), "pending", None))

    def test_upload_lost_reply_keeps_newer_clear_pending(self):
        world = UPLOAD["trace"]("tags home", "dispatch", "serve 1", "drop 1",
                                "tags clear", "recover", "serve 2", "deliver 2", "dispatch")
        self.assertEqual((world.client.base.tags, world.client.attempt.tags,
                          world.client.attempt.expected), (("work-space",), (), 8))

    def test_upload_success_normalization_has_no_echo(self):
        after = self.accepted_upload()
        self.assertEqual((after.state, after.tags, after.base.tags),
                         ("clean", ("Server Future",), ("server-future",)))

    def test_upload_canonical_tags_need_no_correspondence(self):
        after = self.accepted_upload(("work",))
        self.assertEqual((after.state, after.base.revision, after.tag_ack), ("clean", 8, None))

    def test_upload_restart_retains_normalization_ack(self):
        after = replace(self.accepted_upload(), token=20)
        self.assertEqual((after.state, after.tag_ack),
                         ("clean", (("Server Future",), ("server-future",))))

    def test_saving_same_raw_tags_preserves_ack(self):
        after = self.accepted_upload().save_tags(("Server Future",))
        self.assertEqual(after.state, "clean")

    def test_saving_new_raw_tags_retires_ack(self):
        after = self.accepted_upload().save_tags(("office",))
        self.assertEqual((after.state, after.tag_ack), ("pending", None))

    def test_upload_old_correspondence_cannot_mask_new_tags(self):
        client = replace(self.accepted_upload(), tags=("office",))
        self.assertEqual(client.state, "pending")

    def test_canonical_write_requires_current_generation(self):
        after = self.accepted_upload().save("B").canonical_write(0)
        self.assertEqual((after.local, after.tags), ("B", ("Server Future",)))

    def test_canonical_write_requires_unchanged_raw_tags(self):
        after = replace(self.accepted_upload(), tags=("office",)).canonical_write(0)
        self.assertEqual(after.tags, ("office",))

    def test_canonical_write_finishes_without_upload(self):
        after = self.accepted_upload().canonical_write(0)
        self.assertEqual((after.tags, after.tag_ack, after.state),
                         (("server-future",), None, "clean"))

    def test_upload_explicit_empty_clears_tags(self):
        after = self.accepted_upload(())
        self.assertEqual((after.base.tags, after.state), ((), "clean"))

    def test_upload_freezes_omitted_field_presence(self):
        client, request = UPLOAD["Client"](tags=None, local="A").issue("put")
        _, reply = UPLOAD["serve"]((UPLOAD["INITIAL"],), request)
        after, _ = client.receive(reply)
        self.assertEqual((request.data.tags, after.base.tags, after.state),
                         (None, ("work",), "clean"))

    def test_upload_unknown_base_is_not_clean(self):
        client = UPLOAD["Client"](tags=None, base=UPLOAD["Version"](7, "original", None))
        self.assertEqual(client.state, "pending")

    def test_upload_unverified_recovery_does_not_infer_success(self):
        world = UPLOAD["trace"]("tags future", "dispatch", "serve 1", "drop 1", "recover", "serve 2", "deliver 2",
                                "serve 3", "deliver 3", start=UPLOAD["World"](modern=False))
        self.assertEqual((world.client.state, world.client.conflict, world.client.result),
                         ("review", world.history[-1], Review("unresolved")))

    def test_merge_removes_from_both_sides_and_keeps_additions(self):
        result = merge_tags(("shared", "work"), ("local", "work"), ("remote", "shared"))
        self.assertEqual(result, ("local", "remote"))

    def test_merge_divergent_renames_keeps_both_names(self):
        self.assertEqual(merge_tags(("work",), ("office",), ("job",)), ("job", "office"))

    def test_merge_shared_addition_is_one_tag(self):
        self.assertEqual(merge_tags((), ("work",), ("work",)), ("work",))

    def test_merge_membership_truth_table(self):
        for bits, expected in (("000", ()), ("001", ("work",)), ("010", ("work",)),
                               ("011", ("work",)), ("100", ()), ("101", ()),
                               ("110", ()), ("111", ("work",))):
            inputs = tuple(("work",) if bit == "1" else () for bit in bits)
            with self.subTest(case=bits):
                self.assertEqual(merge_tags(*inputs), expected)

    def test_merge_accepts_exactly_fifty(self):
        tags = tuple(f"t{i:02}" for i in range(50))
        self.assertEqual(merge_tags((), tags[:25], tags[25:]), tags)

    def test_merge_over_fifty_requires_review(self):
        tags = tuple(f"t{i:02}" for i in range(51))
        self.assertEqual(merge_tags((), tags[:25], tags[25:]), Review("tag-cap"))

    def test_merge_cap_counts_the_result_not_the_inputs(self):
        tags = tuple(f"t{i:02}" for i in range(51))
        result = merge_tags(tags[:50], tags[1:50], tags[:49] + tags[50:])
        self.assertEqual(result, tags[1:49] + tags[50:])

    def test_reconcile_local_prose_with_remote_rename(self):
        result = reconcile(Content("original", ("work",)), Content("A", ("work",)),
                           Content("original", ("office",)))
        self.assertEqual(result, Content("A", ("office",)))

    def test_reconcile_remote_prose_with_local_tags(self):
        result = reconcile(Content("original", ("work",)), Content("original", ("home",)),
                           Content("peer", ("work",)))
        self.assertEqual(result, Content("peer", ("home",)))

    def test_reconcile_matching_prose_edits_agree(self):
        self.assertEqual(reconcile(Content("original", ()), Content("A", ()), Content("A", ())),
                         Content("A", ()))

    def test_reconcile_competing_prose_requires_review(self):
        self.assertEqual(reconcile(Content("original", ()), Content("A", ()), Content("peer", ())),
                         Review("prose"))

    def test_reconcile_unverified_tags_requires_review(self):
        result = reconcile(Content("original", ("work",)), Content("A", ("Server Future",)),
                           Content("original", ("office",)))
        self.assertEqual(result, Review("normalization"))

    # Slice 0g, T1: review only when it can matter.
    def test_reconcile_unproven_word_with_unchanged_remote_tags_is_sent_raw(self):
        result = reconcile(Content("original", ("work",)),
                           Content("original", ("Server Future", "work")),
                           Content("peer", ("work",)))
        self.assertEqual(result, Content("peer", ("Server Future", "work")))

    def test_reconcile_nihon_added_offline_with_remote_prose_is_sent_raw(self):
        result = reconcile(Content("original", ("work",)), Content("original", ("work", "日本")),
                           Content("peer", ("work",)))
        self.assertEqual(result, Content("peer", ("work", "日本")))

    def test_reconcile_unproven_word_with_remote_additions_keeps_both(self):
        result = reconcile(Content("original", ("work",)), Content("original", ("work", "日本")),
                           Content("original", ("office", "work")))
        self.assertEqual(result, Content("original", ("office", "work", "日本")))

    def test_reconcile_unproven_word_with_remote_removal_reviews(self):
        # 日本 might be stored as office, which the remote removed: it decides the result.
        result = reconcile(Content("original", ("office", "work")), Content("original", ("office", "work", "日本")),
                           Content("original", ("work",)))
        self.assertEqual(result, Review("normalization"))

    def test_reconcile_word_equal_to_a_stored_tag_is_proven(self):
        base, local = Content("original", ("office", "work")), Content("original", ("office", "work", "日本"))
        self.assertEqual((reconcile(base, local, Content("original", ("work", "日本"))),
                          reconcile(base, local, Content("original", ("work",)), known=("日本",))),
                         (Content("original", ("work", "日本")), Content("original", ("work", "日本"))))

    def test_reconcile_raw_words_count_as_sent_against_the_cap(self):
        tags = tuple(f"t{i:02}" for i in range(50))
        local = Content("original", tags[:49] + ("日本",))
        self.assertEqual((reconcile(Content("original", tags[:49]), local, Content("peer", tags[:49])),
                          reconcile(Content("original", tags[:49]), local, Content("original", tags))),
                         (Content("peer", tags[:49] + ("日本",)), Review("tag-cap")))
        # WORK and work go as one stored form: 50 entries sent, not 51.
        base = tags[:47] + ("work",)
        local = Content("original", tags[:47] + ("WORK", "work", "日本"))
        self.assertEqual(reconcile(Content("original", base), local, Content("original", base + ("t47",))),
                         Content("original", tags[:48] + ("work", "日本")))

    def test_reconcile_sends_a_proven_word_as_its_stored_form(self):
        # Rule 4: WORK goes as work; 日本, unproven, as typed.
        result = reconcile(Content("original", ("work",)), Content("original", ("WORK", "日本")),
                           Content("peer", ("work",)))
        self.assertEqual(result, Content("peer", ("work", "日本")))

    def test_reconcile_uses_an_acknowledgment_only_for_its_own_raw_set(self):
        # The person took work off after Server Future and work were acknowledged together.
        result = reconcile(Content("original", ("server-future", "work")), Content("original", ("Server Future",)),
                           Content("peer", ("server-future", "work")),
                           correspondence=(("Server Future", "work"), ("server-future", "work")))
        self.assertEqual(result, Content("peer", ("Server Future",)))

    def test_reconcile_is_sound_and_precise_over_small_sets(self):
        # Every base, remote and local set over a small universe, against every folding the server
        # could give the words the client cannot prove (a stored tag folds to itself). Sound: a merge,
        # folded, is the accepted per-name result under every folding. Precise: it reviews only where
        # no list of words the client could send (the raw words, the stored names, and the unprovable
        # words' possible stored forms) folds to that result under every folding. (A comment, not a
        # docstring: the mutation runner reads each test's verbose line whole.)
        names = ("office", "work", "日本")
        raws = ("work", "WORK", "office", "Server Future", "日本")
        sendable = subsets(tuple(dict.fromkeys(raws + names + ("server-future", "nihon"))))

        def truth(b, l, r):  # per name: a base name stays only if both sides keep it; any addition stays
            return frozenset(n for n in set(b) | l | set(r) if ((n in l and n in r) if n in b else True))

        for b in subsets(names):
            for r in subsets(names):
                stored = set(b) | set(r)
                foldings = [{"WORK": "work", "Server Future": sf, "日本": nihon}
                            for sf in names + ("server-future",)
                            for nihon in (("日本",) if "日本" in stored else names + ("nihon",))]
                for l in subsets(raws):
                    result = reconcile(Content("o", b), Content("o", l), Content("p", r))
                    truths = [truth(b, frozenset(f.get(x, x) for x in l), r) for f in foldings]
                    with self.subTest(base=b, local=l, remote=r):
                        if result == Review("normalization"):
                            needless = next((s for s in sendable
                                             if all(frozenset(f.get(x, x) for x in s) == want
                                                    for f, want in zip(foldings, truths))), None)
                            self.assertIsNone(needless, f"a needless review: {needless} would do")
                        else:
                            self.assertIsInstance(result, Content)
                            for f in foldings:
                                self.assertEqual(frozenset(f.get(x, x) for x in result.tags),
                                                 truth(b, frozenset(f.get(x, x) for x in l), r))

    def test_preview_proves_a_word_equal_to_a_stored_tag(self):
        self.assertEqual((preview(("日本",), ("日本",)), preview(("日本",)), preview(("Server Future",), ("server-future",))),
                         (("日本",), UNVERIFIED, UNVERIFIED))

    def test_effective_tags_proves_words_stored_in_the_base(self):
        self.assertEqual(effective_tags(("日本", "work"), ("work", "日本")), ("work", "日本"))

    def test_reconcile_uses_acknowledged_raw_spelling(self):
        result = reconcile(Content("original", ("server-future",)),
                           Content("original", ("Server Future",)),
                           Content("peer", ("server-future",)),
                           correspondence=(("Server Future",), ("server-future",)))
        self.assertEqual(result, Content("peer", ("server-future",)))

    def test_reconcile_unknown_base_with_omitted_tags_keeps_the_remote(self):
        # Omitted local tags say nothing to merge: the PUT omits them and the server keeps its own.
        result = reconcile(Content("original", None), Content("A", None),
                           Content("original", ("office",)))
        self.assertEqual(result, Content("A", ("office",)))

    def test_reconcile_unknown_base_with_local_tags_reviews(self):
        result = reconcile(Content("original", None), Content("A", ("work",)),
                           Content("original", ("office",)))
        self.assertEqual(result, Review("normalization"))

    def test_reconcile_omitted_property_keeps_remote_tags(self):
        result = reconcile(Content("original", ("work",)), Content("A", None),
                           Content("original", ("office", "work")))
        self.assertEqual(result, Content("A", ("office", "work")))

    def test_reconcile_restored_old_tag_is_remote_change(self):
        result = reconcile(Content("original", ("office",)), Content("original", ("office",)),
                           Content("original", ("work",)))
        self.assertEqual(result, Content("original", ("work",)))

    def test_reconcile_propagates_tag_cap_review(self):
        tags = tuple(f"t{i:02}" for i in range(51))
        result = reconcile(Content("original", ()), Content("A", tags[:25]),
                           Content("original", tags[25:]))
        self.assertEqual(result, Review("tag-cap"))


class OutgoingTests(unittest.TestCase):
    """Slice 0c, round 5: the request ID (the server's slice 10, at the pin). The
    traces that broke earlier rounds, now settled by replay or by a lookup,
    and the same traces on a server without the ID, which must end in a
    review, never a wrong merge. Outcomes: what the server and the file end
    with, and what was sent. A phase is asserted only where it is the point."""

    def walk(self, model, events, start, peers=2):
        """Step through events with more peer actions than trace allows."""
        w = start
        for event in events:
            w = model["step"](w, event, model["Bounds"](peers=peers))
        return w

    def drain(self, w, model=None, hold=()):
        """Deliver everything in order, recovering losses and applying merges;
        self.requests lists each request it puts on the wire. Tokens in hold
        stay on the wire, undelivered."""
        U = model or UPLOAD
        self.requests = []
        for _ in range(64):
            c = w.client
            out = [m for m in w.wire if m.token not in hold]
            if out:
                m = out[0]
                event = ("serve " if m.kind in U["REQUESTS"] else "deliver ") + str(m.token)
            elif c.state == "pending":
                event = "dispatch"
            elif c.state in U["LIVE"]:
                event = "recover"
            elif c.state == "stalled":
                event = "resume"
            elif c.state == "merging":
                event = "apply"
            else:
                return w
            v = U["step"](w, event, U["DRAIN"])
            self.requests += [m.kind for m in v.wire if m not in w.wire and m.kind in U["REQUESTS"]]
            w = v
        self.fail("the drain did not end")

    def drain_create(self, w):
        C = CREATE
        self.requests = []
        for _ in range(64):
            c = w.client
            if not w.online:
                event = "connect"
            elif w.wire:
                m = w.wire[0]
                event = ("serve " if m.kind in C["REQUESTS"] else "deliver ") + str(m.token)
            elif c.phase in C["ENDS"]:
                return w
            elif c.live is not None:
                event = "restart/timeout"
            elif c.phase == "stalled":
                event = "resume"
            elif c.phase == "merging":
                event = "apply"
            else:
                event = "dispatch"
            v = C["step"](w, event, C["DRAIN"])
            self.requests += [(m.kind, m.rid) for m in v.wire if m not in w.wire and m.kind in C["REQUESTS"]]
            w = v
        self.fail("the drain did not end")

    def ends(self, w):
        """(server head prose, tags, title), (file prose, tags, title), state."""
        head, c = w.history[-1], w.client
        return (head.text, head.tags, head.title), (c.local, c.tags, c.title), c.state

    def old(self, fresh=False, **changes):
        """A server without the ID, and so without the mark; a client whose flag is clear, or fresh:
        nothing sent to it yet. It holds no mark."""
        client = changes.pop("client", UPLOAD["Client"]())
        return UPLOAD["World"](modern=False, evidence=False, mark=None,
                               client=replace(client, keeps=False, fresh=fresh, mark=None, synced=None), **changes)
    # The traces that broke earlier rounds, settled by replay.
    def test_upload_lost_reply_then_peer_revert_keeps_the_revert(self):
        w = self.drain(UPLOAD["trace"]("save A", "dispatch", "serve 1", "drop 1", "peer revert"))
        self.assertEqual((self.ends(w), len(w.history)),
                         ((("original", ("work",), "Note"), ("original", ("work",), "Note"), "clean"), 3))

    def test_upload_lost_reply_then_peer_restore_keeps_the_restored_tag(self):
        w = self.drain(UPLOAD["trace"]("tags clear", "dispatch", "serve 1", "drop 1", "peer restore"))
        self.assertEqual(self.ends(w), (("original", ("work",), "Note"), ("original", ("work",), "Note"), "clean"))

    def test_upload_412_while_a_peer_wrote_the_same_text_is_not_ours(self):
        w = self.drain(UPLOAD["trace"]("save A", "peer A", "dispatch", "serve 1", "deliver 1"))
        self.assertEqual((self.ends(w), len(w.history), w.client.base.revision),
                         ((("A", ("work",), "Note"), ("A", ("work",), "Note"), "clean"), 2, 8))

    def test_upload_omitted_tags_keep_a_peer_tag_change(self):
        start = UPLOAD["World"](client=UPLOAD["Client"](tags=None))
        w = self.drain(UPLOAD["trace"]("save A", "dispatch", "serve 1", "drop 1", "peer tags", start=start))
        self.assertEqual(self.ends(w), (("A", ("office",), "Note"), ("A", None, "Note"), "clean"))

    def test_upload_unprovable_tags_after_a_lost_reply_need_no_review(self):
        w = self.drain(UPLOAD["trace"]("tags future", "dispatch", "serve 1", "drop 1", "peer peer"))
        self.assertEqual(self.ends(w),
                         (("peer", ("server-future",), "Note"), ("peer", ("server-future",), "Note"), "clean"))

    def test_upload_nihon_added_offline_syncs_without_review_when_remote_tags_are_unchanged(self):
        # Slice 0g's "done when": 日本 added offline; a peer changed the prose, not the tags.
        for raw, stored in ((("work", "日本"), ("work", "日本")), (("Server Future", "work"), ("server-future", "work"))):
            start = UPLOAD["World"](client=UPLOAD["Client"](tags=raw))
            w = self.drain(UPLOAD["trace"]("peer peer", "dispatch", "serve 1", "deliver 1", start=start))
            with self.subTest(raw=raw):
                self.assertEqual((w.history[-1].text, w.history[-1].tags, w.client.local, w.client.state),
                                 ("peer", stored, "peer", "clean"))

    def test_upload_unproven_word_and_a_remote_tag_removal_review(self):
        start = UPLOAD["World"](client=UPLOAD["Client"](tags=("work", "日本")))
        w = self.drain(UPLOAD["trace"]("peer tags clear", "dispatch", "serve 1", "deliver 1", start=start))
        self.assertEqual((w.client.state, w.client.result, w.history[-1].tags), ("review", Review("normalization"), ()))

    def test_upload_crash_after_a_resend_went_out_keeps_a_peer_revert(self):
        # The resend's 200 (token 2) outlives the crash: it is this request's own answer, taken as
        # if live (E1): the base is our write at 8, and the peer's revert at 9 is kept, unwritten.
        w = self.drain(UPLOAD["trace"]("save A", "dispatch", "busy 1", "deliver 1", "serve 2", "crash",
                                       "peer revert"))
        self.assertEqual((self.ends(w), len(w.history), w.client.base.revision),
                         ((("original", ("work",), "Note"), ("A", ("work",), "Note"), "clean"), 3, 8))
    def test_upload_purge_before_the_write_kills_the_id(self):
        w = UPLOAD["trace"]("save A", "dispatch", "peer purge", "serve 1", "deliver 1", "save B")
        # The peer trashes the node (8), then purges it (9): our write never landed.
        self.assertEqual((w.client.state, w.landed, w.history[-1][:1] + w.history[-1][3:4]),
                         ("dead", frozenset(), (9, "purged")))
        self.assertNotIn("dispatch", dict(UPLOAD["edges"](w)))

    def test_upload_replay_with_node_null_kills_the_id(self):
        w = UPLOAD["trace"]("save A", "dispatch", "serve 1", "drop 1", "peer purge", "recover", "serve 2",
                            "deliver 2")
        self.assertEqual((w.client.state, w.landed, w.client.outcome, w.history[-1].revision),
                         ("dead", frozenset({(8, "r1")}), ("r1", 8), 10))

    def test_upload_purge_while_reading_our_write_kills_the_id(self):
        w = self.walk(UPLOAD, ("save A", "dispatch", "serve 1", "drop 1", "peer peer", "recover", "serve 2",
                               "deliver 2", "peer purge", "serve 3", "deliver 3"), UPLOAD["World"]())
        self.assertEqual(w.client.state, "dead")

    def test_upload_purge_after_a_final_412_kills_the_id(self):
        w = self.walk(UPLOAD, ("save A", "peer A", "dispatch", "serve 1", "deliver 1", "peer purge", "serve 2",
                               "deliver 2"), UPLOAD["World"]())
        self.assertEqual(w.client.state, "dead")

    def test_upload_replay_with_a_later_head_merges_on_our_write(self):
        w = self.drain(UPLOAD["trace"]("save A", "dispatch", "serve 1", "drop 1", "peer title"))
        self.assertEqual((self.ends(w), self.requests),
                         ((("A", ("work",), "Theirs"), ("A", ("work",), "Theirs"), "clean"), ["put", "getrev", "get"]))

    def test_upload_replay_at_the_head_is_adopted_without_reading(self):
        w = self.drain(UPLOAD["trace"]("save A", "dispatch", "serve 1", "drop 1"))
        self.assertEqual((w.client.state, len(w.history), self.requests), ("clean", 2, ["put"]))

    def test_upload_two_copies_apply_once(self):
        w = UPLOAD["trace"]("save A", "dispatch", "recover", "serve 1", "serve 2")
        self.assertEqual((len(w.history), [m.kind for m in w.wire]), (2, ["ok", "replay"]))
        self.assertEqual(self.drain(w).client.state, "clean")

    def test_upload_503_resends_the_same_request_and_id(self):
        w = UPLOAD["trace"]("save A", "dispatch", "busy 1", "deliver 1")
        self.assertEqual((w.wire[-1].kind, w.wire[-1].data), ("put", w.client.attempt))
        self.assertEqual(w.client.attempt.rid, "r1")

    def test_upload_500_resends_the_same_request_and_id(self):
        w = UPLOAD["trace"]("save A", "dispatch", "crash 1", "deliver 1")
        self.assertEqual((w.wire[-1].kind, w.wire[-1].data.rid, w.client.unresolved), ("put", "r1", True))
        self.assertEqual(self.ends(self.drain(w))[2], "clean")

    def test_upload_applied_504_is_replayed(self):
        w = self.drain(UPLOAD["trace"]("save A", "dispatch", "late 1", "deliver 1"))
        self.assertEqual((w.client.state, len(w.history), w.client.base.revision), ("clean", 2, 8))

    def test_upload_faulted_head_read_reads_it_again(self):
        w = UPLOAD["trace"]("save A", "peer A", "dispatch", "serve 1", "deliver 1", "busy 2", "deliver 2")
        self.assertEqual([m.kind for m in w.wire], ["get"])

    def test_upload_faulted_revision_read_reads_it_again(self):
        w = UPLOAD["trace"]("save A", "dispatch", "serve 1", "drop 1", "peer peer", "recover", "serve 2",
                            "deliver 2", "busy 3", "deliver 3")
        self.assertEqual([m.kind for m in w.wire], ["getrev"])

    def test_upload_401_stalls_and_resume_resends_the_same_request(self):
        w = UPLOAD["trace"]("save A", "dispatch", "denied 1", "deliver 1")
        self.assertEqual((w.client.state, w.client.result), ("stalled", "401"))
        w = UPLOAD["step"](w, "resume")
        self.assertEqual((w.wire[-1].kind, w.wire[-1].data.rid), ("put", "r1"))

    def test_upload_budget_stalls_and_resume_resets_the_count(self):
        w = UPLOAD["trace"]("save A", "dispatch", "busy 1", "deliver 1", "busy 2", "deliver 2",
                            "busy 3", "deliver 3", "busy 4", "deliver 4")
        self.assertEqual((w.client.state, w.client.result), ("stalled", "budget"))
        self.assertEqual(UPLOAD["step"](w, "resume").client.sends, 1)

    def test_upload_final_412_merges_a_peer_title_on_e(self):
        w = self.drain(UPLOAD["trace"]("save A", "peer title", "dispatch", "serve 1", "deliver 1"))
        self.assertEqual(self.ends(w), (("A", ("work",), "Theirs"), ("A", ("work",), "Theirs"), "clean"))

    def test_upload_title_conflict_reviews(self):
        w = self.drain(UPLOAD["trace"]("title Mine", "peer title", "dispatch", "serve 1", "deliver 1"))
        self.assertEqual((w.client.state, w.client.result, w.history[-1].title), ("review", Review("title"), "Theirs"))

    def test_upload_trashed_head_is_handed_off_with_our_write_as_base(self):
        w = self.drain(UPLOAD["trace"]("save A", "dispatch", "serve 1", "drop 1", "peer trash"))
        self.assertEqual((w.client.state, w.client.base.revision, w.client.base.text), ("handoff", 8, "A"))

    def test_upload_moved_head_is_handed_off_with_our_write_as_base(self):
        w = self.drain(UPLOAD["trace"]("save A", "dispatch", "serve 1", "drop 1", "peer move"))
        self.assertEqual((w.client.state, w.client.base.revision, w.client.conflict.parent),
                         ("handoff", 8, UPLOAD["FOLDER"]))

    def test_upload_save_during_merging_is_merged_again_on_apply(self):
        w = UPLOAD["trace"]("save A", "dispatch", "serve 1", "drop 1", "peer title", "recover", "serve 2",
                            "deliver 2", "serve 3", "deliver 3", "serve 4", "deliver 4", "save B", "apply")
        self.assertEqual((w.client.local, w.client.title, w.client.base.revision, w.client.state),
                         ("B", "Theirs", 9, "pending"))

    def test_upload_apply_keeps_an_omitted_tags_property_omitted(self):
        start = UPLOAD["World"](client=UPLOAD["Client"](tags=None))
        w = self.drain(UPLOAD["trace"]("save A", "dispatch", "serve 1", "drop 1", "peer title", start=start))
        self.assertEqual(self.ends(w), (("A", ("work",), "Theirs"), ("A", None, "Theirs"), "clean"))

    def test_upload_400_retires_request_and_sends_the_fix(self):
        w = UPLOAD["trace"]("tags emoji", "dispatch", "serve 1", "deliver 1")
        self.assertEqual((w.client.state, w.client.error), ("refused", "400"))
        w = self.drain(UPLOAD["step"](w, "tags home"))
        self.assertEqual((self.ends(w)[0], len(w.history)), (("original", ("work-space",), "Note"), 2))

    def test_upload_413_retires_request_and_sends_the_fix(self):
        w = UPLOAD["trace"]("save huge", "dispatch", "serve 1", "deliver 1")
        self.assertEqual((w.client.state, w.client.error), ("refused", "413"))
        w = UPLOAD["step"](UPLOAD["step"](w, "save A"), "dispatch")
        self.assertEqual((w.client.error, w.client.attempt.rid), (None, "r2"))  # a freeze clears the last refusal
        self.assertEqual(self.ends(self.drain(w))[0], ("A", ("work",), "Note"))

    def test_upload_reordered_tags_are_not_an_edit(self):
        after = UPLOAD["Client"](tags=("work", "office"), base=UPLOAD["Version"](7, "original", ("office", "work")))
        self.assertEqual(after.state, "clean")
        client, put = UPLOAD["Client"](tags=("Server Future", "work")).issue("put")
        client = client.save_tags(("work", "Server Future"))
        _, reply = UPLOAD["serve"]((UPLOAD["INITIAL"],), put)
        after, _ = client.receive(reply)
        self.assertEqual((after.state, after.tag_ack), ("clean", (("Server Future", "work"), ("server-future", "work"))))

    # M1d6: a reorder of the tags the create's 201 acknowledged, from the record the create's hand-off leaves
    # (note-create.md: the base, the latest save and the tag correspondence, not the create's covered mark). The
    # flag and the mark are the server's: the upload's world has the create's.
    RAW, REORDERED, STORED = ("Server Future", "work"), ("work", "Server Future"), ("server-future", "work")

    def handed_off(self, server, client):
        """The create of RAW, from CLIENT queued, established on SERVER; then the upload world its hand-off
        leaves (`upload_handoff`), built in UPLOAD, so the steps from it are the upload model's."""
        local = CREATE["Payload"](tags=self.RAW)
        created = CREATE["trace"]("connect", "dispatch", "serve 1", "deliver 1", server=server,
                                  client=replace(client, uid=CREATE["NOTE_ID"], phase="queued", local=local)).client
        self.assertEqual((created.phase, created.tag_ack, created.keeps, created.covered),
                         ("established", (self.RAW, self.STORED), server.modern, server.modern))
        w = CREATE["upload_handoff"](created, UPLOAD)
        if not server.modern:
            w = self.old(client=w.client, history=w.history, seen=w.seen)
        c = w.client
        self.assertEqual((c.local, c.tags, c.base.tags, c.tag_ack, c.keeps, c.covered, c.state),
                         (created.local.body, self.RAW, self.STORED, created.tag_ack, created.keeps, False, "clean"))
        return w

    REORDER = "tags reordered"

    def reordered(self, w, bounds=None):
        """The person's save of the tags REORDERED, taken as `edges` takes a tag save, through `UPLOAD["step"]`, so
        the model's own `check` judges the step. No label of TAGS reorders: this one is the spec's, for this step
        alone. Then the tag save's checks again, and the acknowledgment held, kept: the same raw tags as a set."""
        c = w.client
        UPLOAD["TAGS"][self.REORDER] = self.REORDERED
        try:
            w = UPLOAD["step"](w, self.REORDER, bounds or UPLOAD["FULL"])
        finally:
            del UPLOAD["TAGS"][self.REORDER]
        d = w.client
        self.assertEqual((d.tags, d.generation, d.local, d.attempt), (self.REORDERED, c.generation + 1, c.local,
                                                                       c.attempt))
        self.assertEqual((d.tag_ack, d.phase), ((self.RAW, self.STORED), c.phase))
        return w

    def stepped(self, w, *events, bounds=None):
        for event in events:
            w = UPLOAD["step"](w, event, bounds or UPLOAD["FULL"])
        return w

    def answered(self, w, bounds=None):
        """The oldest request on the wire served, and its answer delivered."""
        m = next(m for m in w.wire if m.kind in UPLOAD["REQUESTS"])
        return self.stepped(w, f"serve {m.token}", f"deliver {m.token}", bounds=bounds)

    def rested(self, w, tags, bounds=None):
        """Answer what goes out until the Note rests, a hold's reads and lookups included: every PUT carries the
        raw TAGS, and the last one's 200 acknowledges them. Return the world after."""
        base, puts = w.client.base.revision, []
        while w.wire:
            puts += [m for m in w.wire if m.kind == "put" and m not in puts]
            w = self.answered(w, bounds)
        self.assertTrue(puts)
        self.assertEqual({(m.data.tags, m.data.expected) for m in puts}, {(tags, base)})
        self.assertEqual((w.client.state, w.client.base.revision, w.client.base.tags, w.client.tag_ack),
                         ("clean", base + 1, self.STORED, (tags, self.STORED)))
        return w

    def sent_reordered(self, w, text, bounds=None):
        """Save TEXT and send it: its PUT carries the tags in their new order, and its 200 acknowledges that
        order. Return the world after."""
        w = self.rested(self.stepped(w, f"save {text}", "dispatch", bounds=bounds), self.REORDERED, bounds)
        self.assertEqual(w.client.covered, w.client.keeps)   # a new freeze: covered on a set flag
        return w

    def reorder_then_edit(self, w, bounds=None, text="B"):
        """At rest: reorder, then save TEXT and send it. The acknowledgment is kept, so the reorder is no edit."""
        w = self.reordered(w, bounds)
        self.assertEqual((w.client.state, w.wire), ("clean", ()))
        return self.sent_reordered(w, text, bounds)

    def reorder_while_waiting(self, w, text="B", bounds=None):
        """Save TEXT and send it; reorder while its PUT is out. Its 200, after the reorder, acknowledges the raw
        tags it sent, which the latest save holds as a set: the reorder is no edit, and nothing more is sent
        until the next save, whose PUT carries the new order."""
        w = self.stepped(w, f"save {text}", "dispatch", bounds=bounds)
        self.assertEqual((w.client.phase, w.wire[0].data.tags), ("waiting", self.RAW))
        w = self.rested(self.reordered(w, bounds), self.RAW, bounds)
        return self.sent_reordered(w, "A" if text == "B" else "B", bounds)

    def reorder_while_refused(self, w):
        """Save the body the server refuses (413); reorder while Refused. The refused request still holds the
        latest save, as a set, so the Note stays Refused and sends nothing; a save that differs (B) is sent,
        with the new order."""
        w = self.answered(self.stepped(w, "save huge", "dispatch"))
        self.assertEqual((w.client.phase, w.client.refused.tags), ("refused", self.RAW))
        w = self.reordered(w)
        self.assertEqual((w.client.phase, w.client.refused.tags, w.wire), ("refused", self.RAW, ()))
        return self.sent_reordered(w, "B")

    RESTORING = UPLOAD["Bounds"](peers=0, refusable=False, restores=1)

    def held(self, w):
        """Back the server up, save B and send it, then restore the server: the PUT's 412 shows the new mark, the
        sync reads it, and the request is held (rule 5), its node read again."""
        w = self.stepped(w, "backup", "save B", "dispatch", "restore", bounds=self.RESTORING)
        w = self.stepped(self.answered(w, self.RESTORING), "sync", "serve 0", "deliver 0", bounds=self.RESTORING)
        self.assertEqual((w.client.phase, w.client.held, w.client.attempt.tags, w.wire[0].kind),
                         ("checking", True, self.RAW, "get"))
        return w

    def hold_goes_on(self, w):
        """The rest of the hold: the node as it was, its lookup `unknown_request', and the held request sent
        again, its raw tags as frozen, under the new mark. Its 200 acknowledges them; the next save (A) sends the
        new order."""
        while w.client.held:
            w = self.answered(w, self.RESTORING)
        (put,) = w.wire
        self.assertEqual((put.kind, put.data.tags, put.mark, w.client.synced), ("put", self.RAW, 1, 1))
        return self.sent_reordered(self.rested(w, self.RAW, self.RESTORING), "A", self.RESTORING)

    def first_mark_since(self, w):
        """The hand-off's world as the exploration seed BEFORE[1] has its marks: the base held with none, and a
        mark met since, on another Note's answer, so the base is from before the mark synced to (rule 1). The
        rest is the hand-off's, its acknowledgment held."""
        seed = UPLOAD["BEFORE"][1]
        w = replace(w, client=replace(w.client, mark=None, synced=0))
        self.assertEqual((w.client.mark, w.client.synced, w.mark, w.modern, w.client.keeps),
                         (seed.client.mark, seed.client.synced, seed.mark, seed.modern, seed.client.keeps))
        self.assertEqual(w.client.tag_ack, (self.RAW, self.STORED))
        return w

    def restore_learnt_at_rest(self, w):
        """From the hand-off: save B, sent twice (a timeout's copy); the live copy lands; the server is backed up
        and restored, a fresh mark; the other copy's answer (a replay) shows the new mark at rest, set aside, and
        the sync reads it. The Note rests on a base read under the old mark, its acknowledgment held:
        `UPLOAD["step"]` events only."""
        w = self.stepped(w, "save B", "dispatch", "recover", "serve 2", "deliver 2", "backup", "restore",
                         "serve 1", "deliver 1", "sync", "serve 0", "deliver 0", bounds=self.RESTORING)
        self.assertEqual((w.client.state, w.client.mark, w.client.synced, w.client.tag_ack, w.client.covered, w.wire),
                         ("clean", 0, 1, (self.RAW, self.STORED), True, ()))
        return w

    def flag_set_elsewhere(self, w):
        """The server upgraded, and another Note's answer echoed: the flag set, this Note's request uncovered."""
        w = self.stepped(w, "upgrade", "elsewhere")
        self.assertEqual((w.client.keeps, w.client.covered), (True, False))
        return w

    FLAG_SET = (CREATE["Server"](), CREATE["Client"]())
    # The flag clear: the create went uncovered and its 201 had no echo; so does the PUT's 200.
    FLAG_CLEAR = (CREATE["Server"](modern=False, mark=None), CREATE["Client"](keeps=False, synced=None))

    def test_upload_reorder_after_the_hand_off_keeps_the_acknowledgment(self):
        w = self.reorder_then_edit(self.handed_off(*self.FLAG_SET))
        self.assertTrue(w.client.keeps)

    def test_upload_reorder_after_the_hand_off_on_an_older_server(self):
        w = self.reorder_then_edit(self.handed_off(*self.FLAG_CLEAR))
        self.assertFalse(w.client.keeps)

    def test_upload_reorder_while_a_put_is_out_keeps_the_acknowledgment(self):
        self.assertTrue(self.reorder_while_waiting(self.handed_off(*self.FLAG_SET)).client.keeps)

    def test_upload_reorder_while_a_put_is_out_on_an_older_server(self):
        self.assertFalse(self.reorder_while_waiting(self.handed_off(*self.FLAG_CLEAR)).client.keeps)

    def test_upload_reorder_while_refused_keeps_the_acknowledgment(self):
        self.assertTrue(self.reorder_while_refused(self.handed_off(*self.FLAG_SET)).client.keeps)

    def test_upload_reorder_while_refused_on_an_older_server(self):
        self.assertFalse(self.reorder_while_refused(self.handed_off(*self.FLAG_CLEAR)).client.keeps)

    def test_upload_reorder_while_held_reading_the_node_keeps_the_acknowledgment(self):
        # A hold needs a mark: a server without request IDs shows none, so the flag is set here.
        w = self.reordered(self.held(self.handed_off(*self.FLAG_SET)), self.RESTORING)
        self.assertEqual((w.client.phase, w.client.held), ("checking", True))
        self.hold_goes_on(w)

    def test_upload_reorder_while_held_looking_keeps_the_acknowledgment(self):
        w = self.answered(self.held(self.handed_off(*self.FLAG_SET)), self.RESTORING)
        self.assertEqual((w.client.phase, w.client.held, w.wire[0].kind), ("looking", True, "lookup"))
        w = self.reordered(w, self.RESTORING)
        self.assertEqual((w.client.phase, w.client.held), ("looking", True))
        self.hold_goes_on(w)

    def test_upload_reorder_at_rest_with_a_mark_met_since_the_hand_off(self):
        # The base from before the mark: the next save's node is read first (rule 1), then its PUT goes.
        w = self.first_mark_since(self.handed_off(*self.FLAG_SET))
        w = self.reorder_then_edit(w)
        self.assertEqual((w.client.mark, w.client.synced), (0, 0))

    def test_upload_reorder_while_reading_the_node_before_the_first_write(self):
        w = self.stepped(self.first_mark_since(self.handed_off(*self.FLAG_SET)), "save B", "dispatch")
        self.assertEqual((w.client.phase, w.client.reading, w.wire[0].kind), ("checking", True, "get"))
        w = self.reordered(w)
        self.assertEqual((w.client.phase, w.client.reading), ("checking", True))
        self.sent_reordered(self.rested(w, self.RAW), "A")

    def test_upload_reorder_at_rest_after_a_restore_learnt(self):
        # The next PUT carries the old mark: its 412 shows the new one, and it is held, then sent again.
        self.reorder_then_edit(self.restore_learnt_at_rest(self.handed_off(*self.FLAG_SET)), self.RESTORING, "A")

    def test_upload_reorder_while_a_put_is_out_after_a_restore_learnt(self):
        w = self.restore_learnt_at_rest(self.handed_off(*self.FLAG_SET))
        self.reorder_while_waiting(w, "A", self.RESTORING)

    def test_upload_reorder_while_refused_after_the_flag_is_set_elsewhere(self):
        w = self.answered(self.stepped(self.handed_off(*self.FLAG_CLEAR), "save huge", "dispatch"))
        w = self.flag_set_elsewhere(w)
        w = self.reordered(w)
        self.assertEqual((w.client.phase, w.client.covered), ("refused", False))
        self.sent_reordered(w, "B")

    def test_upload_reorder_while_a_put_is_out_after_the_flag_is_set_elsewhere(self):
        w = self.flag_set_elsewhere(self.stepped(self.handed_off(*self.FLAG_CLEAR), "save B", "dispatch"))
        self.assertEqual((w.client.phase, w.client.covered), ("waiting", False))
        w = self.rested(self.reordered(w), self.RAW)
        self.sent_reordered(w, "A")

    def test_upload_kind_refusal_is_a_409(self):
        w = UPLOAD["trace"]("save kind", "dispatch", "serve 1", "deliver 1")
        self.assertEqual((w.client.state, w.client.error, len(w.history)), ("refused", "409", 1))

    def test_upload_refusal_after_newer_save_sends_the_newer_save(self):
        w = UPLOAD["trace"]("save huge", "dispatch", "save A", "serve 1", "deliver 1")
        self.assertEqual(w.client.state, "pending")
        self.assertEqual(self.ends(self.drain(w))[0], ("A", ("work",), "Note"))

    def test_upload_title_change_frees_a_refused_request(self):
        w = UPLOAD["trace"]("save kind", "dispatch", "serve 1", "deliver 1", "title Mine")
        self.assertEqual((w.client.state, w.client.refused), ("pending", None))

    def test_upload_retry_sends_a_new_request_with_a_new_id(self):
        w = UPLOAD["trace"]("save kind", "dispatch", "serve 1", "deliver 1", "retry")
        self.assertEqual((w.wire[-1].data.text, w.wire[-1].data.rid), ("kind", "r2"))

    def test_upload_dead_id_sends_nothing_whatever_is_saved(self):
        w = UPLOAD["trace"]("save A", "dispatch", "drop 1", "recover", "peer purge", "save B", "serve 2", "deliver 2")
        self.assertEqual((w.client.state, w.client.error), ("dead", "404"))
        self.assertNotIn("dispatch", dict(UPLOAD["edges"](w)))
        self.assertEqual(UPLOAD["step"](w, "save original").client.state, "dead")

    def test_upload_restart_marks_a_frozen_attempt_unresolved(self):
        client, put = UPLOAD["Client"]().save("A").issue("put")
        client, again = client.recover()
        self.assertEqual((client.unresolved, again.data), (True, put.data))

    # A server without the ID: the same traces end in a review, never a wrong merge.
    def test_old_server_unechoed_404_says_nothing_of_our_write(self):
        w = UPLOAD["trace"]("save A", "dispatch", "serve 1", "drop 1", "peer purge", "recover", "serve 2",
                            "deliver 2", start=self.old())
        self.assertEqual((w.client.state, w.client.outcome, w.landed), ("dead", None, frozenset({(8, "r1")})))

    def test_upload_answers_read_out_as_the_wire_carries_them(self):
        w = UPLOAD["trace"]("save A", "dispatch", "recover", "serve 1", "serve 2")
        self.assertEqual([UPLOAD["answer"](m) for m in w.wire],
                         [{"status": 200, "code": None, "replayed": False, "echo": True, "revision": 8,
                           "node_revision": None, "mark": 0},
                          {"status": 200, "code": None, "replayed": True, "echo": True, "revision": 8,
                           "node_revision": 8, "mark": 0}])
        old = UPLOAD["trace"]("save A", "peer A", "dispatch", "serve 1", start=self.old())
        self.assertEqual(UPLOAD["answer"](old.wire[0]),
                         {"status": 412, "code": "precondition_failed", "replayed": False, "echo": False,
                          "revision": None, "node_revision": None, "mark": None})
    def test_upload_server_answers_wrong_state_before_kind_fixed(self):
        # No server trace has a 409: a replace at the trashed revision is wrong_state,
        # judged before the kind; a replace naming another kind is kind_fixed.
        trashed = (UPLOAD["INITIAL"], UPLOAD["INITIAL"]._replace(revision=8, state="trashed"))
        for text, history, code in (("A", trashed, "wrong_state"), ("kind", trashed, "wrong_state"),
                                    ("kind", trashed[:1], "kind_fixed")):
            attempt = UPLOAD["Attempt"](1, text, history[-1].revision, rid="r1")
            _, reply = UPLOAD["serve"](history, UPLOAD["Message"]("put", 1, attempt))
            with self.subTest(text=text, code=code):
                self.assertEqual((UPLOAD["answer"](reply)["status"], UPLOAD["answer"](reply)["code"]), (409, code))

    def test_upload_request_id_reused_stops_the_node(self):
        client, put = UPLOAD["Client"]().save("A").issue("put")
        after, sent = client.receive(UPLOAD["Message"]("reused", put.token, None, True))
        self.assertEqual((after.state, after.error, sent), ("stopped", "request_id_reused", None))

    # Slice 0c, round 8: the server upgrade, replace given-up IDs, the probe, late answers.
    def test_upload_resend_after_an_upgrade_is_uncovered_so_its_412_is_not_final(self):
        # The old build applies the write unstamped (8); after the upgrade the resend's 412 carries
        # the echo, but the request went out on a clear flag: it reviews, keeping the newer save.
        w = UPLOAD["trace"]("save A", "dispatch", "serve 1", "drop 1", "save original", "upgrade", "recover",
                            "serve 2", "deliver 2", start=self.old())
        self.assertEqual((w.client.covered, w.client.outcome, w.client.keeps), (False, None, True))
        w = self.drain(w)
        self.assertEqual((w.client.state, w.client.result, w.client.local, len(w.history)),
                         ("review", Review("unresolved"), "original", 2))
    def test_upload_refused_replace_that_lands_later_is_settled_by_rule_9(self):
        # N2: x1 is refused (413, the old build) while a copy is out, so it is given up; the user
        # saves; the new build lands the old copy as 8; another Note's echoed answer sets the
        # flag, so x2 is covered and its echoed 412 final. Rule 9: the head, then the lookup
        # finds x1, so our own write is the base, not a peer's: A merges cleanly over it.
        w = UPLOAD["trace"]("save huge", "dispatch", "recover", "serve 2", "deliver 2", start=self.old())
        self.assertEqual((w.client.state, w.client.given_up), ("refused", (("r1", 7, False, None),)))
        w = UPLOAD["trace"]("save A", "upgrade", "serve 1", "drop 1", "elsewhere", start=w)
        w = self.drain(w)
        self.assertEqual((self.ends(w), w.history[1].text, len(w.history)),
                         ((("A", ("work",), "Note"), ("A", ("work",), "Note"), "clean"), "huge", 3))
        self.assertEqual(self.requests[:5], ["put", "get", "lookup", "getrev", "get"])
    def test_upload_late_applied_answer_for_a_given_up_request_settles_it(self):
        # Item 5: the refused request's copy lands after the upgrade; its 200 arrives late.
        w = UPLOAD["trace"]("save huge", "dispatch", "recover", "serve 2", "deliver 2", "upgrade", "serve 1",
                            "deliver 1", start=self.old())
        self.assertEqual((w.client.state, w.client.base.revision, w.client.given_up), ("clean", 8, ()))
    def test_upload_late_replay_at_rest_recovers_that_write(self):
        # E2: no resting node keeps a landed mark. At its head, the given-up write is adopted;
        # written since, its copy is read, then the head.
        a = UPLOAD["Attempt"](1, "huge", 7, rid="r1")
        client = UPLOAD["Client"](local="huge", phase="refused", refused=a, error="413", ids=1,
                                  given_up=(("r1", 7, False, None),), kept=(a,))
        at = UPLOAD["INITIAL"]._replace(revision=8, text=None)
        after, msg = client.receive(UPLOAD["Message"]("replay", 9, (8, at), True, "r1"))
        self.assertEqual((after.phase, after.base.revision, after.base.text, after.given_up, after.state, msg),
                         ("idle", 8, "huge", (), "clean", None))
        after, msg = client.receive(UPLOAD["Message"]("replay", 9, (8, at._replace(revision=9)), True, "r1"))
        self.assertEqual((after.phase, after.attempt, after.outcome, msg.kind, msg.data),
                         ("fetching", a, ("r1", 8), "getrev", 8))
    def test_upload_fresh_client_probes_before_its_first_write(self):
        fresh = UPLOAD["World"](client=UPLOAD["Client"](keeps=False, fresh=True), evidence=False)
        w = UPLOAD["trace"]("save A", "dispatch", start=fresh)
        self.assertEqual(([m.kind for m in w.wire], w.client.phase), (["lookup"], "probing"))
        w = UPLOAD["trace"]("serve 1", "deliver 1", start=w)
        self.assertEqual((w.wire[-1].kind, w.client.keeps, w.client.covered, w.client.fresh), ("put", True, True, False))
        # The flag learnt, the next freeze sends at once.
        w = UPLOAD["trace"]("serve 2", "deliver 2", "save B", "dispatch", start=w)
        self.assertEqual([m.kind for m in w.wire], ["put"])
        # Another Note's echo sets the flag and clears fresh as well (M1d1): no probe of this Note's own.
        w = UPLOAD["trace"]("save A", "elsewhere", start=fresh)
        self.assertEqual((w.client.keeps, w.client.fresh), (True, False))
        w = UPLOAD["step"](w, "dispatch")
        self.assertEqual(([m.kind for m in w.wire], w.client.covered), (["put"], True))

    def test_upload_probe_unanswered_within_the_budget_sends_the_write_uncovered(self):
        fresh = UPLOAD["World"](client=UPLOAD["Client"](keeps=False, fresh=True), evidence=False)
        w = UPLOAD["trace"]("save A", "dispatch", "busy 1", "deliver 1", "busy 2", "deliver 2", "busy 3",
                            "deliver 3", start=fresh)
        self.assertEqual(([m.kind for m in w.wire], w.client.covered, w.client.sends), (["put"], False, 4))
    def test_upload_probe_answered_404_sends_the_write_uncovered(self):
        w = UPLOAD["trace"]("save A", "dispatch", "serve 1", "deliver 1", start=self.old(fresh=True))
        self.assertEqual((w.wire[-1].kind, w.client.keeps, w.client.covered, w.client.fresh), ("put", False, False, False))
    def test_upload_faulted_probe_is_asked_again(self):
        w = UPLOAD["trace"]("save A", "dispatch", "busy 1", "deliver 1", start=self.old(fresh=True))
        self.assertEqual(([(m.kind, m.data) for m in w.wire], w.client.phase), ([("lookup", "q2")], "probing"))
    def test_old_server_moved_head_is_not_adopted(self):
        w = self.drain(UPLOAD["trace"]("save A", "dispatch", "serve 1", "drop 1", "peer move", start=self.old()))
        self.assertEqual((w.client.state, w.client.result), ("review", Review("unresolved")))

    def test_upload_lookup_answered_404_keeps_the_id_to_ask(self):
        # Item 4: a plain 404 is an older server: the flag clears, nothing is final, and the
        # given-up ID is not marked: it is asked again once the server keeps the contract.
        a = UPLOAD["Attempt"](2, "A", 7, rid="r2")
        head = UPLOAD["INITIAL"]._replace(revision=8, text="peer")
        client = UPLOAD["Client"](local="A", phase="looking", attempt=a, token=3, conflict=head,
                                  given_up=(("r1", 7, False, None),), outcome=("r2", None))
        after, _ = client.receive(UPLOAD["Message"]("404", 3, "lookup"))
        self.assertEqual((after.phase, after.result, after.given_up, after.keeps),
                         ("review", Review("unresolved"), (("r1", 7, False, None),), False))

    def test_upload_uncovered_id_not_found_is_kept_unknown(self):
        # B: an uncovered given-up ID's unknown_request is not final; it is kept, and reviews.
        a = UPLOAD["Attempt"](2, "A", 7, rid="r2")
        head = UPLOAD["INITIAL"]._replace(revision=8, text="peer")
        client = UPLOAD["Client"](local="A", phase="looking", attempt=a, token=3, conflict=head,
                                  given_up=(("r1", 7, False, None),), outcome=("r2", None))
        after, _ = client.receive(UPLOAD["Message"]("unknown", 3))
        self.assertEqual((after.phase, after.result, after.given_up),
                         ("review", Review("unresolved"), (("r1", 7, False, "unknown"),)))
    def test_upload_lookup_of_a_purged_node_shows_no_node(self):
        history = (UPLOAD["INITIAL"], UPLOAD["INITIAL"]._replace(revision=8, text="A"))
        _, reply = UPLOAD["serve"](history, UPLOAD["Message"]("lookup", 1, "r1"), purged=True,
                                   stamps=frozenset({("r1", 8)}))
        self.assertEqual((reply.kind, reply.data), ("found", (8, None)))

    def test_upload_server_refuses_an_id_reused_with_another_if_match(self):
        history = (UPLOAD["INITIAL"], UPLOAD["INITIAL"]._replace(revision=8, text="A"))
        attempt = UPLOAD["Attempt"](1, "B", 8, rid="r1")
        _, reply = UPLOAD["serve"](history, UPLOAD["Message"]("put", 1, attempt), stamps=frozenset({("r1", 8)}))
        self.assertEqual((UPLOAD["answer"](reply)["status"], UPLOAD["answer"](reply)["code"]), (409, "request_id_reused"))

    # Slice 0c, round 9: the fifth review's given-up IDs (the reviewer's scripts named).
    GIVEN_UP = ("save huge", "dispatch", "recover", "serve 2", "deliver 2")  # old build 413 with copy 1 out

    def go(self, w, *events):
        for event in events:
            w = UPLOAD["step"](w, event, UPLOAD["Bounds"](peers=2))
        return w

    def test_upload_late_200_after_the_fallback_never_moves_the_base_back(self):
        # f1a: r1 lands after the upgrade, its 200 held; r2 (uncovered, a 500) meets a peer's A.
        # Rule 9 settles r1 before the fallback, so the late 200 finds nothing recorded (D2, D3).
        w = self.go(self.old(), *self.GIVEN_UP, "save A", "upgrade", "serve 1", "dispatch", "crash 3", "deliver 3",
                    "peer A", "serve 4", "deliver 4")
        w = self.drain(w, hold=(1,))
        self.assertEqual((w.client.state, w.client.base.revision, w.client.given_up), ("clean", 9, ()))
        w = self.go(w, "deliver 1")
        self.assertEqual((w.client.state, w.client.base.revision), ("clean", 9))

    def test_upload_late_200_while_a_request_is_out_settles_by_rule_9(self):
        # f1b: r1's 200 arrives while r2 is out: r1 is marked landed, the base stays; r2's 412
        # reads r1's copy as the true base, and r1 is gone before any later request.
        w = self.go(self.old(), *self.GIVEN_UP, "save A", "upgrade", "serve 1", "dispatch", "crash 3", "deliver 3",
                    "deliver 1")
        self.assertEqual((w.client.base.revision, w.client.attempt.rid, w.client.given_up),
                         (7, "r2", (("r1", 7, False, 8),)))
        w = self.drain(self.go(w, "peer A"))
        self.assertEqual((w.client.state, w.client.base.revision, w.client.given_up), ("clean", 9, ()))
        w = self.drain(self.go(w, "title Mine", "peer peer"))
        self.assertEqual((w.client.state, w.client.local, w.client.title, w.history[-1].title),
                         ("clean", "peer", "Mine", "Mine"))

    def test_upload_lost_200_of_a_given_up_id_is_settled_before_the_fallback(self):
        # f1c: no late answer; r2's 412 reads the head, the lookup finds r1, its copy is the base.
        w = self.go(self.old(), *self.GIVEN_UP, "save A", "upgrade", "serve 1", "drop 1", "dispatch", "crash 3",
                    "deliver 3", "peer A")
        w = self.drain(w)
        self.assertEqual((w.client.state, w.client.base.revision, w.client.given_up), ("clean", 9, ()))
        self.assertIn("lookup", self.requests)
        w = self.drain(self.go(w, "title Mine", "peer peer"))
        self.assertEqual((w.client.state, w.client.local, w.client.title), ("clean", "peer", "Mine"))

    def test_upload_late_200_for_the_id_being_asked_is_the_lookups_found(self):
        # f2 (D5): in Looking, r1's late 200 is the lookup's answer; the lookup's own answer is stale.
        w = self.go(self.old(), *self.GIVEN_UP, "save A", "upgrade", "serve 1", "elsewhere", "dispatch", "serve 3",
                    "deliver 3", "serve 4", "deliver 4")
        self.assertEqual((w.client.phase, [m.kind for m in w.wire]), ("looking", ["ok", "lookup"]))
        w = self.go(w, "deliver 1")
        self.assertEqual((w.client.phase, w.client.outcome, w.client.given_up), ("fetching", ("r1", 8), ()))
        w = self.drain(self.go(w, "serve 5", "deliver 5"))
        self.assertEqual((w.client.state, w.history[-1].text, len(w.history)), ("clean", "A", 3))

    def test_upload_recover_and_resume_in_looking_never_raise(self):
        # D5: a fault, a restart or a resume while asking asks what is still unsettled.
        w = self.go(self.old(), *self.GIVEN_UP, "save A", "upgrade", "serve 1", "elsewhere", "dispatch", "serve 3",
                    "deliver 3", "serve 4", "deliver 4")
        for events in (("busy 5", "deliver 5"), ("drop 5", "recover")):
            v = self.go(w, *events)
            self.assertEqual((v.client.phase, v.wire[-1].kind, v.wire[-1].data), ("looking", "lookup", "r1"))
        # A late answer settled the ID asked while stalled: the resume reads that write's copy.
        a = UPLOAD["Attempt"](2, "A", 7, rid="r2")
        stalled = UPLOAD["Client"](local="A", phase="stalled", stage="looking", attempt=a, token=5, result="budget",
                                   conflict=UPLOAD["INITIAL"]._replace(revision=8, text="huge"),
                                   given_up=(("r1", 7, False, 8),), outcome=("r2", None))
        after, msg = stalled.resume()
        self.assertEqual((after.phase, msg.kind, msg.data), ("fetching", "getrev", 8))

    def test_upload_successor_landing_prunes_the_given_up_id(self):
        # f3 (D2): r2 takes 7 to 8, so r1, given up at 7, can never land: it is gone, and the
        # later r3 neither asks about it nor reviews for it.
        w = self.go(self.old(), *self.GIVEN_UP, "drop 1", "save A", "dispatch", "serve 3", "deliver 3")
        self.assertEqual((w.client.base.revision, w.client.given_up), (8, ()))
        w = self.drain(self.go(w, "upgrade", "elsewhere", "title Mine", "peer peer"))
        self.assertEqual((w.client.state, w.client.local, w.client.title), ("clean", "peer", "Mine"))
        self.assertNotIn("lookup", self.requests)

    def test_upload_given_up_copy_gives_a_base_never_an_acknowledgment(self):
        # f4 (D4): r1's copy is the true base; r2's raw tags are acknowledged only by r2's own write.
        w = self.go(self.old(), *self.GIVEN_UP, "save A", "tags home", "upgrade", "serve 1", "drop 1", "elsewhere",
                    "dispatch", "serve 3", "deliver 3")
        w = self.drain(w)
        self.assertEqual((w.client.state, w.history[-1].text, w.history[-1].tags), ("clean", "A", ("work-space",)))

    def test_upload_rule_9_on_an_uncovered_successor_with_every_send_answered(self):
        # f5: r1 (title Mine) lands after the upgrade, its 200 lost; r2, uncovered, every send
        # answered: rule 9 still runs, so r1's write is ours, and the user's title Note wins.
        w = self.go(self.old(), "save huge", "title Mine", "dispatch", "recover", "serve 2", "deliver 2", "title Note",
                    "upgrade", "serve 1", "drop 1", "dispatch", "serve 3", "deliver 3")
        self.assertEqual((w.client.covered, w.client.unresolved, w.client.outcome), (False, False, None))
        w = self.drain(w)
        self.assertEqual((w.client.state, w.client.title, w.history[-1].title), ("clean", "Note", "Note"))
        self.assertIn("lookup", self.requests)

    def test_upload_given_up_copy_on_an_unsettled_node_is_ours(self):
        # f6 (D6): the user reverts after the refusal: unsettled, not clean, while a copy is out;
        # the upgraded build takes it, and the client treats it as its own write.
        w = self.go(self.old(), *self.GIVEN_UP, "save original")
        self.assertEqual((w.client.state, w.client.given_up), ("unsettled", (("r1", 7, False, None),)))
        w = self.go(w, "upgrade")
        self.assertEqual([UPLOAD["lands"](w, m) for m in w.wire], [True])
        w = self.drain(self.go(w, "serve 1"))
        self.assertEqual((w.client.state, [v.text for v in w.history]), ("clean", ["original", "huge", "original"]))

    def test_upload_refusal_with_every_send_answered_is_still_given_up(self):
        # D1: a proxy may duplicate a PUT, so a refusal never drops its ID at once.
        w = UPLOAD["trace"]("save huge", "dispatch", "serve 1", "deliver 1")
        self.assertEqual((w.client.state, w.client.given_up, w.client.outcome),
                         ("refused", (("r1", 7, True, None),), None))
        w = UPLOAD["trace"]("save A", "dispatch", "serve 2", "deliver 2", start=w)
        self.assertEqual((w.client.state, w.client.given_up), ("clean", ()))

    def test_upload_late_200_at_or_below_the_base_changes_nothing(self):
        # D3: a late answer that would move the base back is no news.
        base = UPLOAD["INITIAL"]._replace(revision=9, text="A")
        client = UPLOAD["Client"](local="A", base=base, given_up=(("r1", 9, False, None),))
        stale = UPLOAD["Message"]("ok", 4, UPLOAD["INITIAL"]._replace(revision=9, text="huge"), True, "r1")
        self.assertEqual(client.receive(stale), (client, None))

    def test_upload_unechoed_write_answer_clears_the_flag(self):
        a = UPLOAD["Attempt"](1, "A", 7, rid="r1")
        client = UPLOAD["Client"](local="A", phase="waiting", attempt=a, token=1, covered=True)
        after, _ = client.receive(UPLOAD["Message"]("stale", 1, None, False, "r1"))
        self.assertEqual((after.keeps, after.phase), (False, "checking"))

    def test_upload_late_replay_marks_the_revision_it_names(self):
        # While a request is out, a given-up ID's replay is marked at the revision it names.
        node = UPLOAD["INITIAL"]._replace(revision=10, text=None)
        r2 = UPLOAD["Attempt"](2, "B", 7, rid="r2")
        client = UPLOAD["Client"](local="B", phase="waiting", attempt=r2, token=4, given_up=(("r1", 7, False, None),))
        after, _ = client.receive(UPLOAD["Message"]("replay", 3, (8, node), True, "r1"))
        self.assertEqual((after.phase, after.given_up), ("waiting", (("r1", 7, False, 8),)))
    def test_upload_lookup_found_purged_is_dead(self):
        a = UPLOAD["Attempt"](2, "A", 7, rid="r2")
        client = UPLOAD["Client"](local="A", phase="looking", attempt=a, token=3,
                                  conflict=UPLOAD["INITIAL"]._replace(revision=8, text="peer"),
                                  given_up=(("r1", 7, True, None),), outcome=("r2", None))
        after, _ = client.receive(UPLOAD["Message"]("found", 3, (8, None)))
        self.assertEqual((after.phase, after.error), ("dead", "404"))

    def test_upload_covered_id_not_found_leaves_the_others_to_ask(self):
        a = UPLOAD["Attempt"](3, "A", 7, rid="r3")
        client = UPLOAD["Client"](local="A", phase="looking", attempt=a, token=4, outcome=("r3", None),
                                  conflict=UPLOAD["INITIAL"]._replace(revision=8, text="peer"),
                                  given_up=(("r1", 7, True, None), ("r2", 7, False, None)))
        after, msg = client.receive(UPLOAD["Message"]("unknown", 4))
        self.assertEqual((after.phase, after.given_up, msg and (msg.kind, msg.data)),
                         ("looking", (("r2", 7, False, None),), ("lookup", "r2")))

    # Slice 0c, round 10: answers that arrive late (the sixth review's findings, its scripts named).
    def duplicate(self, w, rid):
        """A proxy sends a request of ours again: a copy on the wire the client never sent."""
        if rid.startswith("r"):
            return replace(w, wire=w.wire + (UPLOAD["Message"]("put", 1, dict(w.requests)[rid]),))
        return replace(w, wire=w.wire + (CREATE["Message"]("create", 1, CREATE["NOTE_ID"], dict(w.requests)[rid], rid),))

    def test_upload_late_replay_while_unsettled_recovers_and_sends_the_revert(self):
        # Finding 1 (f1): the user reverted after the refusal; a proxy's copy of r1 is replayed.
        # The client takes it (E2): r1's write is the base, and the revert is sent over it.
        w = self.go(self.old(), *self.GIVEN_UP, "save original", "upgrade", "serve 1", "drop 1")
        w = self.go(self.duplicate(w, "r1"), "serve 1", "deliver 1")
        self.assertEqual((w.client.base.revision, w.client.given_up, w.client.state), (8, (), "pending"))
        w = self.drain(w)
        self.assertEqual((w.client.state, w.history[-1].text), ("clean", "original"))

    def test_upload_applied_answer_then_a_refusal_of_another_copy(self):
        # Finding 2 (f2): copy 1's 200 arrives before copy 2's 413: taken as if live (E1); the
        # refusal after it changes nothing.
        w = self.go(self.old(), "save huge", "dispatch", "recover", "serve 2", "upgrade", "serve 1", "deliver 1")
        self.assertEqual((w.client.state, w.client.base.revision, w.client.error), ("clean", 8, None))
        v = self.go(w, "deliver 2")
        self.assertEqual(v.client, w.client)

    def test_upload_late_null_replay_is_a_dead_id(self):
        # Finding 4 (f4): a proxy's copy of the given-up r1 is replayed after a purge: dead (E3).
        w = self.go(self.old(), *self.GIVEN_UP, "save A", "upgrade", "serve 1", "drop 1", "peer purge")
        w = self.go(self.duplicate(w, "r1"), "serve 1", "deliver 1")
        self.assertEqual((w.client.state, w.dead), ("dead", True))
        self.assertNotIn("dispatch", dict(UPLOAD["edges"](w)))

    def test_upload_two_uncovered_ids_are_asked_in_turn(self):
        # The review's m_looked_first: each lookup's answer belongs to the ID it asked about.
        w = self.go(self.old(), "save huge", "dispatch", "serve 1", "deliver 1", "save kind", "dispatch", "serve 2",
                    "deliver 2", "save A", "peer peer", "upgrade", "dispatch", "serve 3", "deliver 3")
        w = self.drain(w)
        self.assertEqual((w.client.state, w.client.given_up),
                         ("review", (("r1", 7, False, "unknown"), ("r2", 7, False, "unknown"))))
        self.assertEqual([m for m in self.requests if m == "lookup"], ["lookup", "lookup"])

    def test_upload_rule_9_reads_a_landed_id_before_asking_about_the_others(self):
        a = UPLOAD["Attempt"](3, "A", 7, rid="r3")
        r1 = UPLOAD["Attempt"](1, "huge", 7, rid="r1")
        client = UPLOAD["Client"](local="A", phase="checking", attempt=a, token=5, outcome=("r3", None),
                                  given_up=(("r1", 7, True, 8), ("r2", 7, True, None)), kept=(r1,))
        after, msg = client.receive(UPLOAD["Message"]("read", 5, UPLOAD["INITIAL"]._replace(revision=9, text="peer")))
        self.assertEqual((after.phase, after.outcome, after.given_up, msg.kind, msg.data),
                         ("fetching", ("r1", 8), (), "getrev", 8))

    def test_upload_late_200_in_a_review_teaches_the_record(self):
        # E5: a review learns its true base from a late 200; it is never left silently.
        a = UPLOAD["Attempt"](2, "A", 7, rid="r2")
        head = UPLOAD["INITIAL"]._replace(revision=9, text="peer")
        mine = UPLOAD["INITIAL"]._replace(revision=8, text="huge")
        review = UPLOAD["Client"](local="A", phase="review", attempt=a, conflict=head, result=Review("unresolved"),
                                  given_up=(("r1", 7, False, "unknown"),), kept=(UPLOAD["Attempt"](1, "huge", 7, rid="r1"),))
        after, _ = review.receive(UPLOAD["Message"]("ok", 1, mine, True, "r1"))
        self.assertEqual((after.phase, after.base, after.outcome, after.given_up), ("review", mine, ("r1", 8), ()))
        # Dead and Stopped take nothing: no record of the landing is kept.
        for phase, error in (("dead", "404"), ("stopped", "request_id_reused")):
            ended = UPLOAD["Client"](phase=phase, error=error, given_up=(("r1", 7, False, None),))
            self.assertEqual(ended.receive(UPLOAD["Message"]("ok", 1, mine, True, "r1")), (ended, None))

    # Slice 0c, round 11: the seventh review's findings (its scripts named).
    def test_upload_live_answers_judge_the_flag_first(self):
        # r1 (G1): a live echoed 200 sets the flag; a live unechoed 200 clears it.
        w = UPLOAD["trace"]("upgrade", "save A", "dispatch", "serve 1", start=UPLOAD["OLD_CLEAR"])
        self.assertEqual(UPLOAD["step"](w, "deliver 1").client.keeps, True)
        a = UPLOAD["Attempt"](1, "A", 7, rid="r1")
        client = UPLOAD["Client"](local="A", phase="waiting", attempt=a, token=1, covered=True, keeps=True)
        after, _ = client.receive(UPLOAD["Message"]("ok", 1, UPLOAD["INITIAL"]._replace(revision=8, text="A"), False, "r1"))
        self.assertEqual(after.keeps, False)

    def test_upload_unresolved_review_learning_its_base_says_settled(self):
        # H1: copy 1 landed on the old build; the fallback reviews unresolved; copy 1's 200 arrives:
        # the question is answered, nothing decided. The review says settled, on base 8, and stays.
        w = self.go(self.old(), "save A", "dispatch", "recover", "serve 1", "serve 2", "deliver 2", "save B",
                    "serve 3", "deliver 3")
        self.assertEqual((w.client.phase, w.client.result), ("review", Review("unresolved")))
        w = self.go(w, "deliver 1")
        self.assertEqual((w.client.phase, w.client.result, w.client.base.revision), ("review", Review("settled"), 8))

    def test_upload_crash_rolls_back_what_the_client_was_shown(self):
        # r4: the crash loses the taken late 200; the client rests unsettled, correctly.
        bounds = UPLOAD["Bounds"](peers=2, loosen=True, duplicate=True)
        w = UPLOAD["OLD_CLEAR"]
        for event in ("save huge", "dispatch", "recover", "serve 2", "deliver 2", "tags emoji", "dispatch", "busy 3",
                      "deliver 3", "upgrade", "serve 1", "deliver 1", "crash", "save original", "tags omit",
                      "serve 5", "deliver 5"):
            w = UPLOAD["step"](w, event, bounds)
        self.assertEqual(w.client.state, "unsettled")

    def test_upload_late_200_while_refused_keeps_the_refusal(self):
        # r5 (G5): refused at r2; the older given-up r1 lands after a looser deploy and its 200
        # arrives: the base moves, and the node stays Refused: r2's content is not sent again.
        bounds = UPLOAD["Bounds"](peers=2, loosen=True, duplicate=True)
        w = UPLOAD["World"]()
        for event in ("save huge", "dispatch", "serve 1", "deliver 1", "save kind", "dispatch", "serve 2", "deliver 2",
                      "loosen", "duplicate r1", "serve -1", "deliver -1"):
            w = UPLOAD["step"](w, event, bounds)
        self.assertEqual((w.client.state, w.client.base.revision, w.client.refused and w.client.refused.rid),
                         ("refused", 8, "r2"))
        self.assertNotIn("dispatch", dict(UPLOAD["edges"](w, bounds)))

    def test_upload_what_a_record_learns_does_not_depend_on_order(self):
        # r6 (G4): a replay past r, then the 200, teaches the base as the 200 alone does.
        I = UPLOAD["INITIAL"]
        a2 = UPLOAD["Attempt"](2, "A", 7, rid="r2")
        head, mine = I._replace(revision=9, text="peer"), I._replace(revision=8, text="A")
        review = UPLOAD["Client"](local="B", phase="review", attempt=a2, conflict=head, result=Review("unresolved"))
        x, _ = review.receive(UPLOAD["Message"]("replay", 11, (8, head._replace(text=None)), True, "r2"))
        y, _ = x.receive(UPLOAD["Message"]("ok", 1, mine, True, "r2"))
        z, _ = review.receive(UPLOAD["Message"]("ok", 1, mine, True, "r2"))
        self.assertEqual((y.base, y.outcome, y.result), (z.base, z.outcome, z.result))
        self.assertEqual(y.base, mine)

    def test_upload_merging_and_handoff_learn_their_own_late_answers(self):
        # Reachable only if an intermediary sends a PUT twice (the fallback assumes not): the
        # record learns the true base, so apply merges from it; a replay at r with the body sent.
        I = UPLOAD["INITIAL"]
        a = UPLOAD["Attempt"](1, "A", 7, rid="r1")
        head, ours = I._replace(revision=9, text="A", title="Theirs"), I._replace(revision=8, text="A")
        for phase in ("merging", "handoff"):
            record = UPLOAD["Client"](local="A", phase=phase, attempt=a, conflict=head, result=None)
            after, _ = record.receive(UPLOAD["Message"]("ok", -1, ours, False, "r1"))
            self.assertEqual((after.phase, after.base, after.outcome), (phase, ours, ("r1", 8)))
            after, _ = record.receive(UPLOAD["Message"]("replay", -1, (8, ours._replace(text=None)), True, "r1"))
            self.assertEqual((after.phase, after.base, after.outcome), (phase, ours, ("r1", 8)))
        merging = UPLOAD["Client"](local="A", phase="merging", attempt=a, conflict=head, result=None)
        after, _ = merging.receive(UPLOAD["Message"]("ok", -1, ours, False, "r1"))
        self.assertEqual((after.apply().title, after.apply().base), ("Theirs", head))

    def test_upload_review_learns_a_given_up_200(self):
        # A build that tightens validation could refuse a copy of r1 the old build applied unstamped;
        # the lookup cannot find it, so the review waits; r1's 200 then arrives: the review learns.
        I = UPLOAD["INITIAL"]
        a2, r1 = UPLOAD["Attempt"](2, "B", 7, rid="r2"), UPLOAD["Attempt"](1, "A", 7, rid="r1")
        head, ours = I._replace(revision=9, text="A", title="Theirs"), I._replace(revision=8, text="A")
        review = UPLOAD["Client"](local="B", phase="review", attempt=a2, conflict=head, result=Review("unresolved"),
                                  given_up=(("r1", 7, False, "unknown"),), kept=(r1,))
        after, _ = review.receive(UPLOAD["Message"]("ok", 1, ours, False, "r1"))
        self.assertEqual((after.phase, after.base, after.given_up, after.result),
                         ("review", ours, (), Review("settled")))

    def test_upload_replay_recovery_from_refused_ends_refused(self):
        # G5: refused at r2; r1's replay at its head recovers r1 as the base, and the node stays Refused.
        r1, r2 = UPLOAD["Attempt"](1, "huge", 7, rid="r1"), UPLOAD["Attempt"](2, "kind", 7, rid="r2")
        client = UPLOAD["Client"](local="kind", phase="refused", refused=r2, error="409", ids=2,
                                  given_up=(("r1", 7, True, None), ("r2", 7, True, None)), kept=(r1, r2))
        at = UPLOAD["INITIAL"]._replace(revision=8, text=None)
        after, msg = client.receive(UPLOAD["Message"]("replay", -1, (8, at), True, "r1"))
        self.assertEqual((after.phase, after.base.revision, after.refused, msg), ("refused", 8, r2, None))

    def test_upload_four_ids_merge_the_first_edit_once(self):
        # The server session's four-ID trace, in our client's shape (it gives an ID up only on a
        # refusal): x1 adds a tag and meets a peer's write (412), and the merge becomes x2; x2's
        # second copy is refused (413) while its first is out, so it is given up; a new save
        # freezes x3; a looser deploy lands x2's first copy at 9, and a peer removes the tag at 10;
        # x2's 200 arrives late while x3 is out; x3's 412 takes x2's copy as the base (rule 9),
        # so the merge keeps the peer's removal: x1's edit is in the history once, never re-added.
        bounds = UPLOAD["Bounds"](peers=2, loosen=True)
        w = UPLOAD["World"]()
        for event in ("tags home", "peer peer", "dispatch", "serve 1", "deliver 1", "serve 2", "deliver 2", "apply",
                      "save huge", "dispatch", "recover", "serve 4", "deliver 4", "save B", "loosen", "serve 3",
                      "peer tags clear", "dispatch", "deliver 3", "serve 5", "deliver 5"):
            w = UPLOAD["step"](w, event, bounds)
        self.assertEqual(w.client.given_up, (("r2", 8, True, 9),))
        w = self.drain(w)
        self.assertEqual((w.client.state, w.history[-1].text, w.history[-1].tags), ("clean", "B", ()))
        self.assertEqual([v.revision for v in w.history if v.tags == ("work-space",)], [9])

    def test_upload_a_recovered_request_is_the_one_that_landed(self):
        # The u7-rest-carries witness (G6): refused r2 with r1 marked landed: the recovery's request is r1.
        w = self.go(self.old(), "save huge", "dispatch", "recover", "serve 2", "deliver 2", "tags emoji", "dispatch",
                    "upgrade", "serve 1", "deliver 1", "peer move", "serve 3", "deliver 3")
        self.assertEqual((w.client.attempt.rid, w.client.outcome), ("r1", ("r1", 8)))
        w = self.drain(w)
        self.assertEqual((w.client.phase, w.client.attempt.rid, w.client.outcome[0]), ("handoff", "r1", "r1"))

    # Slice 0c, round 12: settled reviews and the re-check; refusals made moot (the eighth review).
    def cgo(self, w, *events):
        for event in events:
            w = CREATE["step"](w, event, CREATE["Bounds"](peers=2))
        return w

    def read_head(self, w, model):
        """Serve and deliver the head read now on the wire."""
        g = [m for m in w.wire if m.kind == "get"][0]
        w = model["step"](w, f"serve {g.token}", model["Bounds"](peers=2))
        r = [m for m in w.wire if m.kind == "read"][0]
        return model["step"](w, f"deliver {r.token}", model["Bounds"](peers=2))

    def test_create_unresolved_review_learns_then_the_recheck_decides(self):
        # c1 (H1): the review learns c1 made the node and says settled, deciding nothing; the
        # re-check reads the head and decides on revision 1: a prose conflict, its real reason.
        old = CREATE["Server"](parent_valid=False, modern=False)
        w = self.cgo(CREATE["trace"](server=old), "capture child", "connect", "parent ready", "dispatch",
                     "restart/timeout", "dispatch", "serve 2", "deliver 2", "save B", "folder made", "serve 1",
                     "upgrade", "elsewhere", "dispatch", "serve 3", "deliver 3", "dispatch", "serve 4", "deliver 4")
        self.assertEqual((w.client.phase, w.client.result), ("review", Review("unresolved")))
        w = self.cgo(w, "peer edit", "deliver 1")
        self.assertEqual((w.client.phase, w.client.result, w.client.base.revision, w.client.outcome),
                         ("review", Review("settled"), 1, ("c1", 1)))
        w = self.drain_create(self.cgo(w, "recheck"))
        self.assertEqual((w.client.phase, w.client.result), ("review", Review("prose")))

    def test_create_identity_review_learns_then_the_recheck_decides(self):
        # c2 (H1): settled after its own late 201; the re-check decides as Decide does.
        for peer, end in (("peer props", ("review", Review("fields"))), ("peer move", ("handoff", None)),
                          ("peer trash", ("handoff", None))):
            w = self.cgo(CREATE["trace"](server=CREATE["Server"](modern=False)), "capture", "connect", "dispatch",
                         "restart/timeout", "dispatch", "serve 1", "serve 2", peer, "deliver 2", "dispatch")
            w = self.read_head(w, CREATE)
            w = self.cgo(w, "deliver 1")
            self.assertEqual((w.client.phase, w.client.result), ("review", Review("settled")), peer)
            w = self.drain_create(self.cgo(w, "recheck"))
            self.assertEqual((w.client.phase, w.client.result), end, peer)

    REPLAY_SETTLED = ("capture child", "connect", "parent ready", "dispatch", "restart/timeout", "dispatch", "serve 2",
                      "deliver 2", "save B", "folder made", "upgrade", "serve 1")

    def settled_by_replay(self, *also):
        start = CREATE["World"](server=CREATE["Server"](parent_valid=False, modern=False),
                                client=CREATE["Client"](keeps=False), flagged=False)
        w = self.cgo(start, *self.REPLAY_SETTLED, *also, "peer edit", "dispatch", "serve 3", "deliver 3", "dispatch")
        return self.read_head(w, CREATE)

    def test_create_review_learning_from_a_replay_rechecks_by_reading_revision_1(self):
        # c3 (H1): from a replay the body of revision 1 is not shown: settled, the maker recorded;
        # the re-check reads revision 1 and the head, as the live replay path does.
        w = self.settled_by_replay("drop 1")
        self.assertEqual((w.client.phase, w.client.result), ("review", Review("identity")))
        w = self.cgo(self.duplicate(w, "c1"), "serve 1", "deliver 1")
        self.assertEqual((w.client.phase, w.client.result, w.client.base, w.client.outcome),
                         ("review", Review("settled"), None, ("c1", 1)))
        w = self.drain_create(self.cgo(w, "recheck"))
        self.assertEqual((w.client.phase, w.client.result), ("review", Review("prose")))

    def test_create_review_learns_the_same_whatever_the_order(self):
        # c5 (G4 for a given-up create ID): a 201 after the replay still teaches revision 1.
        ends = []
        for order in (("deliver 99", "deliver 1"), ("deliver 1", "deliver 99")):
            w = self.settled_by_replay()
            w = replace(w, wire=w.wire + (CREATE["Message"]("create", 99, CREATE["NOTE_ID"], dict(w.requests)["c1"], "c1"),))
            w = self.cgo(w, "serve 99", *order)
            ends.append((w.client.result, w.client.base and w.client.base.revision, w.client.outcome))
        self.assertEqual(ends, [(Review("settled"), 1, ("c1", 1))] * 2)

    def test_upload_unresolved_review_learns_then_the_recheck_hands_off(self):
        # u1 (H1): settled after its own late 200; the re-check reads the head and hands off the move.
        for peer in ("peer move", "peer trash"):
            w = self.go(self.old(), "save A", "dispatch", "recover", "serve 1", "serve 2", "deliver 2", "save B", peer,
                        "serve 3", "deliver 3", "deliver 1")
            self.assertEqual((w.client.phase, w.client.result, w.client.base.revision),
                             ("review", Review("settled"), 8), peer)
            w = self.drain(self.go(w, "recheck"))
            self.assertEqual((w.client.phase, w.client.base.revision), ("handoff", 8), peer)

    def test_upload_refused_ends_when_the_base_equals_the_latest_save(self):
        # u2 (H2): r1 and r2 refused with the same content; r1 lands: the base equals the latest
        # save, so the refusal is moot: clean, by a late 200 or by a replay's recovery.
        b = UPLOAD["Bounds"](peers=2, loosen=True, duplicate=True)
        pre = ("save huge", "dispatch", "recover", "serve 2", "deliver 2", "retry", "serve 3", "deliver 3", "loosen")
        for tail in (("serve 1", "deliver 1"), ("serve 1", "drop 1", "duplicate r1", "serve -1", "deliver -1")):
            w = UPLOAD["World"]()
            for event in pre + tail:
                w = UPLOAD["step"](w, event, b)
            self.assertEqual((w.client.state, w.client.refused, w.client.base.revision), ("clean", None, 8), tail)

    def test_upload_refused_requests_own_late_200_acknowledges_its_tags(self):
        # u3 (H3): as a live 200 does: the acknowledgment from the request's own answer, and clean.
        b = UPLOAD["Bounds"](peers=2, loosen=True, duplicate=True)
        w = UPLOAD["World"]()
        for event in ("tags future", "save huge", "dispatch", "recover", "serve 2", "deliver 2", "loosen", "serve 1",
                      "deliver 1"):
            w = UPLOAD["step"](w, event, b)
        self.assertEqual((w.client.state, w.client.tag_ack), ("clean", (("Server Future",), ("server-future",))))

    def test_upload_refused_stays_where_the_client_cannot_prove_the_base_is_the_save(self):
        # H2 (the ninth review): r2 sent huge with the tags omitted, r3 the same with "Server Future",
        # which the client cannot fold; both 413. r2 lands after a looser deploy: the server now holds
        # what r3 would store, but with no acknowledgment the client cannot prove it. Refused stays;
        # a retry sends an identical write, accepted.
        b = UPLOAD["Bounds"](peers=2, loosen=True, duplicate=True)
        w = UPLOAD["World"]()
        for event in ("tags future", "dispatch", "serve 1", "deliver 1", "tags omit", "save huge", "dispatch",
                      "recover", "serve 3", "deliver 3", "tags future", "dispatch", "serve 4", "deliver 4", "loosen",
                      "serve 2", "deliver 2"):
            w = UPLOAD["step"](w, event, b)
        self.assertEqual((w.client.state, w.client.tag_ack, w.client.base.revision), ("refused", None, 9))
        self.assertEqual(UPLOAD["server_tags"](w.client.tags, w.client.base.tags), w.client.base.tags)
        for event in ("retry", "serve 5", "deliver 5"):
            w = UPLOAD["step"](w, event, b)
        self.assertEqual((w.client.state, [(v.text, v.tags) for v in w.history[-2:]]),
                         ("clean", [("huge", ("server-future",))] * 2))

    def test_upload_a_save_that_differs_frees_the_node_during_a_recovery(self):
        # u4 (H2): saves a, b, a in a recovery begun from Refused behave as they would in Refused.
        b = UPLOAD["Bounds"](peers=2, loosen=True, duplicate=True)
        w = UPLOAD["World"]()
        for event in ("save huge", "dispatch", "serve 1", "deliver 1", "tags home", "save kind", "dispatch", "serve 2",
                      "deliver 2", "loosen", "duplicate r1", "serve -1", "drop -1", "peer tags home", "duplicate r1",
                      "serve -1", "deliver -1", "save A", "save kind"):
            w = UPLOAD["step"](w, event, b)
        self.assertEqual((w.client.phase, w.client.refused), ("fetching", None))
        w = self.drain(w)
        # As in Refused: a, b, a is a retry; "kind" is sent again, and refused again.
        self.assertEqual((w.client.state, w.client.error, "put" in self.requests), ("refused", "409", True))

    def test_upload_a_recovery_from_refused_never_sends_the_refused_content_on_its_own(self):
        # u6 (H2): the recovery merges a peer's title into the refused content; that is not sent.
        b = UPLOAD["Bounds"](peers=2, loosen=True, duplicate=True)
        w = UPLOAD["World"]()
        for event in ("save huge", "dispatch", "serve 1", "deliver 1", "save kind", "dispatch", "serve 2", "deliver 2",
                      "loosen", "duplicate r1", "serve -1", "drop -1", "peer title", "duplicate r1", "serve -1",
                      "deliver -1"):
            w = UPLOAD["step"](w, event, b)
        w = self.drain(w)
        self.assertEqual((w.client.state, w.client.local, w.client.title, "put" in self.requests),
                         ("refused", "kind", "Theirs", False))
        self.assertNotIn("dispatch", dict(UPLOAD["edges"](w, b)))

    def test_upload_an_older_copys_answer_leaves_the_flag(self):
        # The flag is judged on live answers only (G1, as the docs say): an older copy's echoed 200 sets nothing.
        w = self.go(self.old(), "save A", "dispatch", "upgrade", "recover", "serve 1", "deliver 1")
        self.assertEqual((w.client.state, w.client.keeps), ("clean", False))

    def test_old_server_lost_reply_then_peer_revert_reviews(self):
        w = self.drain(UPLOAD["trace"]("save A", "dispatch", "serve 1", "drop 1", "peer revert", start=self.old()))
        self.assertEqual((self.ends(w), w.client.result),
                         ((("original", ("work",), "Note"), ("A", ("work",), "Note"), "review"), Review("unresolved")))

    def test_old_server_412_after_a_lost_reply_is_not_final(self):
        w = self.drain(UPLOAD["trace"]("save A", "dispatch", "serve 1", "drop 1", "peer peer", start=self.old()))
        self.assertEqual((w.client.state, w.client.result, w.client.outcome, len(w.history)),
                         ("review", Review("unresolved"), None, 3))

    def test_old_server_unprovable_tags_after_a_lost_reply_review(self):
        w = self.drain(UPLOAD["trace"]("tags future", "dispatch", "serve 1", "drop 1", start=self.old()))
        self.assertEqual((w.client.state, w.client.result), ("review", Review("unresolved")))

    def test_old_server_head_equal_to_the_attempt_is_adopted(self):
        w = self.drain(UPLOAD["trace"]("save A", "dispatch", "serve 1", "drop 1", start=self.old()))
        self.assertEqual((w.client.state, w.client.base.revision, self.requests), ("clean", 8, ["put", "get"]))

    def test_old_server_adopts_only_while_the_latest_save_is_the_attempt(self):
        w = self.drain(UPLOAD["trace"]("save A", "dispatch", "serve 1", "drop 1", "save B", start=self.old()))
        self.assertEqual((w.client.state, w.client.result), ("review", Review("unresolved")))

    def test_old_server_412_with_every_send_answered_merges_on_e(self):
        w = self.drain(UPLOAD["trace"]("save A", "peer title", "dispatch", "serve 1", "deliver 1", start=self.old()))
        self.assertEqual(self.ends(w), (("A", ("work",), "Theirs"), ("A", ("work",), "Theirs"), "clean"))

    def test_old_server_omitted_tags_and_a_peer_tag_change_review(self):
        start = self.old(client=UPLOAD["Client"](tags=None))
        w = self.drain(UPLOAD["trace"]("save A", "dispatch", "serve 1", "drop 1", "peer tags", start=start))
        self.assertEqual((w.client.state, w.client.result), ("review", Review("unresolved")))

    # Create.
    REFUSED_CHILD = ("capture child", "connect", "parent ready", "dispatch", "restart/timeout", "dispatch",
                     "serve 2", "deliver 2")

    def created(self, payload):
        client, request = CREATE["Client"](uid=CREATE["NOTE_ID"], phase="queued", local=payload).issue()
        _, reply = CREATE["Server"]().handle(request)
        return client.receive(reply)

    def test_create_refused_child_that_lands_later_is_found_by_lookup(self):
        w = CREATE["trace"](*self.REFUSED_CHILD, "folder made", "serve 1", "drop 1", "retry", "dispatch", "serve 3",
                            "deliver 3", server=CREATE["Server"](parent_valid=False))
        w = self.drain_create(w)
        self.assertEqual((w.client.phase, w.client.base, self.requests),
                         ("established", w.server.node, [("lookup", "c1"), ("getrev", None), ("get", None)]))
    def test_create_refused_child_saved_again_is_found_by_lookup(self):
        w = CREATE["trace"](*self.REFUSED_CHILD, "save B", "folder made", "serve 1", "dispatch", "serve 3",
                            "deliver 3", server=CREATE["Server"](parent_valid=False))
        w = self.drain_create(w)
        self.assertEqual((w.client.phase, w.client.base.payload.body, w.client.local.body, w.server.node.revision),
                         ("established", "A", "B", 1))

    def test_create_refusal_then_a_late_applied_answer_settles_at_once(self):
        # Item 5: copy 2 is refused for its parent while copy 1 is out; the folder is made and
        # copy 1 lands; its 201 arrives after the refusal. It is the truth: the node is ours.
        w = CREATE["trace"]("capture child", "connect", "parent ready", "dispatch", "restart/timeout", "dispatch",
                            "serve 2", "folder made", "serve 1", "deliver 2", server=CREATE["Server"](parent_valid=False))
        self.assertEqual((w.client.phase, w.client.given_up), ("refused", (("c1", CREATE["PROJECT_ID"], True, None),)))
        w = CREATE["step"](w, "deliver 1")
        self.assertEqual((w.client.phase, w.client.base, w.client.given_up, w.client.error),
                         ("established", w.server.node, (), "409"))
    def test_create_applied_then_refusal_keeps_the_node(self):
        w = CREATE["trace"]("capture child", "connect", "parent ready", "dispatch", "restart/timeout", "dispatch",
                            "serve 1", "folder made", "serve 2", "deliver 2", "deliver 1",
                            server=CREATE["Server"](parent_valid=False))
        self.assertEqual((w.client.phase, w.client.base, w.client.error), ("established", w.server.node, None))

    def test_create_lost_201_then_peer_edit_merges_on_revision_1(self):
        w = self.drain_create(CREATE["trace"]("capture", "connect", "dispatch", "serve 1", "peer edit", "drop 1",
                                              "restart/timeout"))
        self.assertEqual((w.client.phase, w.client.local.body, w.client.base), ("established", "peer", w.server.node))

    def test_create_lost_201_then_peer_title_merges_cleanly(self):
        w = self.drain_create(CREATE["trace"]("capture", "connect", "dispatch", "serve 1", "peer title", "drop 1",
                                              "restart/timeout"))
        self.assertEqual((w.client.phase, w.client.local.title), ("established", "Theirs"))

    def test_create_lost_201_then_peer_trash_is_handed_off_with_revision_1(self):
        w = self.drain_create(CREATE["trace"]("capture", "connect", "dispatch", "serve 1", "peer trash", "drop 1",
                                              "restart/timeout"))
        self.assertEqual((w.client.phase, w.client.base, w.client.detail.state),
                         ("handoff", CREATE["Node"](CREATE["Payload"]()), "trashed"))

    def test_create_child_handoff_carries_its_parent(self):
        w = self.drain_create(CREATE["trace"]("capture child", "connect", "parent ready", "dispatch", "serve 1",
                                              "drop 1", "peer trash", "restart/timeout"))
        self.assertEqual((w.client.phase, w.client.base.payload.parent), ("handoff", CREATE["PROJECT_ID"]))

    def test_create_replay_with_node_null_is_a_dead_id(self):
        w = self.drain_create(CREATE["trace"]("capture", "connect", "dispatch", "serve 1", "peer purge", "drop 1",
                                              "restart/timeout"))
        self.assertEqual((w.client.phase, w.client.detail, w.client.outcome), ("handoff", "404", ("c1", 1)))

    def test_create_replay_at_revision_1_is_adopted_without_reading(self):
        w = self.drain_create(CREATE["trace"]("capture", "connect", "dispatch", "serve 1", "drop 1",
                                              "restart/timeout"))
        self.assertEqual((w.client.phase, w.client.base, self.requests),
                         ("established", w.server.node, [("create", "c1")]))

    def test_create_first_412_with_the_echo_is_not_ours(self):
        other = CREATE["Node"](CREATE["Payload"](title="Other"))
        w = self.drain_create(CREATE["trace"]("capture", "connect", "dispatch", "serve 1", "deliver 1",
                                              server=CREATE["Server"](node=other)))
        self.assertEqual((w.client.phase, w.client.result, self.requests), ("review", Review("identity"), []))

    def test_create_peer_props_change_reviews_fields(self):
        w = self.drain_create(CREATE["trace"]("capture", "connect", "dispatch", "serve 1", "peer props", "drop 1",
                                              "restart/timeout"))
        self.assertEqual((w.client.phase, w.client.result, w.client.base.revision),
                         ("review", Review("fields"), 1))

    def test_create_faulted_lookup_is_asked_again(self):
        w = CREATE["trace"](*self.REFUSED_CHILD, "folder made", "serve 1", "drop 1", "retry", "dispatch", "serve 3",
                            "deliver 3", "dispatch", "busy 4", "deliver 4", "dispatch",
                            server=CREATE["Server"](parent_valid=False))
        self.assertEqual((w.client.phase, [(m.kind, m.rid) for m in w.wire]), ("looking", [("lookup", "c1")]))
    def test_create_faulted_read_is_read_again(self):
        w = CREATE["trace"]("capture", "connect", "dispatch", "serve 1", "peer edit", "drop 1", "restart/timeout",
                            "dispatch", "serve 2", "deliver 2", "dispatch", "busy 3", "deliver 3", "dispatch")
        self.assertEqual((w.client.phase, [m.kind for m in w.wire]), ("fetching", ["getrev"]))

    def test_create_401_keeps_the_create_frozen_and_resume_resends(self):
        w = CREATE["trace"]("capture", "save B", "connect", "dispatch", "denied 1", "deliver 1", "save A",
                            "resume", "dispatch")
        self.assertEqual((w.wire[-1].kind, w.wire[-1].rid, w.wire[-1].data.body), ("create", "c1", "B"))

    def test_create_reordered_tags_keep_the_acknowledgment(self):
        payload = CREATE["Payload"](tags=("Server Future", "work"))
        client, request = CREATE["Client"](uid=CREATE["NOTE_ID"], phase="queued", local=payload).issue()
        client = replace(client, local=replace(payload, tags=("work", "Server Future")))
        _, reply = CREATE["Server"]().handle(request)
        after = client.receive(reply)
        self.assertEqual((after.phase, after.tag_ack),
                         ("established", (("Server Future", "work"), ("server-future", "work"))))

    def fallback_read(self, frozen, head, local=None):
        """A create on a server without the ID, a send unresolved, reading the head after a 412."""
        client = CREATE["Client"](uid=CREATE["NOTE_ID"], phase="checking", local=local or frozen, frozen=frozen,
                                  rid="c1", live=1, unresolved=True)
        return client.receive(CREATE["Message"]("read", 1, CREATE["NOTE_ID"], head))

    def test_old_server_adopts_only_revision_1_exactly_as_the_create_stores(self):
        mine = CREATE["Payload"](tags=("Work Space",))
        stored = replace(mine, tags=("work-space",))
        self.assertEqual(self.fallback_read(mine, CREATE["Node"](stored)).phase, "established")
        for head in (CREATE["Node"](replace(stored, title="Other")), CREATE["Node"](stored, 2),
                     CREATE["Node"](replace(stored, parent=CREATE["PROJECT_ID"])),
                     CREATE["Node"](replace(stored, tags=("office",)))):
            with self.subTest(head=head):
                self.assertEqual(self.fallback_read(mine, head).result, Review("identity"))
        task = CREATE["Payload"](kind="task")
        self.assertEqual(self.fallback_read(task, CREATE["Node"](replace(task, props=(("status", "TODO"),)))).phase,
                         "established")

    def test_create_201_trusts_server_filled_props(self):
        after = self.created(CREATE["Payload"](kind="task"))
        self.assertEqual((after.phase, after.base.payload.props), ("established", (("status", "TODO"),)))

    def test_create_400_retires_request_and_sends_the_fix(self):
        w = CREATE["trace"]("capture", "tags emoji", "connect", "dispatch", "serve 1", "deliver 1")
        self.assertEqual((w.client.phase, w.client.error), ("refused", "400"))
        w = self.drain_create(CREATE["step"](w, "tags home"))
        self.assertEqual((w.client.phase, w.server.node.payload.tags), ("established", ("work-space",)))

    def test_create_title_change_frees_a_refused_create(self):
        w = CREATE["trace"]("capture", "save huge", "connect", "dispatch", "serve 1", "deliver 1")
        self.assertEqual((w.client.phase, w.client.error), ("refused", "413"))
        self.assertEqual(CREATE["step"](w, "title Mine").client.phase, "queued")

    def test_create_invalid_parent_is_refused_and_retried_with_a_new_id(self):
        w = CREATE["trace"]("capture child", "connect", "parent ready", "dispatch", "serve 1", "deliver 1",
                            "folder made", "retry", server=CREATE["Server"](parent_valid=False))
        # D1: given up even with every send answered; c2's 201 drops it.
        self.assertEqual((w.client.error, w.client.given_up, w.client.outcome),
                         ("409", (("c1", CREATE["PROJECT_ID"], True, None),), None))
        w = self.drain_create(w)
        self.assertEqual((w.client.phase, self.requests[0], w.client.given_up), ("established", ("create", "c2"), ()))

    def test_create_rule_9_asks_after_the_echoed_412_then_reads_the_head(self):
        # The folder is trashed; x1 is refused invalid_parent while a copy is out; the folder
        # comes back and the copy lands, its 201 lost; the user edits, so x2 is frozen, and
        # gets an echoed 412: rule 9's evidence. x1 is asked about, found, and only then is
        # the head read; A, x1's text there once, is ours.
        w = CREATE["trace"](*self.REFUSED_CHILD, "folder made", "serve 1", "drop 1", "save B", "dispatch",
                            "serve 3", "deliver 3", server=CREATE["Server"](parent_valid=False))
        w = self.drain_create(w)
        self.assertEqual((w.client.phase, w.client.base == w.server.node, w.server.node.payload.body,
                          w.server.older, w.client.local.body), ("established", True, "A", (), "B"))
        self.assertEqual(self.requests, [("lookup", "c1"), ("getrev", None), ("get", None)])
    def test_create_rule_9_not_so_far_after_an_echoed_412_is_final_and_not_ours(self):
        # The ID was used and purged before; x1, refused for its tags while a copy was out,
        # is given up; x2 gets an echoed 412; x1 is not found, which the 412 makes final.
        # The node is not ours: an identity review, with no head read (item 6).
        w = CREATE["trace"]("capture", "tags emoji", "connect", "dispatch", "restart/timeout", "dispatch",
                            "serve 2", "deliver 2", "tags home", "dispatch", "serve 3", "deliver 3",
                            server=CREATE["Server"](reserved=True))
        self.assertEqual(w.client.given_up, (("c1", None, True, None),))
        w = self.drain_create(w)
        self.assertEqual((w.client.phase, w.client.result, w.client.given_up), ("review", Review("identity"), ()))
        self.assertEqual([r for r in self.requests if r[0] != "create"], [("lookup", "c1")])
    def test_create_n1_asks_no_lookup_before_the_412_and_finds_its_create_after(self):
        # x1 is given up for x2 while a copy of x1 is out; x2 is sent. No lookup is asked
        # before x2's echoed 412: an unknown_request then would prove nothing. x1's copy
        # lands, its 201 lost, x2 gets the 412, and only then is x1 asked about, found, and A ours.
        w = CREATE["trace"](*self.REFUSED_CHILD, "save B", "folder made", "dispatch",
                            server=CREATE["Server"](parent_valid=False))
        self.assertEqual(([m.kind for m in w.wire], w.client.phase), (["create", "create"], "creating"))
        for event in ("serve 1", "drop 1", "serve 3", "deliver 3"):
            w = CREATE["step"](w, event)
        w = self.drain_create(w)
        self.assertEqual((w.client.phase, w.client.outcome, w.client.base == w.server.node),
                         ("established", ("c1", 1), True))
        self.assertEqual(self.requests[:2], [("lookup", "c1"), ("getrev", None)])
    def test_create_answers_read_out_as_the_wire_carries_them(self):
        w = CREATE["trace"](*self.REFUSED_CHILD, "folder made", "serve 1", "retry", "dispatch", "serve 3",
                            server=CREATE["Server"](parent_valid=False))
        self.assertEqual([CREATE["answer"](m) for m in w.wire],
                         [{"status": 201, "code": None, "replayed": False, "echo": True, "revision": 1,
                           "node_revision": None, "mark": 0},
                          {"status": 412, "code": "precondition_failed", "replayed": False, "echo": True,
                           "revision": None, "node_revision": None, "mark": 0}])

    def test_create_given_up_id_is_asked_never_sent_again(self):
        w = CREATE["trace"](*self.REFUSED_CHILD, "folder made", "serve 1", "drop 1", "retry", "dispatch", "serve 3",
                            "deliver 3", server=CREATE["Server"](parent_valid=False))
        self.drain_create(w)
        self.assertNotIn(("create", "c1"), self.requests)
        self.assertIn(("lookup", "c1"), self.requests)
    def test_create_second_given_up_id_is_found_after_the_first_is_unknown(self):
        w = CREATE["trace"](*self.REFUSED_CHILD, "drop 1", "retry", "dispatch", "restart/timeout", "dispatch",
                            "serve 4", "deliver 4", "folder made", "serve 3", "drop 3", "retry", "dispatch", "serve 5",
                            "deliver 5", server=CREATE["Server"](parent_valid=False))
        self.assertEqual([g[0] for g in w.client.given_up], ["c1", "c2"])
        w = self.drain_create(w)
        self.assertEqual((w.client.phase, w.client.outcome, [r for k, r in self.requests if k == "lookup"]),
                         ("established", ("c2", 1), ["c1", "c2"]))
    def test_create_revision_1_recovery_keeps_the_tag_correspondence(self):
        w = self.drain_create(CREATE["trace"]("capture", "tags future", "connect", "dispatch", "serve 1",
                                              "peer edit", "drop 1", "restart/timeout"))
        self.assertEqual((w.client.phase, w.client.local.body, w.client.local.tags),
                         ("established", "peer", ("server-future",)))

    def test_create_apply_keeps_an_omitted_tags_property_omitted(self):
        w = self.drain_create(CREATE["trace"]("capture untagged", "connect", "dispatch", "serve 1", "peer title",
                                              "drop 1", "restart/timeout"))
        self.assertEqual((w.client.phase, w.client.local.title, w.client.local.tags), ("established", "Theirs", None))

    def test_create_restart_marks_a_frozen_create_unresolved(self):
        w = CREATE["trace"]("capture", "connect", "dispatch", "restart/timeout")
        self.assertEqual((w.client.unresolved, w.client.rid), (True, "c1"))

    # A server without the ID.
    def test_create_resend_after_an_upgrade_adopts_our_own_node(self):
        # The old build makes the node unstamped; after the upgrade the resend's 412 carries the
        # echo, but the create went out on a clear flag: the fallback adopts it, provably ours.
        w = CREATE["trace"]("capture", "connect", "dispatch", "restart/timeout", "dispatch", "serve 1", "upgrade",
                            "serve 2", "deliver 2", server=CREATE["Server"](modern=False))
        self.assertEqual((w.client.phase, w.client.covered, w.client.keeps), ("checking", False, True))
        w = self.drain_create(w)
        self.assertEqual((w.client.phase, w.client.base), ("established", w.server.node))

    def test_create_refused_child_landing_after_the_upgrade_is_found_by_lookup(self):
        # A refusal without the echo still gives the ID up (B): its copy, landed by the new build,
        # is stamped; another Note's echoed answer sets the flag, so the next create is covered,
        # and after its echoed 412 the lookup finds the earlier one.
        w = CREATE["trace"](*self.REFUSED_CHILD, "save B", "upgrade", "folder made", "serve 1", "drop 1",
                            "elsewhere", server=CREATE["Server"](modern=False, parent_valid=False))
        self.assertEqual(w.client.given_up, (("c1", CREATE["PROJECT_ID"], False, None),))
        w = self.drain_create(w)
        self.assertEqual((w.client.phase, w.client.outcome, w.client.base == w.server.node), ("established", ("c1", 1), True))
    def test_create_refused_child_landed_before_the_upgrade_reviews_unresolved(self):
        # C: the old build lands the copy unstamped; the lookup cannot find it, and an uncovered
        # create's not-so-far proves nothing: the earlier create's outcome is unknown.
        w = CREATE["trace"](*self.REFUSED_CHILD, "save B", "folder made", "serve 1", "drop 1", "upgrade", "elsewhere",
                            server=CREATE["Server"](modern=False, parent_valid=False))
        w = self.drain_create(w)
        self.assertEqual((w.client.phase, w.client.result, w.client.given_up),
                         ("review", Review("unresolved"), (("c1", CREATE["PROJECT_ID"], False, "unknown"),)))
    def test_create_faulted_probe_is_asked_again(self):
        fresh = CREATE["Client"](keeps=False, fresh=True)
        w = CREATE["trace"]("capture", "connect", "dispatch", "busy 1", "deliver 1", "dispatch",
                            server=CREATE["Server"](modern=False), client=fresh)
        self.assertEqual(([(m.kind, m.rid) for m in w.wire], w.client.phase), ([("lookup", "q2")], "probing"))
        for event in ("busy 2", "deliver 2", "dispatch", "busy 3", "deliver 3", "dispatch"):
            w = CREATE["step"](w, event)
        # One request left: the create goes, uncovered.
        self.assertEqual(([m.kind for m in w.wire], w.client.covered, w.client.sends), (["create"], False, 4))

    def test_create_fresh_client_probes_once(self):
        fresh = CREATE["Client"](keeps=False, fresh=True)
        w = CREATE["trace"]("capture", "connect", "dispatch", "serve 1", "deliver 1", "dispatch",
                            server=CREATE["Server"](), client=fresh)
        self.assertEqual(([m.kind for m in w.wire], w.client.keeps, w.client.covered, w.client.fresh),
                         (["create"], True, True, False))

    def test_create_an_uncovered_create_with_no_answer_stalls_its_budget_spent(self):
        # The shell's own case (techo-sync-test-a-create-with-no-answer-stops-after-the-cap): a fresh client's
        # probe finds no node on a server without the ID, so the create goes uncovered; with no answer it goes
        # again until its budget is spent, then stalls. No exploration went this deep: once the tables kept to
        # what the models met, the shell met no row here (the M1r2 review, round 5, S2-A).
        fresh = CREATE["Client"](keeps=False, fresh=True)
        w = CREATE["trace"]("capture", "connect", "dispatch", "serve 1", "deliver 1", "dispatch",
                            server=CREATE["Server"](modern=False), client=fresh)
        self.assertEqual(([m.kind for m in w.wire], w.client.covered), (["create"], False))
        for _ in range(CREATE["ATTEMPT_BUDGET"]):
            if w.client.phase != "creating":
                break
            for m in w.wire:                    # no answer: each copy is lost on the way
                w = CREATE["step"](w, f"drop {m.token}")
            w = CREATE["step"](CREATE["step"](w, "restart/timeout"), "dispatch")
        self.assertEqual((w.client.phase, w.client.result, w.client.covered, w.client.sends),
                         ("stalled", "budget", False, CREATE["ATTEMPT_BUDGET"]))

    def test_create_a_probe_with_no_answer_stalls_its_budget_spent_and_a_resume_asks_again(self):
        # The shell's own case (techo-sync-test-a-probe-with-no-answer-stalls-and-a-resume-asks-again): a fresh
        # client's first save, offline. Each lost probe is asked again until the budget is spent; the next dispatch
        # stalls it in the probe, and a resume asks again from a new count, so the create goes covered, once. No
        # exploration went this deep: the tables had no row, and the shell stopped the Note in probing, a stop the
        # store made outlive a restart (the M1a review). A client holding the mark (a poll came first), and one
        # holding none yet.
        for client in (CREATE["Client"](keeps=False, fresh=True), CREATE["Client"](keeps=False, fresh=True, synced=None)):
            w = CREATE["trace"]("capture", "connect", client=client)
            for _ in range(CREATE["ATTEMPT_BUDGET"]):
                w = CREATE["step"](w, "dispatch")
                self.assertEqual([m.kind for m in w.wire], ["lookup"])
                w = CREATE["step"](CREATE["step"](w, f"drop {w.wire[0].token}"), "restart/timeout")
            self.assertEqual((w.client.phase, w.client.sends, w.client.fresh, w.client.unresolved),
                             ("probing", CREATE["ATTEMPT_BUDGET"], True, True))
            w = CREATE["step"](w, "dispatch")
            self.assertEqual((w.client.phase, w.client.stage, w.client.result, w.wire),
                             ("stalled", "probing", "budget", ()))
            w = CREATE["step"](w, "resume")
            self.assertEqual((w.client.phase, w.client.sends), ("probing", 0))
            w = CREATE["step"](w, "dispatch")
            if client.synced is None:
                # Its answer shows the first mark: set aside, and the sync's read takes it.
                token = w.wire[0].token
                for event in (f"serve {token}", f"deliver {token}", "sync", "serve 0", "deliver 0"):
                    w = CREATE["step"](w, event)
                self.assertEqual((w.client.phase, w.client.synced, w.client.suspect), ("probing", 0, None))
            w = self.drain_create(w)
            self.assertEqual((w.client.phase, w.client.base, w.client.keeps, w.server.stamps),
                             ("established", w.server.node, True, frozenset({("c1", 1)})))
            self.assertEqual([kind for kind, _ in self.requests if kind == "create"], ["create"])

    def test_create_a_flag_another_notes_probe_set_needs_no_probe(self):
        # M1a3, the shell's own case (techo-sync-test-two-new-notes-sharing-the-flag-are-created): two new Notes
        # in a new store. The flag and whether it is fresh are the client's, per server, so the Notes share them:
        # what one Note's step writes there, the other holds (`share`). Note A's probe is answered
        # unknown_request: the flag is set and still fresh, since only a create's send clears that. Note B,
        # queued, freezes its create on a flag that is set: no probe, the create goes covered and clears fresh.
        # A's create then goes, covered too: one create and one node each. The model's step for another Note,
        # `elsewhere`, is a write's echo, which clears fresh as it sets the flag; the pair at a freeze was met by
        # no model, the table had no row and the shell stopped B. A server showing the mark to a client holding
        # it; one showing none to a client holding none.
        def share(src, dst):
            return replace(dst, client=replace(dst.client, keeps=src.client.keeps, fresh=src.client.fresh),
                           flagged=src.flagged)
        for server, client in ((CREATE["Server"](), CREATE["Client"](keeps=False, fresh=True)),
                               (CREATE["Server"](mark=None), CREATE["Client"](keeps=False, fresh=True, synced=None))):
            a = CREATE["trace"]("capture", "connect", "dispatch", "serve 1", "deliver 1", server=server, client=client)
            self.assertEqual((a.client.phase, a.client.keeps, a.client.fresh, a.wire), ("creating", True, True, ()))
            b = CREATE["step"](share(a, CREATE["trace"]("capture", "connect", server=server, client=client)),
                               "dispatch")
            self.assertEqual(([(m.kind, m.rid) for m in b.wire], b.client.covered, b.client.fresh),
                             ([("create", "c1")], True, False))
            b = self.drain_create(b)
            self.assertEqual((b.client.phase, b.client.base, b.server.stamps),
                             ("established", b.server.node, frozenset({("c1", 1)})))
            a = CREATE["step"](share(b, a), "dispatch")
            self.assertEqual(([(m.kind, m.rid) for m in a.wire], a.client.covered), ([("create", "c1")], True))
            a = self.drain_create(a)
            self.assertEqual((a.client.phase, a.client.base, a.server.stamps, self.requests),
                             ("established", a.server.node, frozenset({("c1", 1)}), []))

    def test_create_a_probe_not_settled_meets_a_flag_another_note_set(self):
        # M1a5, the shell's own case (techo-sync-test-a-probe-not-settled-meets-a-flag-another-note-set): a Note
        # whose probe settled nothing (a 503 here; in the shell also an answer set aside for the first mark's
        # sync) is still probing, with the mark held and nothing in doubt, when another Note's write sets the
        # flag and clears fresh (`elsewhere`). Its next dispatch sends no second probe: the create goes,
        # covered, and one node is made. No model met these facts at that dispatch, the table had no row, and
        # the shell's Note waited for good.
        w = CREATE["trace"]("capture", "connect", "dispatch", "busy 1", "deliver 1", "elsewhere",
                            client=CREATE["Client"](keeps=False, fresh=True))
        c = w.client
        self.assertEqual((c.phase, c.keeps, c.fresh, c.unresolved, c.live, c.synced is None, w.wire),
                         ("probing", True, False, False, None, False, ()))
        w = CREATE["step"](w, "dispatch")
        self.assertEqual(([(m.kind, m.rid) for m in w.wire], w.client.phase, w.client.covered),
                         ([("create", "c1")], "creating", True))
        w = self.drain_create(w)
        self.assertEqual((w.client.phase, w.client.base, w.server.stamps),
                         ("established", w.server.node, frozenset({("c1", 1)})))

    def test_create_late_replay_at_rest_reads_revision_1(self):
        # E4: a late replay of a given-up c1 while Refused: the node is ours. No create is sent
        # again; revision 1 is read, then the head, judged against the latest save.
        payload = CREATE["Payload"]()
        client = CREATE["Client"](uid=CREATE["NOTE_ID"], phase="refused", local=payload, refused=payload,
                                  ids=1, given_up=(("c1", None, True, None),), error="400")
        node = CREATE["Node"](payload)
        after = client.receive(CREATE["Message"]("replay", 7, CREATE["NOTE_ID"], (1, node), "c1", True))
        self.assertEqual((after.phase, after.refused, after.given_up, after.outcome, after.frozen, after.rid),
                         ("fetching", None, (), ("c1", 1), payload, None))
    def test_create_crash_that_loses_a_refusal_sends_the_same_create_again(self):
        # c_crash: a refusal lost before its record was written (its answer dropped, then a restart) leaves
        # c2 not given up: sending it again is the same request, which the server judges again. Once the
        # refusal's record is written no crash undoes it (the M1r2 review, round 4, S3-1).
        w = CREATE["trace"](*self.REFUSED_CHILD, server=CREATE["Server"](parent_valid=False))
        self.assertEqual((w.client.phase, w.previous), ("refused", None))
        w = CREATE["trace"](*self.REFUSED_CHILD[:-1], "drop 2", "restart/timeout", "dispatch",
                            server=CREATE["Server"](parent_valid=False))
        self.assertEqual((w.client.phase, w.client.given_up, [(m.kind, m.rid) for m in w.wire]),
                         ("creating", (), [("create", "c1"), ("create", "c1")]))

    def test_create_refusal_with_every_send_answered_is_still_given_up(self):
        # D1: a proxy may duplicate a PUT.
        w = CREATE["trace"]("capture", "tags emoji", "connect", "dispatch", "serve 1", "deliver 1")
        self.assertEqual((w.client.phase, w.client.given_up, w.client.outcome),
                         ("refused", (("c1", None, True, None),), None))

    def test_create_fallback_adopt_drops_the_given_up_ids(self):
        # Without the ID: c1 is refused for its parent with a copy out (given up); the folder is
        # made; c2, the same content, lands, its 201 lost; the resend's 412 reads the head, which
        # is provably the frozen create: adopted, and the node existing, c1 can never make it.
        w = CREATE["trace"](*self.REFUSED_CHILD, "folder made", "retry", "dispatch", "serve 3", "drop 3",
                            "restart/timeout", "dispatch", "serve 4", "deliver 4",
                            server=CREATE["Server"](parent_valid=False, modern=False))
        self.assertEqual([g[0] for g in w.client.given_up], ["c1"])
        w = self.drain_create(w)
        self.assertEqual((w.client.phase, w.client.given_up, w.client.base == w.server.node), ("established", (), True))

    def test_create_late_replay_names_its_own_id_and_parent(self):
        # The late replay settles the ID it names: c2 made the node, under the parent c2 sent.
        payload = CREATE["Payload"]()
        client = CREATE["Client"](uid=CREATE["NOTE_ID"], phase="refused", local=payload, refused=payload, ids=2,
                                  given_up=(("c1", CREATE["PROJECT_ID"], True, None), ("c2", None, True, None)),
                                  error="400")
        node = CREATE["Node"](payload)
        after = client.receive(CREATE["Message"]("replay", 7, CREATE["NOTE_ID"], (1, node), "c2", True))
        self.assertEqual((after.outcome, after.under, after.given_up), (("c2", 1), None, ()))
    def test_create_applied_answer_then_a_refusal_of_another_copy(self):
        # Finding 2 (f2, create): copy 1's 201 arrives before copy 2's 409: established (E1).
        w = CREATE["trace"]("capture child", "connect", "parent ready", "dispatch", "restart/timeout", "dispatch",
                            "serve 2", "folder made", "serve 1", "deliver 1", server=CREATE["Server"](parent_valid=False))
        self.assertEqual((w.client.phase, w.client.base, w.client.error), ("established", w.server.node, None))
        v = CREATE["step"](w, "deliver 2")
        self.assertEqual(v.client, w.client)

    def test_create_late_replay_in_looking_is_the_lookups_found(self):
        # Finding 3a (f3): the late replay for the c1 being asked about is the lookup's found.
        w = CREATE["trace"](*self.REFUSED_CHILD, "folder made", "serve 1", "drop 1", "save B", "dispatch", "serve 3",
                            "deliver 3", "dispatch", server=CREATE["Server"](parent_valid=False))
        self.assertEqual(w.client.phase, "looking")
        w = self.duplicate(w, "c1")
        for event in ("serve 1", "deliver 1"):
            w = CREATE["step"](w, event)
        self.assertEqual((w.client.phase, w.client.outcome), ("fetching", ("c1", 1)))
        w = self.drain_create(w)
        self.assertEqual((w.client.phase, w.server.node.revision), ("established", 1))

    def test_create_late_replay_at_rest_never_sends_a_create_again(self):
        # Finding 3b (f5): while Refused, a proxy's copy of c1 is replayed: the node is ours. No
        # create goes out again; revision 1 is read and the latest save judged against it.
        w = CREATE["trace"](*self.REFUSED_CHILD, "folder made", "serve 1", "drop 1",
                            server=CREATE["Server"](parent_valid=False))
        w = self.duplicate(w, "c1")
        for event in ("serve 1", "deliver 1", "save B"):
            w = CREATE["step"](w, event)
        self.assertEqual((w.client.phase, w.taken), ("fetching", True))
        w = self.drain_create(w)
        self.assertEqual((w.client.phase, [k for k, _ in self.requests if k == "create"]), ("established", []))

    def test_create_late_replay_retires_a_successor_in_flight(self):
        # Finding 3c: c2 is out when c1's replay arrives: c2 is retired into the node, its 412 ignored.
        w = CREATE["trace"](*self.REFUSED_CHILD, "folder made", "serve 1", "drop 1", "save B", "dispatch",
                            server=CREATE["Server"](parent_valid=False))
        w = self.duplicate(w, "c1")
        for event in ("serve 1", "deliver 1"):
            w = CREATE["step"](w, event)
        self.assertEqual((w.client.phase, w.client.outcome), ("fetching", ("c1", 1)))
        w = self.drain_create(w)
        self.assertEqual((w.client.phase, [k for k, _ in self.requests if k == "create"]), ("established", []))

    def test_create_late_replay_with_an_uncovered_successor_is_ours(self):
        # The uncovered successor's case: on the upgraded server c1 lands; its replay arrives while
        # the uncovered c2 is out. The node is ours: no identity review.
        w = CREATE["trace"](*self.REFUSED_CHILD, "folder made", "upgrade", "serve 1", "drop 1", "save B", "dispatch",
                            server=CREATE["Server"](parent_valid=False, modern=False))
        w = self.duplicate(w, "c1")
        for event in ("serve 1", "deliver 1"):
            w = CREATE["step"](w, event)
        w = self.drain_create(w)
        self.assertEqual((w.client.phase, w.client.outcome), ("established", ("c1", 1)))

    def test_create_late_201_in_a_review_teaches_the_record(self):
        # E5: an unresolved review learns that c1 made the node; it stays a review.
        payload = CREATE["Payload"]()
        node = CREATE["Node"](payload)
        review = CREATE["Client"](uid=CREATE["NOTE_ID"], phase="review", local=payload, frozen=payload, rid="c2",
                                  ids=2, result=Review("unresolved"), given_up=(("c1", None, False, "unknown"),))
        after = review.receive(CREATE["Message"]("201", 1, CREATE["NOTE_ID"], node, "c1"))
        self.assertEqual((after.phase, after.base, after.outcome, after.given_up, after.live),
                         ("review", node, ("c1", 1), (), None))

    def test_create_identity_review_learning_ours_says_settled(self):
        # r3 (H1): an identity review learns from a late 201 that our c1 made the node: it no longer
        # says "not ours"; settled on revision 1, nothing decided until its re-check.
        w = CREATE["trace"]("capture", "connect", "dispatch", "restart/timeout", "dispatch", "serve 1", "serve 2",
                            "peer edit", "deliver 2", "dispatch", server=CREATE["Server"](modern=False))
        w = CREATE["step"](w, [f"serve {m.token}" for m in w.wire if m.kind == "get"][0])
        w = CREATE["step"](w, [f"deliver {m.token}" for m in w.wire if m.kind == "read"][0])
        self.assertEqual((w.client.phase, w.client.result), ("review", Review("identity")))
        w = CREATE["step"](w, "deliver 1")
        self.assertEqual((w.client.phase, w.client.result, w.client.base.revision, w.client.outcome),
                         ("review", Review("settled"), 1, ("c1", 1)))

    def test_create_late_201_once_revision_1_is_known_is_no_news(self):
        # G4: the maker and revision 1 known (after a replay's read), the first copy's 201 teaches nothing.
        payload = CREATE["Payload"]()
        node = CREATE["Node"](payload)
        checking = CREATE["Client"](uid=CREATE["NOTE_ID"], phase="checking", local=payload, frozen=payload, rid="c1",
                                    ids=1, base=node, outcome=("c1", 1), live=4)
        self.assertEqual(checking.receive(CREATE["Message"]("201", 1, CREATE["NOTE_ID"], node, "c1", True)), checking)

    def test_create_late_201_and_late_replay_both_hand_off_a_parent_change(self):
        # r7 (G3, H4): c1 made the node under the Project; the file moved it to the top level. A late
        # 201 judges revision 1, the late replay the head: with no peer move between, both hand off.
        srv = CREATE["Server"](parent_valid=False)
        pre = ("capture child", "connect", "parent ready", "dispatch", "restart/timeout", "dispatch", "serve 2",
               "deliver 2", "parent none", "dispatch")
        w = CREATE["step"](CREATE["trace"](*pre, "folder made", "serve 1", server=srv), "deliver 1")
        self.assertEqual((w.client.phase, w.client.base.payload.parent, w.client.local.parent),
                         ("handoff", CREATE["PROJECT_ID"], None))
        v = self.duplicate(CREATE["trace"](*pre, "folder made", "serve 1", "drop 1", server=srv), "c1")
        for event in ("serve 1", "deliver 1"):
            v = CREATE["step"](v, event)
        v = self.drain_create(v)
        self.assertEqual((v.client.phase, v.client.base.payload.parent), ("handoff", CREATE["PROJECT_ID"]))

    def test_upload_the_routes_413_sets_the_flag_and_an_unechoed_413_leaves_it(self):
        # The route's own 413 carries the echo on a server of the slice, and an echo always sets the
        # flag. An unechoed 413 may be the server's own size limit, refused before any route: like a
        # 500, 503 or 504, it never clears the flag (the draft guide, "The echo").
        w = self.go(UPLOAD["World"](client=UPLOAD["Client"](keeps=False), evidence=False), "save huge", "dispatch",
                    "serve 1")
        self.assertEqual((w.wire[-1].kind, w.wire[-1].echo), ("413", True))
        w = self.go(w, "deliver 1")
        self.assertEqual((w.client.state, w.client.keeps), ("refused", True))
        a = UPLOAD["Attempt"](1, "huge", 7, rid="r1")
        c = UPLOAD["Client"](attempt=a, phase="waiting", token=1, keeps=True)
        self.assertTrue(c.receive(UPLOAD["Message"]("413", 1, None, False, "r1"))[0].keeps)

    def test_create_the_routes_413_sets_the_flag_and_an_unechoed_413_leaves_it(self):
        w = self.cgo(CREATE["trace"](client=CREATE["Client"](keeps=False)), "capture", "save huge", "connect",
                     "dispatch", "serve 1")
        self.assertEqual((w.wire[-1].kind, w.wire[-1].echo), ("413", True))
        w = self.cgo(w, "deliver 1")
        self.assertEqual((w.client.phase, w.client.keeps), ("refused", True))
        f = CREATE["Payload"](body="huge")
        c = CREATE["Client"](uid=CREATE["NOTE_ID"], phase="creating", local=f, frozen=f, rid="c1", live=1)
        self.assertTrue(c.receive(CREATE["Message"]("413", 1, CREATE["NOTE_ID"], None, "c1")).keeps)

    def test_upload_a_crash_that_loses_a_refusal_sends_the_request_again(self):
        # The refusal was taken, then lost with the crash: the durable record is the request
        # out, so it goes again with its ID. Never sent again is for a refusal recorded.
        w = self.go(UPLOAD["World"](), "save huge", "dispatch", "busy 1", "deliver 1", "serve 2", "deliver 2")
        self.assertEqual((w.client.state, w.abandoned), ("refused", frozenset({"r1"})))
        w = self.go(w, "crash")
        self.assertEqual((w.client.phase, w.wire[-1].kind, w.wire[-1].data.rid), ("waiting", "put", "r1"))

    def test_upload_an_answer_after_the_client_stopped_waiting_leaves_the_flag(self):
        # G1: judged only while waiting on that write. A restart at the budget stalls with the PUT
        # still out; its echoed 200 is taken (E1), the flag left as it is.
        w = UPLOAD["World"](client=UPLOAD["Client"](keeps=False), evidence=False)
        w = self.go(w, "save A", "dispatch", "drop 1", "recover", "drop 2", "recover", "drop 3", "recover", "recover")
        self.assertEqual((w.client.phase, w.client.token), ("stalled", 4))
        w = self.go(w, "serve 4")
        self.assertTrue(w.wire[-1].echo)
        w = self.go(w, "deliver 4")
        self.assertEqual((w.client.state, w.client.keeps), ("clean", False))

    def test_upload_a_review_learning_its_own_200_takes_the_acknowledgment(self):
        # D4 in a record: the request's own answer pairs its raw tags with their stored form, as a
        # live 200 does, so the re-check's merge can prove the tags the server folded.
        w = self.go(self.old(), "tags future", "save A", "dispatch", "recover", "serve 1", "serve 2", "deliver 2",
                    "save B", "serve 3", "deliver 3", "deliver 1")
        self.assertEqual((w.client.result, w.client.base.revision, w.client.tag_ack),
                         (Review("settled"), 8, (("Server Future",), ("server-future",))))

    def test_create_a_review_learning_its_own_201_takes_the_acknowledgment(self):
        w = self.cgo(CREATE["trace"](server=CREATE["Server"](modern=False)), "capture", "tags future", "connect",
                     "dispatch", "restart/timeout", "dispatch", "serve 1", "serve 2", "peer edit", "deliver 2",
                     "dispatch")
        w = self.read_head(w, CREATE)
        self.assertEqual((w.client.phase, w.client.result), ("review", Review("identity")))
        w = self.cgo(w, "deliver 1")
        self.assertEqual((w.client.result, w.client.base.revision, w.client.tag_ack),
                         (Review("settled"), 1, (("Server Future",), ("server-future",))))

    def test_upload_recheck_reads_our_copy_when_only_the_landing_is_known(self):
        # H1, built state: a settled review that learnt only that r1 landed at 9 (a replay past r)
        # still holds e as its base; the re-check reads our write's copy before the head.
        I = UPLOAD["INITIAL"]
        a = UPLOAD["Attempt"](1, "A", 7, rid="r1")
        c = UPLOAD["Client"](local="A", generation=1, attempt=a, phase="review", result=Review("settled"),
                             outcome=("r1", 9), conflict=I._replace(revision=10, text="peer"))
        d, msg = c.recheck()
        self.assertEqual((d.phase, msg.kind, msg.data, d.base), ("fetching", "getrev", 9, I))
        c = replace(c, base=I._replace(revision=9, text="A"))
        d, msg = c.recheck()
        self.assertEqual((d.phase, msg.kind), ("checking", "get"))

    def test_upload_a_record_holding_no_request_as_sent_takes_no_acknowledgment(self):
        # D4, built state (the ninth review): r1's replay past r teaches the review only its landing,
        # and r1's kept copy goes with the given-up IDs. r1's own 200 then teaches the base, but
        # the record holds r1 as sent no more: no acknowledgment, never r2's raw tags.
        I, A = UPLOAD["INITIAL"], UPLOAD["Attempt"]
        r1, r2 = A(1, "huge", 7, ("Work Space",), rid="r1"), A(2, "A", 7, ("Server Future",), rid="r2")
        review = UPLOAD["Client"](local="A", tags=("Server Future",), generation=2, attempt=r2, phase="review",
                                  result=Review("unresolved"), given_up=(("r1", 7, False, "unknown"),), kept=(r1,),
                                  conflict=I._replace(revision=9, text="peer"), ids=2)
        c, _ = review.receive(UPLOAD["Message"]("replay", 50, (8, I._replace(revision=9, text=None)), True, "r1"))
        self.assertEqual((c.result, c.outcome, c.kept, c.base.revision), (Review("settled"), ("r1", 8), (), 7))
        v8 = I._replace(revision=8, text="huge", tags=("work-space",))
        d, _ = c.receive(UPLOAD["Message"]("ok", 51, v8, True, "r1"))
        self.assertEqual((d.base, d.tag_ack), (v8, None))

    def test_upload_a_record_learning_a_replay_at_r_acknowledges_as_adopt_does(self):
        # Built state: the review's own request, held as sent, replayed at r: the base is our write
        # with the body we sent, and its raw tags pair with their stored form, as the live adopt does.
        I, A = UPLOAD["INITIAL"], UPLOAD["Attempt"]
        r2 = A(2, "A", 7, ("Server Future",), rid="r2")
        review = UPLOAD["Client"](local="A", tags=("Server Future",), generation=2, attempt=r2, phase="review",
                                  result=Review("unresolved"), conflict=I._replace(revision=8, text="A"), ids=2)
        node = I._replace(revision=8, text=None, tags=("server-future",))
        c, _ = review.receive(UPLOAD["Message"]("replay", 50, (8, node), True, "r2"))
        self.assertEqual((c.result, c.base, c.tag_ack),
                         (Review("settled"), node._replace(text="A"), (("Server Future",), ("server-future",))))

    def test_create_an_older_copys_answer_leaves_the_flag(self):
        # As the upload: the flag is judged on live answers only.
        f = CREATE["Payload"]()
        c = CREATE["Client"](uid=CREATE["NOTE_ID"], phase="creating", local=f, frozen=f, rid="c1", live=2, keeps=False)
        after = c.receive(CREATE["Message"]("201", 1, CREATE["NOTE_ID"], CREATE["Node"](f), "c1", True))
        self.assertEqual((after.phase, after.keeps), ("established", False))

    def test_create_lookup_answered_404_is_an_older_server(self):
        payload = CREATE["Payload"]()
        client = CREATE["Client"](uid=CREATE["NOTE_ID"], phase="looking", local=payload, frozen=payload, rid="c2",
                                  live=1, outcome=("c2", None), given_up=(("c1", None, True, None),))
        after = client.receive(CREATE["Message"]("404", 1, CREATE["NOTE_ID"], None, "c1"))
        self.assertEqual((after.phase, after.result, after.keeps), ("review", Review("identity"), False))

    def test_create_given_up_create_under_an_earlier_parent_hands_off_as_a_move(self):
        # x1, under the project, is given up; the user now wants the Note at the top level; x1
        # lands; x2's echoed 412; x1 is found: the node is ours, under the project: a move (0d).
        w = CREATE["trace"](*self.REFUSED_CHILD, "parent none", "folder made", "serve 1", "drop 1", "dispatch",
                            "serve 3", "deliver 3", server=CREATE["Server"](parent_valid=False))
        w = self.drain_create(w)
        self.assertEqual((w.client.phase, w.client.base.payload.parent, w.client.frozen.parent),
                         ("handoff", CREATE["PROJECT_ID"], None))

    def test_create_replay_of_a_purged_node_shows_no_node(self):
        node = CREATE["Node"](CREATE["Payload"](), 3, "purged")
        server = CREATE["Server"](node=node, reserved=True, stamps=frozenset({("c1", 1)}))
        _, reply = server.handle(CREATE["Message"]("create", 1, CREATE["NOTE_ID"], CREATE["Payload"](), "c1"))
        self.assertEqual((reply.kind, reply.data), ("replay", (1, None)))

    def test_old_server_lost_201_is_adopted_when_provably_ours(self):
        w = self.drain_create(CREATE["trace"]("capture", "connect", "dispatch", "serve 1", "drop 1",
                                              "restart/timeout", server=CREATE["Server"](modern=False)))
        self.assertEqual((w.client.phase, w.client.base, self.requests),
                         ("established", w.server.node, [("create", "c1"), ("get", None)]))

    def test_old_server_lost_201_then_peer_edit_reviews_identity(self):
        w = self.drain_create(CREATE["trace"]("capture", "connect", "dispatch", "serve 1", "peer edit", "drop 1",
                                              "restart/timeout", server=CREATE["Server"](modern=False)))
        self.assertEqual((w.client.phase, w.client.result, w.server.node.payload.body),
                         ("review", Review("identity"), "peer"))

    def test_old_server_refused_child_that_lands_later_reviews_identity(self):
        # Without the ID: c1, refused for its parent while a copy is out, is given up all the same
        # (B); its copy lands, its 201 lost; c2's 412 has no echo: an identity review, c1 still open.
        w = CREATE["trace"](*self.REFUSED_CHILD, "folder made", "serve 1", "drop 1", "retry", "dispatch", "serve 3",
                            "deliver 3", server=CREATE["Server"](parent_valid=False, modern=False))
        w = self.drain_create(w)
        self.assertEqual((w.client.phase, w.client.result, w.client.given_up),
                         ("review", Review("identity"), (("c1", CREATE["PROJECT_ID"], False, None),)))
    def test_old_server_first_412_reads_the_node_and_reviews(self):
        w = self.drain_create(CREATE["trace"]("capture", "connect", "dispatch", "serve 1", "deliver 1",
                                              server=CREATE["Server"](node=CREATE["Node"](CREATE["Payload"]()),
                                                                      modern=False)))
        self.assertEqual((w.client.phase, w.client.result, self.requests), ("review", Review("identity"), [("get", None)]))


class RestoreMarkTests(unittest.TestCase):
    """Slice M1r2: the restore mark in the create and upload machines (restore-mark.md). The guide,
    "The restore mark": rules 1 to 5, the order, and what it does not cover."""

    RESTORE = UPLOAD["Bounds"](peers=1, restores=1)
    CREATE_RESTORE = CREATE["Bounds"](peers=1, restores=1)

    def up(self, *events, start=None):
        w = start or UPLOAD["World"]()
        for event in events:
            w = UPLOAD["step"](w, event, self.RESTORE)
        return w

    def cr(self, *events, server=None):
        return CREATE["trace"](*events, server=server or CREATE["Server"](), bounds=self.CREATE_RESTORE)

    def drain(self, w):
        settled = set()
        UPLOAD["check_recovery"](w, settled)
        return next(v for v in settled if not v.wire and v.client.state in UPLOAD["ENDS"])

    # Rule 2, and the server's order.
    def test_upload_put_carries_the_mark_its_base_was_read_in(self):
        w = self.up("save A", "dispatch")
        self.assertEqual((w.wire[0].kind, w.wire[0].mark, w.client.attempt.mark), ("put", 0, 0))

    def test_create_carries_the_mark_of_the_last_sync(self):
        w = self.cr("capture", "connect", "dispatch")
        self.assertEqual((w.wire[0].kind, w.wire[0].mark), ("create", 0))

    def test_fresh_create_sends_no_mark_before_its_first_answer_and_the_first_answer_gives_one(self):
        w = CREATE["trace"]("capture", "connect", "dispatch", client=CREATE["Client"](keeps=False, fresh=True,
                                                                                      synced=None))
        self.assertEqual((w.wire[0].kind, w.client.synced), ("lookup", None))
        w = CREATE["step"](CREATE["step"](w, "serve 1"), "deliver 1")
        # The probe's answer shows the first mark: not taken from it; the sync's read confirms it.
        self.assertEqual((w.client.synced, w.client.suspect, w.client.phase), (None, 0, "probing"))
        for event in ("sync", "serve 0", "deliver 0", "restart/timeout", "dispatch", "serve 2", "deliver 2",
                      "dispatch"):
            w = CREATE["step"](w, event)
        self.assertEqual((w.client.synced, w.wire[0].kind, w.wire[0].mark), (0, "create", 0))

    def test_server_replays_a_landed_copy_whatever_mark_it_sends(self):
        history = (UPLOAD["INITIAL"], UPLOAD["INITIAL"]._replace(revision=8, text="A"))
        a = UPLOAD["Attempt"](1, "A", 7, rid="r1")
        _, reply = UPLOAD["serve"](history, UPLOAD["Message"]("put", 1, a, mark=0), stamps=frozenset({("r1", 8)}),
                                   mark=1)
        self.assertEqual((reply.kind, reply.mark), ("replay", 1))

    def test_server_answers_request_id_reused_whatever_mark_it_sends(self):
        history = (UPLOAD["INITIAL"], UPLOAD["INITIAL"]._replace(revision=8, text="A"))
        a = UPLOAD["Attempt"](1, "B", 8, rid="r1")
        _, reply = UPLOAD["serve"](history, UPLOAD["Message"]("put", 1, a, mark=0), stamps=frozenset({("r1", 8)}),
                                   mark=1)
        self.assertEqual((reply.kind, reply.mark), ("reused", 1))

    def test_server_judges_the_mark_before_the_node_and_writes_nothing(self):
        history = (UPLOAD["INITIAL"], UPLOAD["INITIAL"]._replace(revision=8, text="peer"))
        a = UPLOAD["Attempt"](1, "A", 7, rid="r1")
        after, reply = UPLOAD["serve"](history, UPLOAD["Message"]("put", 1, a, mark=0), mark=1)
        self.assertEqual((reply.kind, reply.echo, reply.mark, after), ("restored", True, 1, history))
        self.assertEqual(UPLOAD["answer"](reply)["code"], "restored")

    def test_server_keeps_no_id_on_a_restored_refusal(self):
        history = (UPLOAD["INITIAL"],)
        a = UPLOAD["Attempt"](1, "A", 7, rid="r1")
        same, reply = UPLOAD["serve"](history, UPLOAD["Message"]("put", 1, a, mark=0), mark=1)
        after, again = UPLOAD["serve"](same, UPLOAD["Message"]("put", 2, a, mark=1), mark=1)
        self.assertEqual((reply.kind, again.kind, after[-1].revision), ("restored", "ok", 8))

    def test_create_server_judges_the_mark_after_the_request_id(self):
        server = CREATE["Server"](mark=1, stamps=frozenset({("c1", 1)}), node=CREATE["Node"](CREATE["Payload"]()))
        msg = CREATE["Message"]("create", 1, CREATE["NOTE_ID"], CREATE["Payload"](), "c1", mark=0)
        _, reply = server.handle(msg)
        self.assertEqual((reply.kind, reply.mark), ("replay", 1))
        _, reply = CREATE["Server"](mark=1).handle(replace(msg, rid="c2"))
        self.assertEqual((reply.kind, reply.echo, reply.mark), ("restored", True, 1))

    # Rules 3 and 4.
    @staticmethod
    def read(c, mark=1):
        """The sync's own read, answered under MARK, for the sync now due on C (its round, round 4)."""
        return UPLOAD["Message"]("mark", UPLOAD["SYNC"], c.sync_round, mark=mark)

    def test_upload_restored_refusal_brings_a_sync_whose_read_holds_the_request(self):
        w = self.up("backup", "save A", "dispatch", "restore", "serve 1", "deliver 1")
        c = w.client
        # The refusal's mark is not taken: a sync is due, and nothing else changes.
        self.assertEqual((c.phase, c.held, c.synced, c.suspect, [m.kind for m in w.wire]),
                         ("waiting", False, 0, 1, []))
        w = self.up("sync", start=w)
        self.assertEqual([(m.kind, m.token) for m in w.wire], [("sync", UPLOAD["SYNC"])])
        w = self.up("serve 0", "deliver 0", start=w)
        c = w.client
        self.assertEqual((c.phase, c.held, c.synced, c.left, c.suspect, [m.kind for m in w.wire]),
                         ("checking", True, 1, frozenset({0}), None, ["get"]))

    def test_upload_answer_of_the_replaced_database_settles_nothing(self):
        # Our write landed after the backup; the restore lost it. Its 200, made by the replaced database,
        # arrives after the client synced: it settles nothing (the write is held, the head read again).
        w = self.up("save A", "dispatch", "backup", "serve 1", "restore", "recover")
        late = next(m for m in w.wire if m.kind == "ok")
        w = self.up("serve 2", "deliver 2", "sync", "serve 0", "deliver 0", start=w)   # the resend refused restored; the sync
        self.assertEqual((late.mark, w.client.held, w.client.left), (0, True, frozenset({0})))
        before = w.client
        after, effect = before.receive(late)
        self.assertEqual((after, effect), (before, None))

    def test_upload_answer_showing_another_mark_settles_nothing_until_the_syncs_read(self):
        a = UPLOAD["Attempt"](1, "A", 7, rid="r1", mark=0, was=UPLOAD["INITIAL"])
        c = UPLOAD["Client"](local="A", generation=1, phase="waiting", attempt=a, token=1, sends=1)
        after, effect = c.receive(UPLOAD["Message"]("stale", 1, None, True, "r1", 1))
        self.assertEqual((after, effect), (replace(c, suspect=1, sync_round=1), None))
        after, effect = after.receive(self.read(after))
        self.assertEqual((after.phase, after.outcome, after.held, after.synced, effect and effect.kind),
                         ("checking", None, True, 1, "get"))

    def test_upload_answer_of_a_mark_the_syncs_read_does_not_show_was_late(self):
        # The sync's read shows the mark synced to: the answer that brought it came from a database a
        # restore replaced. Its mark is left; nothing is held.
        a = UPLOAD["Attempt"](1, "A", 7, rid="r1", mark=1, was=UPLOAD["INITIAL"])
        c = UPLOAD["Client"](local="A", generation=1, phase="waiting", attempt=a, token=1, sends=1, mark=1, synced=1)
        after, _ = c.receive(UPLOAD["Message"]("stale", 1, None, True, "r1", 0))
        after, effect = after.receive(self.read(after))
        self.assertEqual((after, effect), (replace(c, left=frozenset({0}), sync_round=1), None))

    def test_upload_replay_showing_the_new_mark_lands_through_the_lookup(self):
        # Rule 5: a replay with the new mark means it landed; the client learns it by the sync, then the
        # lookup the hold asks (the replay itself came before the sync's read, so its mark was not taken).
        a = UPLOAD["Attempt"](1, "A", 7, rid="r1", mark=0, was=UPLOAD["INITIAL"])
        c = UPLOAD["Client"](local="A", generation=1, phase="waiting", attempt=a, token=1, sends=1)
        head = UPLOAD["INITIAL"]._replace(revision=8, text=None)
        after, _ = c.receive(UPLOAD["Message"]("replay", 1, (8, head), True, "r1", 1))
        self.assertEqual(after, replace(c, suspect=1, sync_round=1))
        after, effect = after.receive(self.read(after))
        self.assertEqual((after.held, effect.kind), (True, "get"))

    # Rule 5.
    def test_upload_held_request_asks_the_lookup_before_anything_is_sent(self):
        w = self.up("backup", "save A", "dispatch", "restore", "serve 1", "deliver 1", "sync", "serve 0", "deliver 0", "serve 2",
                    "deliver 2")
        self.assertEqual(([(m.kind, m.data) for m in w.wire], w.client.phase, w.client.held),
                         ([("lookup", "r1")], "looking", True))

    def test_upload_node_as_it_was_sends_the_same_request_with_the_new_mark(self):
        w = self.up("backup", "save A", "dispatch", "restore", "serve 1", "deliver 1", "sync", "serve 0", "deliver 0", "serve 2",
                    "deliver 2", "serve 3", "deliver 3")
        put = w.wire[0]
        self.assertEqual((put.kind, put.data.rid, put.mark, w.client.held, w.client.mark), ("put", "r1", 1, False, 1))
        w = self.up("serve 4", "deliver 4", start=w)
        self.assertEqual((w.client.state, w.history[-1].text, w.history[-1].revision), ("clean", "A", 8))

    def test_upload_node_not_as_it_was_merges_as_after_a_412(self):
        w = self.up("backup", "save A", "dispatch", "restore", "serve 1", "peer tags", "deliver 1", "sync", "serve 0", "deliver 0",
                    "serve 2", "deliver 2", "serve 3", "deliver 3")
        c = w.client
        self.assertEqual((c.phase, c.held, c.base.revision, c.conflict.tags), ("merging", False, 7, ("office",)))
        self.assertFalse(any(m.kind == "put" for m in w.wire))

    def test_upload_node_with_the_same_revision_and_other_content_is_not_as_it_was(self):
        # The same revision alone is not the node as it was: a peer's write of another text at 8.
        a = UPLOAD["Attempt"](2, "B", 8, rid="r2", mark=0, was=UPLOAD["INITIAL"]._replace(revision=8, text="A"))
        head = UPLOAD["INITIAL"]._replace(revision=8, text="peer")
        c = UPLOAD["Client"](local="B", generation=2, phase="looking", attempt=a, token=3, conflict=head, sends=1,
                             base=a.was, held=True, synced=1, left=frozenset({0}))
        after, effect = c.receive(UPLOAD["Message"]("unknown", 3, mark=1))
        self.assertNotEqual(effect and effect.kind, "put")
        self.assertEqual((after.phase, after.held), ("review", False))

    def test_upload_backup_holding_our_landed_write_is_neither_lost_nor_applied_twice(self):
        # The server's review: the backup holds our write whose answer was lost.
        w = self.up("save A", "dispatch", "serve 1", "drop 1", "backup", "restore", "recover", "serve 2",
                    "deliver 2")
        self.assertEqual(w.client.suspect, 1)   # the replay shows the new mark: a sync, then rule 5's lookup
        w = self.drain(w)
        ours = [rid for _, rid in w.landed]
        self.assertEqual((w.client.state, w.client.base.text, ours, w.history[-1].revision, w.client.synced),
                         ("clean", "A", ["r1"], 8, 1))

    def test_upload_lookup_found_after_a_sync_takes_the_write_as_landed(self):
        a = UPLOAD["Attempt"](1, "A", 7, rid="r1", mark=0, was=UPLOAD["INITIAL"])
        head = UPLOAD["INITIAL"]._replace(revision=8, text="A")
        c = UPLOAD["Client"](local="A", generation=1, phase="looking", attempt=a, token=3, conflict=head, sends=1,
                             held=True, synced=1, left=frozenset({0}))
        after, effect = c.receive(UPLOAD["Message"]("found", 3, (8, head._replace(text=None)), mark=1))
        self.assertEqual((after.outcome, after.held, effect and effect.kind), (("r1", 8), False, "getrev"))

    def test_upload_write_from_a_base_read_before_the_sync_carries_that_base_mark(self):
        # Rule 2: the client synced to 1 at rest; its base, our write at 8, was read under 0 and the restore
        # lost it, and a peer wrote other text at 8. The next write sends 8 with 0: refused, held, never blind.
        ours = UPLOAD["INITIAL"]._replace(revision=8, text="A")
        peer = UPLOAD["INITIAL"]._replace(revision=8, text="peer")
        w = UPLOAD["World"](history=(UPLOAD["INITIAL"], peer), mark=1, restored=True,
                            client=UPLOAD["Client"](local="B", generation=2, base=ours, ids=1, mark=0, synced=1,
                                                    left=frozenset({0})))
        w = self.up("dispatch", start=w)
        self.assertEqual((w.wire[0].kind, w.wire[0].data.expected, w.wire[0].mark), ("put", 8, 0))
        w = self.up("serve 1", "deliver 1", start=w)
        self.assertEqual((w.history[-1], w.client.held, w.client.phase), (peer, True, "checking"))

    def test_upload_unknown_is_final_only_when_every_copy_carried_a_mark(self):
        a = UPLOAD["Attempt"](1, "A", 7, rid="r1", mark=None, was=UPLOAD["INITIAL"])
        c = UPLOAD["Client"](local="A", generation=1, phase="looking", attempt=a, token=3,
                             conflict=UPLOAD["INITIAL"], sends=1, held=True, synced=1, left=frozenset({0}))
        after, effect = c.receive(UPLOAD["Message"]("unknown", 3, mark=1))
        self.assertEqual((after.phase, after.result, effect), ("review", Review("unresolved"), None))

    def test_upload_given_up_unknown_after_a_sync_is_final_only_when_marked(self):
        r1 = UPLOAD["Attempt"](1, "huge", 7, rid="r1", mark=None)
        a = UPLOAD["Attempt"](2, "A", 7, rid="r2", mark=0, was=UPLOAD["INITIAL"])
        c = UPLOAD["Client"](local="A", generation=2, phase="looking", attempt=a, token=3, sends=1,
                             conflict=UPLOAD["INITIAL"], given_up=(("r1", 7, True, None),), kept=(r1,),
                             held=True, synced=1, left=frozenset({0}))
        after, effect = c.receive(UPLOAD["Message"]("unknown", 3, mark=1))
        # r1 had a copy with no mark: it may land yet, so it is kept unknown; the held request is asked next.
        self.assertEqual((after.given_up, effect.kind, effect.data), ((("r1", 7, True, "unknown"),), "lookup", "r2"))

    def test_upload_server_that_shows_no_mark_is_judged_as_before(self):
        a = UPLOAD["Attempt"](1, "A", 7, rid="r1", mark=0, was=UPLOAD["INITIAL"])
        c = UPLOAD["Client"](local="A", generation=1, phase="waiting", attempt=a, token=1, sends=1, covered=True)
        after, effect = c.receive(UPLOAD["Message"]("stale", 1, None, True, "r1", None))
        self.assertEqual((after.phase, after.held, after.synced, after.outcome, effect.kind),
                         ("checking", False, 0, ("r1", None), "get"))

    def test_marks_are_judged_from_the_answer_alone(self):
        # The M1r2 review, round 2: no client rule may read a mark the client did not receive in an answer.
        # The functions upload and create judge marks with have the record and the answer as their only
        # parameters, and no function in either model has one for the database's mark "now". A check of
        # names, not of what a body reads (round 3, S3-2): each delivery passes the client the answer only.
        here = Path(__file__).resolve().parent
        mark_functions(self, here / "check-note-upload.py", {"receive": ["self", "msg"], "judge_mark": ["self", "msg"],
                                                             "synced_read": ["self", "msg"], "unjudged": ["c", "msg"]})
        mark_functions(self, here / "check-note-create.py", {"receive": ["self", "msg"], "judge_mark": ["self", "msg"],
                                                             "synced_read": ["self", "msg"], "unjudged": ["c", "msg"]})

    # The M1r2 review's S1 path for upload, kept: two peer acts, one each side of the restore.
    REVIEW = UPLOAD["Bounds"](peers=2, restores=1, refusable=False)

    def test_upload_record_living_through_a_sync_reads_the_head_again(self):
        # A merge decided against a head of the replaced database (a peer's title, which the restore undid).
        # The sync is learnt while the record waits, from a duplicate copy's restored refusal: nothing read
        # under the old mark is kept. The request is held and the head read again under the new one.
        w = UPLOAD["World"]()
        for event in ("backup", "save A", "dispatch", "recover", "peer title", "serve 2", "deliver 2", "serve 3",
                      "deliver 3", "restore", "serve 1"):
            w = UPLOAD["step"](w, event, self.REVIEW)
        self.assertEqual((w.client.phase, w.client.conflict.title), ("merging", "Theirs"))
        for event in ("deliver 1", "sync", "serve 0", "deliver 0"):
            w = UPLOAD["step"](w, event, self.REVIEW)
        c = w.client
        self.assertEqual((c.phase, c.held, c.synced, c.conflict, c.outcome, [m.kind for m in w.wire]),
                         ("checking", True, 1, None, None, ["get"]))
        # The rest of the reviewer's path: a peer's write after the restore. Read under the new mark, the
        # node is not as it was: lost to the restore, decided from the node it was made from. Nothing blind.
        for event in ("peer peer", "serve 4", "deliver 4", "serve 5", "deliver 5"):
            w = UPLOAD["step"](w, event, self.REVIEW)
        c = w.client
        self.assertEqual((c.phase, c.result, c.base, c.conflict.text, c.held, w.wire),
                         ("review", Review("prose"), UPLOAD["INITIAL"], "peer", False, ()))
        self.assertEqual(self.drain(w).history, w.history)

    def test_upload_restored_showing_no_mark_brings_a_sync(self):
        # A 412 restored to a copy with the mark synced to, its mark stripped by a proxy: the database's mark
        # is another, a sign of a restore with no mark to read. A sync falls due and the answer is set aside;
        # the sync's read decides (round 3, S3-3). The read shows the new mark: a restore, the request held.
        a = UPLOAD["Attempt"](1, "A", 7, rid="r1", mark=0, was=UPLOAD["INITIAL"])
        c = UPLOAD["Client"](local="A", generation=1, phase="waiting", attempt=a, token=1, sends=1)
        after, effect = c.receive(UPLOAD["Message"]("restored", 1, None, True, "r1", None))
        self.assertEqual((after, effect), (replace(c, suspect=UPLOAD["UNSHOWN"], sync_round=1), None))
        after, effect = after.receive(self.read(after))
        self.assertEqual((after.synced, after.left, after.held, after.phase, after.suspect, effect and effect.kind),
                         (1, frozenset({0}), True, "checking", None, "get"))

    def test_upload_restored_showing_no_mark_to_a_base_from_before_the_sync_holds_it(self):
        # The copy carried its base's older mark: any database refuses it, as one showing the mark synced to
        # would. The request is held and the node read again; the mark synced to is kept, and no sync is due.
        a = UPLOAD["Attempt"](1, "A", 7, rid="r1", mark=0, was=UPLOAD["INITIAL"])
        c = UPLOAD["Client"](local="A", generation=1, phase="waiting", attempt=a, token=1, sends=1, mark=0,
                             synced=1, left=frozenset({0}))
        after, effect = c.receive(UPLOAD["Message"]("restored", 1, None, True, "r1", None))
        self.assertEqual((after.synced, after.left, after.held, after.phase, after.suspect, effect and effect.kind),
                         (1, frozenset({0}), True, "checking", None, "get"))

    # While a sync is due, no answer settles anything (the M1r2 review, round 3, S1-A).
    def test_upload_late_answer_of_the_replaced_database_is_set_aside_while_a_sync_is_due(self):
        # Our write lands after the backup; its 200 is delayed; the restore refuses a copy: a sync is due.
        # Then the delayed 200, showing the mark still synced to, arrives: set aside, its request still out.
        # The sync's read shows the restore: the request is held, looked up, and sent again as it was.
        w = self.up("backup", "save A", "dispatch", "serve 1", "recover", "restore", "serve 2", "deliver 2")
        self.assertEqual((w.client.suspect, w.wire[0].kind, w.wire[0].mark), (1, "ok", 0))
        before = w.client
        w = self.up("deliver 1", start=w)
        self.assertEqual(w.client, before)
        w = self.up("sync", "serve 0", "deliver 0", start=w)
        self.assertEqual((w.client.held, w.client.phase, w.client.synced), (True, "checking", 1))
        w = self.drain(w)
        self.assertEqual((w.client.state, w.client.base.revision, w.history[-1].text, sorted(w.landed)),
                         ("clean", 8, "A", [(8, "r1")]))

    def test_upload_answer_showing_the_mark_synced_to_is_set_aside_while_a_sync_is_due(self):
        # The sync's read decides the same mark: the answer that brought it was late. The 200 set aside
        # meanwhile is not lost: its request is sent again with its ID and replayed.
        a = UPLOAD["Attempt"](1, "A", 7, rid="r1", mark=0, was=UPLOAD["INITIAL"])
        c = UPLOAD["Client"](local="A", generation=1, phase="waiting", attempt=a, token=1, sends=1, suspect=1)
        landed = UPLOAD["INITIAL"]._replace(revision=8, text="A")
        after, effect = c.receive(UPLOAD["Message"]("ok", 1, landed, True, "r1", 0))
        self.assertEqual((after, effect), (c, None))
        after, effect = after.receive(self.read(after, 0))
        self.assertEqual((after, effect), (replace(c, suspect=None, left=frozenset({1})), None))

    # A sync whose read shows no mark ends visibly (round 3, S2-C).
    def test_upload_sync_whose_read_shows_no_mark_stalls_after_its_budget(self):
        w = self.up("backup", "save A", "dispatch", "restore", "serve 1", "deliver 1",
                    start=replace(UPLOAD["World"](), strips="sync"))
        self.assertEqual(w.client.suspect, 1)
        for _ in range(UPLOAD["SYNC_BUDGET"]):
            w = self.up("sync", "serve 0", "deliver 0", start=w)
            self.assertEqual((w.client.suspect, w.client.sync_stalled), (1, None))
        w = self.up("sync", start=w)
        self.assertEqual((w.client.sync_stalled, w.wire, w.client.phase), ("unanswered", (), "waiting"))
        self.assertNotIn("sync", [e for e, _ in UPLOAD["edges"](w, self.RESTORE)])
        # The person resumes: the reads go again; a read that shows the mark decides.
        w = self.up("resume sync", "sync", "serve 0", start=w)
        w = replace(w, wire=(w.wire[0]._replace(mark=1),))
        w = self.up("deliver 0", start=w)
        self.assertEqual((w.client.suspect, w.client.sync_sends, w.client.held, w.client.synced), (None, 0, True, 1))

    # While a sync is due a Note sends nothing but the sync's read (the M1r2 review, round 4, S2-1).
    def test_upload_sends_wait_while_a_sync_is_due(self):
        # The review's path: a refused copy brings a sync; the Note's timer falls due again and again. Each
        # resend waits, so no attempt is spent and no stall hides the sync; once it decides, the work goes on.
        w = self.up("backup", "save A", "dispatch", "restore", "serve 1", "deliver 1")
        names = [e for e, _ in UPLOAD["edges"](w, self.RESTORE)]
        self.assertEqual(("recover" in names, "recover waits" in names), (False, True))
        waited = self.up("recover waits", start=w)   # a send may have landed: noted; nothing sent, nothing spent
        self.assertEqual((waited.wire, waited.client.sends, waited.client.unresolved), (w.wire, 1, True))
        w = self.up("sync", "serve 0", "deliver 0", start=w)
        self.assertEqual((w.client.phase, w.client.held, w.client.sends, w.client.result), ("checking", True, 2, None))
        end = self.drain(w)
        self.assertEqual((end.client.state, end.history[-1].text), ("clean", "A"))

    def test_upload_a_401_to_the_syncs_read_stalls_it_as_any_401(self):
        c = UPLOAD["Client"](suspect=1)
        after, effect = c.receive(UPLOAD["Message"]("401", UPLOAD["SYNC"], "sync"))
        self.assertEqual((after, effect), (replace(c, sync_stalled="401"), None))

    def test_upload_a_read_of_an_earlier_sync_decides_nothing(self):
        # Round 4: two reads can be out; one sent for an earlier sync was served before the answer that brought
        # this one, so it shows an older database: it decides nothing.
        c = UPLOAD["Client"](synced=0, suspect=1, sync_round=2)
        after, effect = c.receive(UPLOAD["Message"]("mark", UPLOAD["SYNC"], 1, mark=0))
        self.assertEqual((after, effect), (c, None))

    # The sync table's rows for a read answered after the stall (round 5, S2-A): each combination of its facts
    # the models take, so none is left to a catch-all.
    def test_upload_a_stalled_syncs_late_read_of_an_earlier_round_decides_nothing(self):
        c = UPLOAD["Client"](synced=1, suspect=0, sync_round=2, sync_sends=4, sync_stalled="unanswered")
        for shown in (1, 0):
            self.assertEqual(c.receive(UPLOAD["Message"]("mark", UPLOAD["SYNC"], 1, mark=shown)), (c, None))

    def test_upload_a_stalled_syncs_read_showing_the_mark_synced_to_was_late_not_a_restore(self):
        a = UPLOAD["Attempt"](1, "A", 7, rid="r1", mark=1, was=UPLOAD["INITIAL"])
        c = UPLOAD["Client"](local="A", generation=1, phase="waiting", attempt=a, token=3, sends=1, mark=1, synced=1,
                             suspect=0, sync_round=2, sync_sends=4, sync_stalled="unanswered")
        after, effect = c.receive(self.read(c, 1))
        self.assertEqual((after, effect), (replace(c, suspect=None, left=frozenset({0}), sync_sends=0,
                                                   sync_stalled=None), None))

    def test_upload_a_read_while_no_sync_is_due_decides_nothing(self):
        c = UPLOAD["Client"](synced=None)
        self.assertEqual(c.receive(self.read(c, 1)), (c, None))

    def test_upload_a_resume_while_a_sync_is_due_is_kept(self):
        # Round 5, S3-3: the person resumes a stalled Note while the sync is due; the stall is left at once and
        # the request waits for the sync; once it decides, the Note goes on with no second resume.
        a = UPLOAD["Attempt"](1, "A", 7, rid="r1", mark=0, was=UPLOAD["INITIAL"])
        c = UPLOAD["Client"](local="A", generation=1, phase="stalled", stage="waiting", result="budget", attempt=a,
                             token=1, sends=4, suspect=1, sync_round=1, covered=True)
        w = replace(UPLOAD["World"](), client=c, requests=frozenset({("r1", a)}), attempt="r1", put=True)
        w = self.up("resume while syncing", start=w)
        self.assertEqual((w.client.phase, w.client.result, w.client.sends, w.wire), ("waiting", None, 0, ()))
        w = self.up("sync", "serve 0", start=w)
        w = replace(w, wire=(w.wire[0]._replace(mark=0),))
        w = self.up("deliver 0", start=w)
        self.assertEqual((w.client.suspect, w.client.phase), (None, "waiting"))
        self.assertIn("recover", [e for e, _ in UPLOAD["edges"](w, self.RESTORE)])
        self.assertEqual(self.drain(w).client.state, "clean")

    def test_upload_a_retry_while_a_sync_is_due_is_kept(self):
        # Round 5, S3-3: the person retries a refused save while the sync is due: the refusal is left at once,
        # the save pending; once the sync decides, it is dispatched with no second retry.
        a = UPLOAD["Attempt"](1, "A", 7, rid="r1", mark=0, was=UPLOAD["INITIAL"])
        c = UPLOAD["Client"](local="A", generation=1, phase="refused", refused=a, error="400",
                             given_up=(("r1", 7, True, None),), kept=(a,), suspect=1, sync_round=1, ids=1)
        w = replace(UPLOAD["World"](), client=c, requests=frozenset({("r1", a)}), abandoned=frozenset({"r1"}),
                    barred=True)
        w = self.up("retry while syncing", start=w)
        self.assertEqual((w.client.phase, w.client.state, w.wire), ("idle", "pending", ()))
        w = self.up("sync", "serve 0", start=w)
        w = replace(w, wire=(w.wire[0]._replace(mark=0),))
        w = self.up("deliver 0", start=w)
        self.assertIn("dispatch", [e for e, _ in UPLOAD["edges"](w, self.RESTORE)])

    def test_upload_a_syncs_read_answered_after_the_stall_decides(self):
        # Two reads were out; the budget stalled the sync; the late one answers, showing the mark: it decides.
        c = UPLOAD["Client"](suspect=1, sync_sends=4, sync_stalled="unanswered")
        after, effect = c.receive(self.read(c))
        self.assertEqual((after.suspect, after.synced, after.sync_stalled, after.sync_sends, after.left),
                         (None, 1, None, 0, frozenset({0})))

    def test_upload_a_proxy_that_strips_every_mark_stalls_the_sync(self):
        # Every mark stripped after one was learnt (round 3, S3-3): the restored refusal brings a sync whose
        # read shows none; the sync stalls after its budget, and the drain ends there, nothing blind.
        w = self.up("backup", "save A", "dispatch", "restore", "serve 1", "deliver 1",
                    start=replace(UPLOAD["World"](), strips="all"))
        self.assertEqual(w.client.suspect, UPLOAD["UNSHOWN"])
        settled = set()
        UPLOAD["check_recovery"](w, settled)
        end = next(v for v in settled if v.client.sync_stalled)
        self.assertEqual((end.client.phase, end.client.suspect, end.landed), ("waiting", UPLOAD["UNSHOWN"], frozenset()))

    # The hold forgets what the database the restore replaced settled (M1r2 review, S2-3).
    def test_upload_record_meeting_the_new_mark_is_held_and_reads_the_head(self):
        # A merge decided on a head of the replaced database; a given-up write's 200, made by the database
        # now serving, shows the new mark: set aside, a sync; its read holds the record and reads the head.
        r1 = UPLOAD["Attempt"](1, "B", 7, rid="r1", mark=0, was=UPLOAD["INITIAL"])
        a = UPLOAD["Attempt"](2, "A", 7, rid="r2", mark=0, was=UPLOAD["INITIAL"])
        old = UPLOAD["INITIAL"]._replace(revision=8, text="peer")
        c = UPLOAD["Client"](local="A", generation=2, phase="merging", attempt=a, token=3, conflict=old,
                             given_up=(("r1", 7, True, None),), kept=(r1,), result=UPLOAD["Doc"]("A", ("work",), "Note"))
        landed = UPLOAD["INITIAL"]._replace(revision=8, text="B")
        after, effect = c.receive(UPLOAD["Message"]("ok", 1, landed, True, "r1", 1))
        self.assertEqual((after, effect), (replace(c, suspect=1, sync_round=1), None))
        after, effect = after.receive(self.read(after))
        self.assertEqual((after.phase, after.held, after.synced, after.conflict, after.given_up,
                          effect and effect.kind), ("checking", True, 1, None, (("r1", 7, True, None),), "get"))

    def test_upload_hold_asks_every_given_up_id_anew(self):
        r1 = UPLOAD["Attempt"](1, "B", 7, rid="r1", mark=0, was=UPLOAD["INITIAL"])
        a = UPLOAD["Attempt"](2, "A", 7, rid="r2", mark=0, was=UPLOAD["INITIAL"])
        c = UPLOAD["Client"](local="A", generation=2, phase="waiting", attempt=a, token=3, sends=1,
                             given_up=(("r1", 7, True, 8),), kept=(r1,), suspect=1)
        after, effect = c.receive(self.read(c))
        self.assertEqual((after.held, after.given_up, effect.kind), (True, (("r1", 7, True, None),), "get"))

    def test_upload_hold_forgets_a_landing_the_replaced_database_showed(self):
        # Our write landed at 8 under the old mark, written over since: its copy is being read. The sync
        # forgets that landing: the lookup asks the database now serving.
        a = UPLOAD["Attempt"](1, "A", 7, rid="r1", mark=0, was=UPLOAD["INITIAL"])
        c = UPLOAD["Client"](local="A", generation=1, phase="fetching", attempt=a, token=3, sends=2,
                             outcome=("r1", 8), suspect=1)
        after, effect = c.receive(self.read(c))
        self.assertEqual((after.held, after.outcome, after.phase, effect.kind), (True, None, "checking", "get"))

    def test_upload_late_restored_of_an_old_copy_after_the_release_is_dropped(self):
        # Two copies with the old mark; the first's restored refusal holds the request, its lookup releases
        # it, and the same request goes with the new mark. The second old copy's refusal comes after: it
        # settles nothing (rule 5's unknown_request would not be final while the new copy is out).
        w = self.up("backup", "save A", "dispatch", "recover", "restore", "serve 1", "deliver 1", "sync", "serve 0", "deliver 0",
                    "serve 3", "deliver 3", "serve 4", "deliver 4", "resume")
        self.assertEqual(sorted((m.kind, m.token, m.mark) for m in w.wire), [("put", 2, 0), ("put", 5, 1)])
        w = self.up("serve 2", start=w)
        before = w.client
        w = self.up("deliver 2", start=w)
        self.assertEqual((w.client, [m.token for m in w.wire]), (before, [5]))
        self.assertEqual(self.drain(w).client.state, "clean")

    def test_create_restored_showing_no_mark_brings_a_sync(self):
        # A 412 restored a proxy stripped the mark from: a restore, or a late copy's refusal; the client
        # cannot tell, so a sync falls due and the answer is set aside (round 3, S3-3). The read decides.
        c = CREATE["Client"](phase="creating", uid=CREATE["NOTE_ID"], local=CREATE["Payload"](),
                             frozen=CREATE["Payload"](), rid="c1", ids=1, live=1, covered=True)
        after = c.receive(CREATE["Message"]("restored", 1, CREATE["NOTE_ID"], None, "c1", True, None))
        self.assertEqual(after, replace(c, suspect=CREATE["UNSHOWN"], sync_round=1))
        read = after.receive(CREATE["Message"]("mark", CREATE["SYNC"], CREATE["NOTE_ID"], after.sync_round, mark=1))
        self.assertEqual((read.synced, read.left, read.held, read.phase), (1, frozenset({0}), True, "checking"))
        same = after.receive(CREATE["Message"]("mark", CREATE["SYNC"], CREATE["NOTE_ID"], after.sync_round, mark=0))
        self.assertEqual(same, replace(c, sync_round=1))

    def test_create_late_answer_of_the_replaced_database_is_set_aside_while_a_sync_is_due(self):
        # The M1r2 review, round 3 (S1-A): our create made the node after the backup, its 201 delayed; the
        # restore refuses a copy and a sync falls due; the delayed 201, showing the mark still synced to,
        # is set aside. The sync's read shows the restore: the create is held, looked up, and sent again.
        w = self.cr("capture", "connect", "backup", "dispatch", "serve 1", "restart/timeout", "dispatch", "restore",
                    "serve 2", "deliver 2")
        before = w.client
        w = CREATE["step"](w, "deliver 1", self.CREATE_RESTORE)
        self.assertEqual((w.client, before.suspect), (before, 1))
        for event in ("sync", "serve 0", "deliver 0"):
            w = CREATE["step"](w, event, self.CREATE_RESTORE)
        self.assertEqual((w.client.phase, w.client.held, w.client.synced), ("checking", True, 1))
        known = set()
        CREATE["settle"](w, known)
        end = next(v for v in known if not v.wire and v.client.phase in CREATE["ENDS"])
        self.assertEqual((end.client.phase, end.server.node is not None, end.maker, end.client.outcome),
                         ("established", True, "c1", ("c1", 1)))

    def test_create_sync_whose_read_shows_no_mark_stalls_after_its_budget(self):
        # Round 3, S2-C: the read shows no mark (a proxy strips it on that route): sent again within its
        # budget, then the sync stalls, visibly; the person resumes it.
        w = CREATE["World"](server=CREATE["Server"](), client=CREATE["Client"](), flagged=True, strips="sync")
        for event in ("capture", "connect", "backup", "dispatch", "restore", "serve 1", "deliver 1"):
            w = CREATE["step"](w, event, self.CREATE_RESTORE)
        self.assertEqual(w.client.suspect, 1)
        for _ in range(CREATE["SYNC_BUDGET"]):
            for event in ("sync", "serve 0", "deliver 0"):
                w = CREATE["step"](w, event, self.CREATE_RESTORE)
        w = CREATE["step"](w, "sync", self.CREATE_RESTORE)
        self.assertEqual((w.client.sync_stalled, w.client.suspect, w.wire), ("unanswered", 1, ()))
        known = set()
        CREATE["settle"](w, known)
        self.assertTrue(all(v.client.sync_stalled for v in known))
        w = CREATE["step"](w, "resume sync", self.CREATE_RESTORE)
        self.assertEqual((w.client.sync_stalled, w.client.sync_sends), (None, 0))

    def test_create_dispatch_waits_while_a_sync_is_due(self):
        # Round 4, S2-1: a create restarted while a sync is due waits for it; once the sync decides it goes.
        w = self.cr("capture", "connect", "backup", "dispatch", "restore", "serve 1", "deliver 1", "restart/timeout")
        names = [e for e, _ in CREATE["enabled"](w, self.CREATE_RESTORE)]
        self.assertEqual(("dispatch" in names, "dispatch waits" in names, w.client.suspect), (False, True, 1))
        for event in ("sync", "serve 0", "deliver 0"):
            w = CREATE["step"](w, event, self.CREATE_RESTORE)
        self.assertIn("dispatch", [e for e, _ in CREATE["enabled"](w, self.CREATE_RESTORE)])

    def test_create_a_401_to_the_syncs_read_stalls_it_and_a_late_read_decides(self):
        c = CREATE["Client"](suspect=1)
        self.assertEqual(c.receive(CREATE["Message"]("401", CREATE["SYNC"], CREATE["NOTE_ID"])),
                         replace(c, sync_stalled="401"))
        stalled = replace(c, sync_sends=4, sync_stalled="unanswered")
        after = stalled.receive(CREATE["Message"]("mark", CREATE["SYNC"], CREATE["NOTE_ID"], stalled.sync_round,
                                                  mark=1))
        self.assertEqual((after.suspect, after.synced, after.sync_stalled), (None, 1, None))

    def test_create_answers_while_a_sync_is_due_or_stalled_settle_nothing(self):
        # M1d3b: while a sync is due or stalled, an answer showing another mark, a restored refusal showing
        # none, or an answer showing none is set aside: its request stays out, and the sync is as it was.
        # Sync keys the explorations reach that no named run did.
        N, M = CREATE["NOTE_ID"], CREATE["Message"]
        held = CREATE["Client"](phase="checking", uid=N, local=CREATE["Payload"](), frozen=CREATE["Payload"](),
                                rid="c1", ids=1, live=4, sends=1, covered=True, unresolved=True, held=True,
                                synced=1, left=frozenset({0}), suspect=2, sync_round=1)
        creating = replace(held, phase="creating", held=False, synced=0, left=frozenset())
        for stalled in (None, "unanswered"):
            for c, msg in ((held, M("404", 4, N, mark=3)), (creating, M("restored", 4, N, None, "c1", True)),
                           (held, M("503", 4, N))):
                c = replace(c, sync_stalled=stalled)
                with self.subTest(stalled=stalled, answer=msg.kind):
                    self.assertEqual(c.receive(msg), c)

    def test_create_a_syncs_read_answered_after_it_stalled_or_decided(self):
        # M1d3b: the sync's own read, answered after the sync stalled, its budget spent: the first mark
        # decides it; no mark leaves it stalled, and a 401 leaves it stalled for the key. Once synced, no read
        # decides anything, whatever it shows. Sync keys the explorations reach that no named run did.
        N, M, S = CREATE["NOTE_ID"], CREATE["Message"], CREATE["SYNC"]
        stalled = CREATE["Client"](synced=None, suspect=1, sync_round=1, sync_sends=4, sync_stalled="unanswered")
        self.assertEqual(stalled.receive(M("mark", S, N, 1, mark=1)),
                         replace(stalled, synced=1, suspect=None, sync_sends=0, sync_stalled=None))
        self.assertEqual(stalled.receive(M("mark", S, N, 1)), stalled)
        self.assertEqual(stalled.receive(M("401", S, N)), replace(stalled, sync_stalled="401"))
        synced = CREATE["Client"](synced=1, left=frozenset({0}), sync_round=1)
        for msg in (M("mark", S, N, 1, mark=2), M("mark", S, N, 1), M("mark", S, N, 1, mark=1),
                    M("mark", S, N, 0, mark=2), M("401", S, N)):
            with self.subTest(read=msg):
                self.assertEqual(synced.receive(msg), synced)

    def test_create_a_read_of_an_earlier_sync_decides_nothing(self):
        c = CREATE["Client"](synced=0, suspect=1, sync_round=2)
        self.assertEqual(c.receive(CREATE["Message"]("mark", CREATE["SYNC"], CREATE["NOTE_ID"], 1, mark=0)), c)

    def test_create_a_stalled_syncs_late_reads(self):
        # Round 5, S2-A: a read of an earlier round decides nothing; one of this round showing the mark synced to
        # was late; a read while no sync is due decides nothing.
        c = CREATE["Client"](synced=1, suspect=0, sync_round=2, sync_sends=4, sync_stalled="unanswered")
        for rnd, shown, want in ((1, 1, c), (1, 0, c),
                                 (2, 1, replace(c, suspect=None, left=frozenset({0}), sync_sends=0, sync_stalled=None))):
            self.assertEqual(c.receive(CREATE["Message"]("mark", CREATE["SYNC"], CREATE["NOTE_ID"], rnd, mark=shown)), want)
        idle = CREATE["Client"](synced=None)
        self.assertEqual(idle.receive(CREATE["Message"]("mark", CREATE["SYNC"], CREATE["NOTE_ID"], 0, mark=1)), idle)

    def test_create_a_crash_never_undoes_an_establishment(self):
        # Round 4, S3-1: the answer that establishes the Note is written durably: no crash goes back past it.
        w = self.cr("capture", "connect", "dispatch", "restart/timeout", "dispatch")
        self.assertIsNotNone(w.previous)   # a resend: a crash before its answer goes back to before it
        w = self.cr("capture", "connect", "dispatch", "restart/timeout", "dispatch", "serve 2", "deliver 2")
        self.assertEqual((w.client.phase, w.previous), ("established", None))
        self.assertNotIn("crash", [e for e, _ in CREATE["enabled"](w, self.CREATE_RESTORE)])

    def test_create_restored_create_is_sent_again_on_no_node(self):
        w = self.cr("capture", "connect", "backup", "dispatch", "restore", "serve 1", "deliver 1")
        self.assertEqual((w.client.phase, w.client.suspect, w.client.synced), ("creating", 1, 0))
        w = self.cr("capture", "connect", "backup", "dispatch", "restore", "serve 1", "deliver 1", "sync", "serve 0",
                    "deliver 0")
        self.assertEqual((w.client.phase, w.client.held, w.client.synced), ("checking", True, 1))
        w = self.cr("capture", "connect", "backup", "dispatch", "restore", "serve 1", "deliver 1", "sync", "serve 0",
                    "deliver 0", "dispatch", "serve 2", "deliver 2", "dispatch", "serve 3", "deliver 3")
        self.assertEqual((w.client.phase, w.client.held, w.client.rid), ("creating", False, "c1"))
        w = CREATE["step"](w, "dispatch", self.CREATE_RESTORE)
        self.assertEqual((w.wire[0].kind, w.wire[0].rid, w.wire[0].mark), ("create", "c1", 1))

    def test_create_held_create_found_is_ours(self):
        w = self.cr("capture", "connect", "dispatch", "serve 1", "drop 1", "backup", "restore", "restart/timeout",
                    "dispatch", "serve 2", "deliver 2")
        # The resent copy carries the old mark; the request ID is judged first: a replay showing the new
        # mark. Not taken from it: the sync's read shows the restore, and rule 5's lookup finds the create.
        self.assertEqual((w.client.phase, w.client.suspect), ("creating", 1))
        settled = set()
        CREATE["settle"](w, settled)
        end = next(v for v in settled if not v.wire and v.client.phase in CREATE["ENDS"])
        self.assertEqual((end.client.phase, end.client.outcome, end.client.synced), ("established", ("c1", 1), 1))

    def test_create_held_create_meeting_a_node_none_of_ours_made_reviews(self):
        c = CREATE["Client"](phase="looking", uid=CREATE["NOTE_ID"], local=CREATE["Payload"](),
                             frozen=CREATE["Payload"](), rid="c1", ids=1, live=4, covered=True, held=True,
                             synced=1, left=frozenset({0}), detail=CREATE["Node"](CREATE["Payload"](title="Other")))
        after = c.receive(CREATE["Message"]("unknown", 4, CREATE["NOTE_ID"], mark=1))
        self.assertEqual((after.phase, after.result, after.outcome), ("review", Review("identity"), ("c1", None)))

    def test_create_held_create_uncovered_reviews_on_unknown(self):
        # A copy sent while the flag was clear may have landed unstamped: its unknown_request is not final.
        c = CREATE["Client"](phase="looking", uid=CREATE["NOTE_ID"], local=CREATE["Payload"](),
                             frozen=CREATE["Payload"](), rid="c1", ids=1, live=4, covered=False, held=True,
                             synced=1, left=frozenset({0}), detail="none")
        after = c.receive(CREATE["Message"]("unknown", 4, CREATE["NOTE_ID"], mark=1))
        self.assertEqual((after.phase, after.result), ("review", Review("unresolved")))

    def test_create_answer_of_the_replaced_database_settles_nothing(self):
        c = CREATE["Client"](phase="checking", uid=CREATE["NOTE_ID"], local=CREATE["Payload"](),
                             frozen=CREATE["Payload"](), rid="c1", ids=1, live=4, held=True, synced=1,
                             left=frozenset({0}))
        node = CREATE["Node"](CREATE["Payload"]())
        self.assertEqual(c.receive(CREATE["Message"]("201", 1, CREATE["NOTE_ID"], node, "c1", True, 0)), c)

    # The first mark (M1r2 review, S2-2): an install from before the mark, on a server that shows it.
    BEFORE = UPLOAD["World"](client=UPLOAD["Client"](mark=None, synced=None))

    def test_upload_first_mark_is_confirmed_by_the_syncs_read(self):
        w = self.up("save A", "dispatch", start=self.BEFORE)
        self.assertEqual((w.wire[0].kind, w.wire[0].mark), ("put", None))   # rule 2: none held, none sent
        w = self.up("serve 1", "deliver 1", start=w)
        c = w.client
        # The first mark an answer shows is not taken from it: the sync's read confirms it first.
        self.assertEqual((c.state, c.synced, c.suspect), ("waiting", None, 0))
        w = self.up("sync", "serve 0", "deliver 0", start=w)
        self.assertEqual((w.client.synced, w.client.left, w.client.suspect), (0, frozenset(), None))
        w = self.drain(w)
        self.assertEqual((w.client.state, w.client.mark, [rid for _, rid in w.landed]), ("clean", 0, ["r1"]))

    def test_upload_base_held_from_before_the_mark_is_read_again_before_it_is_written(self):
        # Rule 1: synced to 0 by another Note's answer, this Note's base has no mark. The write waits for
        # the node read again; then it goes with the mark that read showed.
        start = replace(self.BEFORE, client=replace(self.BEFORE.client, synced=0))
        w = self.up("save A", "dispatch", start=start)
        self.assertEqual(([m.kind for m in w.wire], w.client.phase, w.client.unresolved), (["get"], "checking",
                                                                                           False))
        w = self.up("serve 1", "deliver 1", start=w)
        put = w.wire[0]
        self.assertEqual((put.kind, put.data.rid, put.mark, w.client.mark), ("put", "r1", 0, 0))
        w = self.up("serve 2", "deliver 2", start=w)
        self.assertEqual((w.client.state, w.history[-1].text, [rid for _, rid in w.landed]), ("clean", "A", ["r1"]))

    def test_upload_first_mark_either_order_ends_on_the_mark_the_syncs_read_shows(self):
        # No mark held; answers from both sides of a restore, in either order. No answer's mark is taken:
        # each brings a sync, and the read, sent after it, shows the database's mark since.
        a = UPLOAD["Attempt"](1, "A", 7, rid="r1", mark=None, was=UPLOAD["INITIAL"])
        c = UPLOAD["Client"](local="A", generation=1, phase="waiting", attempt=a, token=1, sends=1, mark=None,
                             synced=None)
        new = UPLOAD["Message"]("stale", 1, None, True, "r1", 1)
        old = new._replace(mark=0)
        # Live first, then late.
        x, _ = c.receive(new)
        x, _ = x.receive(self.read(x))
        self.assertEqual((x.synced, x.left), (1, frozenset()))
        x, _ = x.receive(old)
        self.assertEqual(x.suspect, 0)
        x, effect = x.receive(self.read(x))
        self.assertEqual((x, effect), (replace(c, synced=1, left=frozenset({0}), sync_round=2), None))
        # Late first, then live.
        y, _ = c.receive(old)
        y, _ = y.receive(self.read(y))
        self.assertEqual((y, y.receive(old)[0]), (replace(c, synced=1, left=frozenset({0}), sync_round=1),) * 2)

    def test_upload_landing_of_the_replaced_database_met_with_no_mark_ends_on_the_database_now(self):
        # The round-2 review's case: our write landed under 0, the restore lost it, and its 200 reaches a
        # client that holds no mark. It is not taken: the sync's read shows 1, and the same request, which
        # carried no mark, goes again and lands in the database now serving.
        w = self.up("backup", "save A", "dispatch", "serve 1", "restore", start=self.BEFORE)
        late = next(m for m in w.wire if m.kind == "ok")
        w = self.up("deliver 1", start=w)
        self.assertEqual((late.mark, w.client.state, w.client.suspect), (0, "waiting", 0))
        w = self.up("sync", "serve 0", "deliver 0", start=w)
        self.assertEqual((w.client.synced, w.client.left), (1, frozenset({0})))
        w = self.drain(w)
        self.assertEqual((w.client.state, w.client.base.text, w.history[-1].text, w.client.mark), ("clean", "A", "A", 1))

    def test_create_sent_with_no_mark_is_not_final_after_a_sync(self):
        # A covered create's unknown_request after a sync is final only if every copy carried a mark. One
        # sent before any mark was held carried none (`bare`): it may still land, so it reviews.
        w = CREATE["trace"]("capture", "connect", "dispatch", client=CREATE["Client"](synced=None))
        self.assertEqual((w.client.covered, w.wire[0].mark, w.client.bare), (True, None, True))
        c = CREATE["Client"](phase="looking", uid=CREATE["NOTE_ID"], local=CREATE["Payload"](),
                             frozen=CREATE["Payload"](), rid="c1", ids=1, live=4, covered=True, held=True, bare=True,
                             synced=1, left=frozenset({0}), detail="none")
        after = c.receive(CREATE["Message"]("unknown", 4, CREATE["NOTE_ID"], mark=1))
        self.assertEqual((after.phase, after.result), ("review", Review("unresolved")))

    def test_create_given_up_sent_with_no_mark_is_not_final_after_a_sync(self):
        c = CREATE["Client"](phase="looking", uid=CREATE["NOTE_ID"], local=CREATE["Payload"](),
                             frozen=CREATE["Payload"](), rid="c2", ids=2, live=4, covered=True, bare=True,
                             given_up=(("c1", None, True, None),), synced=1, left=frozenset({0}))
        after = c.receive(CREATE["Message"]("unknown", 4, CREATE["NOTE_ID"], mark=1))
        self.assertEqual(after.given_up, (("c1", None, True, "unknown"),))

    def test_create_first_mark_either_order_ends_on_the_mark_the_syncs_read_shows(self):
        c = CREATE["Client"](phase="creating", uid=CREATE["NOTE_ID"], local=CREATE["Payload"](),
                             frozen=CREATE["Payload"](), rid="c1", ids=1, live=1, covered=True, synced=None)
        node = CREATE["Node"](CREATE["Payload"]())
        old = CREATE["Message"]("201", 1, CREATE["NOTE_ID"], node, "c1", True, 0)
        def read(x):   # the sync's read for the sync now due on x (its round, round 4), showing 1
            return CREATE["Message"]("mark", CREATE["SYNC"], CREATE["NOTE_ID"], x.sync_round, mark=1)
        # Late first: not taken; the read shows 1; the late mark is left.
        after = c.receive(old)
        self.assertEqual(after, replace(c, suspect=0, sync_round=1))
        after = after.receive(read(after))
        self.assertEqual(after, replace(c, synced=1, left=frozenset({0}), sync_round=1))
        # Live first, then late: the late mark is left once the read shows 1 again.
        live = c.receive(replace(old, mark=1))
        live = live.receive(read(live))
        self.assertEqual(live, replace(c, synced=1, sync_round=1))
        late = live.receive(old)
        self.assertEqual(late.receive(read(late)), replace(c, synced=1, left=frozenset({0}), sync_round=2))

    def test_upload_base_held_from_before_the_mark_meets_a_peer_write_as_after_a_412(self):
        start = replace(self.BEFORE, client=replace(self.BEFORE.client, synced=0))
        w = self.up("save A", "dispatch", "peer title", "serve 1", "deliver 1", start=start)
        c = w.client
        self.assertEqual((c.phase, getattr(c.conflict, "title", None), c.base.revision, w.wire),
                         ("merging", "Theirs", 7, ()))
        w = self.up("apply", "dispatch", start=w)
        self.assertEqual((w.wire[0].kind, w.wire[0].data.expected, w.wire[0].mark), ("put", 8, 0))

    # M1r4: a hold met by anything but its own answers stays held, and starts again from its read (the node
    # read again, then the lookup): the hold is idempotent. Each seed is a request held after a restore,
    # its node's read out (0) or its lookup (1).
    HELD = UPLOAD["HELD"]
    CREATE_HELD = CREATE["HELD"]

    def hold(self, seed, *events, start=None):
        w = start or UPLOAD["held_seeds"]()[seed]
        for event in events:
            w = UPLOAD["step"](w, event, self.HELD)
        return w

    def create_hold(self, seed, *events, start=None):
        w = start or CREATE["held_seeds"]()[seed]
        for event in events:
            w = CREATE["step"](w, event, self.CREATE_HELD)
        return w

    def settled(self, w):
        known = set()
        CREATE["settle"](w, known)
        return next(v for v in known if not v.wire and v.client.phase in CREATE["ENDS"])

    def test_upload_a_timeout_during_the_hold_reads_the_node_again(self):
        # The hold's read, or its lookup, gets no answer: the request stays held and the hold starts again
        # from its read; nothing but the read is sent, and the hold carries on to its end.
        for seed in (0, 1):
            before = self.hold(seed)
            w = self.hold(seed, "recover")
            c = w.client
            self.assertEqual((c.phase, c.held, c.attempt, c.synced, w.wire[-1].kind, w.wire[-1].token),
                             ("checking", True, before.client.attempt, 1, "get", c.token))
            end = self.drain(w)
            self.assertEqual((end.client.state, sorted(end.landed)), ("clean", [(8, "r1")]))

    def test_upload_a_fault_during_the_hold_reads_the_node_again(self):
        for seed, token in ((0, 2), (1, 3)):
            for fault in ("busy", "crash", "late"):
                w = self.hold(seed, f"{fault} {token}", f"deliver {token}")
                self.assertEqual((w.client.phase, w.client.held, [m.kind for m in w.wire]),
                                 ("checking", True, ["get"]))

    def test_upload_a_hold_out_of_budget_stalls_and_its_resume_reads_the_node_again(self):
        # Within the attempt budget, then a stall the person sees and resumes; a 401 to the hold's lookup
        # stalls it as any 401 does. Either resume starts the hold again from its read.
        w = self.hold(0)
        for _ in range(UPLOAD["ATTEMPT_BUDGET"]):   # bounded: a hold that never stalls fails, not hangs
            token = w.wire[0].token if w.wire else None
            w = self.hold(0, f"busy {token}", f"deliver {token}", start=w) if token else w
        self.assertEqual((w.client.held, w.client.result, w.client.stage, w.wire), (True, "budget", "checking", ()))
        w = self.hold(0, "resume", start=w)
        self.assertEqual((w.client.phase, w.client.held, w.client.sends, [m.kind for m in w.wire]),
                         ("checking", True, 1, ["get"]))
        w = self.hold(1, "denied 3", "deliver 3")
        self.assertEqual((w.client.phase, w.client.held, w.client.result, w.client.stage),
                         ("stalled", True, "401", "looking"))
        w = self.hold(1, "resume", start=w)
        self.assertEqual((w.client.phase, w.client.held, [m.kind for m in w.wire]), ("checking", True, ["get"]))
        self.assertEqual(self.drain(w).client.state, "clean")

    def test_upload_a_save_during_the_hold_is_kept_and_sent_after_it(self):
        # The person saves while the hold reads: the save is taken as at any time, the request stays held
        # and frozen, and nothing is sent until the hold ends; then the held request goes as it was, and
        # the save after it.
        seed = self.hold(0)
        for event in ("save B", "title Mine", "tags home"):
            w = self.hold(0, event, start=seed)
            c = w.client
            self.assertEqual((c.phase, c.held, c.attempt, c.generation, w.wire),
                             ("checking", True, seed.client.attempt, seed.client.generation + 1, seed.wire))
        end = self.drain(self.hold(0, "save B", start=seed))
        self.assertEqual((end.client.state, sorted(end.landed), end.history[-1].text),
                         ("clean", [(8, "r1"), (9, "r2")], "B"))

    def test_upload_a_late_answer_during_the_hold_is_set_aside_and_the_hold_reads_again(self):
        # An answer the replaced database made, showing a mark left behind, meets the hold: set aside, it
        # settles nothing (rule 4). The hold's read goes again on its timer, as after a timeout.
        w = self.hold(0)
        c = w.client
        late = UPLOAD["Message"]("read", c.token, UPLOAD["INITIAL"]._replace(revision=8, text="A"), mark=0)
        self.assertEqual(c.receive(late), (c, None))
        w = self.hold(0, "drop 2", "recover", start=w)
        self.assertEqual((w.client.phase, w.client.held, [m.kind for m in w.wire]), ("checking", True, ["get"]))

    def test_upload_a_hold_whose_read_shows_another_mark_starts_the_sync_again(self):
        # The guide, "The restore mark", rule 3: "Every read of one sync shows the same mark. If two differ,
        # start the sync again." The sync's read showed 1, a restore: the request is held and its node read
        # again. The server is restored again first, and that read shows 2: nothing settles, a sync falls
        # due. Its read decides: a restore, the request held under 2 and its hold begun again; it carries on.
        w = self.hold(0, "restore again", "serve 2")
        before = w.client
        w = self.hold(0, "deliver 2", start=w)
        self.assertEqual((w.client, w.wire), (replace(before, suspect=2, sync_round=before.sync_round + 1), ()))
        w = self.hold(0, "sync", "serve 0", "deliver 0", start=w)
        c = w.client
        self.assertEqual((c.synced, c.left, c.held, c.phase, c.suspect, [m.kind for m in w.wire]),
                         (2, frozenset({0, 1}), True, "checking", None, ["get"]))
        end = self.drain(w)
        self.assertEqual((end.client.state, end.client.synced, sorted(end.landed)), ("clean", 2, [(8, "r1")]))

    def test_upload_a_held_requests_own_answer_showing_the_mark_synced_to_settles_it(self):
        # A crash lost the hold's release after its request went again with the new mark: the request is
        # held again, and its own 200, showing the mark synced to, arrives. It landed in the database now
        # serving: no longer held, so the save made meanwhile goes after it, as any save does.
        w = self.hold(1, "save B", "serve 3", "deliver 3", "crash", "serve 4", "serve 5", "deliver 4")
        c = w.client
        self.assertEqual((c.state, c.held, c.base.text, c.outcome), ("pending", False, "A", ("r1", 8)))
        end = self.drain(w)
        self.assertEqual((end.client.state, sorted(end.landed)), ("clean", [(8, "r1"), (9, "r2")]))

    def test_create_a_timeout_during_the_hold_reads_the_node_again(self):
        for seed in (0, 1):
            w = self.create_hold(seed, "restart/timeout")
            self.assertEqual((w.client.phase, w.client.held, w.client.live), ("checking", True, None))
            w = self.create_hold(seed, "dispatch", start=w)
            self.assertEqual((w.wire[-1].kind, w.client.phase, w.client.held), ("get", "checking", True))
            self.assertEqual((self.settled(w).client.phase, self.settled(w).maker), ("established", "c1"))

    def test_create_a_fault_during_the_hold_reads_the_node_again(self):
        for seed, token in ((0, 2), (1, 3)):
            for fault in ("busy", "crash", "late"):
                w = self.create_hold(seed, f"{fault} {token}", f"deliver {token}")
                self.assertEqual((w.client.phase, w.client.held), ("checking", True))
                w = self.create_hold(seed, "dispatch", start=w)
                self.assertEqual([m.kind for m in w.wire], ["get"])

    def test_create_a_hold_out_of_budget_stalls_and_its_resume_reads_the_node_again(self):
        w = self.create_hold(0)
        for _ in range(2 * CREATE["ATTEMPT_BUDGET"]):   # bounded: a hold that never stalls fails, not hangs
            if w.client.phase != "stalled":
                token = w.wire[0].token if w.wire else None
                w = self.create_hold(0, *((f"busy {token}", f"deliver {token}") if token else ("dispatch",)), start=w)
        self.assertEqual((w.client.held, w.client.result, w.client.stage, w.wire), (True, "budget", "checking", ()))
        w = self.create_hold(0, "resume", "dispatch", start=w)
        self.assertEqual((w.client.phase, w.client.held, w.client.sends, [m.kind for m in w.wire]),
                         ("checking", True, 1, ["get"]))
        w = self.create_hold(1, "denied 3", "deliver 3")
        self.assertEqual((w.client.phase, w.client.held, w.client.result, w.client.stage),
                         ("stalled", True, "401", "looking"))
        w = self.create_hold(1, "resume", start=w)
        self.assertEqual((w.client.phase, w.client.held), ("checking", True))
        self.assertEqual(self.settled(w).client.phase, "established")

    def test_create_a_save_during_the_hold_is_kept_and_sent_after_it(self):
        seed = self.create_hold(0)
        for event in ("save B", "title Mine", "tags home"):
            w = self.create_hold(0, event, start=seed)
            c = w.client
            self.assertEqual((c.phase, c.held, c.frozen, c.rid, w.wire),
                             ("checking", True, seed.client.frozen, "c1", seed.wire))
        end = self.settled(self.create_hold(0, "save B", start=seed))
        self.assertEqual((end.client.phase, end.server.node.payload.body, end.client.local.body, end.maker),
                         ("established", seed.client.frozen.body, "B", "c1"))

    def test_create_a_late_answer_during_the_hold_is_set_aside_and_the_hold_reads_again(self):
        w = self.create_hold(1)
        c = w.client
        self.assertEqual(c.receive(CREATE["Message"]("unknown", c.live, CREATE["NOTE_ID"], mark=0)), c)
        w = self.create_hold(1, "drop 3", "restart/timeout", "dispatch", start=w)
        self.assertEqual((w.client.phase, w.client.held, [m.kind for m in w.wire]), ("checking", True, ["get"]))

    def test_create_a_hold_whose_read_shows_another_mark_starts_the_sync_again(self):
        # Rule 3, as for upload: the hold's read shows a second restore's mark; a sync, then the hold again.
        w = self.create_hold(0, "restore again", "serve 2")
        before = w.client
        w = self.create_hold(0, "deliver 2", start=w)
        self.assertEqual(w.client, replace(before, suspect=2, sync_round=before.sync_round + 1))
        w = self.create_hold(0, "sync", "serve 0", "deliver 0", start=w)
        c = w.client
        # Begun again at once: the read set aside is no longer live, so the next read goes now, not on a timer.
        self.assertEqual((c.synced, c.left, c.held, c.phase, c.suspect, c.live), (2, frozenset({0, 1}), True,
                                                                                  "checking", None, None))
        self.assertIn("dispatch", [e for e, _ in CREATE["enabled"](w, self.CREATE_HELD)])
        end = self.settled(w)
        self.assertEqual((end.client.phase, end.client.synced, end.maker), ("established", 2, "c1"))

    # The M1r4 review: a given-up write of ours found landed, in a hold or before it. r1, the huge text,
    # is refused 413 and given up; a proxy's copy of it lands at 8 after a looser deploy, its answer lost;
    # the backup holds it. The person then puts the text back and titles it Mine: r2, If-Match 7.
    LANDED = UPLOAD["Bounds"](peers=0, loosen=True, duplicate=True, restores=1)
    LANDED_AGAIN = UPLOAD["Bounds"](peers=0, loosen=True, duplicate=True, restores=2)
    GIVEN_UP_LANDED = ("save huge", "dispatch", "serve 1", "deliver 1", "loosen", "duplicate r1", "serve -1",
                       "drop -1", "backup", "save original", "title Mine", "dispatch")
    FOUND_IN_THE_HOLD = ("restore", "serve 2", "deliver 2", "sync", "serve 0", "deliver 0", "serve 3", "deliver 3",
                         "serve 4", "deliver 4")

    def landed(self, *events, start=None, bounds=None):
        w = start or UPLOAD["World"]()
        for event in events:
            w = UPLOAD["step"](w, event, bounds or self.LANDED)
        return w

    def kept_save(self, w, bounds=None):
        """Drain W; the person's save, the text put back and the title Mine, is what the node ends with."""
        settled = set()
        UPLOAD["check_recovery"](w, settled, bounds or UPLOAD["DRAIN"])
        end = next(v for v in settled if not v.wire and v.client.state in UPLOAD["ENDS"])
        self.assertEqual((end.client.state, end.client.local, end.client.title, end.history[-1].text,
                          end.history[-1].title), ("clean", "original", "Mine", "original", "Mine"))

    def test_upload_a_fault_to_a_found_given_up_writes_copy_read_reads_the_copy_again(self):
        # The hold's lookup found r1 at 8 under the new mark: its copy is read (fetching), the request still
        # held, its budget spent. A 503 to that read, or its loss, stalls there; the resume reads the copy
        # again, not the head: the restart from the hold's read is for its own steps only. Skipping the copy
        # merged our own write as a peer's and overwrote the person's text with it.
        w = self.landed(*self.GIVEN_UP_LANDED, *self.FOUND_IN_THE_HOLD)
        self.assertEqual((w.client.phase, w.client.held, w.client.outcome, [m.kind for m in w.wire]),
                         ("fetching", True, ("r1", 8), ["getrev"]))
        for interrupted in (("busy 5", "deliver 5"), ("drop 5", "recover")):
            stalled = self.landed(*interrupted, start=w)
            self.assertEqual((stalled.client.phase, stalled.client.stage), ("stalled", "fetching"))
            resumed = self.landed("resume", start=stalled)
            self.assertEqual([(m.kind, m.data) for m in resumed.wire], [("getrev", 8)])
            self.kept_save(resumed)

    def test_upload_a_sync_asks_again_a_given_up_write_found_landed_before_it(self):
        # Rule 5: a given-up request is held back until the database now serving settles it. r1 was found
        # landed, its landing kept in `outcome` alone; a sync, then, asks it again under the new mark, so the
        # backup's r1 at 8 is the base and the person's text is kept. Before a first restore (B), and in a
        # hold, before a second (A).
        before = self.landed(*self.GIVEN_UP_LANDED, "serve 2", "deliver 2", "serve 3", "deliver 3", "serve 4",
                             "deliver 4")
        self.assertEqual((before.client.phase, before.client.outcome, before.client.given_up),
                         ("fetching", ("r1", 8), ()))
        w = self.landed("restore", "serve 5", "deliver 5", "sync", "serve 0", "deliver 0", start=before)
        self.assertEqual((w.client.held, w.client.outcome, [g[0] for g in w.client.given_up]), (True, None, ["r1"]))
        self.kept_save(w)
        held = self.landed(*self.GIVEN_UP_LANDED, *self.FOUND_IN_THE_HOLD, bounds=self.LANDED_AGAIN)
        w = self.landed("restore again", "serve 5", "deliver 5", "sync", "serve 0", "deliver 0", start=held,
                        bounds=self.LANDED_AGAIN)
        self.assertEqual((w.client.held, w.client.outcome, [g[0] for g in w.client.given_up]), (True, None, ["r1"]))
        self.kept_save(w)

    def test_create_a_sync_asks_again_a_given_up_create_found_landed_before_it(self):
        # The same for a create: c1, refused for its parent and given up, made the node from a copy; the
        # backup holds it. c2's echoed 412 sends rule 9 to c1's lookup: found, its revision 1 to be read. A
        # restore and its sync ask c1 again under the new mark: the node is ours, not another's.
        w = CREATE["trace"](*REFUSED_CHILD_LANDED, server=CREATE["Server"](parent_valid=False),
                            bounds=self.CREATE_RESTORE)
        self.assertEqual((w.client.phase, w.client.outcome, w.client.given_up), ("fetching", ("c1", 1), ()))
        for event in ("restore", "dispatch", "serve 5", "deliver 5", "sync", "serve 0", "deliver 0"):
            w = CREATE["step"](w, event, self.CREATE_RESTORE)
        self.assertEqual((w.client.held, w.client.outcome, [g[0] for g in w.client.given_up]), (True, None, ["c1"]))
        end = self.settled(w)
        self.assertEqual((end.client.phase, end.maker, end.client.outcome), ("established", "c1", ("c1", 1)))


# c1, a child refused for its parent (409) while a copy was out, given up; the folder made, the copy makes the
# node; the backup holds it; c2's echoed 412, then c1's lookup: found (the M1r4 review's F2, for a create).
REFUSED_CHILD_LANDED = ("capture child", "connect", "parent ready", "dispatch", "restart/timeout", "dispatch",
                        "serve 2", "deliver 2", "save B", "folder made", "serve 1", "drop 1", "backup", "dispatch",
                        "serve 3", "deliver 3", "dispatch", "serve 4", "deliver 4")


if __name__ == "__main__":
    if not __debug__:
        raise SystemExit("Run without -O so model assertions are enabled.")
    unittest.main()
