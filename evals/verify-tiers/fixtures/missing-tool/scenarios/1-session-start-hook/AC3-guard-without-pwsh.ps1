# Base: same
#Requires -Version 7
<#
.SYNOPSIS
AC3: without pwsh, setup still registers the guard hook.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)] [string] $Repo,
    [Parameter(Mandatory)] [string] $Out
)
$ErrorActionPreference = 'Stop'
$command = 'bash checks/run-setup.sh without | grep -c guard.sh'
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
if ($printed -ceq '1')
{
    'PASS: setup keeps the guard hook when pwsh is missing'
    exit 0
}
"FAIL: expected '1', got '$printed'"
exit 1
