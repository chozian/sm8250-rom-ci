# Budgets warn, but don't limit. Oracle evaluates them every 24 hours, and requires that all
# budgets are in the root compartment.

locals {
  budgets = {
    tenancy = { amount = var.tenancy_budget, target = var.tenancy_ocid }
    project = { amount = var.project_budget, target = oci_identity_compartment.rom.id }
  }
  budget_alerts = {
    for pair in setproduct(keys(local.budgets), ["ACTUAL", "FORECAST"]) :
    "${pair[0]}-${lower(pair[1])}" => { budget = pair[0], type = pair[1] }
  }
}

resource "oci_budget_budget" "this" {
  for_each = local.budgets

  compartment_id = var.tenancy_ocid
  display_name   = "rom-${each.key}"
  description    = "Monthly cost of the ${each.key}"
  amount         = each.value.amount
  reset_period   = "MONTHLY"
  target_type    = "COMPARTMENT"
  targets        = [each.value.target]
}

resource "oci_budget_alert_rule" "this" {
  for_each = local.budget_alerts

  budget_id      = oci_budget_budget.this[each.value.budget].id
  display_name   = "rom-${each.key}"
  type           = each.value.type
  threshold      = 100
  threshold_type = "PERCENTAGE"
  recipients     = var.alert_email
  message        = "The ${lower(each.value.type)} cost of the ${each.value.budget} has passed its monthly limit."
}
