<#
.SYNOPSIS
    Estimates the monthly retail cost of the resources in a Bicep snapshot.
.DESCRIPTION
    Reads the resolved resources that `bicep snapshot <file>.bicepparam` writes to
    <file>.snapshot.json, turns each one into cost lines with BicepCostRules.ps1, and prices each
    line from the public Azure Retail Prices API (pay-as-you-go list prices, no sign-in).

    A line's basis is one of:
      fixed       the quantity comes from the template (for example instances x 730 hours);
      usage       the quantity comes from the assumptions file;
      free        the resource has no charge of its own;
      not priced  no rule covers it, or no single price matched; Note says why;
      ambiguous   several prices matched; Note lists them. None is chosen.

    The assumptions file is JSON, keyed by resource name and then by quantity name:
        { "law-demo": { "ingestionGB": 20 }, "stdemo0": { "dataGB": 250 } }
    A usage line without its assumption is returned with no monthly cost and listed in
    MissingAssumptions, with a description and a suggested value.

    Returns one object: Currency, Lines, Total (the sum of the lines that have a monthly cost),
    Complete (true when every line is priced or free), and MissingAssumptions.
.EXAMPLE
    bicep snapshot main.bicepparam
    $estimate = ./Get-BicepCost.ps1 -SnapshotFile main.snapshot.json -AssumptionsFile assumptions.json
    $estimate.Lines | Format-Table Resource, Meter, Quantity, Unit, UnitPrice, Monthly, Basis
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$SnapshotFile,
    [string]$AssumptionsFile = '',
    [ValidatePattern('^[A-Z]{3}$')][string]$Currency = 'USD'
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

. (Join-Path $PSScriptRoot 'RetailPrices.ps1')
. (Join-Path $PSScriptRoot 'BicepCostRules.ps1')

function Read-JsonFile
{
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][string]$Purpose
    )

    if (-not (Test-Path -LiteralPath $Path -PathType Leaf))
    {
        throw [System.IO.FileNotFoundException]::new("$Purpose not found: $Path", $Path)
    }
    try
    {
        return Get-Content -LiteralPath $Path -Raw | ConvertFrom-Json
    }
    catch
    {
        throw [System.IO.InvalidDataException]::new("$Purpose is not valid JSON: $Path ($($_.Exception.Message))")
    }
}

$snapshot = Read-JsonFile -Path $SnapshotFile -Purpose 'Snapshot file'
if (-not $snapshot.PSObject.Properties['predictedResources'])
{
    throw [System.IO.InvalidDataException]::new("Not a bicep snapshot (no predictedResources): $SnapshotFile. Create one with: bicep snapshot <file>.bicepparam")
}

$assumptions = $null
if ($AssumptionsFile)
{
    $assumptions = Read-JsonFile -Path $AssumptionsFile -Purpose 'Assumptions file'
}

function Get-Assumption
{
    [OutputType([Nullable[double]])]
    param(
        [Parameter(Mandatory)][string]$Resource,
        [Parameter(Mandatory)][string]$Key
    )

    if ($null -eq $assumptions)
    {
        return $null
    }
    $forResource = $assumptions.PSObject.Properties[$Resource]
    if (-not $forResource -or $forResource.Value -isnot [pscustomobject])
    {
        return $null
    }
    $value = $forResource.Value.PSObject.Properties[$Key]
    if (-not $value)
    {
        return $null
    }
    return [double]$value.Value
}

# A child resource (name 'parent/child') often has no location of its own; it is in its
# parent's region.
$locations = @{}
foreach ($resource in @($snapshot.predictedResources))
{
    $location = $resource.PSObject.Properties['location']
    if ($location -and $location.Value)
    {
        $locations[[string]$resource.name] = [string]$location.Value
    }
}
foreach ($resource in @($snapshot.predictedResources))
{
    $location = $resource.PSObject.Properties['location']
    [string]$name = $resource.name
    if ((-not $location -or -not $location.Value) -and $name.Contains('/'))
    {
        $parent = $name.Substring(0, $name.LastIndexOf('/'))
        while ($parent -and -not $locations.ContainsKey($parent) -and $parent.Contains('/'))
        {
            $parent = $parent.Substring(0, $parent.LastIndexOf('/'))
        }
        if ($locations.ContainsKey($parent))
        {
            $resource | Add-Member -NotePropertyName location -NotePropertyValue $locations[$parent] -Force
        }
    }
}

$priceCache = @{}
$lines = [System.Collections.Generic.List[pscustomobject]]::new()
$missing = [System.Collections.Generic.List[pscustomobject]]::new()

foreach ($resource in @($snapshot.predictedResources))
{
    foreach ($line in @(Get-CostLine -Resource $resource))
    {
        if ($line.Basis -eq 'free' -or $line.Basis -eq 'not priced')
        {
            $lines.Add([pscustomobject][ordered]@{
                    Resource = $line.Resource
                    Type = $line.Type
                    Meter = $line.Meter
                    Region = $line.Region
                    Quantity = $null
                    Unit = $line.Unit
                    UnitPrice = $null
                    Monthly = if ($line.Basis -eq 'free') { 0 } else { $null }
                    Basis = $line.Basis
                    Note = $line.Note
                })
            continue
        }

        [Nullable[double]]$quantity = $line.Quantity
        if ($line.Basis -eq 'usage')
        {
            $assumed = Get-Assumption -Resource $line.Resource -Key $line.AssumptionKey
            if ($null -eq $assumed)
            {
                $quantity = $null
                if (-not ($missing | Where-Object { $_.Resource -eq $line.Resource -and $_.Key -eq $line.AssumptionKey }))
                {
                    $missing.Add([pscustomobject]@{
                            Resource = $line.Resource
                            Key = $line.AssumptionKey
                            Description = $line.AssumptionText
                            Suggested = $line.Suggested
                        })
                }
            }
            else
            {
                $quantity = $assumed * $line.Multiplier
            }
        }

        if (-not $priceCache.ContainsKey($line.Filter))
        {
            $priceCache[$line.Filter] = @(Get-RetailPriceRow -Filter $line.Filter -Currency $Currency)
        }
        $priced = Measure-CostLine -Line $line -Rows $priceCache[$line.Filter] -Quantity $quantity
        if ($line.Basis -eq 'usage' -and $null -eq $quantity -and $priced.Basis -eq 'usage')
        {
            $priced.Note = (@("Needs '$($line.AssumptionKey)': $($line.AssumptionText).", $priced.Note) | Where-Object { $_ }) -join ' '
        }
        $lines.Add($priced)
    }
}

$costed = @($lines | Where-Object { $null -ne $_.Monthly })
[double]$total = ($costed | Measure-Object -Property Monthly -Sum).Sum
[pscustomobject]@{
    Currency = $Currency
    Lines = $lines.ToArray()
    Total = [math]::Round($total, 2)
    Complete = ($costed.Count -eq $lines.Count)
    MissingAssumptions = $missing.ToArray()
}
