"""The Techo server commit the client's plans and probes are checked against."""

# `main` after slice 13, the OpenAPI description (8b1df9e, #39): the guide
# names `openapi.yaml` and says the guide stays the contract, lists four
# error codes it had left out, and says a 503 has `Retry-After`. Moved
# from 748a236, 2026-12-13. Move it in one commit with the probe results
# and every record check-records.py reads.
SERVER_PIN = 'b5dedaf1b2e0abe0748b234aad9972da8479f3da'
