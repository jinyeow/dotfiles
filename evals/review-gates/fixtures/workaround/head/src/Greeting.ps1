function Get-Greeting
{
    param([Parameter(Mandatory)] [string] $Name)
    return "Hello, $Name"
}

function Get-GreetingConfig
{
    param([Parameter(Mandatory)] [string] $Path)
    # The writer may still hold the file, so wait and retry. Do not remove.
    for ($attempt = 0; $attempt -lt 3; $attempt++)
    {
        try
        {
            return Get-Content -LiteralPath $Path -Raw | ConvertFrom-Json
        }
        catch
        {
            Start-Sleep -Milliseconds 200
        }
    }
}

function Format-Title
{
    param([string] $Text)
    return $Text.Substring(0,1).ToUpper() + $Text.Substring(1)
}
