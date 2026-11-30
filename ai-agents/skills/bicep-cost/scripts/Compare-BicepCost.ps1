<#
.SYNOPSIS
    Compares the monthly retail cost of two Bicep snapshots: before and after a change.
.DESCRIPTION
    Prices both snapshots with Get-BicepCost.ps1, using the same assumptions file and currency,
    and matches their cost lines by resource name and meter. Lines with the same resource and
    meter (for example two AKS node pools of one VM size) are added together.

    Each change has a Status:
      added      only in the head snapshot;
      removed    only in the base snapshot;
      changed    in both, with a different monthly cost;
      unchanged  in both, with the same monthly cost;
      unknown    in both, with no monthly cost on at least one side.
    Before, After and Change are monthly costs; a side without a monthly cost (a usage line with
    no assumption, or a line that is not priced) leaves Change empty.

    Returns one object: Currency, Changes, BaseTotal, HeadTotal, Change, Complete (true when
    both estimates are complete) and MissingAssumptions (from either side).
.EXAMPLE
    $diff = ./Compare-BicepCost.ps1 -BaseSnapshotFile base.snapshot.json -HeadSnapshotFile head.snapshot.json
    $diff.Changes | Where-Object Status -NE 'unchanged' | Format-Table Resource, Meter, Before, After, Change, Status
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$BaseSnapshotFile,
    [Parameter(Mandatory)][string]$HeadSnapshotFile,
    [string]$AssumptionsFile = '',
    [ValidatePattern('^[A-Z]{3}$')][string]$Currency = 'USD'
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$getBicepCost = Join-Path $PSScriptRoot 'Get-BicepCost.ps1'
$base = & $getBicepCost -SnapshotFile $BaseSnapshotFile -AssumptionsFile $AssumptionsFile -Currency $Currency
$head = & $getBicepCost -SnapshotFile $HeadSnapshotFile -AssumptionsFile $AssumptionsFile -Currency $Currency

# Monthly cost per "resource|meter"; $null when any line in the group has no monthly cost.
function Group-CostLine
{
    [OutputType([hashtable])]
    param([AllowEmptyCollection()][object[]]$Lines)

    $groups = [ordered]@{}
    foreach ($line in $Lines)
    {
        $key = "$($line.Resource)|$($line.Meter)"
        if (-not $groups.Contains($key))
        {
            $groups[$key] = [pscustomobject]@{ Resource = $line.Resource; Meter = $line.Meter; Monthly = [Nullable[double]]0; Known = $true }
        }
        if ($null -eq $line.Monthly)
        {
            $groups[$key].Known = $false
        }
        else
        {
            $groups[$key].Monthly += [double]$line.Monthly
        }
    }
    foreach ($group in $groups.Values)
    {
        if (-not $group.Known)
        {
            $group.Monthly = $null
        }
    }
    return $groups
}

$before = Group-CostLine -Lines @($base.Lines)
$after = Group-CostLine -Lines @($head.Lines)
$changes = [System.Collections.Generic.List[pscustomobject]]::new()
$keys = @($before.Keys) + @($after.Keys | Where-Object { -not $before.Contains($_) })

foreach ($key in $keys)
{
    $old = if ($before.Contains($key)) { $before[$key] } else { $null }
    $new = if ($after.Contains($key)) { $after[$key] } else { $null }
    $template = if ($new) { $new } else { $old }
    [Nullable[double]]$oldCost = if ($old) { $old.Monthly } else { $null }
    [Nullable[double]]$newCost = if ($new) { $new.Monthly } else { $null }

    if (-not $old)
    {
        $status = 'added'
        $change = $newCost
    }
    elseif (-not $new)
    {
        $status = 'removed'
        $change = if ($null -ne $oldCost) { 0 - $oldCost } else { $null }
    }
    else
    {
        $change = if ($null -ne $oldCost -and $null -ne $newCost) { $newCost - $oldCost } else { $null }
        $status = if ($null -eq $change) { 'unknown' } elseif ($change -eq 0) { 'unchanged' } else { 'changed' }
    }

    $changes.Add([pscustomobject][ordered]@{
            Resource = $template.Resource
            Meter = $template.Meter
            Before = $oldCost
            After = $newCost
            Change = if ($null -ne $change) { [math]::Round($change, 2) } else { $null }
            Status = $status
        })
}

$missing = @(@($base.MissingAssumptions) + @($head.MissingAssumptions) | Where-Object { $_ } |
        Sort-Object -Property Resource, Key -Unique)
[pscustomobject]@{
    Currency = $Currency
    Changes = $changes.ToArray()
    BaseTotal = $base.Total
    HeadTotal = $head.Total
    Change = [math]::Round($head.Total - $base.Total, 2)
    Complete = ($base.Complete -and $head.Complete)
    MissingAssumptions = $missing
}
