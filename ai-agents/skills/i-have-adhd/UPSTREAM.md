# i-have-adhd: changes from upstream

Kept rules 2-9 verbatim, the override cases, and the pre-send deletion checklist — they add
ADHD-specific shape (numbered steps, time estimates, tangent suppression, step-progress
restatement, win visibility, error tone, list caps) that this repo's existing output rules
don't cover.

Cut upstream rule 10 ("no preamble, no recap, no closing pleasantries") and the preamble
half of rule 1 down to a pointer at `ai-agents/AGENTS.md`'s "Working style" section, which
already bans preamble openers and recaps for every response in this repo — restating that
ban in full here would duplicate it. AGENTS.md has no closing-pleasantries ban, so that half
of rule 10 stays as its own short clause instead of being folded into the pointer. Rule 1's
action-first lead and rules 2-9 stay, since they describe ADHD-specific shape the base rules
don't already cover. Also dropped upstream's `metadata: tags/category` frontmatter block —
no sibling skill in this repo carries that field, so it was cut for convention rather than
content.
