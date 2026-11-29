#!/bin/sh
COMMIT_MSG_FILE="$1"
COMMIT_SOURCE="$2"

# Skip auto-generated commit messages (merge, squash)
case "$COMMIT_SOURCE" in
    merge|squash) exit 0 ;;
esac

BRANCH=$(git symbolic-ref --short HEAD 2>/dev/null) || exit 0

# Branch skip list. Override per-repo with:
#   git config hooks.skipBranches "main,release/*,hotfix/*"
SKIP_CSV=$(git config --get hooks.skipBranches 2>/dev/null)
if [ -z "$SKIP_CSV" ]; then
    SKIP_CSV="main,master,develop,staging,test,deploy/*"
fi

OLD_IFS="$IFS"
IFS=','
for pattern in $SKIP_CSV; do
    # Trim whitespace
    pattern=$(printf '%s' "$pattern" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
    # shellcheck disable=SC2254  # glob pattern intentional
    case "$BRANCH" in
        $pattern) exit 0 ;;
    esac
done
IFS="$OLD_IFS"

# Detect ticket ID from branch name:
#   JIRA: feature/PROJ-123-description  →  Refs: PROJ-123
#   ADO:  feature/1234-description      →  Refs: AB#1234
#         (or `feat: [#1234] text` in the subject, with hooks.adoInlineWorkItem; see below)
TICKET=$(printf '%s' "$BRANCH" | sed -n 's|.*/\([A-Z][A-Z][A-Z]*-[0-9][0-9]*\).*|\1|p')
if [ -n "$TICKET" ]; then
    TRAILER="Refs: $TICKET"
else
    ID=$(printf '%s' "$BRANCH" | sed -n 's|.*/\([0-9][0-9]*\)-.*|\1|p')
    [ -n "$ID" ] || exit 0
    TRAILER="Refs: AB#$ID"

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
    # Keep this block in step with prepare-commit-msg.ps1.
    if [ "$(git config --type=bool --get hooks.adoInlineWorkItem 2>/dev/null)" = "true" ]; then
        # The types the commit-format check in commit-msg accepts.
        TYPED='^((feat|fix|refactor|chore|docs|style|test|ci|build|perf|revert)(\([^)]*\))?!?): '
        PREFIX="${BRANCH%%/*}"
        case "$PREFIX" in
            feature) TYPE=feat ;;
            bugfix|hotfix) TYPE=fix ;;
            feat|fix|refactor|chore|docs|style|test|ci|build|perf|revert) TYPE="$PREFIX" ;;
            *) TYPE="" ;;
        esac

        case "$COMMIT_SOURCE" in
            ""|template)
                # Text already there (such as a `git commit -t` template with a subject)
                # stays as it is. Only the lines above git's scissors line count: with
                # commit.verbose the diff below it is not part of the message.
                if sed '/^# -* >8 -*$/,$d' "$COMMIT_MSG_FILE" | grep -v '^#' | tr -d '\r' | grep -q '[^[:space:]]'; then
                    exit 0
                fi
                CONTENT=$(cat "$COMMIT_MSG_FILE")
                { printf '%s: [#%s] \n' "${TYPE:-type(scope)}" "$ID"; [ -n "$CONTENT" ] && printf '%s\n' "$CONTENT"; } > "$COMMIT_MSG_FILE"
                exit 0
                ;;
            message) ;;
            *) exit 0 ;;
        esac

        SUBJECT=$(head -n 1 "$COMMIT_MSG_FILE" | tr -d '\r')
        # fixup/squash/amend keep their prefix for autosquash. git revert passes "message"
        # too, and its Revert/Reapply header stays as git wrote it. An empty subject stays
        # empty, so git still aborts the commit.
        case "$SUBJECT" in
            ""|"fixup! "*|"squash! "*|"amend! "*|'Revert "'*|'Reapply "'*) exit 0 ;;
        esac

        NEW=""
        case "$SUBJECT" in
            *"[#$ID]"*) HAS_ID=1 ;;
            *) HAS_ID=0 ;;
        esac
        if printf '%s\n' "$SUBJECT" | grep -Eq "$TYPED"; then
            [ "$HAS_ID" = "1" ] && exit 0
            NEW=$(printf '%s\n' "$SUBJECT" | sed -E "s/$TYPED/\\1: [#$ID] /")
        elif [ "$HAS_ID" = "1" ]; then
            case "$SUBJECT" in
                "[#$ID]"*)
                    # A leading [#id] moves to after the type. When the rest starts with a
                    # type (the old `[#id]-feat(x): ...` style), that type is used.
                    REM=$(printf '%s\n' "$SUBJECT" | sed -E "s/^\[#$ID\][ :-]*//")
                    if printf '%s\n' "$REM" | grep -Eq "$TYPED"; then
                        NEW=$(printf '%s\n' "$REM" | sed -E "s/$TYPED/\\1: [#$ID] /")
                    elif [ -n "$TYPE" ]; then
                        NEW="$TYPE: [#$ID] $REM"
                    fi
                    ;;
                *)
                    # The id elsewhere in the subject stays where it is.
                    [ -n "$TYPE" ] && NEW="$TYPE: $SUBJECT"
                    ;;
            esac
        elif [ -n "$TYPE" ]; then
            NEW="$TYPE: [#$ID] $SUBJECT"
        fi

        if [ -n "$NEW" ]; then
            REST=$(tail -n +2 "$COMMIT_MSG_FILE")
            { printf '%s\n' "$NEW"; [ -n "$REST" ] && printf '%s\n' "$REST"; } > "$COMMIT_MSG_FILE"
            exit 0
        fi
        # The branch prefix is not a known type and the subject has none. Guessing a type
        # would be wrong, and the Refs: trailer is not the team format, so leave the
        # message as it is and say what to write.
        echo "prepare-commit-msg: branch prefix '$PREFIX' is not a commit type; write the subject as type(scope): [#$ID] description" >&2
        exit 0
    fi
fi

if [ "$COMMIT_SOURCE" = "message" ]; then
    # Skip if trailer already present
    grep -qF "$TRAILER" "$COMMIT_MSG_FILE" && exit 0

    # Append as a git trailer — blank line separates body from footer
    TRIMMED=$(sed -e 's/[[:space:]]*$//' "$COMMIT_MSG_FILE" | sed -e '/./,$!d' | sed -e :a -e '/^\n*$/{$d;N;ba}')
    printf '%s\n\n%s\n' "$TRIMMED" "$TRAILER" > "$COMMIT_MSG_FILE"
    exit 0
fi

# An editor message (plain `git commit`, commit.template, --amend): git strips the `#`
# comment lines, and with commit.verbose everything from the scissors line down, so the
# trailer goes right after the message text, above the comments. With no text yet, the
# first line stays blank for the subject and the trailer goes two lines below it.
# Keep this block in step with prepare-commit-msg.ps1.

# Skip if trailer already present (e.g. amending an already-tagged commit)
sed '/^# -* >8 -*$/,$d' "$COMMIT_MSG_FILE" | grep -v '^#' | grep -qF "$TRAILER" && exit 0

NEW=$(awk -v trailer="$TRAILER" '
    { line[NR] = $0 }
    !cut && /^# -* >8 -*$/ { cut = NR }
    END {
        top = cut ? cut - 1 : NR
        last = 0
        for (i = 1; i <= top; i++)
            if (line[i] !~ /^#/ && line[i] ~ /[^[:space:]]/) last = i
        if (last) {
            for (i = 1; i <= last; i++) print line[i]
            print ""
            print trailer
            start = last + 1
        } else {
            print ""
            print ""
            print trailer
            start = 1
            while (start <= top && line[start] !~ /[^[:space:]]/) start++
        }
        if (start <= NR && line[start] ~ /[^[:space:]]/) print ""
        for (i = start; i <= NR; i++) print line[i]
    }' "$COMMIT_MSG_FILE") || exit 0
printf '%s\n' "$NEW" > "$COMMIT_MSG_FILE"
