# Account-wide security settings. Everything here applies to the whole AWS account.

terraform {
  required_version = "~> 1.13.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.75"
    }
  }
}

provider "aws" {
  region = "us-east-2"

  default_tags {
    tags = { Project = "sm8250-rom-ci" }
  }
}

variable "alert_email" {
  description = "Address for cost alerts. Set it in an ignored .tfvars file."
  type        = string
}

variable "monthly_limit_usd" {
  description = "Monthly cost that triggers an alert, in US dollars. Set it in an ignored .tfvars file."
  type        = number

  validation {
    condition     = var.monthly_limit_usd > 0
    error_message = "The limit must be more than 0."
  }
}

data "aws_caller_identity" "current" {}

locals {
  # Every region that AWS enables by default. scripts/aws-inventory.sh reads this file too.
  regions = toset(jsondecode(file("${path.module}/regions.json")))
}

# Block public access.

resource "aws_s3_account_public_access_block" "account" {
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_ebs_snapshot_block_public_access" "region" {
  for_each = local.regions
  region   = each.key
  state    = "block-all-sharing"
}

# AWS offers no mode that also hides images that are already public.
resource "aws_ec2_image_block_public_access" "region" {
  for_each = local.regions
  region   = each.key
  state    = "block-new-sharing"
}

# Safe defaults for new disks and instances. A launch can still set its own values.

resource "aws_ebs_encryption_by_default" "region" {
  for_each = local.regions
  region   = each.key
  enabled  = true
}

resource "aws_ec2_instance_metadata_defaults" "region" {
  for_each    = local.regions
  region      = each.key
  http_tokens = "required"
}

# An analyzer sees only the resources in its own region.
resource "aws_accessanalyzer_analyzer" "external" {
  for_each      = local.regions
  region        = each.key
  analyzer_name = "sm8250-rom-ci-external"
  type          = "ACCOUNT"
}

# A budget made by hand comes first and is imported. See docs/aws-account.md.
resource "aws_budgets_budget" "monthly" {
  name         = "monthly-cost"
  budget_type  = "COST"
  time_unit    = "MONTHLY"
  limit_amount = tostring(var.monthly_limit_usd)
  limit_unit   = "USD"

  dynamic "notification" {
    for_each = toset(["ACTUAL", "FORECASTED"])
    content {
      notification_type          = notification.key
      comparison_operator        = "GREATER_THAN"
      threshold                  = 100
      threshold_type             = "PERCENTAGE"
      subscriber_email_addresses = [var.alert_email]
    }
  }
}
