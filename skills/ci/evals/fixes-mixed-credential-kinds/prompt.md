---
tags: [skill-creator]
max_turns: 30
timeout_seconds: 900
allowed_tools: [Read, Glob, Grep, Skill, Write, Edit, Bash]
---

Please move the secrets in .github/workflows/deploy.yml over to Idira Secrets Manager. What I know: the registry login is the deploy-bot account in the ci-registry Safe. The AWS keys are the s3-deployer account in the ci-aws Safe (it's on the AWS access keys platform). The Slack webhook isn't from the vault, it's a native secret at data/apps/web/slack-webhook. No clue where the SSH deploy key lives. Tenant is https://example-tenant.secretsmgr.cyberark.cloud/api, account conjur, authenticator service id github. I'm on a flight so I can't answer questions, just make your best call. Edit the workflow in place and write a short report.md.

Input files: .github/workflows/deploy.yml, scripts/notify.sh
