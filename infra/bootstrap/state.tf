# Encrypted remote state. The bucket and key come from infra/bootstrap.
# Every module uses the same key with its own encryption context.

terraform {
  backend "s3" {
    bucket       = "sm8250-rom-ci-state"
    key          = "bootstrap.tfstate"
    region       = "us-east-2"
    use_lockfile = true
  }

  encryption {
    key_provider "aws_kms" "state" {
      kms_key_id         = "alias/sm8250-rom-ci-state"
      key_spec           = "AES_256"
      region             = "us-east-2"
      encryption_context = { state = "bootstrap" }
    }

    method "aes_gcm" "state" {
      keys = key_provider.aws_kms.state
    }

    state {
      method   = method.aes_gcm.state
      enforced = true
    }

    plan {
      method   = method.aes_gcm.state
      enforced = true
    }
  }
}
