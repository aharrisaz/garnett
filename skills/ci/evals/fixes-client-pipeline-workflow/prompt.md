---
tags: [skill-creator]
max_turns: 30
timeout_seconds: 900
allowed_tools: [Read, Glob, Grep, Skill, Write, Edit, Bash]
---

Our .github/workflows/id-example.yml pulls creds from Secrets Manager but I'm pretty sure it's doing it badly. Fix it so it follows the proper pattern. I won't be around to answer questions while you work, so here's what I know: the username is at data/vault/aam_deposits/prod-db/username and the password is at data/vault/aam_deposits/prod-db/password. No idea yet where the address or database name live. Write the updated workflow back in place and put your report in report.md.

Input files: .github/workflows/id-example.yml
