# Azure Automation Runbook: delete resources with Retention=daily or no tags (skip DoNotDelete).
# Uses Automation account system-assigned managed identity (no Run As).
$ErrorActionPreference = "Continue"

Connect-AzAccount -Identity | Out-Null

$all = Get-AzResource
$toDelete = $all | Where-Object {
    $doNot = $_.Tags["DoNotDelete"]
    if ($doNot -eq $true -or $doNot -eq "true" -or $doNot -eq "True") { return $false }
    $retention = $_.Tags["Retention"]
    $isDaily = $retention -eq "daily"
    $hasNoTags = -not $_.Tags -or $_.Tags.Count -eq 0
    $isDaily -or $hasNoTags
}

$deleted = @()
$errors = @()

foreach ($r in $toDelete) {
    try {
        Remove-AzResource -ResourceId $r.ResourceId -Force -ErrorAction Stop
        $deleted += [PSCustomObject]@{ Id = $r.ResourceId; Name = $r.Name; Type = $r.Type; ResourceGroup = $r.ResourceGroupName }
    } catch {
        $errors += [PSCustomObject]@{ Id = $r.ResourceId; Name = $r.Name; Message = $_.Exception.Message }
    }
}

$result = [PSCustomObject]@{
    DeletedCount = $deleted.Count
    Deleted     = $deleted
    ErrorCount  = $errors.Count
    Errors      = $errors
}
$result | ConvertTo-Json -Depth 5
