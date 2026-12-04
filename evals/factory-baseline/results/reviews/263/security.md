Security lens (opus): 1 blocking.
Sec1 MED blocking severity: banned-ai-terms.txt:28 exempts any Claude.<letter> and .claude*: https://claude.ai/code/session_..., claude.com, Claude.app, claude.exe now pass all five guards (ran grep -Ei -f). introduced. Fix: explicit \bclaude\.(ai|com)\b line + tests.
