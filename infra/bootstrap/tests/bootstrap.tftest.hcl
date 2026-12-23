mock_provider "aws" {}

run "state_storage" {
  command = plan

  assert {
    condition     = aws_s3_bucket_versioning.state.versioning_configuration[0].status == "Enabled"
    error_message = "The state bucket must keep old versions."
  }

  assert {
    condition = alltrue([
      aws_s3_bucket_public_access_block.state.block_public_acls,
      aws_s3_bucket_public_access_block.state.block_public_policy,
      aws_s3_bucket_public_access_block.state.ignore_public_acls,
      aws_s3_bucket_public_access_block.state.restrict_public_buckets,
    ])
    error_message = "The state bucket must block all public access."
  }

  assert {
    condition = jsondecode(aws_s3_bucket_policy.state.policy).Statement == [{
      Sid       = "DenyInsecureTransport"
      Effect    = "Deny"
      Principal = "*"
      Action    = "s3:*"
      Resource  = ["arn:aws:s3:::sm8250-rom-ci-state", "arn:aws:s3:::sm8250-rom-ci-state/*"]
      Condition = { Bool = { "aws:SecureTransport" = "false" } }
    }]
    error_message = "The state bucket must reject every request without TLS, and its policy must allow nothing."
  }

  assert {
    condition = alltrue([
      for rule in aws_s3_bucket_lifecycle_configuration.state.rule :
      rule.status == "Enabled" && rule.noncurrent_version_expiration[0].noncurrent_days >= 90 && length(rule.expiration) == 0
    ])
    error_message = "Old state versions must stay for at least 90 days, and the current one must never expire."
  }
}

run "state_key" {
  command = plan

  assert {
    condition     = aws_kms_key.state.enable_key_rotation
    error_message = "The state key must rotate."
  }

  assert {
    condition     = aws_kms_key.state.deletion_window_in_days == 30
    error_message = "The state key must have the longest deletion window."
  }

  assert {
    condition     = aws_kms_alias.state.name == "alias/sm8250-rom-ci-state"
    error_message = "state.tf in every module refers to this alias."
  }
}
