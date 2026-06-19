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


# --- Resource Group -----------------------------------------------------------

resource "azurerm_resource_group" "keyvault" {
  name     = "keyvault-rg"
  location = "eastus"
  tags                = { Retention = "free", deployment = "terraform" }
}

# --- Key Vault ----------------------------------------------------------------

resource "azurerm_key_vault" "main" {
  name                = "key-vault-tf"
  location            = azurerm_resource_group.keyvault.location
  resource_group_name = azurerm_resource_group.keyvault.name
  tenant_id           = data.azurerm_client_config.current.tenant_id
  sku_name            = "standard"
  tags                = { Retention = "free", deployment = "terraform" }

  access_policy {
    tenant_id = data.azurerm_client_config.current.tenant_id
    object_id = data.azurerm_client_config.current.object_id

    secret_permissions = ["Get", "List", "Set", "Delete", "Purge"]
  }
}

# --- Secret -------------------------------------------------------------------

resource "azurerm_key_vault_secret" "example" {
  name         = "github-pat-example"
  value        = "hello-from-terraform"
  key_vault_id = azurerm_key_vault.main.id
}
