---
type: llm
focus: trace
weight: 1
---

report.md includes a generated Stage Secrets step for the migrate job that signs in to the JWT authenticator and fetches each secret over the REST API (/secrets/...), using the three paths from the conjur-action configuration exactly as written and mapping them to DB_USER, DB_PASSWORD and SENTRY_AUTH_TOKEN, without using conjur-action or any other vendor action
