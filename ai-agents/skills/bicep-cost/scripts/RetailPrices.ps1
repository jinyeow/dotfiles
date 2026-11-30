# Azure Retail Prices API access and the cost arithmetic for one cost line.
# Dot-sourced by Get-BicepCost.ps1. Public API, no authentication:
# https://learn.microsoft.com/rest/api/cost-management/retail-prices/azure-retail-prices

$script:RetailPricesUri = 'https://prices.azure.com/api/retail/prices'
$script:RetailPricesApiVersion = '2023-01-01-preview'

# Returns every price row the OData filter matches, following NextPageLink. Retries a failed
# request with a warning, then throws the last error.
function Get-RetailPriceRow
{
    [OutputType([object[]])]
    param(
        [Parameter(Mandatory)][string]$Filter,
        [Parameter(Mandatory)][string]$Currency,
        [ValidateRange(1, 10)][int]$MaxAttempts = 5
    )

    $rows = [System.Collections.Generic.List[object]]::new()
    $query = "api-version=$script:RetailPricesApiVersion&currencyCode='$Currency'&`$filter=$([uri]::EscapeDataString($Filter))"
    [string]$uri = "$($script:RetailPricesUri)?$query"
    while ($uri)
    {
        $response = $null
        for ($attempt = 1; $attempt -le $MaxAttempts; $attempt++)
        {
            try
            {
                $response = Invoke-RestMethod -Uri $uri -Method Get
                break
            }
            catch
            {
                if ($attempt -eq $MaxAttempts)
                {
                    throw
                }
                Write-Warning "Retail Prices API request failed (attempt $attempt of $MaxAttempts): $($_.Exception.Message). Filter: $Filter"
                Start-Sleep -Seconds ([math]::Pow(2, $attempt))
            }
        }
        foreach ($item in @($response.Items))
        {
            $rows.Add($item)
        }
        $uri = $response.NextPageLink
    }
    return $rows.ToArray()
}

# Turns a cost line and the price rows its filter returned into a priced line.
# A line with Tiered = $true adds up each tier band; any other line needs exactly one distinct
# unit price, or it is reported as ambiguous with the candidates, never chosen silently.
function Measure-CostLine
{
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)][pscustomobject]$Line,
        [AllowEmptyCollection()][object[]]$Rows,
        [AllowNull()][Nullable[double]]$Quantity
    )

    $result = [ordered]@{
        Resource = $Line.Resource
        Type = $Line.Type
        Meter = $Line.Meter
        Region = $Line.Region
        Quantity = $Quantity
        Unit = $Line.Unit
        UnitPrice = $null
        Monthly = $null
        Basis = $Line.Basis
        Note = $Line.Note
    }

    $matching = @($Rows | Where-Object { $_.unitOfMeasure -eq $Line.Unit })
    if ($Line.SkuMatch)
    {
        $matching = @($matching | Where-Object { ($_.skuName -replace '\s', '') -ieq ($Line.SkuMatch -replace '\s', '') })
    }

    if ($matching.Count -eq 0)
    {
        $units = @($Rows | ForEach-Object unitOfMeasure | Sort-Object -Unique) -join ', '
        $result.Basis = 'not priced'
        $result.Note = "No '$($Line.Unit)' price found (rows returned: $(@($Rows).Count); units: $units). Filter: $($Line.Filter)"
        return [pscustomobject]$result
    }

    if ($null -eq $Quantity)
    {
        $result.UnitPrice = ($matching | Sort-Object tierMinimumUnits | Select-Object -First 1).unitPrice
        return [pscustomobject]$result
    }

    if ($Line.Tiered)
    {
        # Each row prices the units from its tierMinimumUnits up to the next row's minimum.
        $tiers = @($matching | Sort-Object { [double]$_.tierMinimumUnits } -Unique)
        [double]$cost = 0
        for ($i = 0; $i -lt $tiers.Count; $i++)
        {
            [double]$start = $tiers[$i].tierMinimumUnits
            [double]$end = if ($i + 1 -lt $tiers.Count) { $tiers[$i + 1].tierMinimumUnits } else { [double]::PositiveInfinity }
            [double]$inBand = [math]::Max(0, [math]::Min($Quantity, $end) - $start)
            $cost += $inBand * [double]$tiers[$i].unitPrice
        }
        $result.UnitPrice = $tiers[0].unitPrice
        $result.Monthly = [math]::Round($cost, 2)
        if ($tiers.Count -gt 1)
        {
            $result.Note = (@($result.Note, "Tiered: $($tiers.Count) price bands applied.") | Where-Object { $_ }) -join ' '
        }
        return [pscustomobject]$result
    }

    $prices = @($matching | ForEach-Object { [double]$_.unitPrice } | Sort-Object -Unique)
    if ($prices.Count -gt 1)
    {
        $candidates = @($matching | ForEach-Object { "$($_.productName) / $($_.skuName) / $($_.meterName) = $($_.unitPrice)" } | Sort-Object -Unique) -join '; '
        $result.Basis = 'ambiguous'
        $result.Note = "Several prices match: $candidates"
        return [pscustomobject]$result
    }

    $result.UnitPrice = $prices[0]
    $result.Monthly = [math]::Round($Quantity * $prices[0], 2)
    return [pscustomobject]$result
}
