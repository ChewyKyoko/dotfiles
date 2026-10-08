/**
 * state.ts — compact external task state + success-claim verification.
 * Set SCAFFOLD_STATE=0 to disable (benchmark config A/B/C).
 *
 * State lives in <cwd>/.ai/minicpm-state.json (written only on test results,
 * edits, and decisions — never the full history), so it survives compaction
 * and reloads. The state-sync skill text (via skill-inject) teaches the model
 * the schema; this file maintains the evidence fields deterministically.
 *
 * quality-monitor: assistant success claims ("fixed", "tests pass", …) are
 * checked against recorded test evidence. Unsupported claims get exactly one
 * correction per edit; supported claims pass silently.
 */
import type { ExtensionAPI } from "@earendil-works/pi-coding-agent";
import {
  emptyState,
  isTestCommand,
  checkClaim,
  loadStateFile,
  saveStateFile,
  pushUnique,
  type TaskState,
} from "./lib/shared.ts";

const ENABLED = process.env.SCAFFOLD_STATE !== "0";

export default function (pi: ExtensionAPI) {
  if (!ENABLED) return;

  let st: TaskState = emptyState();
  let cwd = "";
  let lastEditAt = 0;
  let lastTestAt = 0;
  let lastTestOk = false;
  let lastWarnAt = 0;

  pi.on("session_start", async (_event, ctx) => {
    cwd = ctx.cwd;
    st = await loadStateFile(cwd);
    lastEditAt = 0;
    lastTestAt = 0;
    lastTestOk = st.testStatus === "pass";
    lastWarnAt = 0;
  });

  pi.on("tool_result", async (event, ctx) => {
    if (!cwd) cwd = ctx.cwd;
    const input = event.input as Record<string, unknown>;
    const now = Date.now();
    let dirty = false;

    if ((event.toolName === "edit" || event.toolName === "write") && !event.isError) {
      const p = typeof input.path === "string" ? input.path : "";
      if (p) {
        st.changed = pushUnique(st.changed, p);
        st.testStatus = "unknown";
        dirty = true;
      }
      lastEditAt = now;
    }
    if (event.toolName === "read" && !event.isError && typeof input.path === "string") {
      const before = st.inspected.length;
      st.inspected = pushUnique(st.inspected, input.path);
      if (st.inspected.length !== before) dirty = true;
    }
    if (event.toolName === "bash" && typeof input.command === "string" && isTestCommand(input.command)) {
      lastTestAt = now;
      lastTestOk = !event.isError;
      st.testStatus = event.isError ? "fail" : "pass";
      dirty = true;
    }
    if (dirty) await saveStateFile(cwd, st);
  });

  pi.on("message_end", async (event) => {
    const m = event.message as unknown as { role?: string; content?: unknown; stopReason?: string };
    if (!m || m.role !== "assistant" || !Array.isArray(m.content)) return;
    if (m.stopReason === "aborted" || m.stopReason === "error") return;
    const text = (m.content as Array<{ type?: string; text?: string }>)
      .filter((b) => b && b.type === "text" && typeof b.text === "string")
      .map((b) => b.text as string)
      .join("\n");
    if (!text) return;
    const v = checkClaim(text, { lastTestAt, lastEditAt, lastTestOk });
    if (!v.ok && lastEditAt > lastWarnAt) {
      lastWarnAt = Date.now();
      // followUp: safe whether the agent is idle or still streaming.
      await pi.sendUserMessage(v.correction ?? "Verify before claiming success.", { deliverAs: "followUp" });
    }
  });
}
