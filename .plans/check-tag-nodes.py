"""Named tag protocol specifications; run directly with Python 3.10+."""

from dataclasses import replace
from pathlib import Path
from runpy import run_path
import unittest
from tag_model import UNVERIFIED, Content, Review, merge_tags, preview, reconcile

HERE = Path(__file__).resolve().parent
CREATE = run_path(str(HERE / "check-note-create.py"))
UPLOAD = run_path(str(HERE / "check-note-upload.py"))
INCOMING = run_path(str(HERE / "check-incoming.py"))
BOOTSTRAP = run_path(str(HERE / "check-bootstrap.py"))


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
                                  phase="checking", token=1)
        remote = UPLOAD["Version"](8, "A", ("office",))
        after, _ = client.receive(UPLOAD["Message"]("read", 1, remote))
        self.assertEqual(after.state, "reconciling")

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
        world = CREATE["trace"]("capture", "connect", "dispatch", "serve 1", "deliver 1",
                                "dispatch", "serve 2", "deliver 2",
                                server=CREATE["Server"](node=remote))
        self.assertEqual((world.client.phase, world.client.detail), ("review", remote))

    def test_create_normalized_recovery_establishes(self):
        payload = CREATE["Payload"](tags=("Work Space",))
        client = CREATE["Client"](uid=CREATE["NOTE_ID"], phase="checking", local=payload, frozen=payload, live=1)
        remote = CREATE["Node"](replace(payload, tags=("work-space",)), 3)
        after = client.receive(CREATE["Message"]("read", 1, CREATE["NOTE_ID"], remote))
        self.assertEqual((after.phase, after.base), ("established", remote))

    def test_create_unknown_recovery_requires_review(self):
        payload = CREATE["Payload"](tags=("Server Future",))
        client = CREATE["Client"](uid=CREATE["NOTE_ID"], phase="checking", local=payload, frozen=payload, live=1)
        remote = CREATE["Node"](replace(payload, tags=("server-future",)))
        after = client.receive(CREATE["Message"]("read", 1, CREATE["NOTE_ID"], remote))
        self.assertEqual((after.phase, after.detail), ("review", remote))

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
        client, _ = UPLOAD["Client"](tags=("Server Future",)).issue("put")
        client, _ = client.issue("get")
        remote = UPLOAD["Version"](8, "original", ("server-future",))
        after, _ = client.receive(UPLOAD["Message"]("read", client.token, remote))
        self.assertEqual((after.state, after.conflict), ("reconciling", remote))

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

    def test_reconcile_unverified_tags_requires_review_with_unchanged_remote_tags(self):
        result = reconcile(Content("original", ("work",)),
                           Content("original", ("Server Future", "work")),
                           Content("peer", ("work",)))
        self.assertEqual(result, Review("normalization"))

    def test_reconcile_uses_acknowledged_raw_spelling(self):
        result = reconcile(Content("original", ("server-future",)),
                           Content("original", ("Server Future",)),
                           Content("peer", ("server-future",)),
                           correspondence=(("Server Future",), ("server-future",)))
        self.assertEqual(result, Content("peer", ("server-future",)))

    def test_reconcile_unknown_base_requires_review(self):
        result = reconcile(Content("original", None), Content("A", None),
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


if __name__ == "__main__":
    if not __debug__:
        raise SystemExit("Run without -O so model assertions are enabled.")
    unittest.main()
