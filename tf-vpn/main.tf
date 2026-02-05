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

resource "azurerm_resource_group" "vpn" {
  name     = var.resource_group_name
  location = var.location
  tags     = { Retention = "keep" }
}

# Add VPN resources here (Virtual Network Gateway, connections, etc.)
