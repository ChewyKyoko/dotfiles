/**
 * plan-mode.ts — PLAN MODE + per-phase models for Pi.
 *
 *   /plan [task]            enter PLAN MODE (read-only tools)
 *   /plan-model [ref]       plan-phase model tag (empty = show, off = untag)
 *   /action-model [ref]     action-phase model tag
 *   /phase-models           show tags + active model + handover mode
 *   /model-handover auto|manual
 *   /implement              fresh session on the action model, seeded with .ai/plan.md
 *   Ctrl+Q                  toggle PLAN MODE
 *
 * In plan mode: edit/write only under ./.ai/, bash read-only only.
 * With handover=auto, /plan switches to the plan model and /implement
 * switches to the action model when implementation actually begins.
 * The llama.cpp router (models-max 1) loads models on demand — this
 * extension never starts/stops servers.
 */
import type {
	ExtensionAPI,
	ExtensionCommandContext,
	ExtensionContext,
} from "@earendil-works/pi-coding-agent";
import { existsSync, readFileSync } from "node:fs";

// First word allowlist for bash in PLAN MODE. Every && || ; | segment must
// start with one of these. Anything else (rm, sudo, tee, curl…) blocks.
// `2>/dev/null` and `2>&1` are harmless and allowed; other redirects block.
const READONLY_CMDS = new Set([
	"ls", "cat", "head", "tail", "grep", "rg", "find", "git",
	"wc", "file", "tree", "stat", "du", "df", "echo", "pwd",
	"sed", "awk", "cut", "sort", "uniq", "tr",
]);

const BASE_URL = "http://127.0.0.1:8080";

// Phase tags: "provider/id". Defaults unset for the single-model setup;
// tag live with /plan-model and /action-model (session-scoped).
let planModelRef: string | null = null;
let actionModelRef: string | null = null;
// Default manual: tags show, nothing switches without /model-handover auto.
// Auto-switching mid-thought evicts the model and stalls the session.
let handover: "auto" | "manual" = "manual";

// Model refs for argument completion. getArgumentCompletions gets no ctx,
// so the set is cached here (seeded with the known local models, refreshed
// from the registry on every session start).
let cachedRefs: string[] = ["llama-cpp/MiniCPM5 2B", "llama-cpp/SmolLM3 3B"];

/** Fuzzy match: every whitespace-separated term must appear somewhere. */
function matchesPrefix(candidate: string, prefix: string): boolean {
	const terms = prefix.toLowerCase().split(/\s+/).filter(Boolean);
	if (terms.length === 0) return true;
	const hay = candidate.toLowerCase();
	return terms.every((t) => hay.includes(t));
}

function completeRefs(prefix: string): Array<{ value: string; label: string }> | null {
	const items = cachedRefs
		.filter((r) => matchesPrefix(r, prefix))
		.map((r) => ({ value: r, label: r }));
	return items.length > 0 ? items : null;
}

let planMode = false;
let phaseLabel: string | null = null;

function shortRef(ref: string): string {
	const i = ref.indexOf("/");
	return i >= 0 ? ref.slice(i + 1) : ref;
}

function statusText(): string | undefined {
	if (planMode) return `⏸ plan · ${phaseLabel ?? ""}`.trimEnd();
	return undefined;
}

function segments(cmd: string): string[] {
	return cmd.split(/&&|\|\||[;|]/).map((s) => s.trim()).filter(Boolean);
}

function isReadOnlyBash(cmd: string): boolean {
	// Harmless redirections: stderr merge and /dev/null sinks are not file writes.
	const scrubbed = cmd.replace(/2>&1/g, "").replace(/2?>\/dev\/null/g, "");
	if (/>/.test(scrubbed)) return false;
	for (const seg of segments(cmd)) {
		const first = seg.split(/\s+/)[0] ?? "";
		if (!READONLY_CMDS.has(first)) return false;
		if (first === "git") {
			const sub = seg.split(/\s+/)[1] ?? "";
			if (!["log", "status", "diff", "show", "ls-files"].includes(sub)) return false;
		}
		if (first === "sed" && !seg.includes("-n")) return false;
	}
	return true;
}

function underAiDir(path: string, cwd: string): boolean {
	const p = path.startsWith("/") ? path : `${cwd}/${path}`;
	const norm = p.replace(/\/+/g, "/");
	return norm === `${cwd}/.ai` || norm.startsWith(`${cwd}/.ai/`);
}

const PLAN_BRIEF = (task: string) =>
	`[PLAN MODE — read-only]\nTask: ${task}\n\n` +
	`Do these steps in order:\n` +
	`0. If the deliverable is unclear, ask the user up to 3 short questions ` +
	`and stop. Do not explore or write anything until they answer.\n` +
	`1. Explore with ls, read, grep, find (bash read-only only).\n` +
	`2. Call write with path ".ai/plan.md" containing: objective, relevant files, key findings, ` +
	`chosen approach, implementation steps, tests, risks. Under 30 lines. No file dumps.\n` +
	`3. Reply with the plan text.\n\n` +
	`Think briefly, then act — do not deliberate without calling tools.\n` +
	`Never edit or write project files — only .ai/plan.md.`;

const IMPLEMENT_BRIEF =
	`[ACTION MODE — implement from the approved plan]\n\n` +
	`The approved plan is in this session context; .ai/plan.md, .ai/summary.md and ` +
	`.ai/findings.md on disk say the same. Verify the plan against the repository — ` +
	`if the repo contradicts it, revise the plan, do not apply it blindly. ` +
	`Then: make minimal edits, run the relevant tests/builds, inspect failures, fix, verify.`;

export default function (pi: ExtensionAPI) {
	function setStatus(ctx: ExtensionContext): void {
		ctx.ui.setStatus("two-model", statusText());
	}

	function resolveModel(ctx: ExtensionContext, ref: string) {
		const i = ref.indexOf("/");
		if (i >= 0) return ctx.modelRegistry.find(ref.slice(0, i), ref.slice(i + 1));
		return ctx.modelRegistry.find("llama-cpp", ref);
	}

	function activeRef(ctx: ExtensionContext): string | undefined {
		const m = ctx.model;
		if (!m) return undefined;
		return `${m.provider}/${m.id}`;
	}

	async function serverUp(): Promise<boolean> {
		try {
			const r = await pi.exec("curl", ["-s", "-m", "3", `${BASE_URL}/health`], { timeout: 6000 });
			return r.code === 0 && r.stdout.includes("ok");
		} catch {
			return false;
		}
	}

	/** Switch to the phase model. Returns a status line, or undefined when nothing changed. */
	async function enterPhase(
		ctx: ExtensionContext,
		phase: "plan" | "action",
	): Promise<string | undefined> {
		const ref = phase === "plan" ? planModelRef : actionModelRef;
		if (!ref) return undefined;
		if (activeRef(ctx) === ref) return undefined;
		const model = resolveModel(ctx, ref);
		if (!model) return `${phase} model ${ref} not in registry — staying put`;
		const ok = await pi.setModel(model).catch(() => false);
		if (!ok) return `could not switch to ${ref} — staying put`;
		return `${phase} model: ${shortRef(ref)}`;
	}

	function toggle(ctx: ExtensionContext): void {
		planMode = !planMode;
		phaseLabel = planMode ? activeRef(ctx)?.split("/").pop() ?? null : null;
		setStatus(ctx);
		ctx.ui.notify(
			planMode
				? `⏸ PLAN MODE · ${phaseLabel ?? ""} (read-only tools)`.trimEnd()
				: "Plan mode off. Full access restored.",
			"info",
		);
	}

	pi.registerCommand("plan", {
		description: "Toggle plan mode (read-only) — /plan <task> to start investigating",
		handler: async (args, ctx) => {
			const task = args.trim();
			if (!task) {
				if (!planMode) {
					if (!(await serverUp())) {
						ctx.ui.notify("llama.cpp server is down — start it: sudo systemctl start llama-cpp.", "error");
						return;
					}
					if (handover === "auto") {
						const msg = await enterPhase(ctx, "plan");
						if (msg) ctx.ui.notify(msg, "info");
					}
				}
				toggle(ctx);
				return;
			}
			if (!(await serverUp())) {
				ctx.ui.notify("llama.cpp server is down — start it: sudo systemctl start llama-cpp.", "error");
				return;
			}
			if (handover === "auto") {
				const msg = await enterPhase(ctx, "plan");
				if (msg) ctx.ui.notify(msg, "info");
			}
			if (!planMode) toggle(ctx);
			await pi.sendUserMessage(PLAN_BRIEF(task));
		},
	});

	pi.registerCommand("plan-model", {
		description: "Show/set the plan-phase model — /plan-model <provider/id>, off to untag",
		getArgumentCompletions: (prefix: string) => completeRefs(prefix),
		handler: async (args, ctx) => {
			const ref = args.trim();
			if (!ref) {
				ctx.ui.notify(`plan model: ${planModelRef ?? "(none)"}`, "info");
				return;
			}
			if (ref === "off" || ref === "clear") {
				planModelRef = null;
				ctx.ui.notify("plan model untagged.", "info");
				return;
			}
			planModelRef = ref;
			ctx.ui.notify(`plan model: ${ref}`, "info");
		},
	});

	pi.registerCommand("action-model", {
		description: "Show/set the action-phase model — /action-model <provider/id>, off to untag",
		getArgumentCompletions: (prefix: string) => completeRefs(prefix),
		handler: async (args, ctx) => {
			const ref = args.trim();
			if (!ref) {
				ctx.ui.notify(`action model: ${actionModelRef ?? "(none)"}`, "info");
				return;
			}
			if (ref === "off" || ref === "clear") {
				actionModelRef = null;
				ctx.ui.notify("action model untagged.", "info");
				return;
			}
			actionModelRef = ref;
			ctx.ui.notify(`action model: ${ref}`, "info");
		},
	});

	pi.registerCommand("phase-models", {
		description: "Show plan/action model tags, active model, and handover mode",
		handler: async (_args, ctx) => {
			ctx.ui.notify(
				`plan: ${planModelRef ?? "(none)"}\naction: ${actionModelRef ?? "(none)"}\n` +
					`active: ${activeRef(ctx) ?? "(none)"}\nhandover: ${handover}`,
				"info",
			);
		},
	});

	pi.registerCommand("model-handover", {
		description: "Show/set plan→action handover — /model-handover auto|manual",
		getArgumentCompletions: (prefix: string) => {
			const items = ["auto", "manual"]
				.filter((v) => matchesPrefix(v, prefix))
				.map((v) => ({ value: v, label: v }));
			return items.length > 0 ? items : null;
		},
		handler: async (args, ctx) => {
			const v = args.trim().toLowerCase();
			if (!v) {
				ctx.ui.notify(`handover: ${handover}`, "info");
				return;
			}
			if (v !== "auto" && v !== "manual") {
				ctx.ui.notify("Usage: /model-handover auto|manual", "warning");
				return;
			}
			handover = v;
			ctx.ui.notify(`handover: ${handover}`, "info");
		},
	});

	pi.registerCommand("implement", {
		description: "Run .ai/plan.md in a fresh session on the action model",
		handler: async (_args, ctx) => {
			let planText = "";
			try {
				planText = readFileSync(`${ctx.cwd}/.ai/plan.md`, "utf-8").trim();
			} catch {
				// handled below
			}
			if (!planText) {
				ctx.ui.notify("No .ai/plan.md here — run /plan <task> first.", "error");
				return;
			}
			if (!(await serverUp())) {
				ctx.ui.notify("llama.cpp server is down — start it: sudo systemctl start llama-cpp.", "error");
				return;
			}
			// Handover happens when implementation begins, not at approval.
			if (handover === "auto") {
				const msg = await enterPhase(ctx, "action");
				if (msg) ctx.ui.notify(msg, "info");
			}
			planMode = false;
			phaseLabel = shortRef(actionModelRef ?? activeRef(ctx) ?? "");
			setStatus(ctx);
			try {
				const result = await ctx.newSession({
					setup: async (sessionManager) => {
						sessionManager.appendCustomMessageEntry(
							"two-model-approved-plan",
							"## Approved implementation plan\n\nSee .ai/plan.md (also .ai/summary.md, .ai/findings.md if present).",
							false,
							{ source: ".ai/plan.md" },
						);
					},
					withSession: async (nctx) => {
						await nctx.sendUserMessage(IMPLEMENT_BRIEF);
					},
				});
				if (result.cancelled) ctx.ui.notify("Implementation session cancelled.", "warning");
			} catch (e) {
				ctx.ui.notify(`Session replacement failed: ${(e as Error)?.message ?? e}`, "error");
			}
		},
	});

	try {
		pi.registerShortcut("ctrl+q", {
			description: "Toggle plan mode",
			handler: async (ctx) => {
				toggle(ctx);
			},
		});
	} catch {
		// Shortcut taken — /plan still works.
	}

	// Plan-mode tool guard: edit/write only under .ai/, bash read-only only.
	// Tools stay visible so the model can still write the plan artifact.
	pi.on("tool_call", async (event, ctx) => {
		if (!planMode) return;
		if (event.toolName === "edit" || event.toolName === "write") {
			const raw = (event.input as Record<string, unknown>).path;
			if (typeof raw !== "string" || !underAiDir(raw, ctx.cwd)) {
				return {
					block: true,
					reason:
						"PLAN MODE is read-only: edits are only allowed under .ai/ (plan, summary, findings).",
				};
			}
			return;
		}
		if (event.toolName === "bash") {
			const command = (event.input as Record<string, unknown>).command;
			if (typeof command === "string" && !isReadOnlyBash(command)) {
				return {
					block: true,
					reason: "PLAN MODE allows read-only shell commands only (ls, cat, grep, git log/diff/status…).",
				};
			}
		}
	});

	// Fresh session = full tools, no stale mode. Footer reflects active model.
	// Also refresh the model-ref cache for argument completion.
	pi.on("session_start", async (_event, ctx) => {
		planMode = false;
		phaseLabel = null;
		setStatus(ctx);
		try {
			const all = ctx.modelRegistry.getAll();
			if (Array.isArray(all) && all.length > 0) {
				cachedRefs = all.map((m) => `${m.provider}/${m.id}`);
			}
		} catch {
			// keep seeded fallback list
		}
	});
}
