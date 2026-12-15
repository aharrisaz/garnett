# Bad-practice catalogue

These are the **bad practices** the `ci` skill detects. Check every pipeline against every entry. Each entry says what to look for, why it matters, how severe it is, and the fix. A fix is either **applied** in fix mode, or only **recommended**. Applied fixes all follow the best practice in `SKILL.md`: replace the reference with a Stage Secrets step (`boilerplate.md`) whose masked output is passed to the consumer.

Sources:
- BP-01 to BP-09 are reference examples from `github.com/aharris-nhi-sec/terraform-provider-cyberarkoss`, a Terraform provider whose examples and docs show how infrastructure-as-code (IaC) that a pipeline runs leaks credentials.
- BP-10 to BP-13 come from the proof-of-concept workflow in `github.com/aharris-nhi-sec/client-pipeline`.
- BP-14 comes from review of pipelines that already reach Secrets Manager through a vendor integration.

Apply each pattern to any IaC tool or pipeline, not just to the one where it was found.

When you quote a finding, never reproduce the value. Give its location, its kind, and a redacted shape.

## Contents

- BP-01 Credential hardcoded in an IaC provider block
- BP-02 Secret value hardcoded in an IaC resource argument
- BP-03 Same credential value reused across places
- BP-04 Credential published in docs and examples
- BP-05 Token or secret exposed as an IaC output
- BP-06 Secret persisted in IaC state
- BP-07 Static credential handed to the pipeline through the CI secret store
- BP-08 Over-privileged automation identity
- BP-09 Real tenant and identity details in examples
- BP-10 Secret printed to the job log
- BP-11 Secret passed between jobs as an unmasked output
- BP-12 Secrets discovered through the resources endpoint
- BP-13 Untrusted input interpolated into the Stage Secrets script
- BP-14 Secrets Manager reached through a vendor action or plugin

---

## BP-01 Credential hardcoded in an IaC provider block

**Looks like:** a provider or backend block with a literal credential:

```hcl
provider "cyberarkoss" {
  tenant       = "<tenant-id>"
  clientid     = "automation@cyberark.cloud.<tenant-id>"
  clientsecret = "****"        # literal password
}
```

This applies to any provider with a password, client secret, token or key argument, and to backend blocks too, such as `access_key` or `token`. The pipeline runs `terraform init/plan/apply`, so this file is part of the pipeline even though it isn't CI YAML. (Source: `examples/provider/provider.tf`, `docs/index.md`.)

**Why it matters:** the credential belongs to the automation identity itself, so whoever holds it can do anything the pipeline can do. It sits in the repo, in every clone and fork, and in git history for good.

**Severity:** Critical. It needs rotating: arrange that through the organization's IAM team.

**Fix (apply):**
1. Replace the literal with a sensitive input variable:
   ```hcl
   variable "cyberark_client_secret" {
     type      = string
     sensitive = true
   }
   provider "cyberarkoss" {
     clientsecret = var.cyberark_client_secret
     # other arguments unchanged
   }
   ```
2. In the job that runs Terraform, inject a Stage Secrets step that stages this credential at the path the user mapped. Pass it to the Terraform step as `TF_VAR_cyberark_client_secret: ${{ steps.stage-secrets.outputs.CYBERARK_CLIENT_SECRET }}`, or the platform's equivalent. Pass it only to the steps that run Terraform.

Prefer a `TF_VAR_` variable to the provider's own environment variables, such as `CYBERARK_PROVIDER_CLIENT_SECRET`. The provider-specific environment variable only works when the argument is optional in the provider's schema. In this provider every argument is `Required`, so if you delete the argument and set only the environment variable, `terraform validate` fails. A sensitive variable works with every provider.

## BP-02 Secret value hardcoded in an IaC resource argument

**Looks like:** a resource whose argument holds a secret value, often a resource that onboards or rotates credentials:

```hcl
resource "cyberarkoss_dbaccount" "pgdb" {
  username   = "user-db"
  secrettype = "password"
  secret     = "****"          # literal password being onboarded
}
```

(Source: `examples/resources/cyberarkoss_dbaccount`, `..._msaccount`, `..._awsaccount`, and the matching `docs/resources/*.md`.)

**Why it matters:** this is a credential for some *other* system, now sitting in the repo. Marking the argument `Sensitive` in the provider only hides it from CLI output. It does nothing for the copy in the repo, and see BP-06 for the copy in state.

**Severity:** Critical, and it needs rotating through the organization's IAM team. Use Needs confirmation for an obvious placeholder such as `secret_key`.

**Fix (apply):** do the same as BP-01. Use a `sensitive = true` variable, fed by `TF_VAR_<name>` from the Stage Secrets step's output.

**Recommend:** if the value only needs to *reach* a vault, onboard it from Secrets Manager or the vault side rather than passing it through Terraform at all. If the provider supports write-only or ephemeral arguments (Terraform 1.11 and later), use them so the value never reaches state. See BP-06.

## BP-03 Same credential value reused across places

**Looks like:** the same literal value appears in more than one place, such as a provider block and several resource arguments, or several environments. In the source repo, one password value appears as the provider's client secret *and* as the onboarded database and Microsoft account passwords, in both the examples and the docs.

**Why it matters:** a single leak compromises every system that shares the value, and rotating one copy leaves the others open. Reuse also suggests the value was invented by hand, not generated.

**Severity:** the severity of the worst occurrence. Report it as **one** finding that lists every location, not as separate findings. All the locations get the same Secrets Manager variable only if they really are the same account. Otherwise recommend separate credentials.

**Fix:**
- **Apply:** remove the value from every location, using BP-01 or BP-02.
- **Recommend:** give each system its own credential, and have the organization's IAM team rotate all of them.

## BP-04 Credential published in docs and examples

**Looks like:** a credential in `README.md`, `docs/`, `examples/`, wiki pages, sample `.tfvars`, or generated docs. Generators such as `tfplugindocs` copy `examples/` into `docs/`, so one bad example becomes several copies. (Source: `examples/` and the generated `docs/` in the repo.)

**Why it matters:** secret-harvesting bots scan documentation exactly the way they scan code. Example values also get copied into real configurations.

**Severity:** Critical if the value is or ever was real. Use Needs confirmation if it looks like a placeholder but follows a real password pattern. Never assume an example value is fake just because it's in an example.

**Fix (apply):** replace the value with an obvious placeholder (`var.client_secret`, `"<from-secrets-manager>"`) **in the source example**, then regenerate the generated docs. If you can't run the generator, edit both places and note it in the report.

**Recommend:** have the organization's IAM team rotate the credential, and add the docs and examples folders to the secret scanning that pull requests go through.

## BP-05 Token or secret exposed as an IaC output

**Looks like:** an `output` that returns a token, secret or whole data-source object that contains one, without `sensitive = true`:

```hcl
data "cyberarkoss_authtoken" "token" {}
output "ispss_tk" {
  value = data.cyberarkoss_authtoken.token   # whole object, token included
}
```

The attribute it reads may not even be marked sensitive in the provider. In the source repo, the data source's `token` attribute is `Computed` and not `Sensitive`. (Source: `examples/data-sources/data-source.tf`, `internal/cyberark/data_authtoken.go`.)

**Why it matters:** `terraform apply` and `terraform output` print outputs in plain text in the CI job log, where anyone who can read the logs, and any log-scraping bot, can collect them.

**Severity:** High (runtime exposure).

**Fix:**
- **Apply:** remove the output if nothing uses it. Otherwise mark it `sensitive = true`, and output only the field that's needed, never the whole object.
- **Recommend:** if the repo is the provider itself, mark the attribute `Sensitive: true` in the provider's schema. That's a code change for the provider owner.

## BP-06 Secret persisted in IaC state

**Looks like:** any secret that passes through a resource argument, a data source such as `conjur_secret` or `*_authtoken`, or an output. Terraform state stores every one of these in plain text, whether or not it is marked sensitive. Look at where state goes: a local `terraform.tfstate`, state uploaded as a CI artifact, or a remote backend with no encryption or access control.

**Why it matters:** the state file becomes a second, less-protected secret store. Whoever can read the state bucket or download the artifact gets every secret in it.

**Severity:**
- High if the state is committed, uploaded as an artifact, or kept in an unencrypted or broadly readable backend.
- Medium if it's kept in a backend with access control (still worth reducing).

Ignoring `*.tfstate` in `.gitignore`, as the source repo does, is good. Note it as a control that passes.

**Fix:**
- **Apply:** stop uploading state or plan files as artifacts, and stop printing them (`terraform show` in logs).
- **Recommend:** use an encrypted remote backend with tight access, use write-only or ephemeral arguments where the provider supports them, and fetch secrets in the workload at runtime rather than reading them through Terraform data sources.

## BP-07 Static credential handed to the pipeline through the CI secret store

**Looks like:** a long-lived credential kept in the CI platform's secret store and given to a step:

```yaml
- uses: crazy-max/ghaction-import-gpg@<sha>
  with:
    gpg_private_key: ${{ secrets.GPG_PRIVATE_KEY }}
    passphrase: ${{ secrets.PASSPHRASE }}
```

Also flag documented setups that expect static credentials in environment variables, such as `CYBERARK_PROVIDER_CLIENT_SECRET` or `CYBERARK_ACCOUNT_SECRET`, when the pipeline fills them from the CI store. (Source: `.github/workflows/release.yml`, `README.md`.)

**Why it matters:** the value never expires, isn't rotated centrally, and anyone who can edit the workflow can read it. A signing key is especially valuable: whoever holds it can publish releases that look trusted.

**Severity:** Medium. Migrate it to Secrets Manager.

**Fix:**
- **Apply:** stage the value in a Stage Secrets step at the path the user mapped, or stub it. Pass it to the consumer, here the action's `with:` inputs, and remove the `secrets.*` reference.
- **Recommend:** delete the CI-store secret once the new pipeline is verified. For signing keys, consider keyless signing (for example Sigstore) so there's no signing key to protect at all.

`GITHUB_TOKEN` is short-lived and issued per job, so don't migrate it. Check only that its `permissions:` are as narrow as the job allows.

## BP-08 Over-privileged automation identity

**Looks like:** setup instructions or policy that give the pipeline's identity a broad administrative role. In the source repo, the README tells you to add the Terraform user to the Privilege Cloud **Safe Managers** role. Also look for workflow-level `permissions:` broader than the jobs need, and Secrets Manager policy that grants a pipeline read on a whole branch rather than on specific variables.

**Why it matters:** if the pipeline's credential leaks, the damage is everything that role can do, not just what this pipeline needs.

**Severity:** Medium.

**Fix:**
- **Apply:** move broad workflow-level `permissions:` down to the jobs that need them.
- **Recommend:** a least-privilege role or Safe membership limited to the Safes and actions the pipeline uses. The pipeline's identity and its permissions in Secrets Manager belong to Phase 1 (workload identity), which this skill doesn't change. Include it with the claim output for the security team.

## BP-09 Real tenant and identity details in examples

**Looks like:** real-looking tenant IDs, tenant subdomains, service usernames (`automation@cyberark.cloud.<tenant>`), or member identities in examples and docs.

**Why it matters:** these aren't secrets, but they tell an attacker exactly which tenant and account to target with a leaked or guessed credential. They also make a leaked password from BP-04 immediately usable.

**Severity:** Low.

**Fix (apply):** replace them with placeholders (`<tenant-id>`, `automation@cyberark.cloud.<tenant-id>`).

## BP-10 Secret printed to the job log

**Looks like:** a command that writes a secret to output: `echo "password: $PASSWORD"`, `echo "${{ needs.x.outputs.creds }}"`, `printenv`/`env` in a job that holds secrets, `set -x` or `bash -x` around secret handling, verbose flags (`curl -v`, `TF_LOG=DEBUG`), or `terraform output` of a secret. (Source: the "Testing Credentials" step in `client-pipeline`.)

**Why it matters:** job logs are kept, often readable by everyone with repo access, and scraped by bots. Masking catches only values that were registered for masking, and only on platforms that support it.

**Severity:** High.

**Fix:**
- **Apply:** remove the print, or replace it with a check that reveals nothing (`[ -n "$PASSWORD" ] && echo "password staged"`), and remove `set -x` and verbose flags around secret handling.
- **Recommend:** have the organization's IAM team rotate any secret that has already reached a log.

## BP-11 Secret passed between jobs as an unmasked output

**Looks like:** a staging job that writes secrets to job outputs (`$GITHUB_OUTPUT` plus `outputs:` on the job), dotenv or report artifacts, or a workspace file, which a later job then reads. The `main` branch of `client-pipeline` passes username, password, address and database name this way, and `andy/dev` passes all fetched values as one JSON blob.

**Why it matters:**
- On GitHub, this only "works" because the values aren't masked: a masked value is dropped from job outputs. So every secret passed this way is unmasked and appears wherever the output is shown or logged.
- Artifacts and dotenv reports store secrets on the CI server.

**Severity:** High.

**Fix (apply):** move the Stage Secrets step into each consuming job (`boilerplate.md`), mask the values, pass them through step outputs or the environment within that job, and delete the cross-job outputs.

## BP-12 Secrets discovered through the resources endpoint

**Looks like:** a call to `/resources/{account}` to list, search (`?search=`) or count (`?count=true`) variables, usually followed by fetching whatever matched, for example with `/secrets?variable_ids=` built from the search results. (Source: `client-pipeline`, both branches.)

**Why it matters:**
- The pipeline's identity needs broader rights to discover secrets than to read them.
- The pipeline learns what else exists in the tenant.
- A loose search term, or one built from user input, retrieves secrets nobody reviewed.

The pipeline should fetch exactly the paths a human mapped.

**Severity:** High when the search term comes from user input (see BP-13). Medium otherwise.

**Fix (apply):** replace the discovery with Stage Secrets `stage` lines for explicit paths. Ask the user for the paths (SKILL.md step 4), offering "don't know", which stubs the path.

## BP-13 Untrusted input interpolated into the Stage Secrets script

**Looks like:** an expression the platform expands before the shell runs, used inside a script, especially in a secret path or search term. Examples are `${{ github.event.inputs.query_object }}`, `${{ github.event.pull_request.title }}` and `${{ github.head_ref }}`. (Source: `client-pipeline`, where the dispatch input is pasted into both the `resources` search and the secret path.)

**Why it matters:** the value becomes part of the script text, so whoever controls it can inject shell commands. Here they can also steer which secrets the pipeline fetches, using the pipeline's own identity.

**Severity:** High.

**Fix:**
- **Apply:** pass the input through `env:` and quote it (`"$QUERY_OBJECT"`), so it's data, not code.
- **Recommend:** don't let inputs choose secret paths at all, and use fixed mapped paths instead. If a choice is truly needed, accept only values from a fixed list (`type: choice` on a GitHub dispatch input).

## BP-14 Secrets Manager reached through a vendor action or plugin

**Looks like:** the pipeline fetches from Secrets Manager or Conjur through something it can't see inside: `cyberark/conjur-action` on GitHub, the Jenkins Conjur Credentials plugin, an orb, a marketplace task, Summon or Secretless.

**Why it matters:** don't assume it works. The best practice depends on three things the integration hides:
- how it signs in, and whether the authenticator it expects is the one this tenant has;
- whether it masks every line of a multi-line value such as a private key;
- how it hands values to the next step, and whether that crosses a job boundary.

Its version also drifts (an unpinned `@v2` changes under you), and a reviewer can't check its behaviour from the pipeline file.

**Severity:** Low when pinned to a commit SHA, Medium when not.

**Fix (apply):** replace it with the Stage Secrets step (`boilerplate.md`) in each consuming job. The paths it was configured with are the user's input: use them exactly as written, map each one to the env name its consumer reads, and stub any path that was a placeholder. In report mode, show the generated replacement step.

---

## Controls that pass

Report what the pipeline already does well, so the team doesn't undo it. From the source repos:

- **The pipeline signs in to Secrets Manager with the JWT authenticator and the job's identity token** (`client-pipeline`), so no stored credential is needed to reach Secrets Manager.
- **Third-party actions are pinned to full commit SHAs,** with a version comment.
- **`*.tfstate` and `*.tfvars` are listed in `.gitignore`.**
- **Provider schema marks `clientsecret` and resource `secret` as `Sensitive`,** which redacts them from CLI output. This is not enough on its own, because of BP-06.

Only credit what the pipeline file itself does. Anything done inside a vendor action or plugin (BP-14), such as its sign-in, masking or fetch, is not a control that passes, even when its inputs look right: you can't see that it works. Report it under BP-14 only.
