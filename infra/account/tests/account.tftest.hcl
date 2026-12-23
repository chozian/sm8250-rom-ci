mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }
}

variables {
  alert_email       = "alerts@example.com"
  monthly_limit_usd = 1
}

run "every_region" {
  command = plan

  assert {
    condition     = length(local.regions) == 17 && contains(local.regions, "us-east-2")
    error_message = "AWS enables 17 regions by default."
  }

  assert {
    condition = alltrue([for region in local.regions : (
      aws_ebs_snapshot_block_public_access.region[region].region == region &&
      aws_ebs_snapshot_block_public_access.region[region].state == "block-all-sharing"
    )])
    error_message = "Every region must block public snapshots."
  }

  assert {
    condition = alltrue([for region in local.regions : (
      aws_ec2_image_block_public_access.region[region].region == region &&
      aws_ec2_image_block_public_access.region[region].state == "block-new-sharing"
    )])
    error_message = "Every region must block new public images."
  }

  assert {
    condition = alltrue([for region in local.regions : (
      aws_ebs_encryption_by_default.region[region].region == region &&
      aws_ebs_encryption_by_default.region[region].enabled
    )])
    error_message = "Every region must encrypt new disks."
  }

  assert {
    condition = alltrue([for region in local.regions : (
      aws_ec2_instance_metadata_defaults.region[region].region == region &&
      aws_ec2_instance_metadata_defaults.region[region].http_tokens == "required"
    )])
    error_message = "Every region must require metadata session tokens."
  }

  assert {
    condition = alltrue([for region in local.regions : (
      aws_accessanalyzer_analyzer.external[region].region == region &&
      aws_accessanalyzer_analyzer.external[region].type == "ACCOUNT"
    )])
    error_message = "Every region must have a free external access analyzer."
  }
}

run "public_s3_access" {
  command = plan

  assert {
    condition = alltrue([for block in [aws_s3_account_public_access_block.account, aws_s3_bucket_public_access_block.logs] :
      block.block_public_acls && block.block_public_policy && block.ignore_public_acls && block.restrict_public_buckets
    ])
    error_message = "The account and the log bucket must block all public access."
  }
}

run "audit_trail" {
  command = plan

  assert {
    condition = alltrue([
      aws_cloudtrail.audit.is_multi_region_trail,
      aws_cloudtrail.audit.include_global_service_events,
      aws_cloudtrail.audit.enable_log_file_validation,
      aws_cloudtrail.audit.enable_logging,
    ])
    error_message = "The trail must be on, cover all regions and validate its files."
  }

  assert {
    condition     = length(aws_cloudtrail.audit.event_selector) + length(aws_cloudtrail.audit.advanced_event_selector) == 0
    error_message = "The trail must keep the default of all management events. Data events cost money."
  }

  assert {
    condition = alltrue([
      for rule in aws_s3_bucket_lifecycle_configuration.logs.rule :
      rule.status == "Enabled" && rule.expiration[0].days == 365
    ])
    error_message = "Logs must be kept for one year."
  }

  assert {
    condition = alltrue(flatten([
      for rule in aws_s3_bucket_server_side_encryption_configuration.logs.rule :
      [for default in rule.apply_server_side_encryption_by_default : default.sse_algorithm == "AES256"]
    ]))
    error_message = "Logs must be encrypted."
  }

  assert {
    condition = alltrue([
      for statement in jsondecode(aws_s3_bucket_policy.logs.policy).Statement :
      statement.Effect == "Deny" || (
        statement.Principal == { Service = "cloudtrail.amazonaws.com" } &&
        statement.Condition.StringEquals["aws:SourceArn"] == "arn:aws:cloudtrail:us-east-2:111122223333:trail/sm8250-rom-ci-audit"
      )
    ])
    error_message = "Only this trail may use the log bucket."
  }

  assert {
    condition = contains(
      [for statement in jsondecode(aws_s3_bucket_policy.logs.policy).Statement : statement.Sid if statement.Effect == "Deny"],
      "DenyInsecureTransport"
    )
    error_message = "The log bucket must reject requests without TLS."
  }
}

run "cost_alert" {
  command = plan

  assert {
    condition = (
      toset([for n in aws_budgets_budget.monthly.notification : n.notification_type]) == toset(["ACTUAL", "FORECASTED"]) &&
      alltrue([for n in aws_budgets_budget.monthly.notification : n.threshold == 100 && contains(n.subscriber_email_addresses, var.alert_email)])
    )
    error_message = "Actual and forecast cost over the limit must both send an email."
  }
}
