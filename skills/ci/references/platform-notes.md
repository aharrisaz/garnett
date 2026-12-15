# Platform notes

For each CI platform, this file answers four questions the skill needs, plus the identity claims its token carries. The claims list is for offering choices in step 4. The report gives only the one claim the user named, or the usual one marked unconfirmed:

1. **Credential references:** what a reference to the platform's secret store looks like, so you can find it.
2. **Identity token:** how a job gets the short-lived token it presents to the Secrets Manager JWT authenticator.
3. **Masking:** how to hide a value fetched at runtime from the job log.
4. **Passing values:** how a value moves from the Stage Secrets step to its consumers, and whether it can safely cross a job or stage boundary.

Claim names come from each platform's OIDC documentation. Check them against the current docs if anything looks out of date. For a platform not listed here, find the same four answers.

## GitHub Actions

- **Credential references:** `${{ secrets.NAME }}`, `secrets: inherit`, environment secrets; credential-named entries in `env:` at workflow, job or step level.
- **Identity token:** set `permissions: id-token: write` on the consuming job. The token comes from `$ACTIONS_ID_TOKEN_REQUEST_URL` with `$ACTIONS_ID_TOKEN_REQUEST_TOKEN` (see `boilerplate.md`). Setting `permissions:` replaces the defaults, so keep `contents: read` and anything else the job already used.
- **Identity claims:** `repository` (`<owner>/<repo>`), the usual identifying claim; `sub` (`repo:<owner>/<repo>:ref:refs/heads/<branch>`, or `...:environment:<name>` when the job has an `environment:`, `...:pull_request` for PR runs, `...:ref:refs/tags/<tag>` for tags); `workflow_ref` (`<owner>/<repo>/.github/workflows/<file>@<ref>`); `job_workflow_ref` (for reusable workflows); `ref`, `ref_type`, `environment`, `event_name`, `repository_owner`.
- **Masking:** `echo "::add-mask::VALUE"`, one line at a time.
- **Passing values:**
  - Step outputs (`$GITHUB_OUTPUT` → `steps.<id>.outputs.X`) are safe **within a job**.
  - **Job outputs drop masked values** ("Skip output … since it may contain secret"). If a job output does carry a secret to another job, it isn't masked and is exposed: see BP-11.
  - So Stage Secrets goes in each consuming job.

## GitLab CI

- **Credential references:** CI/CD variables defined in project, group or instance settings, used as `$NAME` but never defined in the YAML. They are often masked or protected, and sometimes file-type variables. A credential-named entry in `variables:` holding a literal value is a literal, not a store reference.
- **Identity token:** `id_tokens:` on the job, with `aud:`. The token is in the named variable, for example `$CONJUR_JWT`.
- **Identity claims:** `project_path` (`<group>/<project>`), the usual identifying claim; `sub` (`project_path:<group>/<project>:ref_type:<branch|tag>:ref:<name>`); `namespace_path`, `ref`, `ref_type`, `ref_protected`, `environment`, `pipeline_source`.
- **Masking:** none for values fetched at runtime. Don't print them, and keep `CI_DEBUG_TRACE` off.
- **Passing values:** `before_script` and `script` run in one shell, so exported values reach the job's commands. Between jobs, values travel only through artifacts or dotenv reports, which store them. So Stage Secrets goes in each consuming job, through a hidden `.stage-secrets` template.

## Azure Pipelines

- **Credential references:** `$(name)` from secret variables, variable groups (including ones linked to Key Vault), `AzureKeyVault@` tasks, and service connection credentials.
- **Identity token:** only through a service connection that uses workload identity federation. Call `$(System.OidcRequestUri)` with `$(System.AccessToken)` and the connection ID (see `boilerplate.md`). If there's no such connection, use the API key fallback and report it.
- **Identity claims:** `sub` (`sc://<organization>/<project>/<service connection>`) is the identifying claim. The audience is `api://AzureADTokenExchange`.
- **Masking:** `##vso[task.setsecret]VALUE` masks a value. `##vso[task.setvariable variable=X;issecret=true]VALUE` masks it and stores it as `$(X)`.
- **Passing values:** secret variables reach later steps in the same job, but must be mapped into each step's `env:`. Keep Stage Secrets in the consuming job.

## Jenkins

- **Credential references:** `credentials('id')`, `withCredentials([...])`, `environment { X = credentials('id') }`.
- **Identity token:** issued through the OpenID Connect Provider plugin, where it's installed. Otherwise use the API key fallback, with the key stored as a Jenkins credential.
- **Identity claims:** set by the plugin's configuration (by default `sub` is the job's URL). Ask the user which claim their authenticator uses. With the API key fallback there are no claims: report the host ID the key belongs to, if known.
- **Masking:** `withCredentials` masks the values it binds. Values fetched at runtime aren't masked, so use `set +x` and never echo them.
- **Passing values:** keep the Stage Secrets commands and their consumers in the **same `sh` step**. Assigning `env.X` in Groovy is unmasked and leaks into later stages.

## CircleCI

- **Credential references:** project environment variables and contexts (`context:` on a workflow job).
- **Identity token:** `$CIRCLE_OIDC_TOKEN_V2`, available in jobs that use a context.
- **Identity claims:** `sub` (`org/<org-id>/project/<project-id>/user/<user-id>`), `oidc.circleci.com/project-id`, `oidc.circleci.com/context-ids`, `oidc.circleci.com/vcs-origin`, `oidc.circleci.com/vcs-ref`. The IDs are UUIDs that aren't in the repo: give them as placeholders.
- **Masking:** only project and context variables are masked. Runtime values aren't.
- **Passing values:** variables written to `$BASH_ENV` reach later steps in the same job. Don't pass secrets between jobs through workspaces.

## Bitbucket Pipelines

- **Credential references:** repository, workspace and deployment variables marked as secured.
- **Identity token:** `oidc: true` on the step. The token is in `$BITBUCKET_STEP_OIDC_TOKEN`.
- **Identity claims:** `sub` (built from the repository and step UUIDs), `repositoryUuid`, `workspaceUuid`, `branchName`, `deploymentEnvironmentUuid`. The UUIDs aren't in the repo: give them as placeholders.
- **Masking:** secured variables are masked. Runtime values aren't.
- **Passing values:** each step runs in its own container, so put Stage Secrets in the same step's `script` as its consumers.
