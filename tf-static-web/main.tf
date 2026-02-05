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

resource "azurerm_resource_group" "static_web" {
  name     = var.resource_group_name
  location = var.location
  tags     = { Retention = "keep" }
}

# Add static site here (e.g. azurerm_static_site or Storage static website)
