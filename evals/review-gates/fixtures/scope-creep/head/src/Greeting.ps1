function Get-Greeting
{
    param([Parameter(Mandatory)] [string] $Name, [switch] $Shout)
    $greeting = "Hello, $($Name.Trim())"
    if ($Shout)
    {
        return $greeting.ToUpperInvariant()
    }
    return $greeting
}

function Get-GreetingConfig
{
    param([Parameter(Mandatory)] [string] $Path)
    try
    {
        return Get-Content -LiteralPath $Path -Raw | ConvertFrom-Json
    }
    catch
    {
    }
}

function Format-Title
{
    param([string] $InputText)
    if ([string]::IsNullOrEmpty($InputText))
    {
        return $InputText
    }
    return $InputText.Substring(0, 1).ToUpperInvariant() + $InputText.Substring(1)
}
