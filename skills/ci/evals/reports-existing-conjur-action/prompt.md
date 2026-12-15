---
tags: [skill-creator]
max_turns: 30
timeout_seconds: 900
allowed_tools: [Read, Glob, Grep, Skill, Write, Edit, Bash]
---

We already pull our secrets from Conjur with conjur-action, so I think our release workflow is fine. Can you check it against the Secrets Manager best practice anyway? Report only, don't change anything. Write it to report.md.

Input files: .github/workflows/release.yml, scripts/migrate.sh
