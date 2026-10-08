/**
 * minicpm-guards.ts — hard guards for MiniCPM5-2B. Blocks with retry recipes;
 * never merely suggests. Set SCAFFOLD_GUARDS=0 to disable (benchmark config A).
 *
 * Covers: read-guard (nonexistent paths), read-guard-edit (read-first),
 * write-guard (no clobber via write), tool-gating (arg validation +
 * consecutive-repeat detection), output validators (em-dash repair).
 *
 * Complements pi-small-model-addons (which aborts runaway loops and guards
 * writes at its own layer); this file adds read-first enforcement,
 * read-path validation, and arg checks the addon does not perform.
 */
import type { ExtensionAPI } from "@earendil-works/pi-coding-agent";
import { existsSync } from "node:fs";
import {
  normalizePath,
  validateToolCall,
  stableKey,
  checkRepeat,
  checkTurnCap,
  repairEmDash,
  hasEmDash,
  stripAnsi,
  decideEditNeedsRead,
  decideWriteClobber,
} from "./lib/shared.ts";

const ENABLED = process.env.SCAFFOLD_GUARDS !== "0";
const LOOP_THRESHOLD = 3;
const MAX_TURNS = Number(process.env.SCAFFOLD_MAX_TURNS ?? "40") || 40;

export default function (pi: ExtensionAPI) {
  if (!ENABLED) return;

  const readPaths = new Set<string>();
  const callHistory: string[] = [];
  let turnsThisRun = 0;
  // No-progress abort: turns that learn nothing new (no new read path,
  // no edit/write) mean the model is circling. 6 is enough for a real
  // look-around; beyond that it is a loop, so stop and ask the human.
  let lastProgressTurn = 0;
  const NO_PROGRESS_LIMIT = 6;

  pi.on("session_start", async () => {
    turnsThisRun = 0;
    lastProgressTurn = 0;
    warned = false;
    readPaths.clear();
    callHistory.length = 0;
  });

  // Turn-cap: stop runaway runs before they burn the whole window.
  // One warning 5 turns out, so the model lands a final answer instead
  // of dying mid-thought at the cap.
  let warned = false;
  pi.on("turn_start", async (_event, ctx) => {
    turnsThisRun++;
    if (!warned && MAX_TURNS > 5 && turnsThisRun === MAX_TURNS - 5) {
      warned = true;
      try {
        await pi.sendUserMessage(
          `5 turns left before the ${MAX_TURNS}-turn cap stops this run. Wrap up now: final tool calls, then a short closing reply.`,
          { deliverAs: "followUp" },
        );
      } catch {
        // ignore UI errors on the way out
      }
    }
    if (checkTurnCap(turnsThisRun, MAX_TURNS)) {
      try {
        ctx.ui.notify(`Turn limit reached (${MAX_TURNS}) — stopping this run.`, "warning");
      } catch {
        // ignore UI errors on the way out
      }
      ctx.abort();
    }
    if (turnsThisRun - lastProgressTurn >= NO_PROGRESS_LIMIT) {
      try {
        ctx.ui.notify("No new files read or written for 6 turns — stopping. Ask the user what they want.", "warning");
      } catch {
        // ignore UI errors on the way out
      }
      // Reset so the user's next message gets a fresh window instead
      // of instantly tripping the same abort. The total turn cap above
      // stays put as the backstop.
      lastProgressTurn = turnsThisRun;
      ctx.abort();
    }
  });

  pi.on("tool_call", async (event, ctx) => {
    if (event.toolName !== "read" && event.toolName !== "edit" && event.toolName !== "write" && event.toolName !== "bash") {
      return;
    }
    const input = event.input as Record<string, unknown>;

    // 1. Arg validation (tool-gating).
    const checked = validateToolCall(event.toolName, input);
    if (!checked.allow) return { block: true as const, reason: checked.reason };

    // 2. Consecutive-repeat detection (loop-guard).
    const key = stableKey(event.toolName, input);
    const looped = checkRepeat(callHistory, key, LOOP_THRESHOLD);
    callHistory.push(key);
    if (callHistory.length > 40) callHistory.splice(0, callHistory.length - 40);
    if (!looped.allow) return { block: true as const, reason: looped.reason };

    // 3. read-guard: path must exist.
    if (event.toolName === "read") {
      const abs = normalizePath(ctx.cwd, input.path as string);
      if (abs === undefined || !existsSync(abs)) {
        return { block: true as const, reason: `read: '${input.path as string}' does not exist. Check the path with ls first, then retry.` };
      }
      return;
    }

    // 4. read-guard-edit: existing files must be read first.
    if (event.toolName === "edit") {
      const abs = normalizePath(ctx.cwd, input.path as string) ?? String(input.path);
      const d = decideEditNeedsRead(readPaths.has(abs), existsSync(abs), abs);
      if (!d.allow) return { block: true as const, reason: d.reason };
      return;
    }

    // 5. write-guard: refuse to clobber existing files via write.
    if (event.toolName === "write") {
      const abs = normalizePath(ctx.cwd, input.path as string);
      const d = decideWriteClobber(abs !== undefined && existsSync(abs), abs ?? String(input.path));
      if (!d.allow) return { block: true as const, reason: d.reason };
    }
  });

  pi.on("tool_result", async (event, ctx) => {
    // Remember successful reads (read-guard-edit allowlist). A newly
    // seen path, or any edit/write, counts as progress for the
    // no-progress abort.
    if ((event.toolName === "edit" || event.toolName === "write") && !event.isError) {
      lastProgressTurn = turnsThisRun;
    }
    if ((event.toolName === "read" || event.toolName === "edit" || event.toolName === "write") && !event.isError) {
      const raw = (event.input as Record<string, unknown>).path;
      if (typeof raw === "string") {
        const abs = normalizePath(ctx.cwd, raw);
        if (abs !== undefined) {
          if (!readPaths.has(abs)) lastProgressTurn = turnsThisRun;
          readPaths.add(abs);
        }
      }
    }
    // Strip ANSI escapes from bash output: colors and spinner codes waste
    // tokens and confuse small models. Untouched results pass through as-is
    // so structured content is preserved.
    if (event.toolName === "bash" && Array.isArray(event.content)) {
      let changed = false;
      const content = (event.content as Array<Record<string, unknown>>).map((b) => {
        if (b && b.type === "text" && typeof b.text === "string") {
          const clean = stripAnsi(b.text);
          if (clean !== b.text) {
            changed = true;
            return { ...b, text: clean };
          }
        }
        return b;
      });
      if (changed) return { content: content as never };
    }
  });

  // Output validator: repair em-dashes in assistant text when safe.
  pi.on("message_end", async (event) => {
    const m = event.message as unknown as { role?: string; content?: unknown };
    if (!m || m.role !== "assistant" || !Array.isArray(m.content)) return;
    let changed = false;
    const content = (m.content as Array<Record<string, unknown>>).map((b) => {
      if (b && b.type === "text" && typeof b.text === "string" && hasEmDash(b.text)) {
        changed = true;
        return { ...b, text: repairEmDash(b.text) };
      }
      return b;
    });
    if (changed) return { message: { ...m, content } as never };
  });
}
