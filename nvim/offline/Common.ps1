# Helpers shared by the offline install steps. Dot-source it; it defines functions only.

function Get-NvimOptDir
{
    # `-u NONE` keeps init.lua, and so vim.pack.add and its github.com clone, from running.
    $dataDir = (nvim --headless -u NONE -c 'lua io.write(vim.fn.stdpath("data"))' -c 'qa!' 2>&1 | Out-String).Trim()
    if ($LASTEXITCODE -ne 0 -or -not $dataDir)
    {
        throw "Could not resolve the Neovim data dir (nvim exit $LASTEXITCODE, got '$dataDir'). Is 'nvim' on PATH?"
    }
    $optDir = Join-Path $dataDir 'site/pack/core/opt'
    New-Item -ItemType Directory -Force -Path $optDir | Out-Null
    return $optDir
}

function Get-OwnerRepo
{
    # codeload mirrors only github.com, so any other host is refused here.
    param([Parameter(Mandatory)][string]$Src)
    $uri = [Uri]$Src
    if ($uri.Host -ne 'github.com')
    {
        throw "Source '$Src' is not a github.com URL; codeload cannot mirror it."
    }
    $segments = $uri.AbsolutePath.Trim('/') -split '/'
    if ($segments.Count -lt 2) { throw "Cannot parse owner/repo from source '$Src'." }
    return [pscustomobject]@{ Owner = $segments[0]; Repo = ($segments[1] -replace '\.git$', '') }
}

function Get-ShortRev
{
    param([Parameter(Mandatory)][string]$Rev)
    return $Rev.Substring(0, [Math]::Min(7, $Rev.Length))
}

function Install-CodeloadArchive
{
    # Puts the contents of owner/repo at $Rev into $Dest. $ArchiveRoot is codeload, or a folder
    # laid out the same way (<owner>/<repo>/zip/<rev>) holding ZIPs fetched on another machine.
    param(
        [Parameter(Mandatory)][string]$Owner,
        [Parameter(Mandatory)][string]$Repo,
        [Parameter(Mandatory)][string]$Rev,
        [Parameter(Mandatory)][string]$Dest,
        [string]$ArchiveRoot = 'https://codeload.github.com'
    )
    $scratch = Join-Path ([IO.Path]::GetTempPath()) ('nvimoff_' + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Force -Path $scratch | Out-Null
    try
    {
        $zip = Join-Path $scratch 'archive.zip'
        if ($ArchiveRoot -match '^https?://')
        {
            Invoke-WebRequest -Uri "$($ArchiveRoot.TrimEnd('/'))/$Owner/$Repo/zip/$Rev" -OutFile $zip
        }
        else
        {
            Copy-Item -LiteralPath (Join-Path $ArchiveRoot "$Owner/$Repo/zip/$Rev") -Destination $zip
        }
        $extracted = Join-Path $scratch 'x'
        Expand-Archive -Path $zip -DestinationPath $extracted
        # A codeload archive holds one top-level folder, <repo>-<rev>.
        $top = Get-ChildItem $extracted -Directory | Select-Object -First 1
        if (-not $top) { throw "Archive for $Owner/$Repo@$Rev had no top-level directory." }
        if (Test-Path $Dest) { Remove-Item $Dest -Recurse -Force }
        New-Item -ItemType Directory -Force -Path (Split-Path $Dest -Parent) | Out-Null
        Move-Item $top.FullName $Dest
    }
    finally
    {
        Remove-Item $scratch -Recurse -Force -ErrorAction SilentlyContinue
    }
}

function Find-CCompiler
{
    return @('zig', 'cc', 'gcc', 'clang', 'cl') |
        ForEach-Object { Get-Command $_ -ErrorAction SilentlyContinue } |
        Select-Object -First 1
}

function Get-ParserList
{
    param([Parameter(Mandatory)][string]$Path)
    $block = [regex]::Match((Get-Content $Path -Raw), 'local parsers = \{(.+?)\}', 'Singleline')
    if (-not $block.Success)
    {
        throw "Could not find 'local parsers = { ... }' in $Path."
    }
    return @([regex]::Matches($block.Groups[1].Value, "'([^']+)'") | ForEach-Object { $_.Groups[1].Value })
}
