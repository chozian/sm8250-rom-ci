# AWS account

How to secure and clean the AWS account, which is being retired. Nothing is built there. Do the sections in order the first time.

Only the maintainer runs these steps. Coding agents have no AWS credentials. This repo is public, so never commit an account ID, email address, cost limit or inventory result.

You need `bash`, `jq` and AWS CLI 2.22 or later.

## 1. First day: secure the root user

Sign in to the [AWS console](https://console.aws.amazon.com/) as root. The account menu is at the top right.

1. **Account menu > Account.** Check the email address under **Account details**, the phone number under **Contact information**, and the security contact under **Alternate contacts**.
2. On the same page, edit **IAM User and Role Access to Billing Information** and select **Activate IAM Access**. Without it, your admin user can't see costs.
3. **Billing and Cost Management > Payment preferences.** Check the payment method.
4. **Account menu > Security credentials > Assign MFA device > Passkey or Security Key.** Register every security key you own (AWS allows eight) and remove old devices.
5. On the same page, delete every root access key under **Access keys**.
6. **Billing and Cost Management > Cost Explorer.** Open it once. AWS then prepares the cost data that the inventory needs. The current month takes about a day, and older months take a few days longer.

### Create a budget alert by hand

The budget emails you about unexpected costs.

1. **Billing and Cost Management > Budgets > Create budget.**
2. Choose **Use a template (simplified)**, then **Monthly cost budget**.
3. Enter a name, your limit and your email address.
4. Check that the budget is in the list.

### Create your daily sign-in

1. Switch the console to **US East (Ohio)**, open **IAM Identity Center**, and choose **Enable**. If AWS asks for the instance type, choose a single Region. Changing the region later means starting again. AWS creates an organization for the account, which is free.
2. **Settings > Authentication > Multi-factor authentication > Configure.** Require MFA at every sign-in, and require users without a device to register one.
3. **Users > Add user.** Create your user, accept the email invitation, and register your security keys.
4. **Permission sets > Create permission set.** Choose the predefined **AdministratorAccess** set. A session lasts one hour unless you choose up to 12.
5. **AWS accounts.** Select the account, choose **Assign users or groups**, and assign your user with that permission set.
6. Set up the CLI. Use the start URL from the Identity Center dashboard, `us-east-2` for both regions, and `rom-admin` as the profile name:

   ```bash
   aws configure sso
   export AWS_PROFILE=rom-admin
   aws sts get-caller-identity
   ```

   The ARN must contain `AWSReservedSSO_AdministratorAccess`. If no browser opens, which can happen in WSL, add `--use-device-code`.

Later, sign in with `aws sso login --profile rom-admin`.

### Deactivate old access keys

Do this only after both root and the new sign-in work. For each IAM user:

```bash
aws iam list-users --query 'Users[].UserName'
aws iam list-access-keys --user-name USER
aws iam update-access-key --user-name USER --access-key-id KEY_ID --status Inactive
```

Don't delete the keys yet. If something you need stops working, you can set a key back to `Active`.

## 2. Take an inventory

```bash
scripts/aws-inventory.sh
```

This only reads. It covers every enabled region, IAM, and the last 60 days of cost. Each run costs $0.01 for the cost request. The full results go to a private file under `~/.local/state/sm8250-rom-ci/`. Use `--output FILE` for another place, but not in this repo.

| Code | Meaning |
|---|---|
| 0 | Only expected or kept items exist |
| 1 | Other items exist. They are listed under **Unexpected items** |
| 2 | An error, or something couldn't be read. An unread service is not an empty one |

- **Expected items** are listed in `config/aws/expected-items.txt`.
- **`billing:check-by-hand`** means that a service charged you, but the inventory doesn't cover it fully. Look at that service in the console, then mark the line like any other item.
- **`account:region`** means that a region is enabled but isn't listed in `config/aws/regions.json`. Disable the region, or add it to that file.

### Mark each item

Copy the unexpected items from the results file into your private keep file:

```bash
mkdir -p ~/.config/sm8250-rom-ci
grep '^unexpected' RESULTS_FILE >>~/.config/sm8250-rom-ci/aws-keep.tsv
```

In the keep file, change the first word of every line to `keep` or `delete`. Leave the tabs as they are. Then run the inventory again. It stops if a line is still unmarked. Kept items no longer count as unexpected, and items marked `delete` do until they are gone.

## 3. Clean up

Deleted resources can't be restored. Before you delete anything, look for data that can't be recreated: domains, DNS zones, S3 buckets, and disk or database snapshots.

1. Delete the marked resources.
2. Check again that root and your Identity Center sign-in work. Then delete old IAM users, keys and roles.
3. Delete the default network (`ec2:vpc` with the detail `default network`) in each region.
4. Run the inventory again.

Some deletions have a waiting period. For example, a KMS key stays listed as `PendingDeletion` for 7 to 30 days. To get exit code 0 before that ends, mark the item as `keep`.
