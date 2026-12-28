# Oracle tenancy

How to secure the Oracle tenancy, and how to run the Terraform code in `infra/tenancy`. The tenancy also holds personal VMs. Nothing here changes them.

Only the maintainer runs these steps. Coding agents have no Oracle credentials. This repo is public, so never commit an OCID, the storage namespace, an email address, a cost limit or an inventory result. Do the sections in order the first time.

You need `bash`, `jq` and a browser. Prices are in [Oracle's price list](https://www.oracle.com/cloud/price-list/).

## 1. Sign in on the command line

Install the [Oracle CLI](https://docs.oracle.com/en-us/iaas/Content/API/SDKDocs/cliinstall.htm). Then sign in through the browser:

```bash
oci session authenticate --region us-ashburn-1 --profile-name rom-admin
```

This creates a temporary session, not an API key. In every new terminal, run:

```bash
umask 077
export OCI_CLI_PROFILE=rom-admin OCI_CLI_AUTH=security_token
TENANCY=$(sed -n '/^\[rom-admin\]/,/^\[/s/^tenancy *= *//p' ~/.oci/config)
oci iam region-subscription list --output table
```

The last command must list one region, US East (Ashburn). Never subscribe to another one, because that can't be undone.

| To | Run |
|---|---|
| Check the session | `oci session validate --profile rom-admin --auth security_token` |
| Extend it by an hour, for up to 24 hours | `oci session refresh --profile rom-admin` |
| End it | `oci session terminate --profile rom-admin` |

Never run `oci setup config`, because it sets up an API key. Don't use `oci session authenticate` in an agent sandbox.

## 2. Take an inventory

Do this before you change anything. The commands only read.

```bash
out=~/.local/state/sm8250-rom-ci/oracle/$(date +%F-%H%M)
mkdir -p "$out"

oci search resource structured-search --query-text 'query all resources' --limit 1000 >"$out/resources.json"
jq -r '.data.items[] | select(."resource-type" == "Instance") | .identifier' "$out/resources.json" |
  while read -r id; do oci compute instance get --instance-id "$id" </dev/null; done >"$out/instances.json"
for type in bootvolume volume bootvolumebackup volumebackup vcn subnet securitylist; do
  oci search resource structured-search --query-text "query $type resources return allAdditionalFields" --limit 1000 >"$out/$type.json"
done

for kind in user group dynamic-group policy; do
  oci iam "$kind" list --compartment-id "$TENANCY" --all >"$out/$kind.json"
done
jq -r '.data[].id' "$out/user.json" | while read -r id; do
  oci iam user api-key list --user-id "$id" </dev/null
  for kind in auth-token customer-secret-key smtp-credential; do
    oci iam "$kind" list --user-id "$id" </dev/null
  done
done >"$out/credentials.json"

oci iam domain list --compartment-id "$TENANCY" --all >"$out/domains.json"
jq -r '.data[].url' "$out/domains.json" | while read -r url; do
  oci identity-domains apps list --endpoint "$url" --all --attributes displayName,active,isOAuthClient </dev/null
done >"$out/apps.json"

oci usage-api usage-summary request-summarized-usages --tenant-id "$TENANCY" --granularity MONTHLY \
  --time-usage-started "$(date -d '-2 months' +%Y-%m-01)" --time-usage-ended "$(date +%F)" \
  --group-by '["service", "skuName"]' >"$out/costs.json"
```

Then check:

- `resources.json` has no `opc-next-page` entry. If it has one, there are more than 1,000 resources, so run the search again with `--page`.
- Every VM that you know is in `instances.json`, with its type, size and state.
- You can explain each line in `costs.json`. For more detail, open **Billing & Cost Management > Cost Management > Cost Analysis**. New costs can take 48 hours to appear.

An empty file means that nothing exists only if the command didn't print an error. `policy.json` and `dynamic-group.json` cover only the root compartment. Policies elsewhere are in `resources.json`.

### Compare two inventories

```bash
diff <(jq -S 'del(.etag)' OLD/instances.json) <(jq -S 'del(.etag)' NEW/instances.json)
diff <(jq -r '.data.items[] | [."resource-type", ."display-name", .identifier] | @tsv' OLD/resources.json | sort) \
     <(jq -r '.data.items[] | [."resource-type", ."display-name", .identifier] | @tsv' NEW/resources.json | sort)
```

The first command must print nothing. The second may show only project resources, removed credentials and new backups. Compare the disk and network files in the same way as the resources.

### Check the addresses

1. **Profile menu > User settings.** Check your email address. It receives security notifications.
2. **Billing & Cost Management > Billing > Upgrade and Manage Payment.** Check the payment method and the contact details.

## 3. Secure sign-in

A wrong sign-on rule can lock out everyone, so keep the order below. Leave one browser signed in as an administrator until this section is done.

Oracle's guide suggests excluding one administrator from MFA, or registering a client application as a way back in. Don't do either. The first leaves the most powerful account weakly protected, and the second is a permanent secret that skips MFA. The emergency administrator replaces both.

### Register your factors

1. Open **Profile menu > User settings** and select the **Security** tab.
2. Under 2-step verification, add a security key first. Oracle doesn't say whether it accepts keys that support only U2F and not FIDO2. If yours is refused, use an authenticator app.
3. Add a second factor, such as an authenticator app on another device.
4. Test each factor with a separate sign-in in a private browser window.

If security keys aren't offered, open **Identity & Security > Identity > Domains**, select the domain, then **Authentication**, and turn the factor on.

### Create the emergency administrator

Use this account only if you can't sign in as yourself.

1. In the domain, open **User management** and create a user. Use an email address in a different mailbox from your daily one, so that losing one mailbox doesn't affect both. Select the **Administrators** group.
2. Open the activation email in a private window, set a strong password and register two factors that belong only to this account.
3. On the **Security** tab, under **Bypass codes**, select **Generate**. Write the code down and store it offline with the password.
4. Sign in once with a factor, and once with the bypass code.
5. The used code no longer works. Generate a new one and store it offline.
6. Check that a message to the address of this account arrives. The activation email proves this.

### Require MFA from everyone

1. In the domain, open **Domain policies** and select **Security Policy for OCI Console**.
2. It must be active. If it isn't, select **Actions > Activate sign-on policy**. Oracle doesn't always activate it itself.
3. It must contain the rules **MFA for administrators** and **MFA for all users**, without excluded users. The console application must be assigned to it.
4. Sign in with only the password in a private window. Oracle must ask for a second factor.
5. Repeat this for each domain in `domains.json`.

### If you're locked out

1. Use the browser session that is still open.
2. Otherwise, sign in as the emergency administrator, with a factor or the bypass code. In the domain, deactivate the changed rule or repair your user. For another user, **More Actions > Generate bypass code** creates a code.
3. Otherwise, contact [Oracle support](https://www.oracle.com/corporate/contact/) through the live chat. Expect to prove who you are.

Afterwards, replace the used bypass code.

## 4. Remove old access

Go through the files from the inventory. For each user, group, dynamic group, policy, API key, auth token, secret key, SMTP credential and OAuth client:

1. Find out what uses it. Search the VMs for `~/.oci/config`, for scripts, and for backup and mail settings.
2. If a VM uses it, keep it and note the reason privately. If you aren't sure, keep it.
3. If nothing uses it, deactivate it first where Oracle allows this. Delete it later.

Administrators must not have an API key. If a VM uses the key of an administrator, first create a separate user with only the access that the VM needs.

Take the inventory again and check that the services on the VMs still work.

## 5. Review the existing VMs

Only look. Note problems privately, and decide about them separately.

- **Open ports:** in `securitylist.json`, look for inbound rules from `0.0.0.0/0` or `::/0`. Network security groups can also open ports.
- **Old metadata endpoint:** in `instances.json`, `are-legacy-imds-endpoints-disabled` should be `true`.
- **Updates:** sign in to each VM and check for pending updates.
- **Backups:** count the entries in `bootvolumebackup.json` and `volumebackup.json`. Five are free in total.

## 6. Turn on Cloud Guard

Cloud Guard reports risky settings and activity. The parts used here are free, but need a paid tenancy.

1. Open **Identity & Security > Cloud Guard** and select **Enable Cloud Guard**.
2. Select **Create policy**. These permissions let Cloud Guard read the tenancy.
3. Choose **US East (Ashburn)** as the reporting region. Emails work only from this region, and changing it later deletes all findings.
4. Monitor **All** compartments, and select Oracle's configuration and activity detector recipes. Then select **Enable**.
5. Open **Cloud Guard > Configuration > Targets** and select the target. Under **Responder recipe**, add Oracle's responder recipe if none is listed.
6. Open the recipe from the target. The **Cloud Event** rule must be enabled, with **Execute automatically** as its trigger.
7. For every other rule, the trigger must be **Ask me before executing rule**. Don't add the policy statements that a rule asks for. Without them, the rule can't change anything.

Emails start after the first apply.

## 7. Check that quotas work

Quotas are the main limit on cost, but Oracle doesn't document whether they work with limits that grow automatically. This check creates one small machine for a few minutes, which should cost a few cents at most.

Find the exact names first. This prints only names, so you can share the list:

```bash
oci limits definition list --compartment-id "$TENANCY" --service-name compute --all \
  --query 'data[?"are-quotas-supported"].name' | jq -r '.[]' | sort
```

Put the two names for E5 into the first lines below. Oracle's documentation uses the names shown, but your list decides.

```bash
E5_CORES=standard-e5-core-ad-count
E5_MEMORY=standard-e5-memory-count

C=$(oci iam compartment create --compartment-id "$TENANCY" --name quota-check \
  --description "Temporary quota check" --wait-for-state ACTIVE --query data.id --raw-output)
AD=$(oci iam availability-domain list --query 'data[0].name' --raw-output)
VCN=$(oci network vcn create --compartment-id "$C" --display-name quota-check --cidr-block 10.99.0.0/24 \
  --wait-for-state AVAILABLE --query data.id --raw-output)
SUBNET=$(oci network subnet create --compartment-id "$C" --vcn-id "$VCN" --display-name quota-check \
  --cidr-block 10.99.0.0/24 --prohibit-public-ip-on-vnic true \
  --wait-for-state AVAILABLE --query data.id --raw-output)

jq -n --arg cores "$E5_CORES" --arg memory "$E5_MEMORY" '[
  "zero compute-core quotas in compartment quota-check",
  "zero compute-memory quotas in compartment quota-check",
  "set compute-core quota \($cores) to 1 in compartment quota-check",
  "set compute-memory quota \($memory) to 16 in compartment quota-check"
]' >/tmp/quota-check.json
date
QUOTA=$(oci limits quota create --compartment-id "$TENANCY" --name quota-check \
  --description "Temporary quota check" --statements file:///tmp/quota-check.json --query data.id --raw-output)
```

A new compartment can take a few minutes to work everywhere. If a command says that it doesn't exist, wait and run it again.

Oracle says that a quota can take 10 minutes to start. Repeat this until it shows `1`, and note how long that took:

```bash
date; oci limits resource-availability get --compartment-id "$C" --service-name compute \
  --limit-name "$E5_CORES" --availability-domain "$AD" --query 'data."effective-quota-value"'
```

Now try the launches:

```bash
launch() { # SHAPE CORES MEMORY_IN_GB
  local image config=()
  image=$(oci compute image list --compartment-id "$TENANCY" --operating-system "Oracle Linux" --shape "$1" \
    --sort-by TIMECREATED --limit 1 --query 'data[0].id' --raw-output)
  [[ $1 != *.Flex ]] || config=(--shape-config "{\"ocpus\": $2, \"memoryInGBs\": $3}")
  oci compute instance launch --compartment-id "$C" --availability-domain "$AD" --subnet-id "$SUBNET" \
    --display-name quota-check --assign-public-ip false --image-id "$image" --shape "$1" "${config[@]}"
}

launch VM.Standard.E5.Flex 2 16
launch VM.Standard.E4.Flex 1 16
launch VM.Standard.A1.Flex 1 6
launch VM.GPU.A10.1 0 0
```

Each of the four must fail with the code `QuotaExceeded`. Any other error proves nothing:

| Error | Meaning |
|---|---|
| `QuotaExceeded` | The quota works for this type |
| `LimitExceeded` | The account's own limit stopped it. Try another type of the same kind |
| `Out of host capacity` | Oracle has no free machine. Try again later or in another availability domain |
| An error about the image | Choose an image that fits the type |

**If a launch succeeds, or you can't get `QuotaExceeded`, clean up and stop.** The cost limits of this project depend on quotas. Tell the agent the type and the error code, without any OCID.

The allowed launch must work:

```bash
VM=$(launch VM.Standard.E5.Flex 1 8 | jq -r .data.id)
```

### Clean up

Run this also when the check failed. If a forbidden machine was created, terminate it in the same way.

```bash
oci compute instance terminate --instance-id "$VM" --preserve-boot-volume false --force --wait-for-state SUCCEEDED
oci network subnet delete --subnet-id "$SUBNET" --force --wait-for-state TERMINATED
oci network vcn delete --vcn-id "$VCN" --force --wait-for-state TERMINATED
oci limits quota delete --quota-id "$QUOTA" --force
oci iam compartment delete --compartment-id "$C" --force
rm /tmp/quota-check.json

oci search resource structured-search \
  --query-text "query all resources where compartmentId = '$C' && lifecycleState != 'TERMINATED' && lifecycleState != 'DELETED'" \
  --query 'data.items[].["resource-type", "lifecycle-state"]'
```

The search must find nothing. Its index can be a few minutes behind. Oracle keeps showing the deleted compartment for 90 days.

## 8. Prepare the first apply

Agents can write to your normal clone, so never apply from there. Use a second clone that no sandbox can reach:

```bash
git clone https://github.com/chozian/sm8250-rom-ci.git ~/rom-infra
```

Create two private files with a text editor, so that the values don't end up in your shell history:

| File in `~/.config/sm8250-rom-ci/` | Content |
|---|---|
| `oci.tfbackend` | `namespace = "..."`, with the output of `oci os ns get` |
| `tenancy.tfvars` | `tenancy_ocid`, `alert_email`, `tenancy_budget` and `project_budget`. The budgets are whole numbers per month, in the currency of your account |

```bash
chmod 600 ~/.config/sm8250-rom-ci/{oci.tfbackend,tenancy.tfvars}
```

The tenancy must not have a compartment named `rom` yet, because Terraform would take it over without asking.

Install the Terraform version from `scripts/tools.lock`.

## 9. First run

The bucket can't hold the state that creates it, so the first apply uses a local state. In a terminal that is set up as in section 1:

```bash
cd ~/rom-infra/infra/tenancy
private=~/.config/sm8250-rom-ci

mv backend.tf backend.tf.off
terraform init -lockfile=readonly
terraform apply -var-file="$private/tenancy.tfvars"
```

Read the plan before you type `yes`. It must only create resources. If Oracle rejects the lifecycle rule because of missing permissions, wait a few minutes and apply again: a new policy doesn't work immediately.

Then move the state into the bucket. Answer `yes` when Terraform asks whether to copy it:

```bash
mv backend.tf.off backend.tf
terraform init -lockfile=readonly -migrate-state -backend-config="$private/oci.tfbackend"
terraform plan -var-file="$private/tenancy.tfvars"
```

Only if the plan shows no changes, delete the local copies:

```bash
rm terraform.tfstate terraform.tfstate.backup
git status --short --ignored
```

Git may list only `.terraform/`, which holds the provider and the backend settings.

Then:

1. Scan the state, as shown in section 10.
2. Check that Oracle refuses a request without a sign-in. This must print an error and no state:

   ```bash
   curl "https://objectstorage.us-ashburn-1.oraclecloud.com/n/NAMESPACE/b/rom-terraform-state/o/tenancy%2Fterraform.tfstate"
   ```

3. Run `terraform plan -destroy -var-file="$private/tenancy.tfvars"`. It must fail with `Instance cannot be destroyed` and name the bucket and both compartments.
4. Open the email from Oracle and select **Confirm Subscription**. Without this, no findings arrive.

## 10. Later changes

Apply only merged code:

```bash
cd ~/rom-infra
git switch main && git pull --ff-only && git status --short
cd infra/tenancy
private=~/.config/sm8250-rom-ci
terraform init -lockfile=readonly -backend-config="$private/oci.tfbackend"
terraform apply -var-file="$private/tenancy.tfvars"
terraform state pull | ../../scripts/scan-secrets.sh state
```

`git status` must print nothing. Read the plan at the prompt, and don't save it with `-out`, because a saved plan contains private values. After an interrupted run, run a plan to see what is missing.

### If the scan finds a secret

The scan doesn't write the state to disk or show the secret. It ignores OCIDs, which every state contains. If it finds something:

1. Revoke the secret where it was issued.
2. Remove the resource from the code, in a pull request, and apply.
3. Delete the old versions of the state that contain it. List them as in section 11, and run `oci os object delete --bucket-name rom-terraform-state --object-name tenancy/terraform.tfstate --version-id VERSION` for each one.
4. Add the resource type to the list in `scripts/check-infra.sh`.

Exit code 2 means that the scan didn't run, for example because the session has expired.

## 11. Recover the state

Every change keeps the previous version for 90 days. List the versions:

```bash
oci os object list-object-versions --bucket-name rom-terraform-state --prefix tenancy/terraform.tfstate --all \
  --query 'data[].{name:name, version:"version-id", modified:"time-modified", deleted:"is-delete-marker"}' --output table
```

Choose the last good version of `tenancy/terraform.tfstate`, not of the `.lock` object. Make sure that nobody is running Terraform. Then:

```bash
oci os object get --bucket-name rom-terraform-state --name tenancy/terraform.tfstate --version-id VERSION --file - |
  terraform state push -force -
terraform plan -var-file="$private/tenancy.tfvars"
```

`-force` lets an older state replace a newer one. The plan must show no changes. If it wants to create resources that already exist, you chose a version that is too old. Don't apply.

If the current state can't be read at all, `terraform state push` fails. In that case, replace the object directly:

```bash
oci os object get --bucket-name rom-terraform-state --name tenancy/terraform.tfstate --version-id VERSION --file - |
  oci os object put --bucket-name rom-terraform-state --name tenancy/terraform.tfstate --file - --force
```

### Remove a stuck lock

If a run is killed, its lock stays and later runs stop with `Error acquiring the state lock`. The message shows who made the lock and when, and its ID.

1. Check that no Terraform process is still running, on any machine.
2. Run `terraform force-unlock LOCK_ID`.
3. Run a plan, because the killed run may have stopped halfway.

## What has been tested

An agent checked the commands, their options and the console paths against Oracle's documentation and CLI 3.99.1 in December 2026, but can't sign in to Oracle. With a throwaway module and local files, it also tested the move of the state, the restore of an older state, the restore of an unreadable one, the lock error and the refusal to destroy.

Only the maintainer can test the rest:

- everything in the console, and all commands that need a session
- creating a lock again after it was deleted, and `terraform force-unlock`, in the bucket
- restoring a version from the bucket
- the emails, the quotas and the deletion of old versions
