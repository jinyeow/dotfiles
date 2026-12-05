#!/bin/bash
# block-dangerous-git.sh
# Codex CLI PreToolUse hook — blocks dangerous git commands before execution.
# The rules now live in ai-agents/_shared/destructive-git-rules.json, shared with the Claude
# (claude/block-destructive-vcs.ps1) and Pi (pi/extensions/git-guardrails.ts) guards so the
# three runtimes cannot drift. Only rules whose `runtimes` list includes "codex" apply here.
#
# Install:
#   Copied to ~/.codex/block-dangerous-git.sh by `setup.ps1 -Module codex`. The rules file
#   must be copied alongside it as ~/.codex/destructive-git-rules.json.
#
# Wired up in ~/.codex/hooks.json:
#   {
#     "hooks": {
#       "PreToolUse": [
#         {
#           "matcher": "Bash",
#           "hooks": [{ "type": "command", "command": "bash ~/.codex/block-dangerous-git.sh" }]
#         }
#       ]
#     }
#   }
#
# The hook reads a JSON object from stdin. Codex passes:
#   { "tool_input": { "command": "<the bash command>" }, ... }
# Exit 0  → allow the command through.
# Exit 2  → block the command (Codex sees the stderr message).
#
# After the rules, a commit or push (the shared defaultBranchGuard pattern) is checked against
# the payload's cwd: on the repo's default branch (origin/HEAD) it is blocked, unless
# `git config --type=bool --get agent.allowDefaultBranch` prints true there. No cwd, no repo, a
# detached HEAD or no origin/HEAD allows. `git -C <path>` is not followed.
#
# Failure modes: payload problems (unparseable, no command) fail open. A missing, unreadable
# or invalid rules file, or no perl to evaluate it, fails CLOSED, but only for commands that
# mention git, so a broken install cannot silently disable the guardrail. Perl is used for
# matching because the shared rules use lookaround (outside POSIX ERE); it ships with Git for
# Windows (the bash that runs this hook) and with standard Linux installs.

set -euo pipefail

# Read stdin (the hook payload)
INPUT=$(cat)

# Extract the command string from the JSON payload.
# Use python if available; fall back to perl's JSON::PP, which the rules check needs anyway.
#
# `command -v` only proves an executable exists on PATH — on Windows this is also
# true for the WindowsApps python3/python "app execution alias" stubs that exist on
# PATH but exit non-zero without Python actually installed. Gate each tier on the
# pipeline itself succeeding (not just presence) so a broken stub falls through to
# the next tier instead of silently producing an empty COMMAND (which would make
# every blocked pattern below fail to match, disabling the guardrail).
# Python writes UTF-8 bytes to stdout. On Windows, text-mode stdout would encode in the ANSI
# code page, which cannot encode characters such as U+2028, and would turn each newline in the
# command into CRLF, which breaks line continuations and heredoc delimiters.
export PYTHONIOENCODING=utf-8
PYTHON_EXTRACT="import sys,json; d=json.load(sys.stdin); sys.stdout.buffer.write(str(d.get('tool_input',{}).get('command','')).encode('utf-8'))"
PYTHON_CWD="import sys,json; d=json.load(sys.stdin); sys.stdout.buffer.write(str(d.get('cwd') or '').encode('utf-8'))"
# shellcheck disable=SC2016 # Perl source, not shell expansions.
PERL_EXTRACT='
use strict; use warnings; use JSON::PP;
binmode STDOUT, ":encoding(UTF-8)";
my $d = eval { decode_json(do { local $/; <STDIN> }) };
exit 0 unless ref $d eq "HASH";
my $value = $ARGV[0] eq "cwd" ? $d->{cwd} : ref $d->{tool_input} eq "HASH" ? $d->{tool_input}{command} : undef;
print defined $value ? $value : "";
'
CWD=""
if command -v python3 &>/dev/null && COMMAND=$(echo "$INPUT" | python3 -c "$PYTHON_EXTRACT" 2>/dev/null); then
  CWD=$(echo "$INPUT" | python3 -c "$PYTHON_CWD" 2>/dev/null || echo "")
elif command -v python &>/dev/null && COMMAND=$(echo "$INPUT" | python -c "$PYTHON_EXTRACT" 2>/dev/null); then
  CWD=$(echo "$INPUT" | python -c "$PYTHON_CWD" 2>/dev/null || echo "")
elif command -v perl &>/dev/null && COMMAND=$(echo "$INPUT" | perl -e "$PERL_EXTRACT" command 2>/dev/null); then
  CWD=$(echo "$INPUT" | perl -e "$PERL_EXTRACT" cwd 2>/dev/null || echo "")
else
  # No parser works, so the checks below get the whole payload: without a working perl they
  # block it when it mentions git.
  COMMAND=$INPUT
fi

if [ -z "$COMMAND" ]; then
  exit 0
fi

block() {
  echo "BLOCKED: Codex does not have authority to run: $COMMAND" >&2
  echo "Reason: $1" >&2
  echo "If you want to run this command, do it yourself in a terminal." >&2
  exit 2
}

# ── Rules file ────────────────────────────────────────────────────────────────
# Installed sibling first, then the repository copy (running from the repo), then $DOTFILES.
RULES_NAME="destructive-git-rules.json"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
RULES_CANDIDATES=("$SCRIPT_DIR/$RULES_NAME" "$SCRIPT_DIR/../ai-agents/_shared/$RULES_NAME")
if [ -n "${DOTFILES:-}" ]; then
  RULES_CANDIDATES+=("$DOTFILES/ai-agents/_shared/$RULES_NAME")
fi
RULES_PATH=""
for candidate in "${RULES_CANDIDATES[@]}"; do
  if [ -f "$candidate" ]; then
    RULES_PATH="$candidate"
    break
  fi
done

# Quote scrubbing and matching, mirroring claude/block-destructive-vcs.ps1: each double-quoted
# (escape-aware) or single-quoted span, in one alternation, is deleted unless it matches the
# shared keepQuoted pattern, in which case it is unquoted in place. Rules then match in order,
# case-sensitively. Exit 0 = allow, 3 = blocked (reason on stdout), 4 = rules unusable,
# 5 = a commit or push for the default-branch check (opt-out key, then reason, on stdout).
# shellcheck disable=SC2016 # Perl source, not shell expansions.
PERL_MATCH='
use strict; use warnings; use JSON::PP;
my ($path, $runtime) = @ARGV;
my $cmd = $ENV{GUARD_COMMAND};
open(my $fh, "<", $path) or exit 4;
my $raw = do { local $/; <$fh> };
close $fh;
my $data = eval { JSON::PP->new->decode($raw) };
exit 4 unless ref $data eq "HASH" && ref $data->{rules} eq "ARRAY" && defined $data->{keepQuoted};
my $keep = eval { qr/$data->{keepQuoted}/ } or exit 4;
my @rules;
for my $rule (@{ $data->{rules} }) {
  next unless ref $rule->{runtimes} eq "ARRAY" && grep { $_ eq $runtime } @{ $rule->{runtimes} };
  my $re = eval { qr/$rule->{pattern}/ } or exit 4;
  push @rules, [$re, $rule->{reason}];
}
my $shell = qr{(?<![\w-])((?:(?:ba|z)?sh(?:\s+-[\w-]+)*\s+-[A-Za-z]*c[A-Za-z]*|eval|ssh(?:\s+[^\s\x27";|&]+)+)\s+)(?:"((?:\\[^\n]|[^"\\])*)"|\x27([^\x27]*)\x27)|(?<![^ \t\n;&|()])(?<!\\[^\n])#[^\n]*|\\([^\n])|\$\x27((?:\\[^\n]|[^\x27\\])*)\x27|"((?:\\[^\n]|[^"\\])*)"|\x27([^\x27]*)\x27|[<>]&|&>};
my $substitution = qr{\\[^\n]|\$\(([\s\S]*)\)|`((?:\\[^\n]|[^`\\])*)`};
my $cat_heredoc = qr{^\s*cat\s+<<-?\s*([\x27"])(\w+)\1[ \t]*\n(?:[\s\S]*\n)?[ \t]*\2\s*$};
sub scrub;
sub token {
  my ($all, $prefix, $dq_arg, $sq_arg, $escaped, @spans) = @_;
  if (defined $prefix) {
    my $inner = defined $dq_arg ? $dq_arg =~ s/\\(["\\\$`])/$1/gr : $sq_arg;
    return "$prefix\n" . scrub($inner) . "\n";
  }
  return $escaped if defined $escaped;
  for my $index (0 .. 2) {
    my $inner = $spans[$index];
    next unless defined $inner;
    return $inner if $inner =~ $keep;
    return "" unless $index == 1;
    my $kept = "";
    while ($inner =~ /$substitution/g) {
      my $body = defined $1 ? $1 : $2;
      $kept .= "\n" . scrub($body) . "\n" if defined $body && $body !~ $cat_heredoc;
    }
    return $kept;
  }
  return "" if $all =~ /^#/;
  return $all =~ tr/&//dr;
}
sub scrub {
  my ($text) = @_;
  $text =~ s/\\\n/ /g;
  $text =~ s{$shell}{token($&, $1, $2, $3, $4, $5, $6, $7)}ge;
  return $text;
}
my $scrubbed = scrub($cmd);
for my $rule (@rules) {
  if ($scrubbed =~ $rule->[0]) { print $rule->[1]; exit 3; }
}
my $guard = $data->{defaultBranchGuard};
if (ref $guard eq "HASH") {
  my $re = eval { qr/$guard->{pattern}/ } or exit 4;
  if ($scrubbed =~ $re) { print "$guard->{optOut}\n$guard->{reason}"; exit 5; }
}
exit 0;
'

on_default_branch() {
  local dir=$1 opt_out=$2 branch default_ref
  [ -n "$dir" ] && [ -d "$dir" ] || return 1
  [ "$(git -C "$dir" config --type=bool --get "$opt_out" 2>/dev/null)" = true ] && return 1
  branch=$(git -C "$dir" symbolic-ref --quiet --short HEAD 2>/dev/null) || return 1
  default_ref=$(git -C "$dir" symbolic-ref --quiet --short refs/remotes/origin/HEAD 2>/dev/null) || return 1
  [ "$branch" = "${default_ref#origin/}" ]
}

mentions_git() {
  echo "$COMMAND" | grep -qE '(^|[^[:alnum:]_])git([^[:alnum:]_]|$)'
}

if [ -z "$RULES_PATH" ] || ! command -v perl &>/dev/null; then
  if mentions_git; then
    block "the dangerous-git guardrail cannot load its rules ($RULES_NAME not found in: ${RULES_CANDIDATES[*]}, or perl is missing), so git commands are refused until it is restored."
  fi
  exit 0
fi

status=0
REASON=$(GUARD_COMMAND="$COMMAND" perl -e "$PERL_MATCH" "$RULES_PATH" codex 2>/dev/null) || status=$?
case "$status" in
  0) exit 0 ;;
  3) block "$REASON" ;;
  5)
    if on_default_branch "$CWD" "${REASON%%$'\n'*}"; then
      block "${REASON#*$'\n'}"
    fi
    exit 0
    ;;
  *)
    if mentions_git; then
      block "the dangerous-git guardrail cannot read $RULES_PATH (unreadable or invalid), so git commands are refused until it is restored."
    fi
    exit 0
    ;;
esac
