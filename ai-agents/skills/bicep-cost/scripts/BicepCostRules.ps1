# Pricing rules: one resolver per ARM resource type. Each resolver takes one resolved resource
# from `bicep snapshot` output and returns cost lines. Dot-sourced by Get-BicepCost.ps1.
#
# A cost line names one Retail Prices meter and how many of its units a month uses:
#   - Basis 'fixed': Quantity comes from the template (instances x 730 hours).
#   - Basis 'usage': Quantity is an assumption the user gives (GB stored, executions, ...),
#     read from the assumptions file by AssumptionKey and multiplied by Multiplier.
#   - Basis 'free': the resource has no charge of its own.
#   - Basis 'not priced': no rule covers it; the reason is in Note.
# Every filter keeps priceType eq 'Consumption': without it, reservation rows (term totals in
# the hundreds or thousands) and Dev/Test rows come back too.

$script:HoursPerMonth = 730

function New-CostLine
{
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)][pscustomobject]$Resource,
        [Parameter(Mandatory)][ValidateSet('fixed', 'usage', 'free', 'not priced')][string]$Basis,
        [string]$Meter = '',
        [string]$Filter = '',
        [string]$Unit = '',
        [string]$SkuMatch = '',
        [Nullable[double]]$Quantity = $null,
        [string]$AssumptionKey = '',
        [string]$AssumptionText = '',
        [Nullable[double]]$Suggested = $null,
        [double]$Multiplier = 1,
        [switch]$Tiered,
        [string]$Note = ''
    )

    return [pscustomobject]@{
        Resource = [string]$Resource.name
        Type = [string]$Resource.type
        Region = Get-ResourceRegion -Resource $Resource
        Basis = $Basis
        Meter = $Meter
        Filter = $Filter
        Unit = $Unit
        SkuMatch = $SkuMatch
        Quantity = $Quantity
        AssumptionKey = $AssumptionKey
        AssumptionText = $AssumptionText
        Suggested = $Suggested
        Multiplier = $Multiplier
        Tiered = [bool]$Tiered
        Note = $Note
    }
}

function Get-ResourceRegion
{
    [OutputType([string])]
    param([Parameter(Mandatory)][pscustomobject]$Resource)

    $location = $Resource.PSObject.Properties['location']
    if (-not $location -or -not $location.Value)
    {
        return ''
    }
    return ([string]$location.Value).ToLowerInvariant() -replace '\s', ''
}

# Reads a nested property such as 'properties.sku.name'; $null when any step is missing.
function Get-ResourceValue
{
    param(
        [Parameter(Mandatory)][pscustomobject]$Resource,
        [Parameter(Mandatory)][string]$Path
    )

    $node = $Resource
    foreach ($step in $Path.Split('.'))
    {
        if ($null -eq $node -or $node -isnot [pscustomobject])
        {
            return $null
        }
        $property = $node.PSObject.Properties[$step]
        if (-not $property)
        {
            return $null
        }
        $node = $property.Value
    }
    return $node
}

function Get-ConsumptionFilter
{
    [OutputType([string])]
    param(
        [Parameter(Mandatory)][string]$Region,
        [Parameter(Mandatory)][string]$Clause
    )
    return "armRegionName eq '$Region' and priceType eq 'Consumption' and $Clause"
}

# Resource types that cost nothing on their own (their children or the traffic they carry
# are priced elsewhere, or Azure does not charge for them).
$script:FreeResourceTypes = @{
    'Microsoft.Resources/resourceGroups' = 'Resource groups are free.'
    'Microsoft.Network/networkSecurityGroups' = 'Network security groups are free.'
    'Microsoft.Network/virtualNetworks' = 'Virtual networks are free; peering and gateways are priced separately.'
    'Microsoft.Network/virtualNetworks/subnets' = 'Subnets are free.'
    'Microsoft.Network/routeTables' = 'Route tables are free.'
    'Microsoft.Authorization/roleAssignments' = 'Role assignments are free.'
    'Microsoft.ManagedIdentity/userAssignedIdentities' = 'Managed identities are free.'
    'Microsoft.Insights/diagnosticSettings' = 'Diagnostic settings are free; the destination is priced.'
    'Microsoft.Web/sites' = 'The site runs on its App Service plan, which is priced.'
    'Microsoft.Web/sites/config' = 'Site configuration is free.'
    'Microsoft.Sql/servers' = 'The logical server is free; its databases are priced.'
    'Microsoft.KeyVault/vaults/secrets' = 'Secrets are priced through the vault operations meter.'
    'Microsoft.Insights/components' = 'Workspace-based Application Insights bills ingestion through its Log Analytics workspace.'
}

# --- App Service plans ---------------------------------------------------------------------

$script:AppServicePlanProducts = @(
    @{ Pattern = '^F'; Product = 'Free Plan' }
    @{ Pattern = '^B'; Product = 'Basic Plan' }
    @{ Pattern = '^S'; Product = 'Standard Plan' }
    @{ Pattern = '^P\d+v2$'; Product = 'Premium v2 Plan' }
    @{ Pattern = '^P\d+m?v3$'; Product = 'Premium v3 Plan' }
    @{ Pattern = '^P\d+m?v4$'; Product = 'Premium v4 Plan' }
    @{ Pattern = '^I\d+v2$'; Product = 'Isolated v2 Plan' }
)

# Elastic Premium (Functions Premium) sizes: vCPU and GiB per instance.
$script:ElasticPremiumSizes = @{
    EP1 = @{ Vcpu = 1; Gib = 3.5 }
    EP2 = @{ Vcpu = 2; Gib = 7 }
    EP3 = @{ Vcpu = 4; Gib = 14 }
}

function Resolve-AppServicePlan
{
    param([Parameter(Mandatory)][pscustomobject]$Resource)

    $region = Get-ResourceRegion -Resource $Resource
    [string]$sku = Get-ResourceValue -Resource $Resource -Path 'sku.name'
    $capacity = Get-ResourceValue -Resource $Resource -Path 'sku.capacity'
    [int]$instances = if ($capacity) { [int]$capacity } else { 1 }
    [bool]$linux = [bool](Get-ResourceValue -Resource $Resource -Path 'properties.reserved') -or ([string](Get-ResourceValue -Resource $Resource -Path 'kind') -match 'linux')

    if ($sku -match '^EP\d$' -and $script:ElasticPremiumSizes.ContainsKey($sku))
    {
        $size = $script:ElasticPremiumSizes[$sku]
        $base = Get-ConsumptionFilter -Region $region -Clause "serviceName eq 'Functions' and productName eq 'Premium Functions'"
        return @(
            New-CostLine -Resource $Resource -Basis fixed -Meter 'Premium vCPU Duration' -Unit '1 Hour' `
                -Filter "$base and meterName eq 'Premium vCPU Duration'" -Quantity ($size.Vcpu * $script:HoursPerMonth * $instances) `
                -Note "$sku`: $($size.Vcpu) vCPU x $instances instance(s), always-ready minimum."
            New-CostLine -Resource $Resource -Basis fixed -Meter 'Premium Memory Duration' -Unit '1 GiB Hour' `
                -Filter "$base and meterName eq 'Premium Memory Duration'" -Quantity ($size.Gib * $script:HoursPerMonth * $instances) `
                -Note "$sku`: $($size.Gib) GiB x $instances instance(s)."
        )
    }

    if ($sku -eq 'Y1' -or $sku -eq 'FC1')
    {
        return @(Resolve-FunctionsConsumption -Resource $Resource -Sku $sku)
    }

    $product = ($script:AppServicePlanProducts | Where-Object { $sku -match $_.Pattern } | Select-Object -First 1).Product
    if (-not $product)
    {
        return @(New-CostLine -Resource $Resource -Basis 'not priced' -Note "No pricing rule for App Service plan SKU '$sku'.")
    }
    $productName = "Azure App Service $product$(if ($linux) { ' - Linux' })"
    # Matched by product and, on this side, by SKU with spaces removed: the API writes P1v3 as
    # 'P1 v3' but P0v3 as 'P0v3', and armSkuName is unreliable.
    return @(
        New-CostLine -Resource $Resource -Basis fixed -Meter "$productName $sku" -Unit '1 Hour' -SkuMatch $sku `
            -Filter (Get-ConsumptionFilter -Region $region -Clause "serviceName eq 'Azure App Service' and productName eq '$productName'") `
            -Quantity ($script:HoursPerMonth * $instances) -Note "$instances instance(s), $(if ($linux) { 'Linux' } else { 'Windows' })."
    )
}

function Resolve-FunctionsConsumption
{
    param(
        [Parameter(Mandatory)][pscustomobject]$Resource,
        [Parameter(Mandatory)][ValidateSet('Y1', 'FC1')][string]$Sku
    )

    $region = Get-ResourceRegion -Resource $Resource
    if ($Sku -eq 'Y1')
    {
        $base = Get-ConsumptionFilter -Region $region -Clause "serviceName eq 'Functions' and productName eq 'Functions'"
        $executionsMeter = 'Standard Total Executions'
        $durationMeter = 'Standard Execution Time'
    }
    else
    {
        $base = Get-ConsumptionFilter -Region $region -Clause "serviceName eq 'Functions' and productName eq 'Flex Consumption'"
        $executionsMeter = 'On Demand Total Executions'
        $durationMeter = 'On Demand Execution Time'
    }
    return @(
        New-CostLine -Resource $Resource -Basis usage -Meter $executionsMeter -Unit '10' -Tiered `
            -Filter "$base and meterName eq '$executionsMeter'" -AssumptionKey 'executions' `
            -AssumptionText 'function executions per month' -Suggested 1000000 -Multiplier 0.1 `
            -Note 'Free grant applied from the price tiers.'
        New-CostLine -Resource $Resource -Basis usage -Meter $durationMeter -Unit '1 GB Second' -Tiered `
            -Filter "$base and meterName eq '$durationMeter'" -AssumptionKey 'gbSeconds' `
            -AssumptionText 'execution time in GB-seconds per month (memory GB x seconds)' -Suggested 400000 `
            -Note 'Free grant applied from the price tiers.'
    )
}

# --- Storage -------------------------------------------------------------------------------

function Resolve-StorageAccount
{
    param([Parameter(Mandatory)][pscustomobject]$Resource)

    $region = Get-ResourceRegion -Resource $Resource
    [string]$sku = Get-ResourceValue -Resource $Resource -Path 'sku.name'
    if ($sku -notmatch '^(Standard|Premium)_(.+)$')
    {
        return @(New-CostLine -Resource $Resource -Basis 'not priced' -Note "Unknown storage SKU '$sku'.")
    }
    $performance = $Matches[1]
    $redundancy = switch ($Matches[2])
    {
        'RAGRS' { 'RA-GRS' }
        'RAGZRS' { 'RA-GZRS' }
        default { $Matches[2] }
    }

    if ($performance -eq 'Premium')
    {
        $skuName = "Premium $redundancy"
        $filter = Get-ConsumptionFilter -Region $region -Clause "serviceName eq 'Storage' and productName eq 'Premium Block Blob' and skuName eq '$skuName' and meterName eq '$skuName Data Stored'"
    }
    else
    {
        [string]$tier = Get-ResourceValue -Resource $Resource -Path 'properties.accessTier'
        if (-not $tier)
        {
            $tier = 'Hot'
        }
        $skuName = "$tier $redundancy"
        $filter = Get-ConsumptionFilter -Region $region -Clause "serviceName eq 'Storage' and productName eq 'General Block Blob v2' and skuName eq '$skuName' and meterName eq '$skuName Data Stored'"
    }
    return @(
        New-CostLine -Resource $Resource -Basis usage -Meter "$skuName Data Stored" -Unit '1 GB/Month' -Tiered -Filter $filter `
            -AssumptionKey 'dataGB' -AssumptionText 'GB stored (blob)' -Suggested 100 `
            -Note 'Blob data stored only; operations, egress and file shares are not included.'
    )
}

# --- Key Vault -----------------------------------------------------------------------------

function Resolve-KeyVault
{
    param([Parameter(Mandatory)][pscustomobject]$Resource)

    $region = Get-ResourceRegion -Resource $Resource
    [string]$sku = Get-ResourceValue -Resource $Resource -Path 'properties.sku.name'
    $skuName = if ($sku -ieq 'premium') { 'Premium' } else { 'Standard' }
    return @(
        New-CostLine -Resource $Resource -Basis usage -Meter 'Operations' -Unit '10K' `
            -Filter (Get-ConsumptionFilter -Region $region -Clause "serviceName eq 'Key Vault' and productName eq 'Key Vault' and skuName eq '$skuName' and meterName eq 'Operations'") `
            -AssumptionKey 'operations' -AssumptionText 'secret, key and certificate operations per month' -Suggested 100000 -Multiplier 0.0001 `
            -Note 'Standard operations only; HSM keys and renewals are not included.'
    )
}

# --- Log Analytics -------------------------------------------------------------------------

function Resolve-LogAnalyticsWorkspace
{
    param([Parameter(Mandatory)][pscustomobject]$Resource)

    $region = Get-ResourceRegion -Resource $Resource
    return @(
        New-CostLine -Resource $Resource -Basis usage -Meter 'Analytics Logs Data Ingestion' -Unit '1 GB' -Tiered `
            -Filter (Get-ConsumptionFilter -Region $region -Clause "serviceName eq 'Log Analytics' and meterName eq 'Analytics Logs Data Ingestion'") `
            -AssumptionKey 'ingestionGB' -AssumptionText 'GB of logs ingested per month' -Suggested 10 `
            -Note 'Free allowance applied from the price tiers; retention beyond the free period is not included.'
    )
}

# --- Container Apps ------------------------------------------------------------------------

function ConvertTo-Gibibyte
{
    [OutputType([double])]
    param([string]$Memory)

    if ($Memory -match '^\s*([\d.]+)\s*Gi\s*$')
    {
        return [double]$Matches[1]
    }
    if ($Memory -match '^\s*([\d.]+)\s*Mi\s*$')
    {
        return [double]$Matches[1] / 1024
    }
    return 0
}

function Resolve-ContainerApp
{
    param([Parameter(Mandatory)][pscustomobject]$Resource)

    $region = Get-ResourceRegion -Resource $Resource
    $workloadProfile = Get-ResourceValue -Resource $Resource -Path 'properties.workloadProfileName'
    if ($workloadProfile -and $workloadProfile -ne 'Consumption')
    {
        return @(New-CostLine -Resource $Resource -Basis 'not priced' -Note "Runs on dedicated workload profile '$workloadProfile'; the profile's compute is priced on the environment, which this skill does not cover yet.")
    }

    [double]$vcpu = 0
    [double]$gib = 0
    foreach ($container in @(Get-ResourceValue -Resource $Resource -Path 'properties.template.containers'))
    {
        if (-not $container)
        {
            continue
        }
        $vcpu += [double](Get-ResourceValue -Resource $container -Path 'resources.cpu')
        $gib += ConvertTo-Gibibyte -Memory ([string](Get-ResourceValue -Resource $container -Path 'resources.memory'))
    }
    $minReplicas = Get-ResourceValue -Resource $Resource -Path 'properties.template.scale.minReplicas'
    [int]$replicas = if ($minReplicas -and [int]$minReplicas -gt 0) { [int]$minReplicas } else { 1 }
    $base = Get-ConsumptionFilter -Region $region -Clause "serviceName eq 'Azure Container Apps' and skuName eq 'Standard'"
    $note = "$vcpu vCPU, $gib GiB x $replicas replica(s); the per-subscription free grant is not deducted."
    return @(
        New-CostLine -Resource $Resource -Basis usage -Meter 'Standard vCPU Active Usage' -Unit '1 Second' `
            -Filter "$base and meterName eq 'Standard vCPU Active Usage'" -AssumptionKey 'activeHours' `
            -AssumptionText 'hours per month the app is active (730 = always on)' -Suggested 730 `
            -Multiplier (3600 * $vcpu * $replicas) -Note $note
        New-CostLine -Resource $Resource -Basis usage -Meter 'Standard Memory Active Usage' -Unit '1 GiB Second' `
            -Filter "$base and meterName eq 'Standard Memory Active Usage'" -AssumptionKey 'activeHours' `
            -AssumptionText 'hours per month the app is active (730 = always on)' -Suggested 730 `
            -Multiplier (3600 * $gib * $replicas) -Note $note
        New-CostLine -Resource $Resource -Basis usage -Meter 'Standard Requests' -Unit '1M' `
            -Filter "$base and meterName eq 'Standard Requests'" -AssumptionKey 'requestsMillions' `
            -AssumptionText 'HTTP requests per month, in millions' -Suggested 1
    )
}

function Resolve-ContainerAppsEnvironment
{
    param([Parameter(Mandatory)][pscustomobject]$Resource)

    $region = Get-ResourceRegion -Resource $Resource
    $dedicated = @(Get-ResourceValue -Resource $Resource -Path 'properties.workloadProfiles') |
        Where-Object { $_ -and [string](Get-ResourceValue -Resource $_ -Path 'workloadProfileType') -ne 'Consumption' }
    if (-not $dedicated)
    {
        return @(New-CostLine -Resource $Resource -Basis free -Note 'Consumption-only environment: its apps are priced.')
    }
    return @(
        New-CostLine -Resource $Resource -Basis fixed -Meter 'Dedicated Plan Management' -Unit '1 Hour' `
            -Filter (Get-ConsumptionFilter -Region $region -Clause "serviceName eq 'Azure Container Apps' and meterName eq 'Dedicated Plan Management'") `
            -Quantity $script:HoursPerMonth `
            -Note "Dedicated workload profiles ($(@($dedicated | ForEach-Object name) -join ', ')) are not priced yet."
    )
}

# --- Service Bus ---------------------------------------------------------------------------

function Resolve-ServiceBusNamespace
{
    param([Parameter(Mandatory)][pscustomobject]$Resource)

    $region = Get-ResourceRegion -Resource $Resource
    [string]$sku = Get-ResourceValue -Resource $Resource -Path 'sku.name'
    $base = "serviceName eq 'Service Bus' and productName eq 'Service Bus'"
    $operations = {
        param([string]$Tier)
        New-CostLine -Resource $Resource -Basis usage -Meter "$Tier Messaging Operations" -Unit '1M' -Tiered `
            -Filter (Get-ConsumptionFilter -Region $region -Clause "$base and skuName eq '$Tier' and meterName eq '$Tier Messaging Operations'") `
            -AssumptionKey 'operationsMillions' -AssumptionText 'messaging operations per month, in millions' -Suggested 10
    }
    switch ($sku)
    {
        'Basic'
        {
            return @(& $operations 'Basic')
        }
        'Standard'
        {
            # Standard has a 1/Hour and a 1/Month row for the same base charge; the unit picks one.
            return @(
                New-CostLine -Resource $Resource -Basis fixed -Meter 'Standard Base Unit' -Unit '1/Hour' `
                    -Filter (Get-ConsumptionFilter -Region $region -Clause "$base and skuName eq 'Standard' and meterName eq 'Standard Base Unit'") `
                    -Quantity $script:HoursPerMonth
                & $operations 'Standard'
            )
        }
        'Premium'
        {
            $capacity = Get-ResourceValue -Resource $Resource -Path 'sku.capacity'
            [int]$units = if ($capacity) { [int]$capacity } else { 1 }
            return @(
                New-CostLine -Resource $Resource -Basis fixed -Meter 'Premium Messaging Unit' -Unit '1/Hour' `
                    -Filter (Get-ConsumptionFilter -Region $region -Clause "$base and skuName eq 'Premium' and meterName eq 'Premium Messaging Unit'") `
                    -Quantity ($script:HoursPerMonth * $units) -Note "$units messaging unit(s)."
            )
        }
        default
        {
            return @(New-CostLine -Resource $Resource -Basis 'not priced' -Note "Unknown Service Bus SKU '$sku'.")
        }
    }
}

# --- Public IP -----------------------------------------------------------------------------

function Resolve-PublicIpAddress
{
    param([Parameter(Mandatory)][pscustomobject]$Resource)

    $region = Get-ResourceRegion -Resource $Resource
    [string]$sku = Get-ResourceValue -Resource $Resource -Path 'sku.name'
    [string]$tier = Get-ResourceValue -Resource $Resource -Path 'sku.tier'
    [string]$allocation = Get-ResourceValue -Resource $Resource -Path 'properties.publicIPAllocationMethod'
    if ($sku -ieq 'Basic')
    {
        $skuName = 'Basic'
        $meter = "Basic IPv4 $(if ($allocation -ieq 'Static') { 'Static' } else { 'Dynamic' }) Public IP"
    }
    elseif ($tier -ieq 'Global')
    {
        $skuName = 'Global'
        $meter = 'Global IPv4 Static Public IP'
    }
    else
    {
        $skuName = 'Standard'
        $meter = 'Standard IPv4 Static Public IP'
    }
    return @(
        New-CostLine -Resource $Resource -Basis fixed -Meter $meter -Unit '1 Hour' `
            -Filter (Get-ConsumptionFilter -Region $region -Clause "serviceName eq 'Virtual Network' and productName eq 'IP Addresses' and skuName eq '$skuName' and meterName eq '$meter'") `
            -Quantity $script:HoursPerMonth
    )
}

# --- Private endpoints ---------------------------------------------------------------------

function Resolve-PrivateEndpoint
{
    param([Parameter(Mandatory)][pscustomobject]$Resource)

    # Private Link prices exist only under armRegionName 'Global'.
    $base = "armRegionName eq 'Global' and priceType eq 'Consumption' and serviceName eq 'Virtual Network' and productName eq 'Virtual Network Private Link'"
    return @(
        New-CostLine -Resource $Resource -Basis fixed -Meter 'Standard Private Endpoint' -Unit '1 Hour' `
            -Filter "$base and meterName eq 'Standard Private Endpoint'" -Quantity $script:HoursPerMonth `
            -Note 'Data processed through the endpoint is not included.'
    )
}

# --- Virtual machines and disks -----------------------------------------------------------

function Test-WindowsVirtualMachine
{
    [OutputType([bool])]
    param([Parameter(Mandatory)][pscustomobject]$Resource)

    [string]$osType = Get-ResourceValue -Resource $Resource -Path 'properties.storageProfile.osDisk.osType'
    if ($osType)
    {
        return $osType -ieq 'Windows'
    }
    [string]$publisher = Get-ResourceValue -Resource $Resource -Path 'properties.storageProfile.imageReference.publisher'
    [string]$offer = Get-ResourceValue -Resource $Resource -Path 'properties.storageProfile.imageReference.offer'
    return ($publisher -match 'Windows') -or ($offer -match 'Windows')
}

function New-VirtualMachineComputeLine
{
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)][pscustomobject]$Resource,
        [Parameter(Mandatory)][string]$VmSize,
        [Parameter(Mandatory)][bool]$Windows,
        [int]$Count = 1,
        [string]$Note = ''
    )

    $region = Get-ResourceRegion -Resource $Resource
    # The Windows price is marked only in productName; Spot and Low Priority rows share the
    # armSkuName and are excluded by their skuName. The API rejects 'not', so exclusions use
    # contains(...) eq false.
    $os = if ($Windows) { 'true' } else { 'false' }
    $filter = Get-ConsumptionFilter -Region $region -Clause "serviceName eq 'Virtual Machines' and armSkuName eq '$VmSize' and contains(productName,'Windows') eq $os and contains(skuName,'Spot') eq false and contains(skuName,'Low Priority') eq false"
    return New-CostLine -Resource $Resource -Basis fixed -Meter "$VmSize $(if ($Windows) { 'Windows' } else { 'Linux' })" -Unit '1 Hour' `
        -Filter $filter -Quantity ($script:HoursPerMonth * $Count) -Note ((@("$Count VM(s), pay as you go.", $Note) | Where-Object { $_ }) -join ' ')
}

# Disk tiers: the smallest tier whose size is at least the disk size, in GiB.
$script:DiskTierSizes = @(4, 8, 16, 32, 64, 128, 256, 512, 1024, 2048, 4096, 8192, 16384, 32767)
$script:DiskTierNumbers = @(1, 2, 3, 4, 6, 10, 15, 20, 30, 40, 50, 60, 70, 80)
$script:DiskProducts = @{
    Premium_LRS = @{ Product = 'Premium SSD Managed Disks'; Prefix = 'P'; Redundancy = 'LRS' }
    Premium_ZRS = @{ Product = 'Premium SSD Managed Disks'; Prefix = 'P'; Redundancy = 'ZRS' }
    StandardSSD_LRS = @{ Product = 'Standard SSD Managed Disks'; Prefix = 'E'; Redundancy = 'LRS' }
    StandardSSD_ZRS = @{ Product = 'Standard SSD Managed Disks'; Prefix = 'E'; Redundancy = 'ZRS' }
    Standard_LRS = @{ Product = 'Standard HDD Managed Disks'; Prefix = 'S'; Redundancy = 'LRS' }
}

function New-ManagedDiskLine
{
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)][pscustomobject]$Resource,
        [Parameter(Mandatory)][AllowEmptyString()][string]$StorageType,
        [AllowNull()]$SizeGb,
        [string]$Label = 'Disk'
    )

    $product = $script:DiskProducts[$StorageType]
    if (-not $product)
    {
        return New-CostLine -Resource $Resource -Basis 'not priced' -Note "$Label`: no pricing rule for disk type '$StorageType'."
    }
    if (-not $SizeGb)
    {
        return New-CostLine -Resource $Resource -Basis 'not priced' -Note "$Label`: the size is not in the template (it comes from the image); set diskSizeGB to price it."
    }
    $index = [Array]::FindIndex([int[]]$script:DiskTierSizes, [Predicate[int]] { param($size) $size -ge [int]$SizeGb })
    if ($index -lt 0)
    {
        return New-CostLine -Resource $Resource -Basis 'not priced' -Note "$Label`: $SizeGb GB is larger than the largest disk tier."
    }
    $tier = "$($product.Prefix)$($script:DiskTierNumbers[$index]) $($product.Redundancy)"
    $region = Get-ResourceRegion -Resource $Resource
    return New-CostLine -Resource $Resource -Basis fixed -Meter "$tier Disk" -Unit '1/Month' -Quantity 1 `
        -Filter (Get-ConsumptionFilter -Region $region -Clause "serviceName eq 'Storage' and productName eq '$($product.Product)' and skuName eq '$tier' and meterName eq '$tier Disk'") `
        -Note "$Label`: $SizeGb GB, billed as the $tier tier ($($script:DiskTierSizes[$index]) GiB). Transactions are not included."
}

function Resolve-VirtualMachine
{
    param([Parameter(Mandatory)][pscustomobject]$Resource)

    [string]$vmSize = Get-ResourceValue -Resource $Resource -Path 'properties.hardwareProfile.vmSize'
    if (-not $vmSize)
    {
        return @(New-CostLine -Resource $Resource -Basis 'not priced' -Note 'No properties.hardwareProfile.vmSize.')
    }
    $lines = @(New-VirtualMachineComputeLine -Resource $Resource -VmSize $vmSize -Windows (Test-WindowsVirtualMachine -Resource $Resource))
    $osDiskType = [string](Get-ResourceValue -Resource $Resource -Path 'properties.storageProfile.osDisk.managedDisk.storageAccountType')
    if ($osDiskType)
    {
        $lines += New-ManagedDiskLine -Resource $Resource -Label 'OS disk' -StorageType $osDiskType `
            -SizeGb (Get-ResourceValue -Resource $Resource -Path 'properties.storageProfile.osDisk.diskSizeGB')
    }
    return $lines
}

function Resolve-ManagedDisk
{
    param([Parameter(Mandatory)][pscustomobject]$Resource)

    return @(New-ManagedDiskLine -Resource $Resource -StorageType ([string](Get-ResourceValue -Resource $Resource -Path 'sku.name')) `
            -SizeGb (Get-ResourceValue -Resource $Resource -Path 'properties.diskSizeGB'))
}

# --- SQL Database --------------------------------------------------------------------------

$script:SqlDtuProducts = @{
    Basic = @{ Product = 'SQL Database Single Basic'; Sku = 'B' }
    Standard = @{ Product = 'SQL Database Single Standard' }
    Premium = @{ Product = 'SQL Database Single Premium' }
}

function Resolve-SqlDatabase
{
    param([Parameter(Mandatory)][pscustomobject]$Resource)

    $region = Get-ResourceRegion -Resource $Resource
    [string]$sku = Get-ResourceValue -Resource $Resource -Path 'sku.name'
    [string]$tier = Get-ResourceValue -Resource $Resource -Path 'sku.tier'
    $base = "serviceName eq 'SQL Database'"
    $storageLine = {
        param([string]$Edition)
        New-CostLine -Resource $Resource -Basis usage -Meter "$Edition Data Stored" -Unit '1 GB/Month' `
            -Filter (Get-ConsumptionFilter -Region $region -Clause "$base and productName eq 'SQL Database Single/Elastic Pool $Edition - Storage' and meterName eq '$Edition Data Stored'") `
            -AssumptionKey 'storageGB' -AssumptionText 'database storage in GB' -Suggested 32
    }

    if ($sku -match '^GP_S_Gen5_(\d+)$')
    {
        [int]$maxVcores = [int]$Matches[1]
        return @(
            New-CostLine -Resource $Resource -Basis fixed -Meter 'General Purpose Serverless vCore' -Unit '1 Hour' `
                -Filter (Get-ConsumptionFilter -Region $region -Clause "$base and productName eq 'SQL Database General Purpose - Serverless - Compute Gen5' and skuName eq '1 vCore' and meterName eq 'vCore'") `
                -Quantity ($script:HoursPerMonth * $maxVcores) -Note "Upper bound: $maxVcores vCore(s) busy all month; serverless bills per second used and pauses when idle."
            & $storageLine 'General Purpose'
        )
    }
    if ($sku -match '^(GP|BC)_Gen5_(\d+)$')
    {
        $edition = if ($Matches[1] -eq 'GP') { 'General Purpose' } else { 'Business Critical' }
        [int]$vcores = [int]$Matches[2]
        return @(
            New-CostLine -Resource $Resource -Basis fixed -Meter "$edition Gen5 $vcores vCore" -Unit '1 Hour' `
                -Filter (Get-ConsumptionFilter -Region $region -Clause "$base and productName eq 'SQL Database Single/Elastic Pool $edition - Compute Gen5' and skuName eq '$vcores vCore'") `
                -Quantity $script:HoursPerMonth
            & $storageLine $edition
        )
    }
    $dtuTier = if ($tier) { $tier } elseif ($sku -eq 'Basic') { 'Basic' } elseif ($sku -match '^S\d') { 'Standard' } elseif ($sku -match '^P\d') { 'Premium' } else { '' }
    $dtu = $script:SqlDtuProducts[$dtuTier]
    if ($dtu)
    {
        $apiSku = if ($dtu.ContainsKey('Sku')) { $dtu['Sku'] } else { $sku }
        return @(
            New-CostLine -Resource $Resource -Basis fixed -Meter "$($dtu.Product) $apiSku" -Unit '1/Day' -SkuMatch $apiSku `
                -Filter (Get-ConsumptionFilter -Region $region -Clause "$base and productName eq '$($dtu.Product)' and skuName eq '$apiSku'") `
                -Quantity ($script:HoursPerMonth / 24) -Note 'DTU price includes its storage allowance.'
        )
    }
    return @(New-CostLine -Resource $Resource -Basis 'not priced' -Note "No pricing rule for SQL Database SKU '$sku'.")
}

# --- Front Door ----------------------------------------------------------------------------

function Resolve-FrontDoorProfile
{
    param([Parameter(Mandatory)][pscustomobject]$Resource)

    [string]$sku = Get-ResourceValue -Resource $Resource -Path 'sku.name'
    $edition = switch ($sku)
    {
        'Standard_AzureFrontDoor' { 'Standard' }
        'Premium_AzureFrontDoor' { 'Premium' }
        default { '' }
    }
    if (-not $edition)
    {
        return @(New-CostLine -Resource $Resource -Basis 'not priced' -Note "No pricing rule for Microsoft.Cdn/profiles SKU '$sku' (classic CDN)." )
    }
    # Front Door prices by zone, not region; the base fee is the same in every commercial zone.
    return @(
        New-CostLine -Resource $Resource -Basis fixed -Meter "$edition Base Fees" -Unit '1/Month' -Quantity 1 `
            -Filter "armRegionName eq 'Zone 1' and priceType eq 'Consumption' and serviceName eq 'Azure Front Door Service' and productName eq 'Azure Front Door' and meterName eq '$edition Base Fees'" `
            -Note 'Base fee only; requests and data transfer are zone-priced and not included.'
    )
}

# --- Application Gateway -------------------------------------------------------------------

function Resolve-ApplicationGateway
{
    param([Parameter(Mandatory)][pscustomobject]$Resource)

    $region = Get-ResourceRegion -Resource $Resource
    [string]$sku = Get-ResourceValue -Resource $Resource -Path 'properties.sku.name'
    $product = switch ($sku)
    {
        'Standard_v2' { 'Application Gateway Standard v2' }
        'WAF_v2' { 'Application Gateway WAF v2' }
        default { '' }
    }
    if (-not $product)
    {
        return @(New-CostLine -Resource $Resource -Basis 'not priced' -Note "No pricing rule for Application Gateway SKU '$sku'.")
    }
    $capacity = Get-ResourceValue -Resource $Resource -Path 'properties.sku.capacity'
    if (-not $capacity)
    {
        $capacity = Get-ResourceValue -Resource $Resource -Path 'properties.autoscaleConfiguration.minCapacity'
    }
    [int]$units = if ($capacity) { [int]$capacity } else { 0 }
    $base = Get-ConsumptionFilter -Region $region -Clause "serviceName eq 'Application Gateway' and productName eq '$product'"
    return @(
        New-CostLine -Resource $Resource -Basis fixed -Meter 'Standard Fixed Cost' -Unit '1/Hour' `
            -Filter "$base and meterName eq 'Standard Fixed Cost'" -Quantity $script:HoursPerMonth
        New-CostLine -Resource $Resource -Basis fixed -Meter 'Standard Capacity Units' -Unit '1/Hour' `
            -Filter "$base and meterName eq 'Standard Capacity Units'" -Quantity ($script:HoursPerMonth * $units) `
            -Note "$units capacity unit(s) from the fixed or minimum capacity; autoscale above it costs more."
    )
}

# --- Cosmos DB -----------------------------------------------------------------------------

function Resolve-CosmosAccount
{
    param([Parameter(Mandatory)][pscustomobject]$Resource)

    $region = Get-ResourceRegion -Resource $Resource
    $serverless = @(Get-ResourceValue -Resource $Resource -Path 'properties.capabilities') |
        Where-Object { $_ -and [string](Get-ResourceValue -Resource $_ -Path 'name') -eq 'EnableServerless' }
    $base = "serviceName eq 'Azure Cosmos DB'"
    $lines = @(
        New-CostLine -Resource $Resource -Basis usage -Meter 'Data Stored' -Unit '1 GB/Month' `
            -Filter (Get-ConsumptionFilter -Region $region -Clause "$base and productName eq 'Azure Cosmos DB' and skuName eq 'RUs' and meterName eq 'Data Stored'") `
            -AssumptionKey 'storageGB' -AssumptionText 'data and index storage in GB' -Suggested 10
    )
    if ($serverless)
    {
        $lines += New-CostLine -Resource $Resource -Basis usage -Meter '1M RUs' -Unit '1M' `
            -Filter (Get-ConsumptionFilter -Region $region -Clause "$base and productName eq 'Azure Cosmos DB serverless' and meterName eq '1M RUs'") `
            -AssumptionKey 'requestUnitsMillions' -AssumptionText 'request units consumed per month, in millions' -Suggested 100
    }
    return $lines
}

function Resolve-CosmosThroughput
{
    param([Parameter(Mandatory)][pscustomobject]$Resource)

    $region = Get-ResourceRegion -Resource $Resource
    $base = "serviceName eq 'Azure Cosmos DB'"
    $manual = Get-ResourceValue -Resource $Resource -Path 'properties.options.throughput'
    $autoscale = Get-ResourceValue -Resource $Resource -Path 'properties.options.autoscaleSettings.maxThroughput'
    if ($autoscale)
    {
        return @(
            New-CostLine -Resource $Resource -Basis fixed -Meter 'Autoscale 100 RU/s' -Unit '1/Hour' `
                -Filter (Get-ConsumptionFilter -Region $region -Clause "$base and productName eq 'Azure Cosmos DB autoscale' and meterName eq 'AP1 100 RUs'") `
                -Quantity ($script:HoursPerMonth * [double]$autoscale / 100) `
                -Note "Upper bound: autoscale max $autoscale RU/s all month, single region."
        )
    }
    if ($manual)
    {
        return @(
            New-CostLine -Resource $Resource -Basis fixed -Meter '100 RU/s' -Unit '1/Hour' `
                -Filter (Get-ConsumptionFilter -Region $region -Clause "$base and productName eq 'Azure Cosmos DB' and skuName eq 'RUs' and meterName eq '100 RU/s'") `
                -Quantity ($script:HoursPerMonth * [double]$manual / 100) -Note "$manual RU/s provisioned, single region."
        )
    }
    return @(New-CostLine -Resource $Resource -Basis free -Note 'No throughput of its own: it shares the database throughput or the account is serverless.')
}

# --- AKS -----------------------------------------------------------------------------------

function Resolve-ManagedCluster
{
    param([Parameter(Mandatory)][pscustomobject]$Resource)

    $region = Get-ResourceRegion -Resource $Resource
    [string]$tier = Get-ResourceValue -Resource $Resource -Path 'sku.tier'
    $lines = @()
    if ($tier -ieq 'Standard' -or $tier -ieq 'Premium')
    {
        $lines += New-CostLine -Resource $Resource -Basis fixed -Meter 'Standard Uptime SLA' -Unit '1 Hour' `
            -Filter (Get-ConsumptionFilter -Region $region -Clause "serviceName eq 'Azure Kubernetes Service' and productName eq 'Azure Kubernetes Service' and meterName eq 'Standard Uptime SLA'") `
            -Quantity $script:HoursPerMonth -Note $(if ($tier -ieq 'Premium') { 'Premium tier: long-term support is not included.' } else { '' })
    }
    else
    {
        $lines += New-CostLine -Resource $Resource -Basis free -Note 'Free tier control plane.'
    }
    foreach ($pool in @(Get-ResourceValue -Resource $Resource -Path 'properties.agentPoolProfiles'))
    {
        if (-not $pool)
        {
            continue
        }
        [string]$vmSize = Get-ResourceValue -Resource $pool -Path 'vmSize'
        $count = Get-ResourceValue -Resource $pool -Path 'count'
        if (-not $count)
        {
            $count = Get-ResourceValue -Resource $pool -Path 'minCount'
        }
        [int]$nodes = if ($count) { [int]$count } else { 1 }
        [bool]$windows = [string](Get-ResourceValue -Resource $pool -Path 'osType') -ieq 'Windows'
        $lines += New-VirtualMachineComputeLine -Resource $Resource -VmSize $vmSize -Windows $windows -Count $nodes `
            -Note "Node pool '$(Get-ResourceValue -Resource $pool -Path 'name')'; OS disks are not included."
    }
    return $lines
}

# Type -> resolver. Get-CostLine dispatches on this; a type in neither table is 'not priced'.
$script:CostResolvers = @{
    'Microsoft.Web/serverfarms' = ${function:Resolve-AppServicePlan}
    'Microsoft.Storage/storageAccounts' = ${function:Resolve-StorageAccount}
    'Microsoft.KeyVault/vaults' = ${function:Resolve-KeyVault}
    'Microsoft.OperationalInsights/workspaces' = ${function:Resolve-LogAnalyticsWorkspace}
    'Microsoft.App/containerApps' = ${function:Resolve-ContainerApp}
    'Microsoft.App/managedEnvironments' = ${function:Resolve-ContainerAppsEnvironment}
    'Microsoft.ServiceBus/namespaces' = ${function:Resolve-ServiceBusNamespace}
    'Microsoft.Network/publicIPAddresses' = ${function:Resolve-PublicIpAddress}
    'Microsoft.Network/privateEndpoints' = ${function:Resolve-PrivateEndpoint}
    'Microsoft.Compute/virtualMachines' = ${function:Resolve-VirtualMachine}
    'Microsoft.Compute/disks' = ${function:Resolve-ManagedDisk}
    'Microsoft.Sql/servers/databases' = ${function:Resolve-SqlDatabase}
    'Microsoft.Cdn/profiles' = ${function:Resolve-FrontDoorProfile}
    'Microsoft.Network/applicationGateways' = ${function:Resolve-ApplicationGateway}
    'Microsoft.DocumentDB/databaseAccounts' = ${function:Resolve-CosmosAccount}
    'Microsoft.DocumentDB/databaseAccounts/sqlDatabases' = ${function:Resolve-CosmosThroughput}
    'Microsoft.DocumentDB/databaseAccounts/sqlDatabases/containers' = ${function:Resolve-CosmosThroughput}
    'Microsoft.ContainerService/managedClusters' = ${function:Resolve-ManagedCluster}
}

function Get-CostLine
{
    [OutputType([pscustomobject[]])]
    param([Parameter(Mandatory)][pscustomobject]$Resource)

    [string]$type = $Resource.type
    $resolver = $script:CostResolvers.Keys | Where-Object { $_ -ieq $type } | Select-Object -First 1
    if ($resolver)
    {
        if (-not (Get-ResourceRegion -Resource $Resource))
        {
            return @(New-CostLine -Resource $Resource -Basis 'not priced' -Note 'No location in the snapshot, so no regional price applies.')
        }
        return @(& $script:CostResolvers[$resolver] -Resource $Resource)
    }
    $free = $script:FreeResourceTypes.Keys | Where-Object { $_ -ieq $type } | Select-Object -First 1
    if ($free)
    {
        return @(New-CostLine -Resource $Resource -Basis free -Note $script:FreeResourceTypes[$free])
    }
    return @(New-CostLine -Resource $Resource -Basis 'not priced' -Note "No pricing rule for $type.")
}
