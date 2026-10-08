/**
 * think.ts — bounded reasoning nudges for MiniCPM5-2B.
 * Set SCAFFOLD_THINK=0 to disable (benchmark configs A–E).
 *
 * Pi already caps thinking tokens via the low thinking level; this module
 * handles the failure mode budgets can't fix: turns with zero actions.
 * Long text with no tool calls is dithering, not progress — a 2B model
 * can restate the same indecision for twenty turns straight.
 * After MAX_IDLE_TURNS consecutive no-call turns it sends one steer:
 * act, or ask the user exactly one question, then stop.
 *
 * Tune: SCAFFOLD_THINK_BUDGET_CHARS (default 7000 ≈ 2000 tokens),
 * SCAFFOLD_THINK_MAX_IDLE_TURNS (default 2).
 */
import type { ExtensionAPI } from "@earendil-works/pi-coding-agent";
import { decideNudge } from "./lib/shared.ts";

const ENABLED = process.env.SCAFFOLD_THINK !== "0";
const BUDGET_CHARS = Number(process.env.SCAFFOLD_THINK_BUDGET_CHARS ?? "7000") || 7000;
const MAX_IDLE_TURNS = Number(process.env.SCAFFOLD_THINK_MAX_IDLE_TURNS ?? "2") || 2;

export default function (pi: ExtensionAPI) {
  if (!ENABLED) return;

  let idleTurns = 0;

  pi.on("turn_end", async (event) => {
    const ev = event as { message?: unknown; stopReason?: string };
    // Aborted or errored turns are legitimately empty. Steering on them
    // lectures the next prompt about a failure that was never the model's.
    if (ev.stopReason === "aborted" || ev.stopReason === "error") {
      idleTurns = 0;
      return;
    }
    const msg = ev.message as
      | { content?: Array<{ type?: string; thinking?: string; text?: string }> }
      | undefined;
    const content = Array.isArray(msg?.content) ? (msg.content as Array<{ type?: string; thinking?: string; text?: string }>) : [];
    let thinkingChars = 0;
    let toolCalls = 0;
    for (const b of content) {
      if (!b) continue;
      if (typeof b.thinking === "string") thinkingChars += b.thinking.length;
      if (b.type === "toolCall") toolCalls++;
    }
    // No tool calls = idling, however long the text. Text without
    // action is the dithering loop; only a call counts as progress.
    if (toolCalls === 0) idleTurns++;
    else idleTurns = 0;
    const d = decideNudge(idleTurns, thinkingChars, { maxIdleTurns: MAX_IDLE_TURNS, budgetChars: BUDGET_CHARS });
    if (d.nudge) {
      idleTurns = 0;
      await pi.sendUserMessage(
        "No tool calls for several turns. Commit now: make the single most useful tool call, or ask the user exactly one clarifying question and stop.",
        { deliverAs: "followUp" },
      );
    }
  });

  pi.on("session_start", async () => {
    idleTurns = 0;
  });
}
