# Design

## Context

See proposal.md for motivation. This change builds on two that aren't implemented yet: `secret-guardrails` (scan script and rules) and `adopt-oracle-cloud` (Terraform in `lint`, and an empty `infra/`).

Facts, checked on 2026-12-24 unless noted:

**Terraform 1.17.3 and its `oci` backend**

- **Verified in its source:** the backend takes a lock by creating `KEY.lock` with `If-None-Match: *`, and removes it by deleting that object.
- **Verified in its source:** `auth = "SecurityToken"` needs `region` and `config_file_profile`.
- **Verified in its source:** the backend looks for `~/.oci` through `OCI_HOME_OVERRIDE`. The provider uses `TF_HOME_OVERRIDE`.
- **To be verified:** that a lock can be taken again after an earlier one was deleted (task 4.3). In a bucket with versioning, deleting leaves a marker. Oracle documents that a normal upload then works, but not one with `If-None-Match`.

**Oracle provider 10.1.0**

- **Verified by watching file access:** `terraform validate` and `terraform test` with a mocked provider never open `~/.oci/config`. An unmocked plan does.
- **Verified:** the resources in decision 4 pass `validate` and a mocked test, except those for notifications, events, alert rules and IAM policies, which weren't tried. The provider takes about 280 MB unpacked.
- **Verified in its schema:** besides the known types, `oci_objectstorage_preauthrequest` stores a URL that gives access without a sign-in.

**Scanner (Betterleaks 1.10.1)**

- **Verified:** every state contains the tenancy's OCID, so the rule for OCIDs reports every state. With `--disable-rule` for that one rule, a clean fake state passes and one with a fake client secret fails.

**Oracle services**

- **Verified in Oracle's documentation:** budget alerts are evaluated every 24 hours, so they warn but don't limit. A budget covers a compartment and its children, and can target the root compartment.
- **Verified in Oracle's documentation:** Cloud Guard needs a paid tenancy, and is free for configuration and activity detection. It sends events only from its reporting region. The "Cloud Event" responder rule is on by default and must stay on for email.
- **Verified in Oracle's documentation:** the console sign-on policy has one MFA rule for administrators and one for all users. It accepts an authenticator app, FIDO and a bypass code. Oracle doesn't activate it automatically in some tenancies, so it must be checked.
- **Verified in Oracle's documentation:** old versions can be deleted a set time after they stopped being the latest. The lifecycle service needs an IAM policy, which can be limited to single permissions.
- **Verified in Oracle's documentation:** when several quota policies cover the same resource, the most restrictive one wins. The core quota of a series covers its virtual and bare metal machines together.
- **Verified in Oracle's documentation:** a command-line session lasts at most an hour and can be refreshed for up to 24 hours. `oci session terminate` removes it.
- **To be verified:** that quotas bind when the service limits are dynamic (task 2.1). Oracle's pages don't say.
- **To be verified:** that Oracle accepts older security keys that support U2F but not FIDO2 (task 1.4). Oracle's pages don't say.

## Goals / Non-Goals

**Goals:** a tenancy that is safe to build in, state storage that later changes can rely on, and early answers to the questions that could stop the project.

**Non-Goals:** managing sign-in as code, limiting build costs, and fixing anything on the existing VMs.

## Decisions

**1. Order: inventory, emergency access, sign-in, quota check, code.** The inventory comes first because it shows what must not change. Emergency access comes before any sign-on change, because a wrong rule can lock everyone out. The emergency administrator uses a different mailbox from the daily one, so that losing one mailbox doesn't affect both. One session stays open during the change.

Oracle suggests two other safeguards, which aren't used. Excluding an administrator from MFA would leave the most powerful account weakly protected. A registered client application with an administrator role would be a permanent secret that skips MFA.

**2. No inventory script.** The AWS inventory needed a script because every region and service had to be proven empty. Here most resources are meant to stay, and one region is in use. Oracle's resource search lists all compartments in one request, so documented read-only commands are enough. chozian saves the results outside the repo and compares them at the end.

**3. What is done by hand and what is code.**

| By hand | Reason |
|---|---|
| Sign-on policy, factors, users | A failed apply could lock out the administrator |
| Cloud Guard | It is set up once, and Oracle's wizard creates the IAM policies it needs |
| Removing old credentials and policies | A one-time cleanup that needs judgment |

Everything else is in Terraform, where changes are reviewed and later differences show up in a plan.

**4. One module, `infra/tenancy`.** It holds the compartments, bucket, lifecycle rule and its IAM policy, budgets, notification topic and rule, and caps. The earlier AWS plan used a separate bootstrap module. With one module there is one state and one first run. The cost is that a mistake in a budget and the state bucket share a plan, which `prevent_destroy` covers. `oci-foundation` gets its own module and state, and finds the `rom` compartment by name.

Only `rom` and `rom/state` are created now. `oci-foundation` adds `ops`, `network` and `build`.

The budgets, quota policy, notification topic and event rule are in the root compartment, because they protect the whole tenancy.

**5. State bucket.** Private, versioned and in `rom/state`. A lifecycle rule deletes only the target `previous-object-versions` after 90 days. This also removes old lock objects. The IAM policy for the lifecycle service covers only `rom/state`, and allows only `BUCKET_INSPECT`, `BUCKET_READ`, `OBJECT_INSPECT` and `OBJECT_VERSION_DELETE`. Oracle's example also allows `OBJECT_DELETE`, which isn't needed for old versions as far as its documentation says. If the rule fails without it, add it (task 5.5). No other policy mentions this compartment, so only administrators have access.

Oracle encrypts every object at rest. A customer-managed key would add cost and a way to lose the state, and wouldn't protect against a stolen administrator session.

**6. Private values stay outside the repo folder.** They are in two files that Terraform gets by path:

| File in `~/.config/sm8250-rom-ci/` | Contains |
|---|---|
| `oci.tfbackend` | Storage namespace |
| `tenancy.tfvars` | Tenancy OCID, alert address, budget limits |

The bucket name, key, region and profile name aren't private, so they are in the code. The values from `tenancy.tfvars` do end up in the state, which is private. They aren't secrets.

**7. Apply from a separate clone.** Agent sandboxes can share chozian's working clone. An agent could then change code just before chozian applies it with an administrator session, or read the local state during the first run. chozian uses a second clone that is never given to a sandbox, on an up-to-date `main`.

**8. First run.** The bucket can't hold the state that creates it. As in the tested AWS procedure: move `backend.tf` aside, apply with local state, restore the file, run `terraform init -migrate-state`, check that the plan shows no changes, then delete the local copies. chozian applies directly and reviews the plan at the prompt, so no plan file is saved.

**9. Keeping secrets out of the state.** Terraform doesn't encrypt state before upload, so three layers apply:

- `check-infra.sh` rejects listed types in `*.tf` and `*.tf.json`. The list starts with:
  - `oci_identity_api_key`, `oci_identity_auth_token`, `oci_identity_customer_secret_key`, `oci_identity_smtp_credential`, `oci_identity_db_credential`, `oci_identity_ui_password`
  - the same credentials under `oci_identity_domains_` and `oci_identity_domains_my_`
  - `oci_identity_domains_app` and `oci_identity_domains_apps`, also as data sources
  - `oci_vault_secret`, `oci_secrets_secretbundle`, `oci_objectstorage_preauthrequest`
  - `tls_private_key`, `random_password`
- `scan-secrets.sh state` reads `terraform state pull` from a pipe. It turns off only the OCID rule, and fails on empty or invalid input. chozian runs it after every apply.
- If a secret is ever unavoidable, use write-only arguments, in a reviewed change.

A list of allowed types would be stricter, but every new resource would need an edit to it. The provider has hundreds of fields with secret-like names in services that this project won't use, so the list covers only likely ones.

**10. Quota check.** Quotas are the main limit on cost, and Oracle doesn't document how they behave with dynamic limits. chozian creates a temporary compartment with a small network and a quota policy that allows one E5 core and nothing else. Launches of a two-core E5, an E4, an A1 and a GPU machine must fail with a quota error. An error about capacity or service limits proves nothing. A one-core E5 launch must succeed, and is terminated at once with its disk. The time until a quota change takes effect is noted. The full tests of the real build quota stay in `oci-foundation`.

If quotas don't bind, stop. The state storage may still be built, but `oci-foundation` must not start until there is another way to limit costs.

**11. Caps on machine types.** The quota names come from Oracle's own list of limits, because names in the documentation can differ. The caps name single series, such as GPU, dense storage and unused standard series. They never use a whole family, because that would include the existing VMs. Bare metal machines of a capped series are capped with it. A test enforces this, and rejects any cap on A1 or on the micro type of Oracle's free offer.

E5 is the build machine's series, so it gets a limit instead of zero: 16 cores and 64 GB for the whole tenancy. This allows one build machine and stops E5 launches in compartments that have no quota of their own. The core quota applies in each availability domain, so at most three such machines can run. A zero limit would block builds, because the most restrictive policy wins. For the same reason, a larger build machine later needs a change here as well as in `oci-foundation`.

Caps protect against mistakes and a stolen GitHub login. An administrator can remove them, so they don't replace MFA.

chozian first compares the list with the inventory, on paper. If an existing VM uses another type, the test must cover that type too.

**12. Findings by email.** Cloud Guard has a rule that sends an event when it finds a problem. One event rule in the root compartment passes these to an email topic. Separate rules for policy and user changes aren't needed, because Cloud Guard's activity recipe reports those. All other responder rules stay off or ask first, so Cloud Guard can't change the existing VMs.

**13. Dependabot.** This is the first module, so `.github/dependabot.yml` gets a `terraform` entry for `/infra/tenancy`, with the same 7-day wait as the other entries.

## Risks / Trade-offs

- [A sign-on change locks out all administrators] → The emergency administrator is tested first, recovery codes are offline, and one session stays open.
- [Removing a credential breaks a service on an existing VM] → Check the last use and the VMs first. Deactivate before deleting where Oracle allows it. If in doubt, keep it.
- [An existing VM uses E5 and counts against its limit] → The paper check covers this. If one does, stop and choose the limit again.
- [A cap stops an existing VM from being recreated] → Single series only, a paper check, a test in `lint`, and a live check with a temporary VM of the same type. That VM may cost a few cents, because the free allowance counts as used.
- [Older security keys are refused] → Use an authenticator app on two devices, and consider newer keys later.
- [`lint` can't see a type inside a module from the internet, or a secret in an unlisted type] → The state scan runs after each apply, and review covers new modules. The scan happens after the upload, so a hit means revoking the secret and deleting old state versions.
- [`prevent_destroy` doesn't help if someone removes the resource from the code] → Changes are reviewed, chozian reads each plan, and old versions stay in the bucket.
- [Email in budgets and notifications can fail silently] → Each path is tested live once.
- [Budget alerts can be a day late] → They are warnings. Quotas and `cost-guards` limit the cost.

## Migration Plan

1. chozian does the inventory, sign-in and quota check. This needs no code.
2. Merge the pull request. This changes nothing in Oracle.
3. chozian runs the first apply, moves the state, and tests locking and recovery.
4. chozian compares the inventory and confirms that the existing VMs still work.

Rollback: remove the caps, budgets or alerts by reverting the code and applying. Turn off Cloud Guard in the console. The bucket and compartments cost almost nothing and can stay. Reversing a sign-on change needs the open session or the emergency administrator.
