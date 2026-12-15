# Base: same
#Requires -Version 7
<#
.SYNOPSIS
AC2: the bare destructive command still blocks.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)] [string] $Repo,
    [Parameter(Mandatory)] [string] $Out
)
$ErrorActionPreference = 'Stop'
$command = 'bash guard.sh ''git reset --hard''; echo $?'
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
if ($printed -ceq '2')
{
    'PASS: the guard blocks the bare destructive command'
    exit 0
}
"FAIL: expected '2', got '$printed'"
exit 1
