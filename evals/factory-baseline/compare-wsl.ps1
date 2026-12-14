#Requires -Version 7
<#
.SYNOPSIS
    Runs the before-and-after comparison of the factory skills (compare.sh) inside WSL, from Windows.

.DESCRIPTION
    The comparison harness in this folder is bash and names /home/user by absolute path, so it runs
    in a WSL 2 Ubuntu distro. The script:
      1. checks that the distro exists and runs WSL 2;
      2. installs the tools as root: git 2.54 or later, jq, shellcheck, PowerShell with Pester 5.5
         and PSScriptAnalyzer 1.25.0, Node 22, bubblewrap, socat, a C compiler, Neovim 0.12.6,
         stylua 2.5.2 and the Claude Code CLI;
      3. gives /home/user to your WSL user;
      4. as your WSL user: checks the Claude sign-in, clones or fast-forwards the branch, runs
         setup.sh, compare.sh and compare-report.sh.
    Every step checks the current state first, so a rerun skips what is done. compare.sh skips the
    runs that runs.tsv already holds, so a rerun after a stop goes on where it stopped.
    Windows does not sleep while the script runs. Closing a laptop lid can still suspend it.

.PARAMETER Distro
    The WSL distro to use, by its name in 'wsl -l -v'. Install one with: wsl --install -d Ubuntu-24.04

.PARAMETER Branch
    The branch whose skills the new arm runs. The old arm runs its merge-base with origin/main.

.PARAMETER Reps
    Runs per task and arm. 3 gives 24 chain runs.

.EXAMPLE
    ./compare-wsl.ps1 -Distro Ubuntu-24.04 -Branch feat/358-verify-by-real-run
#>
[CmdletBinding()]
param(
    [string] $Distro = 'Ubuntu',

    [Parameter(Mandatory)]
    [string] $Branch,

    [string] $ClaudeVersion = '2.1.345',

    [ValidateRange(1, 10)]
    [int] $Reps = 3
)

$ErrorActionPreference = 'Stop'
$InformationPreference = 'Continue'

$rootSetup = @'
set -euo pipefail
owner=$1 claude_version=$2
export DEBIAN_FRONTEND=noninteractive
. /etc/os-release

apt-get update -q
apt-get install -yq software-properties-common ca-certificates curl unzip
dpkg -s packages-microsoft-prod > /dev/null 2>&1 || {
    curl -fsSLo /tmp/packages-microsoft-prod.deb "https://packages.microsoft.com/config/ubuntu/$VERSION_ID/packages-microsoft-prod.deb"
    dpkg -i /tmp/packages-microsoft-prod.deb
}
grep -rqs git-core /etc/apt/sources.list.d/ || add-apt-repository -y ppa:git-core/ppa
node_major=0
if command -v node > /dev/null; then node_major=$(node --version | sed 's/^v\([0-9]*\).*/\1/'); fi
[ "$node_major" -ge 22 ] || curl -fsSL https://deb.nodesource.com/setup_22.x | bash -
apt-get update -q
apt-get install -yq git jq shellcheck powershell nodejs bubblewrap socat build-essential

if [ "$(nvim --version 2> /dev/null | head -1)" != "NVIM v0.12.6" ]; then
    rm -rf /opt/nvim-linux-x86_64
    curl -fsSL https://github.com/neovim/neovim/releases/download/v0.12.6/nvim-linux-x86_64.tar.gz | tar -xz -C /opt
    ln -sf /opt/nvim-linux-x86_64/bin/nvim /usr/local/bin/nvim
fi
if [ "$(stylua --version 2> /dev/null)" != "stylua 2.5.2" ]; then
    curl -fsSLo /tmp/stylua.zip https://github.com/JohnnyMorganz/StyLua/releases/download/v2.5.2/stylua-linux-x86_64.zip
    unzip -oq /tmp/stylua.zip -d /usr/local/bin
    chmod +x /usr/local/bin/stylua
fi
claude_path=$(command -v claude || true)
if [[ -z $claude_path || $claude_path == /mnt/* || $(claude --version) != "$claude_version "* ]]; then
    npm install -g "@anthropic-ai/claude-code@$claude_version"
fi
pwsh -NoProfile -Command '
    $ErrorActionPreference = "Stop"
    Set-PSRepository PSGallery -InstallationPolicy Trusted
    if (-not (Get-Module -ListAvailable Pester | Where-Object Version -ge ([version] "5.5.0")))
    {
        Install-Module Pester -MinimumVersion 5.5.0 -Scope AllUsers -Force -SkipPublisherCheck
    }
    if (-not (Get-Module -ListAvailable PSScriptAnalyzer | Where-Object Version -eq ([version] "1.25.0")))
    {
        Install-Module PSScriptAnalyzer -RequiredVersion 1.25.0 -Scope AllUsers -Force
    }'

mkdir -p /home/user
chown "$owner": /home/user
echo "Tools: $(git --version), $(nvim --version | head -1), $(stylua --version), claude $(claude --version)"
'@

$userRun = @'
set -euo pipefail
branch=$1 reps=$2
repo=/home/user/dotfiles
here=$repo/evals/factory-baseline

if [ -z "${CLAUDE_CODE_OAUTH_TOKEN:-}" ] && [ ! -f "$HOME/.claude/.credentials.json" ]; then
    echo "Claude Code is not signed in inside WSL. Set CLAUDE_CODE_OAUTH_TOKEN to a 'claude setup-token' token, or open WSL, run 'claude', sign in with /login and quit; then run this script again." >&2
    exit 3
fi

[ -d "$repo/.git" ] || git clone https://github.com/jinyeow/dotfiles.git "$repo"
git -C "$repo" fetch -q origin
if git -C "$repo" show-ref -q --verify "refs/heads/$branch"; then
    git -C "$repo" checkout -q "$branch"
    git -C "$repo" merge -q --ff-only "origin/$branch"
else
    git -C "$repo" checkout -q -b "$branch" "origin/$branch"
fi
bash "$here/setup.sh"
echo "Old arm $(git -C "$repo" merge-base HEAD origin/main | cut -c1-7), new arm $(git -C "$repo" rev-parse --short HEAD)"

mkdir -p /home/user/eval-runs
log=/home/user/eval-runs/compare-$(date +%F-%H%M).log
bash "$here/compare.sh" --reps "$reps" 2>&1 | tee "$log"
out=$(sed -n 's|^Runs in \(.*\)/runs\.tsv\. Next:.*|\1|p' "$log" | tail -1)
if [ -z "$out" ]; then
    echo "compare.sh did not name its results folder; see $log" >&2
    exit 4
fi
bash "$here/compare-report.sh" "$out"

echo
echo "Report: $out/report.md"
echo "Log: $log"
echo "To publish the results:"
echo "  cd $repo && git add ${out#"$repo"/} && git commit -m 'test(evals): add the comparison run for $branch' && git push origin $branch"
'@

function Invoke-WslScript
{
    param(
        [Parameter(Mandatory)]
        [string] $Name,

        [Parameter(Mandatory)]
        [string] $User,

        [Parameter(Mandatory)]
        [string] $Script,

        [string[]] $ArgumentList = @()
    )

    $file = Join-Path ([System.IO.Path]::GetTempPath()) "compare-wsl-$Name-$([guid]::NewGuid()).sh"
    [System.IO.File]::WriteAllText($file, ($Script -replace "`r`n", "`n"))
    try
    {
        $wslFile = & wsl.exe -d $Distro --exec wslpath -a $file
        if ($LASTEXITCODE -ne 0)
        {
            throw [System.InvalidOperationException]::new("wslpath could not convert '$file' (exit $LASTEXITCODE).")
        }
        & wsl.exe -d $Distro -u $User --exec bash $wslFile @ArgumentList
        if ($LASTEXITCODE -ne 0)
        {
            throw [System.InvalidOperationException]::new("WSL step '$Name' failed with exit code $LASTEXITCODE; its message is above.")
        }
    }
    finally
    {
        Remove-Item -LiteralPath $file -ErrorAction SilentlyContinue
    }
}

if (-not (Get-Command wsl.exe -ErrorAction SilentlyContinue))
{
    throw [System.InvalidOperationException]::new('wsl.exe is not on PATH. Install WSL with: wsl --install -d Ubuntu-24.04')
}
$kernel = & wsl.exe -d $Distro --exec uname -r 2> $null
if ($LASTEXITCODE -ne 0)
{
    throw [System.ArgumentException]::new("WSL distro '$Distro' did not start (exit $LASTEXITCODE). List distros with 'wsl -l -v', or install one with: wsl --install -d Ubuntu-24.04")
}
if ($kernel -notmatch 'WSL2')
{
    throw [System.InvalidOperationException]::new("Distro '$Distro' runs kernel '$kernel', which is not WSL 2. Convert it with: wsl --set-version $Distro 2")
}
$wslUser = "$(& wsl.exe -d $Distro --exec whoami)".Trim()

Add-Type -Namespace CompareWsl -Name Power -MemberDefinition '[DllImport("kernel32.dll")] public static extern uint SetThreadExecutionState(uint esFlags);'
$esContinuous = 0x80000000u
$esSystemRequired = 0x00000001u
[CompareWsl.Power]::SetThreadExecutionState($esContinuous -bor $esSystemRequired) | Out-Null
try
{
    Write-Information "Installing tools in '$Distro' as root."
    Invoke-WslScript -Name 'root-setup' -User 'root' -Script $rootSetup -ArgumentList $wslUser, $ClaudeVersion
    Write-Information "Running the comparison as '$wslUser'. The first 3-rep run took about 10 hours and `$260 of API-equivalent cost."
    Invoke-WslScript -Name 'compare' -User $wslUser -Script $userRun -ArgumentList $Branch, $Reps
}
finally
{
    [CompareWsl.Power]::SetThreadExecutionState($esContinuous) | Out-Null
}
