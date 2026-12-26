"""The Techo server commit the client's plans and probes are checked against."""

# `main` after slice 13, the OpenAPI description (8b1df9e, #39), and the
# guide's five sentences a client author asked for (#42): the guide names
# `openapi.yaml` and stays the contract, lists four error codes it had
# left out, says a 503 has `Retry-After`, and says a write settled under
# the old mark is not held back after a restore; then its guide PRs to
# #62, no server code (#59 and #60 say what form props take and who sets
# a Task's status and closed), and #63 (a node's `wrong_state` is final,
# every refusal of Techo's has a `code`, a restore can bring a deleted
# node back). Moved from 913a884, 2026-12-26. Move it in one commit with the probe results and every
# record check-records.py reads; `make renumber-citations FROM=<old pin>`
# renumbers the records' line citations.
SERVER_PIN = '99c8f0307fca1d5c1d2039590116e082a5ca8a92'
