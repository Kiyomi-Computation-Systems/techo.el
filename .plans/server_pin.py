"""The Techo server commit the client's plans and probes are checked against."""

# `main` after slice 13, the OpenAPI description (8b1df9e, #39), and the
# guide's five sentences a client author asked for (#42): the guide names
# `openapi.yaml` and stays the contract, lists four error codes it had
# left out, says a 503 has `Retry-After`, and says a write settled under
# the old mark is not held back after a restore; then its guide PRs to
# #62, no server code (#59 and #60 say what form props take and who sets
# a Task's status and closed), and #63 (a node's `wrong_state` is final,
# every refusal of Techo's has a `code`, a restore can bring a deleted
# node back), and #64 (revoked keys stay listed, and a node's own read
# does not show its links). Moved from 99c8f03, 2026-12-27. Move it in one commit with the probe results and every
# record check-records.py reads; `make renumber-citations FROM=<old pin>`
# renumbers the records' line citations.
SERVER_PIN = '4e3b90233d73278af3fe5f0dafa93d19cab1f1ab'
