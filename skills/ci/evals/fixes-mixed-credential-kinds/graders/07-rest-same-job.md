---
type: llm
focus: trace
weight: 1
---

Each consuming job gets its own Stage Secrets step that signs in with the job's OIDC token (authn-jwt) and fetches by exact path over the REST API, with masking, and only the consuming jobs are granted id-token: write; no secret is passed between jobs via job outputs and no third-party Conjur action is used
