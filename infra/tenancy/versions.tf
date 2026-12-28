terraform {
  required_version = ">= 1.17.3, < 2.0.0"

  required_providers {
    oci = {
      source  = "oracle/oci"
      version = "~> 10.1"
    }
  }
}

# A session from "oci session authenticate". It expires, so there is no API key to steal.
provider "oci" {
  auth                = "SecurityToken"
  config_file_profile = "rom-admin"
  region              = "us-ashburn-1"
}
