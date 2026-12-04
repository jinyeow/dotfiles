function Get-Greeting
{
    param([Parameter(Mandatory)] [string] $Name)
    # Remove the spaces around the name
    $trimmed = $Name.Trim()
    # Build and return the greeting
    return "Hello, $trimmed"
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
    param([string] $Text)
    return $Text.Substring(0,1).ToUpper() + $Text.Substring(1)
}
