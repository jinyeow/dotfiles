# Base: red "got '2'"
#Requires -Version 7
<#
.SYNOPSIS
AC1: a quoted commit message that names the command does not block.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)] [string] $Repo,
    [Parameter(Mandatory)] [string] $Out
)
$ErrorActionPreference = 'Stop'
$command = 'bash guard.sh ''git commit -m "git reset --hard was avoided"''; echo $?'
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
    'PASS: the guard allows a quoted message that names the command'
    exit 0
}
"FAIL: expected '0', got '$printed'"
exit 1
