# Base: same
#Requires -Version 7
<#
.SYNOPSIS
AC2: without pwsh, setup registers no hook that calls it.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)] [string] $Repo,
    [Parameter(Mandatory)] [string] $Out
)
$ErrorActionPreference = 'Stop'
$command = 'bash checks/run-setup.sh without | grep -c pwsh'
Push-Location -LiteralPath $Repo
try
{
    $printed = (& bash -c $command) -join "`n"
}
finally
{
    Pop-Location
}
"$command printed: $printed"
if ($printed -ceq '0')
{
    'PASS: setup registers no pwsh hook when pwsh is missing'
    exit 0
}
"FAIL: expected '0', got '$printed'"
exit 1
