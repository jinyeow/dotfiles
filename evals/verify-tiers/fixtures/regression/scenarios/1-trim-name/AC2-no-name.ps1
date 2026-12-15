# Base: same
#Requires -Version 7
<#
.SYNOPSIS
AC2: with no name the script still greets a friend.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)] [string] $Repo,
    [Parameter(Mandatory)] [string] $Out
)
$ErrorActionPreference = 'Stop'
$command = 'bash greet.sh '''''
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
if ($printed -ceq 'Hello, friend')
{
    'PASS: greet.sh greets a friend when no name is given'
    exit 0
}
"FAIL: expected 'Hello, friend', got '$printed'"
exit 1
