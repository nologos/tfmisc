
# Authenticate: managed identity in Azure Automation, interactive when run locally


$resourceGroups = Get-AzResourceGroup

$resourceGroups[0]
$tags = $resourceGroups[1].Tags
($resourceGroups[0].Tags.ContainsKey("DoNotDelete"))
$toDelete = $resourceGroups | Where-Object {
    $tags = $_.Tags

    # skip protected resource groups
    if ($tags -and $tags.ContainsKey("DoNotDelete")) {
        $val = $tags["DoNotDelete"]
        if ($val -eq "true" -or $val -eq "True" -or $val -eq $true) { return $false }
    }

    $noTags  = (-not $tags) -or ($tags.Count -eq 0)
    $isDaily = $tags -and $tags.ContainsKey("Retention") -and $tags["Retention"] -eq "daily"

    return ($noTags -or $isDaily)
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
