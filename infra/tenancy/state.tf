data "oci_objectstorage_namespace" "this" {
  compartment_id = var.tenancy_ocid
}

resource "oci_objectstorage_bucket" "state" {
  compartment_id = oci_identity_compartment.state.id
  namespace      = data.oci_objectstorage_namespace.this.namespace
  name           = "rom-terraform-state"
  access_type    = "NoPublicAccess"
  versioning     = "Enabled"

  lifecycle {
    prevent_destroy = true
  }
}

# Lets the storage service delete old versions, and nothing else.
resource "oci_identity_policy" "state_lifecycle" {
  compartment_id = var.tenancy_ocid
  name           = "rom-state-lifecycle"
  description    = "Lets Object Storage delete old versions of the Terraform state"
  statements = [
    join(" ", [
      "Allow service objectstorage-us-ashburn-1 to manage object-family",
      "in compartment ${oci_identity_compartment.rom.name}:${oci_identity_compartment.state.name}",
      "where any {${join(", ", [
        for permission in ["BUCKET_INSPECT", "BUCKET_READ", "OBJECT_INSPECT", "OBJECT_VERSION_DELETE"] :
        "request.permission='${permission}'"
      ])}}",
    ])
  ]
}

# The current state never expires. This also removes old lock objects.
resource "oci_objectstorage_object_lifecycle_policy" "state" {
  namespace = oci_objectstorage_bucket.state.namespace
  bucket    = oci_objectstorage_bucket.state.name

  rules {
    name        = "delete-previous-versions"
    is_enabled  = true
    action      = "DELETE"
    target      = "previous-object-versions"
    time_amount = 90
    time_unit   = "DAYS"
  }

  # Oracle rejects the rule while the service has no permission.
  depends_on = [oci_identity_policy.state_lifecycle]
}
