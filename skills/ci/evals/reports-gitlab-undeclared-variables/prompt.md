---
tags: [skill-creator]
max_turns: 30
timeout_seconds: 900
allowed_tools: [Read, Glob, Grep, Skill, Write, Edit, Bash]
---

Can you audit our .gitlab-ci.yml for how it handles secrets? The platform team wants a findings report before we start moving things into Secrets Manager — please don't change any files, just write the report to report.md.

Input files: .gitlab-ci.yml, scripts/notify.sh
