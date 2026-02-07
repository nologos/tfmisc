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

# --- Resource Group -----------------------------------------------------------

resource "azurerm_resource_group" "cleanup" {
  name     = var.resource_group_name
  location = var.location
  tags     = { Retention = "donotdelete" }
}

# --- Automation Account -------------------------------------------------------

resource "azurerm_automation_account" "cleanup" {
  name                = var.automation_account_name
  location            = azurerm_resource_group.cleanup.location
  resource_group_name = azurerm_resource_group.cleanup.name
  sku_name            = "Basic"
  tags                = { Retention = "donotdelete" }

  identity {
    type = "SystemAssigned"
  }
}

# --- RBAC: give the managed identity Contributor on the subscription ----------

resource "azurerm_role_assignment" "cleanup_contributor" {
  scope                = data.azurerm_subscription.current.id
  role_definition_name = "Contributor"
  principal_id         = azurerm_automation_account.cleanup.identity[0].principal_id
}

# --- PowerShell Runbook -------------------------------------------------------

resource "azurerm_automation_runbook" "delete_daily" {
  name                    = "Delete-DailyResources"
  location                = azurerm_resource_group.cleanup.location
  resource_group_name     = azurerm_resource_group.cleanup.name
  automation_account_name = azurerm_automation_account.cleanup.name
  log_verbose             = false
  log_progress            = true
  runbook_type            = "PowerShell"
  tags                    = { Retention = "donotdelete" }

  content = file("${path.module}/Delete-DailyResources.ps1")
}

# --- Schedule: every day ------------------------------------------------------

resource "azurerm_automation_schedule" "daily" {
  name                    = "daily-cleanup"
  resource_group_name     = azurerm_resource_group.cleanup.name
  automation_account_name = azurerm_automation_account.cleanup.name
  frequency               = "Day"
  interval                = 1
  timezone                = var.schedule_timezone
  start_time              = formatdate("YYYY-MM-DD'T'${var.schedule_time}+00:00", timeadd(timestamp(), "24h"))
  description             = "Runs daily resource cleanup"

  lifecycle {
    ignore_changes = [start_time]
  }
}

# --- Link runbook to schedule -------------------------------------------------

resource "azurerm_automation_job_schedule" "daily_cleanup" {
  resource_group_name     = azurerm_resource_group.cleanup.name
  automation_account_name = azurerm_automation_account.cleanup.name
  runbook_name            = azurerm_automation_runbook.delete_daily.name
  schedule_name           = azurerm_automation_schedule.daily.name
}