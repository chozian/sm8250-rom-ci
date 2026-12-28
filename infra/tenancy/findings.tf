# Emails each problem that Cloud Guard detects. Cloud Guard itself is set up by hand, with this
# region as its reporting region, because it sends events only from there.
# These are in the root compartment, because a rule sees only its own compartment and those below it.

resource "oci_ons_notification_topic" "findings" {
  compartment_id = var.tenancy_ocid
  name           = "rom-security-findings"
  description    = "Problems detected by Cloud Guard"
}

# Oracle sends nothing until the link in its confirmation email is opened.
resource "oci_ons_subscription" "findings" {
  compartment_id = var.tenancy_ocid
  topic_id       = oci_ons_notification_topic.findings.id
  protocol       = "EMAIL"
  endpoint       = var.alert_email
}

resource "oci_events_rule" "findings" {
  compartment_id = var.tenancy_ocid
  display_name   = "rom-security-findings"
  description    = "Emails each problem that Cloud Guard detects"
  is_enabled     = true

  condition_details {
    event_types = ["com.oraclecloud.cloudguard.problemdetected"]
    data        = jsonencode({})
  }

  actions {
    action {
      action_type = "ONS"
      is_enabled  = true
      topic_id    = oci_ons_notification_topic.findings.id
    }
  }
}
