/**
 * skills.ts — forced + dynamic skill injection (plus per-tool usage cards).
 *
 * SCAFFOLD_SKILLS=off    → register nothing (benchmark config A)
 * SCAFFOLD_SKILLS=forced → forced core skills only (benchmark config B)
 * anything else         → forced + dynamic selection (default)
 *
 * Injection happens in before_agent_start as a tail message (display:false),
 * so the static system prompt prefix stays cache-friendly. The input prompt
 * object is never rewritten (tested).
 */
import type { ExtensionAPI } from "@earendil-works/pi-coding-agent";
import { readdirSync, readFileSync, existsSync } from "node:fs";
import { join, dirname } from "node:path";
import { fileURLToPath } from "node:url";
import {
  derivePhase,
  composeSkills,
  buildInjection,
  pickToolCard,
  makeDedupe,
  statePath,
  stateSummary,
  emptyState,
  type NormEvent,
  type Phase,
  type Skill,
} from "./lib/shared.ts";

const MODE = process.env.SCAFFOLD_SKILLS ?? "all";
const ENABLED = MODE !== "off";

function skillsDir(sub: string): string {
  const cands: string[] = [];
  try {
    cands.push(join(dirname(fileURLToPath(import.meta.url)), "lib", sub));
  } catch {
    // ignore, fall through to HOME-based path
  }
  const home = process.env.HOME ?? "";
  if (home) cands.push(join(home, ".pi", "agent", "extensions", "lib", sub));
  for (const d of cands) {
    try {
      if (d && existsSync(d)) return d;
    } catch {
      // try next
    }
  }
  return "";
}

function loadSkills(): Map<string, Skill> {
  return loadDir("skills");
}

function loadToolCards(): Map<string, Skill> {
  return loadDir("skills/tools");
}

function loadDir(sub: string): Map<string, Skill> {
  const out = new Map<string, Skill>();
  const dir = skillsDir(sub);
  if (!dir || !existsSync(dir)) return out;
  for (const f of readdirSync(dir)) {
    if (!f.endsWith(".md")) continue;
    const name = f.slice(0, -3);
    try {
      out.set(name, { name, text: readFileSync(join(dir, f), "utf-8").trim() });
    } catch {
      // skip unreadable skill files
    }
  }
  return out;
}

function recentToolsKey(history: NormEvent[]): string[] {
  return history.filter((e) => e.kind === "tool").map((e) => e.name ?? "").filter(Boolean);
}

export default function (pi: ExtensionAPI) {
  if (!ENABLED) return;
  const skills = loadSkills();
  const toolCards = loadToolCards();
  const recent: NormEvent[] = [];
  let lastError = "";
  // Tail blocks persist in the conversation; resending an identical one
  // every turn piles up copies for nothing.
  const dedupe = makeDedupe();

  pi.on("tool_call", async (event) => {
    recent.push({ kind: "tool", name: event.toolName });
    if (recent.length > 20) recent.splice(0, recent.length - 20);
  });

  pi.on("tool_result", async (event) => {
    const input = event.input as Record<string, unknown>;
    if (event.isError) {
      const cmd = event.toolName === "bash" && typeof input.command === "string" ? input.command : event.toolName;
      lastError = String(cmd).slice(0, 200);
    }
    if (event.toolName === "bash" && typeof input.command === "string") {
      const last = recent[recent.length - 1];
      if (last && last.kind === "tool" && last.name === "bash") last.text = input.command;
    }
  });

  pi.on("session_start", async () => {
    recent.length = 0;
    lastError = "";
    dedupe.reset();
  });

  pi.on("before_agent_start", async (event) => {
    const task: string = (event as { prompt?: string }).prompt ?? "";
    const phase: Phase = derivePhase(recent);
    // state-sync only earns its tokens when the state file actually says something.
    let extra: string[] | undefined;
    try {
      const { readFileSync } = await import("node:fs");
      const st = JSON.parse(readFileSync(statePath(process.cwd()), "utf-8"));
      if (stateSummary({ ...emptyState(), ...st })) extra = ["state-sync"];
    } catch {
      // no usable state file — skip
    }
    const recentNames = recent.filter((e) => e.kind === "tool").map((e) => e.name ?? "");
    const cardName = pickToolCard(recentNames, lastError);
    const card = cardName ? toolCards.get(cardName) : undefined;
    const composed = composeSkills({
      task,
      phase,
      lastError,
      recentTools: recentNames,
      skills,
      dynamic: MODE === "all",
      extra,
      toolCard: card,
    });
    lastError = "";
    if (composed.tail && !dedupe.send(composed.tail)) return;
    const out = buildInjection(
      composed.tail ? [composed.tail] : [],
      composed.injected.length,
    );
    if (out) return out;
  });
}
