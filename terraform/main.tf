terraform {
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 3.0"
    }
  }
}

provider "azurerm" {
  features {}
}

resource "azurerm_resource_group" "automation" {
  name     = var.resource_group_name
  location = var.location
  tags     = { Retention = "keep" }
}

resource "azurerm_automation_account" "main" {
  name                = var.automation_account_name
  location            = azurerm_resource_group.automation.location
  resource_group_name = azurerm_resource_group.automation.name
  sku_name            = "Basic"
  tags                = { Retention = "keep" }
}

resource "azurerm_automation_runbook" "delete_daily" {
  name                    = var.runbook_name
  location                = azurerm_resource_group.automation.location
  resource_group_name     = azurerm_resource_group.automation.name
  automation_account_name = azurerm_automation_account.main.name
  runbook_type            = "PowerShell"
  log_progress            = false
  log_verbose             = false
  content                 = file("${path.module}/../scripts/runbook-delete-daily-resources.ps1")
}

resource "azurerm_automation_schedule" "daily" {
  name                    = var.schedule_name
  resource_group_name     = azurerm_resource_group.automation.name
  automation_account_name = azurerm_automation_account.main.name
  frequency               = "Day"
  interval                = 1
  start_time              = var.schedule_start_time != "" ? var.schedule_start_time : timeadd(timestamp(), "24h")
  timezone                = var.schedule_timezone
  description             = "Daily run: delete Retention=daily and untagged resources (skip DoNotDelete)"

  lifecycle {
    ignore_changes = [start_time]
  }
}

resource "azurerm_automation_job_schedule" "link" {
  resource_group_name     = azurerm_resource_group.automation.name
  automation_account_name = azurerm_automation_account.main.name
  runbook_name            = azurerm_automation_runbook.delete_daily.name
  schedule_name           = azurerm_automation_schedule.daily.name
}
