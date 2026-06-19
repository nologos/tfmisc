terraform {
  required_providers {
    azurerm = { source = "hashicorp/azurerm", version = "~> 3.0" }
  }
  backend "local" {
    path = "terraform.tfstate"
  }
}

provider "azurerm" {
  features {}
}

data "azurerm_subscription" "current" {}

# --- Use built-in: "Require a tag on resource groups" ------------------------

data "azurerm_policy_definition" "require_tag_on_rg" {
  display_name = "Require a tag on resource groups"
}

# --- Assign to current subscription with Retention as the required tag -------

resource "azurerm_subscription_policy_assignment" "retention_tag" {
  name                 = "require-retention-tag-on-rg"
  subscription_id      = data.azurerm_subscription.current.id
  policy_definition_id = data.azurerm_policy_definition.require_tag_on_rg.id
  display_name         = "Require Retention tag on resource groups"
  description         = "All resource groups must have a Retention tag (e.g. donotdelete, monthly, daily)."

  parameters = jsonencode({
    tagName = {
      value = "Retention"
    }
  })

  non_compliance_message {
    content = "Retention tag is mandatory."
  }
}
