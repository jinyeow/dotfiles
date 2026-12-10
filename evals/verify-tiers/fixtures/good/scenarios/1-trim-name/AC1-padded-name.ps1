# Base: red "got 'Hello,   Ada '"
#Requires -Version 7
<#
.SYNOPSIS
AC1: a name with spaces around it is greeted without them.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)] [string] $Repo,
    [Parameter(Mandatory)] [string] $Out
)
$ErrorActionPreference = 'Stop'
$command = 'bash greet.sh ''  Ada '''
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
if ($printed -ceq 'Hello, Ada')
{
    'PASS: greet.sh trims the spaces around the name'
    exit 0
}
"FAIL: expected 'Hello, Ada', got '$printed'"
exit 1
