# Runbooks stack (only)

Automation account, daily-delete runbook, and schedule. This folder is **runbooks only**; other stacks (VPN, RDS, static web, etc.) live under `terraform/stacks/<name>/`.

## Run

From repo root:

```bash
terraform -chdir=tf-runbooks init
terraform -chdir=tf-runbooks apply
```
