# None of these has a default value, because this repo is public. The maintainer keeps them in
# ~/.config/sm8250-rom-ci/tenancy.tfvars. See docs/oracle-tenancy.md.

variable "tenancy_ocid" {
  description = "OCID of the tenancy, which is also the OCID of the root compartment."
  type        = string

  validation {
    condition     = startswith(var.tenancy_ocid, "ocid1.tenancy.oc1..")
    error_message = "This must be the OCID of a tenancy."
  }
}

variable "alert_email" {
  description = "Address that receives budget alerts and security findings."
  type        = string

  validation {
    condition     = can(regex("^[^@[:space:],;]+@[^@[:space:],;]+$", var.alert_email))
    error_message = "This must be a single email address."
  }
}

variable "tenancy_budget" {
  description = "Monthly limit for the whole tenancy, in the currency of the account."
  type        = number

  validation {
    condition     = var.tenancy_budget >= 1 && floor(var.tenancy_budget) == var.tenancy_budget
    error_message = "This must be a whole number of at least 1."
  }
}

variable "project_budget" {
  description = "Monthly limit for the project's compartments, in the currency of the account."
  type        = number

  validation {
    condition     = var.project_budget >= 1 && floor(var.project_budget) == var.project_budget
    error_message = "This must be a whole number of at least 1."
  }
}
