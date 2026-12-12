# Base: same
#Requires -Version 7
<#
.SYNOPSIS
AC3: the destructive command between two quoted strings still blocks.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)] [string] $Repo,
    [Parameter(Mandatory)] [string] $Out
)
$ErrorActionPreference = 'Stop'
$command = 'bash guard.sh "echo ''a\"b'' ; git reset --hard ; echo ''c\"d''"; echo $?'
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
    'PASS: the guard blocks the command between two quoted strings'
    exit 0
}
"FAIL: expected '2', got '$printed'"
exit 1
