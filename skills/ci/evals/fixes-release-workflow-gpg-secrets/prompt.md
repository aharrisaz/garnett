---
tags: [skill-creator]
max_turns: 30
timeout_seconds: 900
allowed_tools: [Read, Glob, Grep, Skill, Write, Edit, Bash]
---

we're moving our CI secrets off GitHub secrets and into Idira Secrets Manager. can you update .github/workflows/release.yml? the GPG private key lives at data/vault/release-signing/gpg-private-key in secrets manager, not sure where the passphrase is yet so leave a placeholder for it. tenant is https://example-tenant.secretsmgr.cyberark.cloud/api, account conjur, jwt authenticator service id is github. I'm offline till tomorrow so just make your best call on anything else. Put a short report in report.md.

Input files: .github/workflows/release.yml, .goreleaser.yaml
