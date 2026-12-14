"""The Techo server commit the client's plans and probes are checked against."""

# `main` after slice 13, the OpenAPI description (8b1df9e, #39), and the
# guide's five sentences a client author asked for (#42): the guide names
# `openapi.yaml` and stays the contract, lists four error codes it had
# left out, says a 503 has `Retry-After`, and says a write settled under
# the old mark is not held back after a restore. Moved from 748a236,
# 2026-12-13. Move it in one commit with the probe results and every
# record check-records.py reads; `make renumber-citations FROM=<old pin>`
# renumbers the records' line citations.
SERVER_PIN = 'fc17c17d78f4a47c6badb4d404d1c95e38964cda'
