output "automation_account_id" {
  value       = azurerm_automation_account.main.id
  description = "Automation account resource ID"
}

output "runbook_name" {
  value       = azurerm_automation_runbook.delete_daily.name
  description = "Published runbook name"
}

output "schedule_name" {
  value       = azurerm_automation_schedule.daily.name
  description = "Daily schedule name"
}
