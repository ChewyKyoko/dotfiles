/**
 * watchdog.ts — mid-run context watchdog for MiniCPM5-2B.
 * Shares the SCAFFOLD_GUARDS flag with guards.ts so the benchmark
 * matrix stays clean (A–C off, D–F on).
 *
 * Pi only compacts at user-turn boundaries; a long autonomous run can blow
 * past the window without ever yielding. This watches live usage at every
 * turn boundary and triggers pi's own compaction once usage crosses
 * SCAFFOLD_COMPACT_AT_PERCENT (default 80, <=0 or >=100 disables).
 * Cooldown: at most one trigger per 3 turns; never while streaming.
 */
import type { ExtensionAPI } from "@earendil-works/pi-coding-agent";
import { shouldCompactNow } from "./lib/shared.ts";

const ENABLED = process.env.SCAFFOLD_GUARDS !== "0";
const THRESHOLD = Number(process.env.SCAFFOLD_COMPACT_AT_PERCENT ?? "80") || 80;
const COOLDOWN_TURNS = 3;

export default function (pi: ExtensionAPI) {
  if (!ENABLED) return;

  let turnsSinceCompact = COOLDOWN_TURNS;

  pi.on("session_start", async () => {
    turnsSinceCompact = COOLDOWN_TURNS;
  });

  pi.on("turn_start", async (_event, ctx) => {
    turnsSinceCompact++;
    if (turnsSinceCompact < COOLDOWN_TURNS) return;
    let percent: number | null = null;
    try {
      percent = ctx.getContextUsage()?.percent ?? null;
    } catch {
      return;
    }
    if (!shouldCompactNow(percent, THRESHOLD)) return;
    turnsSinceCompact = 0;
    try {
      ctx.compact();
    } catch {
      // compaction unavailable here; pi's boundary paths still apply
    }
  });
}
