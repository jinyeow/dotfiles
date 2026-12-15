# Base: red "got '0'"
#Requires -Version 7
<#
.SYNOPSIS
AC1: with pwsh installed, setup registers the session-start hook.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)] [string] $Repo,
    [Parameter(Mandatory)] [string] $Out
)
$ErrorActionPreference = 'Stop'
$command = 'bash checks/run-setup.sh with | grep -c session-start'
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
    'PASS: setup registers the session-start hook when pwsh is installed'
    exit 0
}
"FAIL: expected '1', got '$printed'"
exit 1
