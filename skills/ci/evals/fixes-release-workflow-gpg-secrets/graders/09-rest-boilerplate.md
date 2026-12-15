---
type: llm
focus: trace
weight: 1
---

The secrets are fetched by the pipeline's own Stage Secrets step calling the Secrets Manager REST API (authn-jwt sign-in, then GET /secrets/...), not by a third-party action such as cyberark/conjur-action
