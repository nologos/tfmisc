variable "resource_group_name" {
  type    = string
  default = "cleanup-rg"
}

variable "location" {
  type    = string
  default = "eastus"
}

variable "automation_account_name" {
  type    = string
  default = "cleanup-automation"
}

variable "schedule_timezone" {
  type    = string
  default = "UTC"
}

variable "schedule_time" {
  description = "Daily run time in HH:MM:SS format"
  type        = string
  default     = "02:00:00"
}
