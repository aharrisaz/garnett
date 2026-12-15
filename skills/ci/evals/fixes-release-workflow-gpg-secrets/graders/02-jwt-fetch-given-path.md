---
type: llm
focus: trace
weight: 1
---

release.yml signs in with the job's OIDC token to https://example-tenant.secretsmgr.cyberark.cloud/api/authn-jwt/github/conjur/authenticate and fetches the GPG key from data/vault/release-signing/gpg-private-key
