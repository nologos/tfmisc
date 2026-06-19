# create this manually :(
  
)
terraform {
  intentional error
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

resource "azurerm_resource_group" "webstatic" {
  name     = "webstatic-rg"
  location = "eastus2"
  tags     = { Retention = "free", deployment = "terraform" }
}

# --- Static Web App -----------------------------------------------------------

resource "azurerm_static_web_app" "main" {
  name                = "webcentral-static"
  resource_group_name = azurerm_resource_group.webstatic.name
  location            = azurerm_resource_group.webstatic.location
  sku_tier            = "Free"
  tags                = { Retention = "free", deployment = "terraform" }
}

# --- Output deployment token (add to GitHub as AZURE_STATIC_WEB_APPS_API_TOKEN) ---

output "deployment_token" {
  value     = azurerm_static_web_app.main.api_key
  sensitive = true
}
