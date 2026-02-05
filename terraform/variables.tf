variable "resource_group_name" {
  type        = string
  default     = "azurequery-rg"
  description = "Resource group for the automation account and runbook"
}

variable "location" {
  type        = string
  default     = "eastus"
  description = "Azure region"
}

variable "automation_account_name" {
  type        = string
  default     = "azurequery-automation"
  description = "Name of the Automation account"
}

variable "runbook_name" {
  type        = string
  default     = "Delete-DailyResources"
  description = "Name of the runbook"
}

variable "schedule_name" {
  type        = string
  default     = "DailyDelete"
  description = "Name of the daily schedule"
}

variable "schedule_timezone" {
  type        = string
  default     = "UTC"
  description = "Timezone for schedule start_time (e.g. Eastern Standard Time)"
}

variable "schedule_start_time" {
  type        = string
  default     = "2025-12-31T02:00:00Z"
  description = "First run time for the daily schedule (ISO8601); must be in the future at first apply"
}
