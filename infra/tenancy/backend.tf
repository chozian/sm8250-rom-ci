# The namespace identifies the tenancy, so it isn't here. Pass it from a private file:
#   terraform init -backend-config="$HOME/.config/sm8250-rom-ci/oci.tfbackend"
# The bucket doesn't exist before the first apply. See docs/oracle-tenancy.md.
terraform {
  backend "oci" {
    auth                = "SecurityToken"
    config_file_profile = "rom-admin"
    region              = "us-ashburn-1"
    bucket              = "rom-terraform-state"
    key                 = "tenancy/terraform.tfstate"
  }
}
