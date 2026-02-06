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
} else {
    $ctx = Get-AzContext
    if (-not $ctx -or -not $ctx.Account) { Connect-AzAccount }
}

$resourceGroups = Get-AzResourceGroup

$toDelete = $resourceGroups | Where-Object {
    $tags = $_.Tags

    # skip protected resource groups
    if ($tags -and $tags.ContainsKey("DoNotDelete")) {
        $val = $tags["DoNotDelete"]
        if ($val -eq "true" -or $val -eq "True" -or $val -eq $true) { return $false }
    }

    $noTags  = (-not $tags) -or ($tags.Count -eq 0)
    $noRetention = (-not $tags.ContainsKey("Retention"))
    $isDaily = $tags -and $tags.ContainsKey("Retention") -and $tags["Retention"] -eq "daily"

    return ($noTags -or $isDaily -or $noRetention)
}

Write-Output "Found $($toDelete.Count) resource group(s) to delete."

foreach ($rg in $toDelete) {
    try {
        Write-Output "Deleting resource group '$($rg.ResourceGroupName)' ($($rg.Location))..."
        Remove-AzResourceGroup -Name $rg.ResourceGroupName -Force -ErrorAction Stop
        Write-Output "  -> Deleted."
    } catch {
        Write-Warning "  -> Failed: $_"
    }
}

Write-Output "Cleanup complete."
