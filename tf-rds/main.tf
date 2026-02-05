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

resource "azurerm_resource_group" "rds" {
  name     = var.resource_group_name
  location = var.location
  tags     = { Retention = "keep" }
}

# Add DB resources here (e.g. azurerm_mssql_server, azurerm_postgresql_flexible_server)
