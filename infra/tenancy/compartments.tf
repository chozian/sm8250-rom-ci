# All project resources go into these compartments, or into others that oci-foundation adds.
# Without enable_delete, the provider never deletes a compartment. It also takes over an existing
# compartment of the same name instead of failing.

resource "oci_identity_compartment" "rom" {
  compartment_id = var.tenancy_ocid
  name           = "rom"
  description    = "Android ROM builds"

  lifecycle {
    prevent_destroy = true
  }
}

# Only administrators have access. Never add a policy that gives it to GitHub jobs or build machines.
resource "oci_identity_compartment" "state" {
  compartment_id = oci_identity_compartment.rom.id
  name           = "state"
  description    = "Terraform state"

  lifecycle {
    prevent_destroy = true
  }
}
