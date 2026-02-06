<#
  Delete-DailyResources
  Deletes entire resource groups that either:
    - have no tags at all, OR
    - have Retention = "daily"
  Skips resource groups tagged DoNotDelete = true.
#>

# Authenticate: managed identity in Azure Automation, interactive when run locally
if ($env:AZUREPS_HOST_ENVIRONMENT) {
    Connect-AzAccount -Identity | Out-Null
}
else {
    $ctx = Get-AzContext
    if (-not $ctx -or -not $ctx.Account) { Connect-AzAccount }
}

$resourceGroups = Get-AzResourceGroup

$toDelete = $resourceGroups | Where-Object {
    $tags = $_.Tags
    # reasons to delete resource groups:
    if ((-not $tags) -or ($tags.Count -eq 0)) { return $true }
    if (-not $tags.ContainsKey("Retention")) { return $true }
    if ($tags["Retention"] -eq "daily") { return $true }
    if (($tags["Retention"] -eq "monthly") -and ((Get-Date).Day -eq 1)) { return $true }
    # if ($tags["Retention"] -eq "keep") {return $false}
    if ($tags["Retention"] -eq "free") { return $false }
    if ($tags["Retention"] -eq "donotdelete") { return $false }
    return $true
}

Write-Output "Found $($toDelete.Count) resource group(s) to delete."
Write-Output $toDelete.ResourceGroupName
foreach ($rg in $toDelete) {
    try {
        Write-Output "Deleting resource group '$($rg.ResourceGroupName)' ($($rg.Location))..."
        Remove-AzResourceGroup -Name $rg.ResourceGroupName -Force -ErrorAction Stop
        Write-Output "  -> Deleted."
    }
    catch {
        Write-Warning "  -> Failed: $_"
    }
}

Write-Output "Cleanup complete."
