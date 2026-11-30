// workspace-wiki.ts
// Pi before_agent_start extension (issue #218): when the session's workspace has a Home Repo
// wiki, inject the planning rule from ai-agents/AGENTS.d/workspace-wiki.md once per session.
// Claude Code and Codex load that rule through the global AGENTS.md; Pi does not load the
// global file, so this extension is how the rule reaches Pi.
//
// Detection follows the rule's own "Find the wiki" steps: the brains.json entry whose scope is
// the longest ancestor of cwd; when its path is <scope>/gateroom/brain, the wiki is
// <scope>/gateroom/wiki, used only when wiki/index.md exists. Anything missing or unreadable
// injects nothing (fail open), so a workspace without a wiki sees no change.
//
// Injection happens on before_agent_start (session_start cannot return a message), gated by a
// flag that session_start resets, the same pattern as project-brain-autoload.ts.

import { existsSync, readFileSync } from "node:fs";
import { homedir } from "node:os";
import { join } from "node:path";
import { fileURLToPath } from "node:url";
import type { ExtensionAPI } from "@earendil-works/pi-coding-agent";

// Overridable so tests can use fixtures instead of this machine's real files.
const BRAINS_FILE =
	process.env.PI_WORKSPACE_WIKI_BRAINS_FILE ?? join(homedir(), ".claude", "project-brain", "brains.json");

// The rule text has one source, ai-agents/AGENTS.d/workspace-wiki.md. Two candidates, tried in
// order, because the loader may or may not resolve import.meta.url through the extensions/
// link that setup creates (see ai-reference-guard.ts for the same problem):
//   1. relative to this module in the repo: pi/extensions/ -> ai-agents/AGENTS.d/;
//   2. ~/.pi/agent/AGENTS.d/, which setup links to ai-agents/AGENTS.d.
function ruleCandidates(): string[] {
	const override = process.env.PI_WORKSPACE_WIKI_RULE;
	if (override) return [override];
	return [
		fileURLToPath(new URL("../../ai-agents/AGENTS.d/workspace-wiki.md", import.meta.url)),
		join(homedir(), ".pi", "agent", "AGENTS.d", "workspace-wiki.md"),
	];
}

function normalize(path: string): string {
	const forward = path.replace(/\\/g, "/").replace(/\/+$/, "");
	return process.platform === "win32" ? forward.toLowerCase() : forward;
}

function readText(path: string): string | undefined {
	try {
		return readFileSync(path, "utf8");
	} catch {
		return undefined;
	}
}

// Returns the wiki folder (forward slashes) for cwd, or undefined.
function resolveWorkspaceWiki(cwd: string, brainsFile: string): string | undefined {
	const raw = readText(brainsFile);
	if (!raw) return undefined;

	let brains: unknown;
	try {
		brains = JSON.parse(raw)?.brains;
	} catch {
		return undefined;
	}
	if (!Array.isArray(brains)) return undefined;

	const cwdNorm = normalize(cwd);
	let best: { scope: string; path: string } | undefined;
	for (const entry of brains) {
		if (typeof entry?.scope !== "string" || typeof entry?.path !== "string") continue;
		const scope = normalize(entry.scope);
		if (!scope || !(cwdNorm === scope || cwdNorm.startsWith(`${scope}/`))) continue;
		if (!best || scope.length > normalize(best.scope).length) best = entry;
	}
	if (!best) return undefined;

	const scopeRaw = best.scope.replace(/\\/g, "/").replace(/\/+$/, "");
	if (normalize(best.path) !== normalize(`${scopeRaw}/gateroom/brain`)) return undefined;

	const wiki = `${scopeRaw}/gateroom/wiki`;
	return existsSync(join(wiki, "index.md")) ? wiki : undefined;
}

export default function (pi: ExtensionAPI) {
	let injected = false;

	pi.on("session_start", () => {
		injected = false;
	});

	pi.on("before_agent_start", async (_event, ctx) => {
		if (injected) return;
		injected = true;

		const wiki = resolveWorkspaceWiki(ctx.cwd, BRAINS_FILE);
		if (!wiki) return;

		const rule = ruleCandidates().map(readText).find((text) => text);
		if (!rule) return;

		return {
			message: {
				customType: "workspace-wiki",
				content: `[workspace-wiki] This workspace has a Home Repo wiki at ${wiki}. Follow this rule when planning:\n\n${rule}`,
				display: true,
			},
		};
	});
}
