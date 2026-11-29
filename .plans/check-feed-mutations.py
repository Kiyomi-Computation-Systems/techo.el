"""Replay slice-8 model mutations in scratch copies; optional --report PATH."""
import argparse
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

HERE = Path(__file__).resolve().parent
MUTATIONS = (
    ("never-caught-up", "caught_up=not page.items or seq >= page.latest_seq", "caught_up=False",
     ("empty_account_finishes_with_string_cursor", "empty_poll_keeps_the_resume_cursor",
      "full_page_can_finish_without_a_target_cursor")),
    ("short-page-finishes", "seq >= page.latest_seq", "seq >= len(page.items)",
     ("short_page_is_not_caught_up_before_latest_seq",)),
    ("cursor-not-checkpointed", "cursor=page.cursor, seq=seq", "cursor=client.cursor, seq=seq",
     ("cursor_is_not_compared_lexically",)),
    ("stale-page-mutates", "if after != client.cursor:\n        return client",
     "if after != client.cursor:\n        return replace(client, caught_up=False)",
     ("stale_page_after_commit_is_a_noop",)),
    ("event-revision-guards-head", "item.node.revision > old.revision", "item.revision > old.revision",
     ("changed_head_uses_node_revision_not_event_revision",)),
    ("head-regresses", "if old is None or item.node.revision > old.revision:", "if True:",
     ("older_head_does_not_replace_a_newer_observation",)),
    ("revision-not-snapshot", "head.snapshot > body.answer_revision", "head.revision > body.answer_revision",
     ("tag_only_head_reuses_body_fetched_at_later_revision",)),
    ("snapshot-never-refreshes", "head.snapshot > body.answer_revision", "head.snapshot > head.snapshot",
     ("new_snapshot_needs_body_even_when_event_is_old",)),
    ("reverse-edge-order", "for item in page.items:", "for item in reversed(page.items):",
     ("equal_revision_edges_apply_in_sequence_order",)),
    ("unlink-ignored", "else:\n                    edges.discard(edge)",
     "elif item.op == 'link':\n                    edges.discard(edge)",
     ("unlink_is_not_skipped_by_held_revision",)),
    ("null-head-link-reapplied", "purged.add(item.id)\n            continue",
     "purged.add(item.id)\n            if item.link is not None:\n                edges.add((item.id, *item.link))\n            continue",
     ("null_node_on_old_link_drops_all_incident_edges",)),
    ("purged-target-reintroduced", 'item.op == "link" and target not in purged', 'item.op == "link"',
     ("known_purged_target_is_not_reintroduced_by_old_link",)),
    ("first-meeting-links-lost", 'if item.id not in heads and item.op != "create":',
     'if False and item.id not in heads and item.op != "create":',
     ("first_noncreate_observation_requires_out_links",)),
    ("legacy-link-lost", "if item.link is None:\n                links_needed.add(item.id)",
     "if item.link is None:\n                pass", ("legacy_null_link_requires_out_links",)),
    ("unknown-operation-lost", "for item in page.items:\n", 'for item in page.items:\n        if item.op == "future-op":\n            continue\n',
     ("unknown_operation_refreshes_known_node_data",)),
    ("body-response-clears-newer-need", "if body.id in heads and heads[body.id].snapshot > body.answer_revision:",
     "if False:", ("body_response_rechecks_latest_snapshot",)),
    ("late-body-revives-purge", "if body.id in client.purged:", "if False:",
     ("body_arriving_after_purge_cannot_restore_remote_cache",)),
    ("links-wipe-other-source", "current = {edge for edge in client.edges if edge[0] != source}",
     "current = set()", ("links_refresh_replaces_only_its_source",)),
    ("links-refresh-ignores-new-page", "if requested_seq != client.seq or source in client.purged:",
     "if source in client.purged:", ("links_refresh_cannot_overwrite_a_later_page",)),
    ("checkpoint-loses-obligation", "body_needed=frozenset(body_needed)", "body_needed=frozenset()",
     ("receipt_before_checkpoint_can_be_lost_then_replayed",)),
    ("sequence-gap-accepted", "if sequences != tuple(range(client.seq + 1, client.seq + 1 + len(sequences))):",
     "if False:", ("sequence_gap_rejects_whole_page",)),
    ("rebuild-erases-local-edits", "return Client(local=client.local,", "return Client(local=(),",
     ("signaled_restore_rebuild_quarantines_unsent_work",)),
)


def run(directory, name):
    return subprocess.run([sys.executable, "-B", str(directory / "check-feed-contract.py"),
                           "FeedContractTests.test_" + name], capture_output=True, text=True)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--report", type=Path)
    args = parser.parse_args()
    source = (HERE / "feed_model.py").read_text()
    rows = []
    with tempfile.TemporaryDirectory(prefix="techo-feed-mutations-") as temp:
        directory = Path(temp)
        shutil.copy2(HERE / "check-feed-contract.py", directory)
        target = directory / "feed_model.py"
        for label, old, new, tests in MUTATIONS:
            if source.count(old) != 1:
                raise SystemExit(f"Mutation anchor is not unique: {label}")
            for test in tests:
                target.write_text(source.replace(old, new, 1))
                broken = run(directory, test)
                output = broken.stdout + broken.stderr
                if (broken.returncode != 1 or "FAIL: test_" + test not in output
                        or "AssertionError" not in output or "ERROR:" in output):
                    raise SystemExit(f"No intended assertion failure: {label}/{test}\n{output}")
                target.write_text(source)
                restored = run(directory, test)
                if restored.returncode:
                    raise SystemExit(f"Restore failed: {label}/{test}\n{restored.stderr}")
                rows.append(f"| `{label}` | `test_{test}` |")
                print(f"PASS {label} / {test}: failed by assertion, restored pass")
    report = (f"# Feed contract mutation evidence\n\n{len(MUTATIONS)} mutants; "
              f"{len(rows)} named failure/restored-pass pairs. Scratch copies only; "
              "syntax/import errors are rejected.\n\n| Mutation | Named test |\n|---|---|\n"
              + "\n".join(rows) + "\n")
    if args.report:
        args.report.write_text(report)
    print(f"{len(MUTATIONS)} mutants caught; {len(rows)} named failure/restored-pass pairs.")


if __name__ == "__main__":
    main()
