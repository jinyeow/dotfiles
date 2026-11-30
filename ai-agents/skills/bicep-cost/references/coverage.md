# Priced resource types

What `scripts/Get-BicepCost.ps1` prices for each resource type, from which Retail Prices meter,
and what it leaves out. Every query filters on `priceType eq 'Consumption'` (pay as you go) and
the resource's region, except where noted. A month is 730 hours.

| Resource type | Priced as | Basis | Left out |
|---|---|---|---|
| `Microsoft.Web/serverfarms` (B, S, P v2/v3/v4, I v2) | Plan instance hours: product by family, `- Linux` when `reserved` or `kind: linux`; SKU matched with spaces removed | fixed: 730 x `sku.capacity` | Autoscale above the set capacity |
| `Microsoft.Web/serverfarms` EP1-EP3 | Functions Premium vCPU and memory hours (EP1 1 vCPU / 3.5 GiB, EP2 2 / 7, EP3 4 / 14) | fixed: always-ready instances | Burst instances |
| `Microsoft.Web/serverfarms` Y1, FC1 | Functions executions (per 10) and GB-seconds, free grant from the price tiers | usage: `executions`, `gbSeconds` | Flex always-ready meters |
| `Microsoft.Storage/storageAccounts` | Blob data stored, by access tier and redundancy (Premium: Premium Block Blob) | usage: `dataGB` | Operations, egress, Files, page blobs |
| `Microsoft.KeyVault/vaults` | Operations per 10K | usage: `operations` | HSM keys, renewals, rotation |
| `Microsoft.OperationalInsights/workspaces` | Analytics Logs ingestion, free allowance from the price tiers | usage: `ingestionGB` | Retention beyond the free period, Basic/Auxiliary logs |
| `Microsoft.Insights/components` | Free: workspace-based ingestion is billed by the workspace | free | Classic (non-workspace) components |
| `Microsoft.App/containerApps` (Consumption) | Active vCPU-seconds and GiB-seconds (containers' cpu and memory x min replicas), requests | usage: `activeHours`, `requestsMillions` | The per-subscription free grant, idle rates |
| `Microsoft.App/managedEnvironments` | Consumption only: free. With dedicated profiles: Dedicated Plan Management hours | free / fixed | Dedicated profile compute |
| `Microsoft.ServiceBus/namespaces` | Basic: operations. Standard: base unit hours plus operations. Premium: messaging unit hours | fixed + usage: `operationsMillions` | Brokered connections |
| `Microsoft.Network/publicIPAddresses` | Static or dynamic IPv4 hours by SKU and tier | fixed | IPv6 |
| `Microsoft.Network/privateEndpoints` | Endpoint hours (region `Global`) | fixed | Data processed |
| `Microsoft.Compute/virtualMachines` | VM hours by `vmSize`, Windows or Linux from `osType` or the image; Spot and Low Priority excluded; plus the OS disk tier | fixed | Licences beyond Windows (SQL, RHEL), extra disks unless declared |
| `Microsoft.Compute/disks` | Disk tier from size: smallest P/E/S tier that holds `diskSizeGB` | fixed: 1 per month | Transactions; a disk without `diskSizeGB` |
| `Microsoft.Sql/servers/databases` | vCore GP/BC compute hours, serverless at max vCores (upper bound), DTU per day; vCore storage | fixed + usage: `storageGB` | Backup storage, zone redundancy, elastic pools |
| `Microsoft.Cdn/profiles` (Front Door Standard/Premium) | Base fee per month (price zone `Zone 1`; the same in every commercial zone) | fixed | Requests, data transfer, rules, WAF policy |
| `Microsoft.Network/applicationGateways` (Standard_v2, WAF_v2) | Fixed hours plus capacity units at the fixed or minimum capacity | fixed | Autoscale above the minimum |
| `Microsoft.DocumentDB/databaseAccounts` | Data stored; serverless accounts also request units | usage: `storageGB`, `requestUnitsMillions` | Backup, analytical store |
| `.../sqlDatabases`, `.../containers` | Provisioned throughput per 100 RU/s; autoscale at its maximum (upper bound) | fixed | Extra regions, multi-region writes |
| `Microsoft.ContainerService/managedClusters` | Standard or Premium tier control plane hours; each node pool as VMs | fixed | Node OS disks, LTS for Premium |

Types that cost nothing on their own (resource groups, VNets, subnets, NSGs, route tables, role
assignments, managed identities, diagnostic settings, sites on a plan, logical SQL servers) are
listed as `free`. Any other type is listed as `not priced`, so the total shows it is incomplete.
