# The mocked provider never contacts Oracle, so all values here are made up.
mock_provider "oci" {
  override_during = plan

  override_resource {
    target = oci_identity_compartment.rom
    values = { id = "rom-id" }
  }
  override_resource {
    target = oci_identity_compartment.state
    values = { id = "state-id" }
  }
  override_resource {
    target = oci_ons_notification_topic.findings
    values = { id = "topic-id" }
  }
  override_resource {
    target = oci_budget_budget.this["tenancy"]
    values = { id = "tenancy-budget-id" }
  }
  override_resource {
    target = oci_budget_budget.this["project"]
    values = { id = "project-budget-id" }
  }
  override_data {
    target = data.oci_objectstorage_namespace.this
    values = { namespace = "mock-namespace" }
  }
}

variables {
  tenancy_ocid   = "ocid1.tenancy.oc1..mock"
  alert_email    = "alerts@mail.invalid"
  tenancy_budget = 20
  project_budget = 10
}

run "compartments_are_nested" {
  command = plan

  assert {
    condition     = oci_identity_compartment.rom.compartment_id == var.tenancy_ocid && oci_identity_compartment.rom.name == "rom"
    error_message = "The rom compartment must be directly below the root compartment."
  }
  assert {
    condition     = oci_identity_compartment.state.compartment_id == "rom-id" && oci_identity_compartment.state.name == "state"
    error_message = "The state compartment must be inside rom."
  }
}

run "state_bucket_is_private_and_versioned" {
  command = plan

  assert {
    condition     = oci_objectstorage_bucket.state.access_type == "NoPublicAccess"
    error_message = "The state bucket must refuse public access."
  }
  assert {
    condition     = oci_objectstorage_bucket.state.versioning == "Enabled"
    error_message = "The state bucket must keep old versions."
  }
  assert {
    condition     = oci_objectstorage_bucket.state.compartment_id == "state-id"
    error_message = "The state bucket must be in rom/state."
  }
}

run "only_previous_versions_expire" {
  command = plan

  assert {
    condition = (
      oci_objectstorage_object_lifecycle_policy.state.bucket == oci_objectstorage_bucket.state.name &&
      length(oci_objectstorage_object_lifecycle_policy.state.rules) == 1
    )
    error_message = "The state bucket must have exactly one lifecycle rule."
  }
  assert {
    condition = alltrue([
      for rule in oci_objectstorage_object_lifecycle_policy.state.rules :
      rule.target == "previous-object-versions" && rule.action == "DELETE" && rule.is_enabled
    ])
    error_message = "The rule must delete only previous versions. The current state must never expire."
  }
  assert {
    condition = alltrue([
      for rule in oci_objectstorage_object_lifecycle_policy.state.rules :
      rule.time_unit == "DAYS" && tonumber(rule.time_amount) >= 90
    ])
    error_message = "Previous versions must stay for at least 90 days."
  }
}

run "lifecycle_policy_covers_only_the_state" {
  command = plan

  # The full text, so that any wider access fails.
  assert {
    condition = oci_identity_policy.state_lifecycle.statements == tolist([
      "Allow service objectstorage-us-ashburn-1 to manage object-family in compartment rom:state where any {request.permission='BUCKET_INSPECT', request.permission='BUCKET_READ', request.permission='OBJECT_INSPECT', request.permission='OBJECT_VERSION_DELETE'}"
    ])
    error_message = "The policy must cover only rom/state, and allow only what deleting old versions needs."
  }
}

run "budgets_cover_the_tenancy_and_the_project" {
  command = plan

  assert {
    condition = (
      length(oci_budget_budget.this) == 2 &&
      oci_budget_budget.this["tenancy"].targets == tolist([var.tenancy_ocid]) &&
      oci_budget_budget.this["project"].targets == tolist(["rom-id"])
    )
    error_message = "One budget must cover the root compartment, and one the rom compartment."
  }
  assert {
    condition     = oci_budget_budget.this["tenancy"].amount == 20 && oci_budget_budget.this["project"].amount == 10
    error_message = "Each budget must use its own limit."
  }
  assert {
    condition = alltrue([
      for budget in oci_budget_budget.this :
      budget.compartment_id == var.tenancy_ocid && budget.target_type == "COMPARTMENT" && budget.reset_period == "MONTHLY"
    ])
    error_message = "Budgets must be monthly, target a compartment and be in the root compartment."
  }
}

run "each_budget_has_an_actual_and_a_forecast_alert" {
  command = plan

  assert {
    condition = { for key, rule in oci_budget_alert_rule.this : key => rule.type } == {
      project-actual   = "ACTUAL"
      project-forecast = "FORECAST"
      tenancy-actual   = "ACTUAL"
      tenancy-forecast = "FORECAST"
    }
    error_message = "Each budget must have one alert for the actual cost and one for the forecast."
  }
  assert {
    condition = alltrue([
      for key, rule in oci_budget_alert_rule.this :
      rule.budget_id == "${split("-", key)[0]}-budget-id"
    ])
    error_message = "Each alert must belong to the budget in its name."
  }
  assert {
    condition = alltrue([
      for rule in oci_budget_alert_rule.this :
      rule.recipients == var.alert_email && rule.threshold == 100 && rule.threshold_type == "PERCENTAGE"
    ])
    error_message = "Each alert must email the maintainer when the limit is reached."
  }
}

run "limits_and_address_are_checked" {
  command = plan

  variables {
    alert_email    = "one@mail.invalid, two@mail.invalid"
    tenancy_budget = 0
    project_budget = 2.5
  }

  expect_failures = [var.alert_email, var.tenancy_budget, var.project_budget]
}

run "findings_are_emailed" {
  command = plan

  assert {
    condition = (
      oci_events_rule.findings.is_enabled &&
      oci_events_rule.findings.compartment_id == var.tenancy_ocid &&
      oci_events_rule.findings.condition_details[0].event_types == tolist(["com.oraclecloud.cloudguard.problemdetected"]) &&
      jsondecode(oci_events_rule.findings.condition_details[0].data) == {}
    )
    error_message = "The rule must match every problem that Cloud Guard detects in any compartment."
  }
  assert {
    condition = (
      one(oci_events_rule.findings.actions[0].action).action_type == "ONS" &&
      one(oci_events_rule.findings.actions[0].action).is_enabled &&
      one(oci_events_rule.findings.actions[0].action).topic_id == "topic-id"
    )
    error_message = "The rule must send findings to the topic."
  }
  assert {
    condition = (
      oci_ons_subscription.findings.topic_id == "topic-id" &&
      oci_ons_subscription.findings.protocol == "EMAIL" &&
      oci_ons_subscription.findings.endpoint == var.alert_email
    )
    error_message = "The topic must email the maintainer."
  }
}
