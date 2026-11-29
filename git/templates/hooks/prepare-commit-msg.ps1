#!/usr/bin/env pwsh
param(
    [string]$CommitMsgFile,
    [string]$CommitSource,
    [string]$CommitSha
)

# Skip auto-generated commit messages (merge, squash)
if ($CommitSource -eq 'merge' -or $CommitSource -eq 'squash') { exit 0 }

$branchName = git symbolic-ref --short HEAD 2>$null
if (-not $branchName) { exit 0 }

# Branch skip list. Override per-repo with:
#   git config hooks.skipBranches "main,release/*,hotfix/*"
$configSkip = git config --get hooks.skipBranches 2>$null
$skipList = if ($configSkip)
{
    $configSkip -split ',' | ForEach-Object { $_.Trim() }
}
else
{
    @('main', 'master', 'develop', 'staging', 'test', 'deploy/*')
}

foreach ($pattern in $skipList)
{
    if ($branchName -like $pattern) { exit 0 }
}

# Detect ticket ID from branch name:
#   JIRA: feature/PROJ-123-description  →  Refs: PROJ-123
#   ADO:  feature/1234-description      →  Refs: AB#1234
#         (or `feat: [#1234] text` in the subject, with hooks.adoInlineWorkItem; see below)
$trailer = $null
if ($branchName -cmatch '.*/(?<ticket>[A-Z][A-Z]+-\d+)')
{
    $trailer = "Refs: $($Matches.ticket)"
}
elseif ($branchName -cmatch '.*/(?<id>\d+)-')
{
    $id = $Matches.id
    $trailer = "Refs: AB#$id"

    # hooks.adoInlineWorkItem (set in gitconfig-work) puts an ADO work item in the subject
    # instead, as `type(scope): [#id] text`. The type comes from the subject, or else from
    # the branch prefix. The Refs: trailer is used only when the key is off.
    #  - Editor commit (plain `git commit`, or with commit.template): when the message has
    #    no text yet, a first line `type: [#id] ` goes above the template and comments, for
    #    you to finish. With no type from the branch prefix it is `type(scope): [#id] `,
    #    which the commit-format check rejects until you replace it.
    #  - `git commit -m`: the subject is rewritten. With no type from the subject or the
    #    branch prefix, the message is left as it is, with a warning.
    #  - Any other commit (amend, -c/-C, merge, squash) is left as it is.
    # Keep this block in step with prepare-commit-msg.sh.
    $adoInline = git config --type=bool --get hooks.adoInlineWorkItem 2>$null
    if ($adoInline -eq 'true')
    {
        # The types the commit-format check in commit-msg accepts.
        $types = 'feat', 'fix', 'refactor', 'chore', 'docs', 'style', 'test', 'ci', 'build', 'perf', 'revert'
        $typed = '^(?<head>(' + ($types -join '|') + ')(\([^)]*\))?!?): (?<text>.*)$'
        $prefix = $branchName.Split('/')[0]
        $type = switch -CaseSensitive ($prefix)
        {
            'feature' { 'feat' }
            { $_ -cin 'bugfix', 'hotfix' } { 'fix' }
            { $_ -cin $types } { $_ }
            default { $null }
        }

        if ($CommitSource -eq '' -or $CommitSource -eq 'template')
        {
            # Text already there (such as a `git commit -t` template with a subject) stays
            # as it is. Only the lines above git's scissors line count: with commit.verbose
            # the diff below it is not part of the message.
            $raw = [string](Get-Content -Path $CommitMsgFile -Raw)
            foreach ($line in ($raw -split "`n"))
            {
                if ($line -cmatch '^# -* >8 -*\r?$') { break }
                if (-not $line.StartsWith('#') -and $line.Trim()) { exit 0 }
            }
            $head = if ($type) { $type } else { 'type(scope)' }
            Set-Content -Path $CommitMsgFile -Value ("${head}: [#$id] `n" + $raw) -NoNewline
            exit 0
        }
        if ($CommitSource -ne 'message') { exit 0 }

        $lines = @(([string](Get-Content -Path $CommitMsgFile -Raw)) -split "`n", 2)
        $subject = $lines[0].TrimEnd("`r")
        # fixup/squash/amend keep their prefix for autosquash. git revert passes "message"
        # too, and its Revert/Reapply header stays as git wrote it. An empty subject stays
        # empty, so git still aborts the commit.
        if (-not $subject -or $subject -cmatch '^((fixup|squash|amend)! |(Revert|Reapply) ")') { exit 0 }

        $new = $null
        $hasId = $subject.Contains("[#$id]")
        if ($subject -cmatch $typed)
        {
            if ($hasId) { exit 0 }
            $new = "$($Matches.head): [#$id] $($Matches.text)"
        }
        elseif ($hasId)
        {
            if ($subject.StartsWith("[#$id]"))
            {
                # A leading [#id] moves to after the type. When the rest starts with a
                # type (the old `[#id]-feat(x): ...` style), that type is used.
                $rest = $subject -replace "^\[#$id\][ :-]*", ''
                if ($rest -cmatch $typed)
                {
                    $new = "$($Matches.head): [#$id] $($Matches.text)"
                }
                elseif ($type)
                {
                    $new = "${type}: [#$id] $rest"
                }
            }
            elseif ($type)
            {
                # The id elsewhere in the subject stays where it is.
                $new = "${type}: $subject"
            }
        }
        elseif ($type)
        {
            $new = "${type}: [#$id] $subject"
        }

        if ($new)
        {
            $lines[0] = $new
            Set-Content -Path $CommitMsgFile -Value ($lines -join "`n") -NoNewline
            exit 0
        }
        # The branch prefix is not a known type and the subject has none. Guessing a type
        # would be wrong, and the Refs: trailer is not the team format, so leave the
        # message as it is and say what to write.
        [Console]::Error.WriteLine("prepare-commit-msg: branch prefix '$prefix' is not a commit type; write the subject as type(scope): [#$id] description")
        exit 0
    }
}
else
{
    exit 0
}

$content = [string](Get-Content -Path $CommitMsgFile -Raw)
if ($CommitSource -eq 'message')
{
    # Skip if trailer already present
    if ($content -match [regex]::Escape($trailer)) { exit 0 }

    # Append as a git trailer — blank line separates body from footer
    $newContent = $content.TrimEnd() + "`n`n$trailer`n"
    Set-Content -Path $CommitMsgFile -Value $newContent -NoNewline
    exit 0
}

# An editor message (plain `git commit`, commit.template, --amend): git strips the `#`
# comment lines, and with commit.verbose everything from the scissors line down, so the
# trailer goes right after the message text, above the comments. With no text yet, the
# first line stays blank for the subject and the trailer goes two lines below it.
# Keep this block in step with prepare-commit-msg.sh.
$lines = @(if ($content) { $content.TrimEnd("`n") -split "`n" })
$cut = $lines.Count
for ($i = 0; $i -lt $lines.Count; $i++)
{
    if ($lines[$i] -cmatch '^# -* >8 -*$') { $cut = $i; break }
}

# Skip if trailer already present (e.g. amending an already-tagged commit)
$last = -1
for ($i = 0; $i -lt $cut; $i++)
{
    if ($lines[$i].StartsWith('#')) { continue }
    if ($lines[$i].Contains($trailer)) { exit 0 }
    if ($lines[$i].Trim()) { $last = $i }
}

$out = [System.Collections.Generic.List[string]]::new()
if ($last -ge 0)
{
    $out.AddRange([string[]]$lines[0..$last])
    $out.Add('')
    $out.Add($trailer)
    $start = $last + 1
}
else
{
    $out.Add('')
    $out.Add('')
    $out.Add($trailer)
    $start = 0
    while ($start -lt $cut -and -not $lines[$start].Trim()) { $start++ }
}
if ($start -lt $lines.Count -and $lines[$start].Trim()) { $out.Add('') }
for ($i = $start; $i -lt $lines.Count; $i++) { $out.Add($lines[$i]) }
Set-Content -Path $CommitMsgFile -Value (($out -join "`n") + "`n") -NoNewline
