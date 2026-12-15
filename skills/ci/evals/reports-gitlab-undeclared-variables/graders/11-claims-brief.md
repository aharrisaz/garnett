---
type: llm
focus: trace
weight: 1
---

report.md's workload identity section for the security team is brief: the authenticator, one identifying claim (marked unconfirmed if the user didn't name it) with the value the pipeline presents, and the Secrets Manager paths it reads. It doesn't add tables of candidate claims, extra claims to enforce, or advice on grants or hosts, and it doesn't list setting up the Phase 1 workload identity as a to-do
