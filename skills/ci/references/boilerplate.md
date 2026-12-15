# Stage Secrets boilerplate

Inject these templates as they are. Change only three things: the connection settings, the `stage` lines (one per mapped or stubbed secret), and the consumer's `env:` mapping. The secrets in the examples (AWS keys, a registry login, an SSH key, a service principal secret, tokens) are only illustrations. Use the names and paths from the pipeline in front of you. Each template follows the same pattern: get the job's identity token, sign in to Secrets Manager's JWT authenticator, fetch each secret by its exact variable path, mask it, and hand it to the consuming steps under the environment variable name they already use.

## Contents
- REST calls the templates make
- GitHub Actions
- GitLab CI
- Azure Pipelines
- Jenkins and other platforms

## REST calls the templates make

| Call | Request |
|---|---|
| Sign in (JWT) | `POST {CONJUR_URL}/authn-jwt/{CONJUR_SERVICE_ID}/{CONJUR_ACCOUNT}/authenticate`, form body `jwt=<identity token>`, header `Accept-Encoding: base64`. Returns a short-lived session token (about 8 minutes), already base64-encoded. |
| Fetch one secret | `GET {CONJUR_URL}/secrets/{CONJUR_ACCOUNT}/variable/{variable path, "/" encoded as %2F}`, header `Authorization: Token token="<session token>"`. Returns the raw value. |

Nothing else. Don't call `/resources` to list, search or count variables: see the ground rules in `SKILL.md`.

Connection settings:

| Setting | SaaS | Self-Hosted |
|---|---|---|
| `CONJUR_URL` | `https://<subdomain>.secretsmgr.cyberark.cloud/api` | `https://<conjur-host>` |
| `CONJUR_ACCOUNT` | `conjur` | the account set at install |
| `CONJUR_SERVICE_ID` | the JWT authenticator's service ID, often the platform name (`github`, `gitlab`) | same |

These aren't secrets. Put them in the step's `env:` as shown, or in the platform's non-secret variables if the repo already does that. If the user answered "don't know", use `TODO-CONJUR_URL` and similar, with a `# TODO(ci)` comment.

`curl --fail` matters in every template: without it, an error page would be captured and used as if it were the secret. Never add `-k`. For a self-hosted server with a private CA, add `--cacert <bundle>`.

## GitHub Actions

Put the Stage Secrets step **in the job that consumes the secrets.** GitHub drops any job output that contains a masked value ("Skip output … since it may contain secret"), so a separate staging job can't hand masked secrets to another job. Step outputs within one job work. If several jobs need secrets, give each job its own Stage Secrets step, fetching only what that job uses.

```yaml
jobs:
  deploy:
    runs-on: ubuntu-latest
    permissions:
      id-token: write        # this job may request its identity token
      contents: read         # keep any permissions the job already had
    steps:
      # ...existing steps before the first consumer stay as they are...

      - name: Stage Secrets
        id: stage-secrets
        env:
          CONJUR_URL: https://<subdomain>.secretsmgr.cyberark.cloud/api
          CONJUR_ACCOUNT: conjur
          CONJUR_SERVICE_ID: github
        run: |
          set -euo pipefail
          # Add "&audience=<aud>" to the URL if the authenticator checks the audience.
          JWT="$(curl -sS --fail -H "Authorization: bearer ${ACTIONS_ID_TOKEN_REQUEST_TOKEN}" \
            "${ACTIONS_ID_TOKEN_REQUEST_URL}" | jq -r .value)"
          echo "::add-mask::${JWT}"
          SESSION_TOKEN="$(curl -sS --fail -X POST \
            -H 'Content-Type: application/x-www-form-urlencoded' -H 'Accept-Encoding: base64' \
            --data-urlencode "jwt=${JWT}" \
            "${CONJUR_URL}/authn-jwt/${CONJUR_SERVICE_ID}/${CONJUR_ACCOUNT}/authenticate")"
          echo "::add-mask::${SESSION_TOKEN}"

          sm_get() {
            curl -sS --fail -H "Authorization: Token token=\"${SESSION_TOKEN}\"" \
              "${CONJUR_URL}/secrets/${CONJUR_ACCOUNT}/variable/$(printf '%s' "$1" | sed 's#/#%2F#g')" \
              || { echo "Stage Secrets: could not fetch $1" >&2; return 1; }
          }
          stage() {  # stage <OUTPUT_NAME> <variable path>
            local value
            value="$(sm_get "$2")"
            while IFS= read -r line; do [ -n "$line" ] && echo "::add-mask::${line}"; done <<< "$value"
            { echo "$1<<__SM_EOF__"; printf '%s\n' "$value"; echo "__SM_EOF__"; } >> "$GITHUB_OUTPUT"
          }

          stage AWS_ACCESS_KEY_ID     'data/vault/ci-aws/deploy-user/awsaccesskeyid'
          stage AWS_SECRET_ACCESS_KEY 'data/vault/ci-aws/deploy-user/password'
          stage SLACK_WEBHOOK_URL     'TODO/SLACK_WEBHOOK_URL'   # TODO(ci): map SLACK_WEBHOOK_URL to its Secrets Manager variable path

      - name: Upload
        env:
          AWS_ACCESS_KEY_ID: ${{ steps.stage-secrets.outputs.AWS_ACCESS_KEY_ID }}
          AWS_SECRET_ACCESS_KEY: ${{ steps.stage-secrets.outputs.AWS_SECRET_ACCESS_KEY }}
        run: aws s3 sync ./dist s3://example-bucket

      - name: Notify
        env:
          SLACK_WEBHOOK_URL: ${{ steps.stage-secrets.outputs.SLACK_WEBHOOK_URL }}
        run: ./scripts/notify.sh
```

Notes:
- `stage` masks every line of a value, so multi-line secrets such as private keys stay masked. It also writes each value with a delimiter, so multi-line values survive the trip to `$GITHUB_OUTPUT`.
- The runner needs `curl`, `jq` and `sed`. GitHub-hosted Ubuntu runners have all three, but check self-hosted runners.
- If a consumer passes the secret to an action's `with:` input, map it there instead: `aws-secret-access-key: ${{ steps.stage-secrets.outputs.AWS_SECRET_ACCESS_KEY }}`.
- Don't leave the replaced reference in a comment (`# was ${{ secrets.X }}`): it still matches secret-reference audits. Record it in the report instead.

## GitLab CI

GitLab jobs don't share a shell, and passing values between jobs would write them to an artifact. So the Stage Secrets commands run in the consuming job's `before_script`, from a hidden template job that each consuming job reuses with `!reference`.

```yaml
.stage-secrets:
  id_tokens:
    CONJUR_JWT:
      aud: <audience the authenticator expects>
  variables:
    CONJUR_URL: https://<subdomain>.secretsmgr.cyberark.cloud/api
    CONJUR_ACCOUNT: conjur
    CONJUR_SERVICE_ID: gitlab
  before_script:
    - |
      SESSION_TOKEN="$(curl -sS --fail -X POST \
        -H 'Content-Type: application/x-www-form-urlencoded' -H 'Accept-Encoding: base64' \
        --data-urlencode "jwt=${CONJUR_JWT}" \
        "${CONJUR_URL}/authn-jwt/${CONJUR_SERVICE_ID}/${CONJUR_ACCOUNT}/authenticate")" || exit 1
      sm_get() {
        curl -sS --fail -H "Authorization: Token token=\"${SESSION_TOKEN}\"" \
          "${CONJUR_URL}/secrets/${CONJUR_ACCOUNT}/variable/$(printf '%s' "$1" | sed 's#/#%2F#g')" \
          || { echo "Stage Secrets: could not fetch $1" >&2; return 1; }
      }

deploy:
  extends: .stage-secrets
  before_script:
    - !reference [.stage-secrets, before_script]
    - |
      REGISTRY_USER="$(sm_get 'data/vault/ci-registry/deploy-bot/username')" || exit 1
      export REGISTRY_USER
      REGISTRY_PASSWORD="$(sm_get 'data/vault/ci-registry/deploy-bot/password')" || exit 1
      export REGISTRY_PASSWORD
      SSH_PRIVATE_KEY="$(sm_get 'TODO/SSH_PRIVATE_KEY')" || exit 1   # TODO(ci): map SSH_PRIVATE_KEY to its Secrets Manager variable path
      export SSH_PRIVATE_KEY
    # ...the job's existing before_script lines, if any, go here...
  script:
    - ./deploy.sh           # unchanged; reads REGISTRY_USER, REGISTRY_PASSWORD and SSH_PRIVATE_KEY as before
```

Notes:
- Assign and `export` on separate lines. `export X="$(cmd)"` hides a failed fetch, because `export` itself succeeds.
- GitLab can't mask values fetched at runtime. Don't print them, and don't run these jobs with `CI_DEBUG_TRACE`.
- Remove the replaced variable from the job's `variables:`. Tell a human to delete it from the project's CI/CD settings once the pipeline is green.
- The job image needs `curl` (Alpine-based images often only have `wget`).

## Azure Pipelines

Run Stage Secrets as a step in the consuming job. `task.setvariable … issecret=true` masks the value, and later steps in the same job read it as `$(NAME)`. Secret variables are not put into the environment automatically, so each consumer maps them with `env:`.

```yaml
steps:
  - bash: |
      set -euo pipefail
      JWT="$(curl -sS --fail -X POST -H "Authorization: Bearer ${SYSTEM_ACCESSTOKEN}" \
        -H 'Content-Type: application/json' -d '{}' \
        "${SYSTEM_OIDCREQUESTURI}?api-version=7.1-preview.1&serviceConnectionId=${SM_SERVICE_CONNECTION_ID}" \
        | jq -r .oidcToken)"
      echo "##vso[task.setsecret]${JWT}"
      SESSION_TOKEN="$(curl -sS --fail -X POST \
        -H 'Content-Type: application/x-www-form-urlencoded' -H 'Accept-Encoding: base64' \
        --data-urlencode "jwt=${JWT}" \
        "${CONJUR_URL}/authn-jwt/${CONJUR_SERVICE_ID}/${CONJUR_ACCOUNT}/authenticate")"
      echo "##vso[task.setsecret]${SESSION_TOKEN}"
      sm_get() {
        curl -sS --fail -H "Authorization: Token token=\"${SESSION_TOKEN}\"" \
          "${CONJUR_URL}/secrets/${CONJUR_ACCOUNT}/variable/$(printf '%s' "$1" | sed 's#/#%2F#g')" \
          || { echo "Stage Secrets: could not fetch $1" >&2; return 1; }
      }
      stage() { local v; v="$(sm_get "$2")"; echo "##vso[task.setvariable variable=$1;issecret=true]${v}"; }

      stage ARM_CLIENT_SECRET 'data/vault/azure-sp/terraform-deployer/password'
      stage SONAR_TOKEN       'TODO/SONAR_TOKEN'   # TODO(ci): map SONAR_TOKEN to its Secrets Manager variable path
    displayName: Stage Secrets
    env:
      SYSTEM_ACCESSTOKEN: $(System.AccessToken)
      SM_SERVICE_CONNECTION_ID: <workload identity federation service connection ID>
      CONJUR_URL: https://<subdomain>.secretsmgr.cyberark.cloud/api
      CONJUR_ACCOUNT: conjur
      CONJUR_SERVICE_ID: azure-devops

  - bash: terraform apply -auto-approve
    displayName: Terraform apply
    env:
      ARM_CLIENT_SECRET: $(ARM_CLIENT_SECRET)   # Stage Secrets output, replacing the variable-group secret
```

Notes:
- Azure DevOps issues identity tokens only through a service connection that uses workload identity federation. The token's audience and subject are set by Azure (`api://AzureADTokenExchange`, `sc://<org>/<project>/<connection>`), and the JWT authenticator must be configured for them. That configuration is Phase 1, which is assumed. If no such service connection exists, stub `SM_SERVICE_CONNECTION_ID` and note it in the report's claim output, with the `sub` value the security team should expect. Check this endpoint against current Azure DevOps docs.
- `setvariable` keeps only one line. Base64-encode multi-line secrets in `stage` and decode them in the consumer.

## Jenkins and other platforms

Apply the same pattern with the platform's own primitives (see `platform-notes.md` for how each platform issues identity tokens and masks values):

1. Get the job's identity token, or use the API key fallback where the platform has none: `POST {CONJUR_URL}/authn/{account}/{url-encoded host id}/authenticate`, with the key from the CI store as the raw body. That key is a remaining "secret zero", so report it as Low.
2. Sign in, then fetch each secret by its exact path with `sm_get` as above.
3. Keep the values in the consuming step's own process. On **Jenkins**, run the Stage Secrets commands and the consumer's commands in the **same `sh` step**, with `set +x`. Values assigned to `env.X` in Groovy aren't masked and spread to later stages.
4. Mask with the platform's mechanism if it has one. If it doesn't, never print the value.
