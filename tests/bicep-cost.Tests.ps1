#Requires -Version 7
# Tests for ai-agents/skills/bicep-cost/scripts: the pricing rules, the cost arithmetic and the
# script end to end. The Retail Prices API is mocked, so no test needs the network or Bicep.

BeforeAll {
    . (Join-Path $PSScriptRoot 'TestSafety.ps1')
    $script:ScriptDir = Join-Path (Split-Path $PSScriptRoot -Parent) 'ai-agents/skills/bicep-cost/scripts'
    $script:GetBicepCost = Join-Path $script:ScriptDir 'Get-BicepCost.ps1'
    . (Join-Path $script:ScriptDir 'RetailPrices.ps1')
    . (Join-Path $script:ScriptDir 'BicepCostRules.ps1')

    function script:ConvertTo-Resource ([string]$Json)
    {
        return $Json | ConvertFrom-Json
    }

    function script:New-PriceRow ([double]$Price, [string]$Unit, [double]$TierMin = 0, [string]$SkuName = 'x', [string]$Product = 'p', [string]$Meter = 'm')
    {
        return [pscustomobject]@{ unitPrice = $Price; unitOfMeasure = $Unit; tierMinimumUnits = $TierMin; skuName = $SkuName; productName = $Product; meterName = $Meter }
    }
}

Describe 'Measure-CostLine' {
    BeforeAll {
        $script:Resource = ConvertTo-Resource '{ "type": "T", "name": "r", "location": "australiaeast" }'
    }

    It 'multiplies a single price by the quantity' {
        $line = New-CostLine -Resource $script:Resource -Basis fixed -Unit '1 Hour' -Filter 'f' -Quantity 730
        $priced = Measure-CostLine -Line $line -Rows @(New-PriceRow 0.184 '1 Hour') -Quantity 730
        $priced.Monthly | Should -Be 134.32
        $priced.UnitPrice | Should -Be 0.184
    }

    It 'adds up each tier band, so a free allowance costs nothing' {
        $line = New-CostLine -Resource $script:Resource -Basis usage -Unit '1 GB' -Filter 'f' -Tiered
        $rows = @((New-PriceRow 0 '1 GB' 0), (New-PriceRow 3.34 '1 GB' 5))
        (Measure-CostLine -Line $line -Rows $rows -Quantity 10).Monthly | Should -Be 16.7
        (Measure-CostLine -Line $line -Rows $rows -Quantity 4).Monthly | Should -Be 0
    }

    It 'ignores rows in another unit, such as the monthly duplicate of an hourly meter' {
        $line = New-CostLine -Resource $script:Resource -Basis fixed -Unit '1/Hour' -Filter 'f' -Quantity 730
        $rows = @((New-PriceRow 0.013441 '1/Hour'), (New-PriceRow 10 '1/Month'))
        (Measure-CostLine -Line $line -Rows $rows -Quantity 730).Monthly | Should -Be 9.81
    }

    It 'matches the SKU with spaces removed (P1 v3 is P1v3)' {
        $line = New-CostLine -Resource $script:Resource -Basis fixed -Unit '1 Hour' -Filter 'f' -SkuMatch 'P1v3' -Quantity 730
        $rows = @((New-PriceRow 0.184 '1 Hour' -SkuName 'P1 v3'), (New-PriceRow 0.368 '1 Hour' -SkuName 'P2 v3'))
        (Measure-CostLine -Line $line -Rows $rows -Quantity 730).UnitPrice | Should -Be 0.184
    }

    It 'treats duplicate rows with the same price as one price' {
        $line = New-CostLine -Resource $script:Resource -Basis fixed -Unit '1 Hour' -Filter 'f' -Quantity 730
        $rows = @((New-PriceRow 0.362276 '1 Hour'), (New-PriceRow 0.362276 '1 Hour'))
        (Measure-CostLine -Line $line -Rows $rows -Quantity 730).Basis | Should -Be 'fixed'
    }

    It 'reports several different prices as ambiguous and chooses none' {
        $line = New-CostLine -Resource $script:Resource -Basis fixed -Unit '1 Hour' -Filter 'f' -Quantity 730
        $rows = @((New-PriceRow 0.12 '1 Hour' -Product 'Linux'), (New-PriceRow 0.212 '1 Hour' -Product 'Windows'))
        $priced = Measure-CostLine -Line $line -Rows $rows -Quantity 730
        $priced.Basis | Should -Be 'ambiguous'
        $priced.Monthly | Should -BeNullOrEmpty
        $priced.Note | Should -Match 'Linux.*0\.12.*Windows.*0\.212'
    }

    It 'reports a line with no matching price as not priced, with the filter' {
        $line = New-CostLine -Resource $script:Resource -Basis fixed -Unit '1 Hour' -Filter 'the-filter' -Quantity 730
        $priced = Measure-CostLine -Line $line -Rows @() -Quantity 730
        $priced.Basis | Should -Be 'not priced'
        $priced.Note | Should -Match 'the-filter'
    }

    It 'gives the unit price but no monthly cost when the quantity is unknown' {
        $line = New-CostLine -Resource $script:Resource -Basis usage -Unit '1 GB/Month' -Filter 'f'
        $priced = Measure-CostLine -Line $line -Rows @(New-PriceRow 0.02 '1 GB/Month') -Quantity $null
        $priced.UnitPrice | Should -Be 0.02
        $priced.Monthly | Should -BeNullOrEmpty
    }
}

Describe 'pricing rules' {
    It 'prices a Linux App Service plan per instance hour from the Linux product' {
        $line = Get-CostLine -Resource (ConvertTo-Resource '{ "type": "Microsoft.Web/serverfarms", "name": "p", "location": "Australia East", "kind": "linux", "sku": { "name": "P1v3", "capacity": 2 }, "properties": { "reserved": true } }')
        $line.Filter | Should -Match "armRegionName eq 'australiaeast' and priceType eq 'Consumption'"
        $line.Filter | Should -Match "productName eq 'Azure App Service Premium v3 Plan - Linux'"
        $line.SkuMatch | Should -Be 'P1v3'
        $line.Quantity | Should -Be 1460
    }

    It 'prices a Windows Standard plan from the Windows product' {
        $line = Get-CostLine -Resource (ConvertTo-Resource '{ "type": "Microsoft.Web/serverfarms", "name": "p", "location": "australiaeast", "sku": { "name": "S1" } }')
        $line.Filter | Should -Match "productName eq 'Azure App Service Standard Plan'"
        $line.Quantity | Should -Be 730
    }

    It 'prices an Elastic Premium plan by its vCPU and memory' {
        $lines = @(Get-CostLine -Resource (ConvertTo-Resource '{ "type": "Microsoft.Web/serverfarms", "name": "p", "location": "australiaeast", "sku": { "name": "EP2" } }'))
        $lines.Meter | Should -Be @('Premium vCPU Duration', 'Premium Memory Duration')
        $lines.Quantity | Should -Be @(1460, 5110)
    }

    It 'turns Consumption plan executions into the 10-execution meter unit' {
        $lines = @(Get-CostLine -Resource (ConvertTo-Resource '{ "type": "Microsoft.Web/serverfarms", "name": "p", "location": "australiaeast", "sku": { "name": "Y1" } }'))
        $lines[0].Unit | Should -Be '10'
        $lines[0].Multiplier | Should -Be 0.1
        $lines[0].Tiered | Should -BeTrue
    }

    It 'maps storage redundancy and access tier to the API SKU: <Sku> <Tier>' -TestCases @(
        @{ Sku = 'Standard_LRS'; Tier = $null; Expected = 'Hot LRS' }
        @{ Sku = 'Standard_RAGRS'; Tier = 'Cool'; Expected = 'Cool RA-GRS' }
        @{ Sku = 'Premium_LRS'; Tier = $null; Expected = 'Premium LRS' }
    ) {
        param($Sku, $Tier, $Expected)
        $properties = if ($Tier) { ", ""properties"": { ""accessTier"": ""$Tier"" }" } else { '' }
        $line = Get-CostLine -Resource (ConvertTo-Resource "{ ""type"": ""Microsoft.Storage/storageAccounts"", ""name"": ""s"", ""location"": ""australiaeast"", ""sku"": { ""name"": ""$Sku"" }$properties }")
        $line.Filter | Should -Match "skuName eq '$Expected' and meterName eq '$Expected Data Stored'"
        $line.Basis | Should -Be 'usage'
    }

    It 'picks the smallest disk tier that holds the size: <Size> GB <Sku>' -TestCases @(
        @{ Sku = 'Premium_LRS'; Size = 128; Expected = 'P10 LRS' }
        @{ Sku = 'Premium_LRS'; Size = 129; Expected = 'P15 LRS' }
        @{ Sku = 'StandardSSD_LRS'; Size = 200; Expected = 'E15 LRS' }
        @{ Sku = 'Standard_LRS'; Size = 4; Expected = 'S1 LRS' }
    ) {
        param($Sku, $Size, $Expected)
        $line = Get-CostLine -Resource (ConvertTo-Resource "{ ""type"": ""Microsoft.Compute/disks"", ""name"": ""d"", ""location"": ""australiaeast"", ""sku"": { ""name"": ""$Sku"" }, ""properties"": { ""diskSizeGB"": $Size } }")
        $line.Filter | Should -Match "skuName eq '$Expected' and meterName eq '$Expected Disk'"
        $line.Unit | Should -Be '1/Month'
    }

    It 'does not guess a disk size that the template leaves to the image' {
        $line = Get-CostLine -Resource (ConvertTo-Resource '{ "type": "Microsoft.Compute/disks", "name": "d", "location": "australiaeast", "sku": { "name": "Premium_LRS" }, "properties": {} }')
        $line.Basis | Should -Be 'not priced'
    }

    It 'prices a Windows VM from the Windows rows and excludes Spot and Low Priority' {
        $lines = @(Get-CostLine -Resource (ConvertTo-Resource '{ "type": "Microsoft.Compute/virtualMachines", "name": "v", "location": "australiaeast", "properties": { "hardwareProfile": { "vmSize": "Standard_D2s_v5" }, "storageProfile": { "imageReference": { "publisher": "MicrosoftWindowsServer", "offer": "WindowsServer" }, "osDisk": { "diskSizeGB": 127, "managedDisk": { "storageAccountType": "Premium_LRS" } } } } }'))
        $lines[0].Filter | Should -Match "armSkuName eq 'Standard_D2s_v5' and contains\(productName,'Windows'\) eq true"
        $lines[0].Filter | Should -Match "contains\(skuName,'Spot'\) eq false and contains\(skuName,'Low Priority'\) eq false"
        $lines[1].Meter | Should -Be 'P10 LRS Disk'
    }

    It 'maps SQL Database SKUs: <Sku>' -TestCases @(
        @{ Sku = 'GP_Gen5_2'; Tier = ''; Product = 'SQL Database Single/Elastic Pool General Purpose - Compute Gen5'; Unit = '1 Hour'; Quantity = 730 }
        @{ Sku = 'BC_Gen5_4'; Tier = ''; Product = 'SQL Database Single/Elastic Pool Business Critical - Compute Gen5'; Unit = '1 Hour'; Quantity = 730 }
        @{ Sku = 'GP_S_Gen5_2'; Tier = ''; Product = 'SQL Database General Purpose - Serverless - Compute Gen5'; Unit = '1 Hour'; Quantity = 1460 }
        @{ Sku = 'S0'; Tier = 'Standard'; Product = 'SQL Database Single Standard'; Unit = '1/Day'; Quantity = (730 / 24) }
        @{ Sku = 'Basic'; Tier = 'Basic'; Product = 'SQL Database Single Basic'; Unit = '1/Day'; Quantity = (730 / 24) }
    ) {
        param($Sku, $Tier, $Product, $Unit, $Quantity)
        $line = @(Get-CostLine -Resource (ConvertTo-Resource "{ ""type"": ""Microsoft.Sql/servers/databases"", ""name"": ""s/d"", ""location"": ""australiaeast"", ""sku"": { ""name"": ""$Sku"", ""tier"": ""$Tier"" } }"))[0]
        $line.Filter | Should -Match ([regex]::Escape("productName eq '$Product'"))
        $line.Unit | Should -Be $Unit
        $line.Quantity | Should -Be $Quantity
    }

    It 'prices the Front Door base fee by zone, not region' {
        $line = Get-CostLine -Resource (ConvertTo-Resource '{ "type": "Microsoft.Cdn/profiles", "name": "f", "location": "global", "sku": { "name": "Premium_AzureFrontDoor" } }')
        $line.Filter | Should -Match "armRegionName eq 'Zone 1'"
        $line.Filter | Should -Match "meterName eq 'Premium Base Fees'"
    }

    It 'prices private endpoints under the Global region' {
        $line = Get-CostLine -Resource (ConvertTo-Resource '{ "type": "Microsoft.Network/privateEndpoints", "name": "pe", "location": "australiaeast" }')
        $line.Filter | Should -Match "armRegionName eq 'Global'"
    }

    It 'prices Application Gateway capacity units from the minimum capacity' {
        $lines = @(Get-CostLine -Resource (ConvertTo-Resource '{ "type": "Microsoft.Network/applicationGateways", "name": "a", "location": "australiaeast", "properties": { "sku": { "name": "WAF_v2" }, "autoscaleConfiguration": { "minCapacity": 3 } } }'))
        $lines[1].Quantity | Should -Be (730 * 3)
    }

    It 'prices Cosmos DB throughput per 100 RU/s: <Name>' -TestCases @(
        @{ Name = 'manual'; Options = '{ "throughput": 400 }'; Meter = '100 RU/s'; Quantity = 2920 }
        @{ Name = 'autoscale'; Options = '{ "autoscaleSettings": { "maxThroughput": 1000 } }'; Meter = 'Autoscale 100 RU/s'; Quantity = 7300 }
    ) {
        param($Name, $Options, $Meter, $Quantity)
        $line = Get-CostLine -Resource (ConvertTo-Resource "{ ""type"": ""Microsoft.DocumentDB/databaseAccounts/sqlDatabases"", ""name"": ""c/db"", ""location"": ""australiaeast"", ""properties"": { ""options"": $Options } }")
        $line.Meter | Should -Be $Meter
        $line.Quantity | Should -Be $Quantity
    }

    It 'prices an AKS Standard tier control plane and each node pool' {
        $lines = @(Get-CostLine -Resource (ConvertTo-Resource '{ "type": "Microsoft.ContainerService/managedClusters", "name": "k", "location": "australiaeast", "sku": { "tier": "Standard" }, "properties": { "agentPoolProfiles": [ { "name": "sys", "vmSize": "Standard_D2s_v5", "count": 3 } ] } }'))
        $lines.Meter | Should -Be @('Standard Uptime SLA', 'Standard_D2s_v5 Linux')
        $lines[1].Quantity | Should -Be 2190
    }

    It 'lists a known free type as free and an unknown type as not priced' {
        (Get-CostLine -Resource (ConvertTo-Resource '{ "type": "Microsoft.Network/virtualNetworks", "name": "v", "location": "australiaeast" }')).Basis | Should -Be 'free'
        (Get-CostLine -Resource (ConvertTo-Resource '{ "type": "Microsoft.Example/widgets", "name": "w", "location": "australiaeast" }')).Basis | Should -Be 'not priced'
    }

    It 'does not price a resource that has no location' {
        (Get-CostLine -Resource (ConvertTo-Resource '{ "type": "Microsoft.Network/publicIPAddresses", "name": "p", "sku": { "name": "Standard" } }')).Basis | Should -Be 'not priced'
    }
}

Describe 'Get-BicepCost.ps1' {
    BeforeAll {
        $script:Snapshot = Join-Path $TestDrive 'main.snapshot.json'
        @'
{
  "predictedResources": [
    { "type": "Microsoft.Web/serverfarms", "name": "plan", "location": "australiaeast", "kind": "linux", "sku": { "name": "P1v3", "capacity": 1 }, "properties": { "reserved": true } },
    { "type": "Microsoft.OperationalInsights/workspaces", "name": "law", "location": "australiaeast", "properties": { "sku": { "name": "PerGB2018" } } },
    { "type": "Microsoft.DocumentDB/databaseAccounts", "name": "cosmos", "location": "australiaeast", "properties": {} },
    { "type": "Microsoft.DocumentDB/databaseAccounts/sqlDatabases", "name": "cosmos/app", "properties": { "options": { "throughput": 400 } } },
    { "type": "Microsoft.Network/virtualNetworks", "name": "vnet", "location": "australiaeast" }
  ],
  "diagnostics": [],
  "outputs": {}
}
'@ | Set-Content -LiteralPath $script:Snapshot

        # Price rows keyed by a fragment of the filter each line sends. Global: the mock body runs
        # in the called script's scope, which cannot see this file's script scope.
        $global:BicepCostTestPrices = @{
            "productName eq 'Azure App Service Premium v3 Plan - Linux'" = @(New-PriceRow 0.184 '1 Hour' -SkuName 'P1 v3')
            "meterName eq 'Analytics Logs Data Ingestion'" = @((New-PriceRow 0 '1 GB' 0), (New-PriceRow 3.34 '1 GB' 5))
            "meterName eq 'Data Stored'" = @(New-PriceRow 0.2875 '1 GB/Month')
            "meterName eq '100 RU/s'" = @(New-PriceRow 0.0092 '1/Hour')
        }
    }

    BeforeEach {
        Mock Start-Sleep {}
        Mock Invoke-RestMethod {
            $filter = [uri]::UnescapeDataString(($Uri -split '\$filter=')[1])
            $key = $global:BicepCostTestPrices.Keys | Where-Object { $filter.Contains($_) } | Select-Object -First 1
            [pscustomobject]@{ Items = if ($key) { $global:BicepCostTestPrices[$key] } else { @() }; NextPageLink = $null }
        }
    }

    AfterAll {
        Remove-Variable -Name BicepCostTestPrices -Scope Global -ErrorAction SilentlyContinue
    }

    It 'prices fixed lines, lists the missing assumptions and leaves the estimate incomplete' {
        $estimate = & $script:GetBicepCost -SnapshotFile $script:Snapshot
        ($estimate.Lines | Where-Object Resource -EQ 'plan').Monthly | Should -Be 134.32
        $estimate.Complete | Should -BeFalse
        @($estimate.MissingAssumptions | ForEach-Object { "$($_.Resource).$($_.Key)" }) | Should -Be @('law.ingestionGB', 'cosmos.storageGB')
        $estimate.Total | Should -Be (134.32 + 26.86)
    }

    It 'uses the assumptions file and completes the estimate' {
        $assumptions = Join-Path $TestDrive 'assumptions.json'
        '{ "law": { "ingestionGB": 10 }, "cosmos": { "storageGB": 20 } }' | Set-Content -LiteralPath $assumptions
        $estimate = & $script:GetBicepCost -SnapshotFile $script:Snapshot -AssumptionsFile $assumptions
        $estimate.Complete | Should -BeTrue
        ($estimate.Lines | Where-Object Resource -EQ 'law').Monthly | Should -Be 16.7
        ($estimate.Lines | Where-Object Resource -EQ 'cosmos').Monthly | Should -Be 5.75
        $estimate.Total | Should -Be (134.32 + 16.7 + 5.75 + 26.86)
    }

    It 'gives a child resource its parent''s location' {
        $estimate = & $script:GetBicepCost -SnapshotFile $script:Snapshot
        ($estimate.Lines | Where-Object Resource -EQ 'cosmos/app').Region | Should -Be 'australiaeast'
    }

    It 'queries each distinct filter once' {
        $null = & $script:GetBicepCost -SnapshotFile $script:Snapshot
        Should -Invoke Invoke-RestMethod -Times 4 -Exactly
    }

    It 'rejects a file that is not a bicep snapshot' {
        $bad = Join-Path $TestDrive 'bad.json'
        '{ "resources": [] }' | Set-Content -LiteralPath $bad
        { & $script:GetBicepCost -SnapshotFile $bad } | Should -Throw '*Not a bicep snapshot*'
    }

    It 'rejects a missing snapshot file' {
        { & $script:GetBicepCost -SnapshotFile (Join-Path $TestDrive 'nope.json') } | Should -Throw '*Snapshot file not found*'
    }
}

Describe 'Get-RetailPriceRow' {
    BeforeEach {
        Mock Start-Sleep {}
    }

    It 'follows NextPageLink until the last page' {
        $script:Page = 0
        Mock Invoke-RestMethod {
            $script:Page++
            if ($script:Page -eq 1)
            {
                [pscustomobject]@{ Items = @(New-PriceRow 1 'u'); NextPageLink = 'https://prices.azure.com/next' }
            }
            else
            {
                [pscustomobject]@{ Items = @(New-PriceRow 2 'u'); NextPageLink = $null }
            }
        }
        $rows = Get-RetailPriceRow -Filter "serviceName eq 'X'" -Currency USD
        $rows.unitPrice | Should -Be @(1, 2)
    }

    It 'retries a failed request with a warning, then throws the last error' {
        Mock Invoke-RestMethod { throw 'HTTP 429' }
        { Get-RetailPriceRow -Filter "serviceName eq 'X'" -Currency USD -MaxAttempts 3 -WarningAction SilentlyContinue } | Should -Throw '*HTTP 429*'
        Should -Invoke Invoke-RestMethod -Times 3 -Exactly
    }

    It 'sends the currency and the encoded filter' {
        Mock Invoke-RestMethod { [pscustomobject]@{ Items = @(); NextPageLink = $null } }
        $null = Get-RetailPriceRow -Filter "serviceName eq 'Key Vault'" -Currency AUD
        Should -Invoke Invoke-RestMethod -Times 1 -Exactly -ParameterFilter {
            # [uri] turns back into a decoded string, so compare the text that was sent.
            $sent = ([uri]$Uri).OriginalString
            $sent -match "currencyCode='AUD'" -and $sent -match ([regex]::Escape('serviceName%20eq%20%27Key%20Vault%27'))
        }
    }
}

Describe 'Compare-BicepCost.ps1' {
    BeforeAll {
        $script:CompareBicepCost = Join-Path $script:ScriptDir 'Compare-BicepCost.ps1'
        $script:BaseSnapshot = Join-Path $TestDrive 'base.snapshot.json'
        $script:HeadSnapshot = Join-Path $TestDrive 'head.snapshot.json'
        # Base: a 1-instance P1v3 plan and a public IP. Head: the plan at 2 instances, the IP
        # removed, and a Log Analytics workspace added.
        '{ "predictedResources": [
            { "type": "Microsoft.Web/serverfarms", "name": "plan", "location": "australiaeast", "sku": { "name": "P1v3", "capacity": 1 }, "properties": { "reserved": true } },
            { "type": "Microsoft.Network/publicIPAddresses", "name": "pip", "location": "australiaeast", "sku": { "name": "Standard" } },
            { "type": "Microsoft.Network/virtualNetworks", "name": "vnet", "location": "australiaeast" } ] }' | Set-Content -LiteralPath $script:BaseSnapshot
        '{ "predictedResources": [
            { "type": "Microsoft.Web/serverfarms", "name": "plan", "location": "australiaeast", "sku": { "name": "P1v3", "capacity": 2 }, "properties": { "reserved": true } },
            { "type": "Microsoft.OperationalInsights/workspaces", "name": "law", "location": "australiaeast" },
            { "type": "Microsoft.Network/virtualNetworks", "name": "vnet", "location": "australiaeast" } ] }' | Set-Content -LiteralPath $script:HeadSnapshot

        $global:BicepCostTestPrices = @{
            "productName eq 'Azure App Service Premium v3 Plan - Linux'" = @(New-PriceRow 0.184 '1 Hour' -SkuName 'P1 v3')
            "meterName eq 'Standard IPv4 Static Public IP'" = @(New-PriceRow 0.005 '1 Hour')
            "meterName eq 'Analytics Logs Data Ingestion'" = @((New-PriceRow 0 '1 GB' 0), (New-PriceRow 3.34 '1 GB' 5))
        }
    }

    BeforeEach {
        Mock Start-Sleep {}
        Mock Invoke-RestMethod {
            $filter = [uri]::UnescapeDataString(($Uri -split '\$filter=')[1])
            $key = $global:BicepCostTestPrices.Keys | Where-Object { $filter.Contains($_) } | Select-Object -First 1
            [pscustomobject]@{ Items = if ($key) { $global:BicepCostTestPrices[$key] } else { @() }; NextPageLink = $null }
        }
    }

    AfterAll {
        Remove-Variable -Name BicepCostTestPrices -Scope Global -ErrorAction SilentlyContinue
    }

    It 'reports each meter as added, removed, changed or unchanged, with the monthly change' {
        $assumptions = Join-Path $TestDrive 'diff-assumptions.json'
        '{ "law": { "ingestionGB": 10 } }' | Set-Content -LiteralPath $assumptions
        $diff = & $script:CompareBicepCost -BaseSnapshotFile $script:BaseSnapshot -HeadSnapshotFile $script:HeadSnapshot -AssumptionsFile $assumptions

        $plan = $diff.Changes | Where-Object Resource -EQ 'plan'
        $plan.Status | Should -Be 'changed'
        $plan.Before | Should -Be 134.32
        $plan.After | Should -Be 268.64
        $plan.Change | Should -Be 134.32

        ($diff.Changes | Where-Object Resource -EQ 'pip').Status | Should -Be 'removed'
        ($diff.Changes | Where-Object Resource -EQ 'pip').Change | Should -Be -3.65
        ($diff.Changes | Where-Object Resource -EQ 'law').Status | Should -Be 'added'
        ($diff.Changes | Where-Object Resource -EQ 'law').Change | Should -Be 16.7
        ($diff.Changes | Where-Object Resource -EQ 'vnet').Status | Should -Be 'unchanged'

        $diff.BaseTotal | Should -Be (134.32 + 3.65)
        $diff.HeadTotal | Should -Be (268.64 + 16.7)
        $diff.Change | Should -Be ([math]::Round(268.64 + 16.7 - 134.32 - 3.65, 2))
        $diff.Complete | Should -BeTrue
    }

    It 'is incomplete, and lists the missing assumptions, when a usage line has no quantity' {
        $diff = & $script:CompareBicepCost -BaseSnapshotFile $script:BaseSnapshot -HeadSnapshotFile $script:HeadSnapshot
        $diff.Complete | Should -BeFalse
        @($diff.MissingAssumptions | ForEach-Object { "$($_.Resource).$($_.Key)" }) | Should -Be @('law.ingestionGB')
        ($diff.Changes | Where-Object Resource -EQ 'law').Change | Should -BeNullOrEmpty
    }

    It 'reports a meter on both sides with an unknown cost as unknown, not changed' {
        $diff = & $script:CompareBicepCost -BaseSnapshotFile $script:HeadSnapshot -HeadSnapshotFile $script:HeadSnapshot
        $law = $diff.Changes | Where-Object Resource -EQ 'law'
        $law.Status | Should -Be 'unknown'
        $law.Change | Should -BeNullOrEmpty
    }
}
