"""The Techo server commit the client's plans and probes are checked against."""

# `main` after slice 13, the OpenAPI description (8b1df9e, #39), and the
# guide's five sentences a client author asked for (#42): the guide names
# `openapi.yaml` and stays the contract, lists four error codes it had
# left out, says a 503 has `Retry-After`, and says a write settled under
# the old mark is not held back after a restore; then its guide PRs to
# #62, no server code (#59 and #60 say what form props take and who sets
# a Task's status and closed). Moved from 4891289, 2026-12-25. Move it in one commit with the probe results and every
# record check-records.py reads; `make renumber-citations FROM=<old pin>`
# renumbers the records' line citations.
SERVER_PIN = '913a884b4c04c3bfc797dc006222716368a50c4f'
