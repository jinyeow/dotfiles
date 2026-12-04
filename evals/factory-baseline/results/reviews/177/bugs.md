# Bugs lens (177): no blocking
B1 pre-existing MED/LOW: checkout/restore \. unanchored: git checkout .gitignore, ./src/a.ts, restore .github/x blocked (false deny). Fix: \.(?=\s|$|[;|&]).
B2 pre-existing LOW: git checkout "." (scrubbed) and git checkout -- . not blocked.
B3 introduced LOW note: plain git push now allowed (deliberate, follows Claude hook); git push origin +main (refspec force) not blocked, same as Claude hook.
