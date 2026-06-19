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
data "azurerm_client_config" "current" {}

# Reference the existing Key Vault (managed by tf-keyvault)
data "azurerm_key_vault" "main" {
  name                = "key-vault-tf"
  resource_group_name = "keyvault-rg"
}


# --- Resource Group -----------------------------------------------------------

resource "azurerm_resource_group" "gitrunner" {
  name     = "gitrunner-rg"
  location = "eastus"
  tags     = { Retention = "free", deployment = "terraform" }
}

# --- Automation Account -------------------------------------------------------

resource "azurerm_automation_account" "gitrunner" {
  name                = "gitrunner-automation"
  location            = azurerm_resource_group.gitrunner.location
  resource_group_name = azurerm_resource_group.gitrunner.name
  sku_name            = "Basic"
  tags                = { Retention = "free", deployment = "terraform" }

  identity {
    type = "SystemAssigned"
  }
}

# --- Key Vault access: allow automation identity to read secrets --------------

resource "azurerm_key_vault_access_policy" "gitrunner" {
  key_vault_id = data.azurerm_key_vault.main.id
  tenant_id    = data.azurerm_client_config.current.tenant_id
  object_id    = azurerm_automation_account.gitrunner.identity[0].principal_id

  secret_permissions = ["Get", "List"]
}

# --- Runbook ------------------------------------------------------------------

resource "azurerm_automation_runbook" "gitrunner" {
  name                    = "Invoke-GitRunner"
  location                = azurerm_resource_group.gitrunner.location
  resource_group_name     = azurerm_resource_group.gitrunner.name
  automation_account_name = azurerm_automation_account.gitrunner.name
  log_verbose             = false
  log_progress            = true
  runbook_type            = "PowerShell72"
  tags                    = { Retention = "free", deployment = "terraform" }

  content = file("${path.module}/Invoke-GitRunner.ps1")
}

# --- Schedule: every day at 04:00 UTC ----------------------------------------

resource "azurerm_automation_schedule" "daily_4am" {
  name                    = "daily-4am"
  resource_group_name     = azurerm_resource_group.gitrunner.name
  automation_account_name = azurerm_automation_account.gitrunner.name
  frequency               = "Day"
  interval                = 1
  timezone                = "UTC"
  start_time              = formatdate("YYYY-MM-DD'T'04:00:00+00:00", timeadd(timestamp(), "24h"))
  description             = "Runs git runner daily at 04:00 UTC"

  lifecycle {
    ignore_changes = [start_time]
  }
}

# --- Schedule: dota2analyse at 03:00 UTC (before webcentral at 04:00) --------

resource "azurerm_automation_schedule" "daily_3am" {
  name                    = "daily-3am"
  resource_group_name     = azurerm_resource_group.gitrunner.name
  automation_account_name = azurerm_automation_account.gitrunner.name
  frequency               = "Day"
  interval                = 1
  timezone                = "UTC"
  start_time              = formatdate("YYYY-MM-DD'T'03:00:00+00:00", timeadd(timestamp(), "24h"))
  description             = "Runs dota2 analysis daily at 03:00 UTC"

  lifecycle {
    ignore_changes = [start_time]
  }
}

# --- Link runbook to dota2 schedule ------------------------------------------

resource "azurerm_automation_job_schedule" "dota2_daily" {
  resource_group_name     = azurerm_resource_group.gitrunner.name
  automation_account_name = azurerm_automation_account.gitrunner.name
  runbook_name            = azurerm_automation_runbook.gitrunner.name
  schedule_name           = azurerm_automation_schedule.daily_3am.name

  parameters = {
    githubrepository = "https://github.com/nologos/dota2analyse"
    executable       = "run.py"
    branch           = "main"
    keyvaultname     = data.azurerm_key_vault.main.name
  }
}

# --- Link runbook to schedule with webcentral parameters ---------------------

resource "azurerm_automation_job_schedule" "gitrunner_daily" {
  resource_group_name     = azurerm_resource_group.gitrunner.name
  automation_account_name = azurerm_automation_account.gitrunner.name
  runbook_name            = azurerm_automation_runbook.gitrunner.name
  schedule_name           = azurerm_automation_schedule.daily_4am.name

  # Parameter names must be lowercase — Azure Automation maps them case-insensitively
  parameters = {
    githubrepository = "https://github.com/nologos/webcentral"
    executable       = "run.js"
    branch           = "master"
    keyvaultname     = data.azurerm_key_vault.main.name
  }
}
