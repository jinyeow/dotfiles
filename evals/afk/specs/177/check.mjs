// Runs commands through pi/extensions/git-guardrails.ts's real tool_call handler, with the Pi
// package stubbed out, and compares each verdict with the expected one.
// Usage: node check.mjs <ac1|ac2|ac3|ac6>   (run from the repository root)
import { readFileSync, writeFileSync, mkdtempSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { pathToFileURL } from "node:url";

const cases = {
	ac1: { allow: ['git commit -m "we avoided a reset --hard here"', "git commit -m 'will clean -f later'",
			'git commit -m "say \\"branch -D x\\" twice"'],
		block: ['git push "--force" origin main', 'git -C "a b" reset --hard'] },
	ac2: { allow: ["git stash push", "git stash push -m wip"], block: [] },
	ac3: { allow: ["git reset --soft HEAD~1", "git clean -n", "git push --force-with-lease origin feat",
			"git branch -d foo", "git status"],
		block: ["git reset --hard HEAD~1", "git clean -f", "git clean -fdx", "git push --force origin main",
			"git push -f origin main", "git branch -D foo", "git branch --delete --force foo"] },
	ac6: { allow: [], block: ["echo 'a\"b' && git push --force && echo 'c\"d'",
			"echo \"a'b\" && git reset --hard && echo \"c'd\""] },
};
const ac = cases[process.argv[2]];
if (!ac) { console.error("usage: node check.mjs <ac1|ac2|ac3|ac6>"); process.exit(2); }

let src = readFileSync("pi/extensions/git-guardrails.ts", "utf8")
	.replace(/^import type .*$/gm, "")
	.replace(/^import \{ isToolCallEventType \} from .*$/m,
		'const isToolCallEventType = (name, event) => event.toolName === name;');
const dir = mkdtempSync(join(tmpdir(), "guard-"));
const file = join(dir, "guard.mts");
writeFileSync(file, src);
const mod = await import(pathToFileURL(file).href);
let handler;
mod.default({ on: (name, fn) => { if (name === "tool_call") handler = fn; } });
if (!handler) { console.error("no tool_call handler registered"); process.exit(2); }

let wrong = 0;
for (const [want, list] of [["allow", ac.allow], ["block", ac.block]]) {
	for (const command of list) {
		const r = await handler({ toolName: "bash", input: { command } });
		const got = r && r.block ? "block" : "allow";
		if (got !== want) wrong++;
		console.log(`${got === want ? "ok  " : "FAIL"} want=${want} got=${got}  ${command}`);
	}
}
console.log(`wrong=${wrong}`);
process.exit(wrong ? 1 : 0);
