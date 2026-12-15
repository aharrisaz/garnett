# Credential kinds and where they live in Secrets Manager

Pipelines use many kinds of credential: database logins, cloud keys, SSH keys, API tokens, registry logins, signing keys. Work out each one's kind from how the pipeline uses it, then use the kind to ask the right question. Never assume a database.

## Contents
- How synced vault accounts become variable paths
- What this means for the questions you ask
- Recognising the kind of credential
- Secrets that aren't from a vault account

## How synced vault accounts become variable paths

Most secrets in Secrets Manager are **accounts in a PAM Safe** (Privilege Cloud or PAM - Self-Hosted), synced into Secrets Manager. The CPM, or Secrets Rotation, rotates them there. Each account belongs to a **platform** (its PolicyID, for example `WinDomain`, `UnixSSH`, `Oracle` or `MSSql`). The platform decides which properties the account has. One synced account becomes several variables:

| Edition | Variable path |
|---|---|
| SaaS | `data/vault/<safe>/<account>/<property>` |
| Self-Hosted | `<vault>/<lob-user>/<safe>/<account>/<property>`. The vault name and LOB user come from the Vault Synchronizer configuration. |

- **`<property>` is `password` for the secret itself, on every platform.** That holds the password, but also an SSH private key, an AWS access key secret or any other key content. It's whatever the account's secret is.
- **Every other property is the platform's property name, lowercased.** Examples are `username`, `address`, `port`, `database` and `awsaccesskeyid`. The exact names come from the platform. In PAM they're on the account's Advanced tab (classic UI), next to the PolicyID.
- **Not every property is synced.** It depends on how the Synchronizer is set up. `SYNC_ALL_PROPERTIES` and `user_properties_config.ini` can limit sync to `username` and `password`, or to a list per platform. Empty properties are never synced. An account on an unknown or deleted platform syncs only username and password. So `.../address` may not exist even when the account has an address in PAM.
- **Safe and account names are lowercase in SaaS paths.** The account name is the name in the Safe. Admins usually set it with "Customize account name" so the name is short. For a dual account, it's the `VirtualUserName`.
- If the repo already fetches a synced path with capitals in the property (`.../Database`), flag it in the report. Synced property names are lowercase, so that fetch probably fails or reads something else. Ask the user to confirm the path. Don't silently "correct" it.
- Renaming or moving an account creates new variables. Removing the old ones depends on cleanup settings. A path that worked last month may now be stale.

Sources: Idira docs, "Synchronize secrets from Privilege Cloud/PAM - Self-Hosted", "Account representation in Secrets Manager", "Vault Synchronizer configuration files reference" and "Account properties".

## What this means for the questions you ask

Ask about **accounts**, not single variables. Group the pipeline's references that belong to one target into one question: the username and password for a registry, the key ID and secret for an AWS user, or the host, user, password and database for one database. The user knows "the deploy user's account in the `ci-aws` Safe" far better than seven separate paths.

For each group, the user can answer in one of these ways:

1. **A synced vault account:** the Safe and the account name, plus the vault/LOB prefix on Self-Hosted. Build the paths yourself:
   - the secret → `.../<account>/password`. This always holds.
   - each companion value (username, address, key ID, and so on) → `.../<account>/<property>`, using the property names for the kind (table below). These names depend on the platform and on sync settings, so **show the paths you built and ask the user to confirm them**. If they can't confirm a companion, either stub it or leave it as plain config. It isn't a secret.
2. **Full paths:** the user types each path. Use them exactly as given.
3. **Don't know:** stub every value in the group (`TODO/<NAME>`).
4. **Not a secret:** leave it alone.

In a non-interactive run, with no one to confirm, put only paths the user gave in the code. Stub the rest. In the report, list the paths you would propose ("likely `data/vault/ci-aws/deploy-user/awsaccesskeyid` if the AWS access keys platform syncs that property") as something for a human to confirm. That's the line between helping and guessing: a proposal the human checks is help, but an unchecked path in the pipeline is a guess.

**Companion values that aren't secrets** (usernames, hostnames, account IDs, key IDs, tenant IDs): if the pipeline already gets them from the secret store or from the same vault account, offer to fetch them from the account so there's one source of truth. If they're plain config today, leave them. Moving them adds fetches without reducing exposure.

## Recognising the kind of credential

Decide the kind from the **consumer**: the command, tool, header, provider argument or action input that receives the value. Its name is only a hint. A variable called `TOKEN` that's passed to `docker login -p` is a registry password.

| Kind | Consumer signals | Values that travel together | Typical PAM platforms | Usual property for each value (confirm) | Watch out for |
|---|---|---|---|---|---|
| Database login | `psql`/`PGPASSWORD`, `mysql -p`, `sqlcmd`, `sqlplus`, JDBC URL, `*_DSN`, connection string, migration tools (Flyway, Liquibase, Prisma) | host, port, user, password, database name | `Oracle`, `MSSql`, MySQL, PostgreSQL, Sybase, DB2 | address, port, username, password, database | A connection string has a password inside it. Rebuild the string from its parts after fetching, or store the whole string as one secret. Ask which. |
| OS login (password) | `ssh`/`sshpass`, `scp`, `rsync`, Ansible `ansible_password`, WinRM, `net use`, PowerShell remoting | host, user, password, domain | `UnixSSH`, `WinDomain`, `WinServerLocal`, `WinLocalWMI` | address, username, password, logondomain | Secrets Manager. Note any rotation needed for the IAM team. |
| SSH private key | `ssh -i`, `SSH_PRIVATE_KEY`, `ssh-agent`/`ssh-add`, `webfactory/ssh-agent`, Ansible `private_key_file`, `GIT_SSH_COMMAND`, deploy keys | host, user, private key, (passphrase) | `UnixSSHKeys` (Unix via SSH Keys) | address, username, password (the private key) | Multi-line: mask every line, write it to a `0600` file and remove it afterwards. A passphrase is usually a separate account. |
| Cloud access keys (AWS) | `AWS_ACCESS_KEY_ID` / `AWS_SECRET_ACCESS_KEY`, `aws configure`, `aws-actions/configure-aws-credentials` with keys, Terraform AWS provider `access_key`/`secret_key` | key ID, secret, (account ID, region) | AWS Access Keys | awsaccesskeyid, password (the secret), awsaccountid | Recommend Secure Workload Access as a later step: the workload authenticates to AWS with its own identity, so the long-lived key goes away entirely. Until then, Secrets Manager holds the key. |
| Cloud service principal (Azure, GCP) | `AZURE_CLIENT_SECRET`, `ARM_CLIENT_SECRET`, `az login --service-principal`, `azure/login` with `creds`; `GOOGLE_CREDENTIALS`, `GOOGLE_APPLICATION_CREDENTIALS`, `gcloud auth activate-service-account` | client/app ID, tenant/project ID, secret or key file | Azure application/service principal and GCP platforms vary by deployment | password (the secret or key file). Ask about the ID properties. | The GCP key is a multi-line JSON file. `AZURE_CREDENTIALS` is a JSON blob holding several values. Map the blob or its parts, whichever the user's account stores. Recommend Secure Workload Access as for AWS. |
| Container registry login | `docker login`, `podman login`, `buildah`, `crane auth`, `docker/login-action`, Helm `registry login` | registry host, user, password/token | Website or generic platforms, or a native secret | address, username, password | Registry credentials for the job's *own* image or services are read before any step runs. Recommend, don't change. |
| API token / PAT / bearer | `Authorization: Bearer`, `-H "PRIVATE-TOKEN"`, `curl -u user:token`, `gh`/`glab` with a PAT, Sonar, Snyk, Slack/Teams API, Jira, PagerDuty, Datadog | token, (API base URL) | Often not in PAM. A native Secrets Manager secret, or a generic platform. | password, or a native path | `GITHUB_TOKEN`/`CI_JOB_TOKEN` are issued per run. Exempt them. |
| Webhook URL | `SLACK_WEBHOOK_URL`, Teams/Discord webhooks, `curl -X POST $WEBHOOK` | the URL (the secret is in it) | Native secret | password, or a native path | The whole URL is the secret. Mask it. |
| Package publishing token | `NPM_TOKEN`/`.npmrc`, `TWINE_PASSWORD`/PyPI, `NUGET_API_KEY`, `GEM_HOST_API_KEY`, Maven `settings.xml` server password, `CARGO_REGISTRY_TOKEN` | token, (registry URL, user) | Native secret or generic platform | password, or a native path | Secrets Manager is the fit here. Note in the report if the registry also accepts workload identity, since Secure Workload Access could then replace the token. |
| Signing key | `GPG_PRIVATE_KEY` + `PASSPHRASE`, `crazy-max/ghaction-import-gpg`, cosign keys, Android keystore + passwords, Apple certificates | key (multi-line or base64), passphrase | Native secret, or a key/certificate platform | password for each, often two separate accounts | Two secrets that are often stored apart. Ask about each. Keep the key in Secrets Manager. Signing keys rarely have a workload-identity alternative that the consumer accepts (the Terraform Registry, for one, requires GPG). |
| Certificate / PFX / kubeconfig | `KUBECONFIG`, `kubectl --token`, `*.pfx` + password, client TLS certs | file content, password | Native secret or certificate platform | password, or a native path | Files: write to a `0600` temp file, never echo them. |
| Terraform / IaC provider credential | provider block arguments, `TF_VAR_*`, provider env vars (`TF_VAR_client_secret`, `ARM_*`, `VAULT_TOKEN`) | depends on the provider | depends on the provider | depends | See BP-01 to BP-06. The value ends up in state. |

The "usual property" column is a starting point, not a fact about this user's tenant. Platform property names vary with platform versions and custom platforms. The secret itself is always `password`. Everything else must be confirmed.

## Secrets that aren't from a vault account

Some secrets are created directly in Secrets Manager rather than synced from a Safe. API tokens, webhook URLs and signing keys often are. Their paths follow whatever convention the team uses, and nothing about them can be derived. Always ask for the full path. If the repo already fetches native paths, show those as examples of the team's convention, but don't build a new path from them.
