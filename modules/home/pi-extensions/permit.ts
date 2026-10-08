/**
 * permit.ts — bash permission gate for MiniCPM5-2B.
 * Port of little-coder's permission-gate (Apache-2.0) minus the parts
 * pi already handles. Set SCAFFOLD_PERMIT=accept-all to skip (controlled
 * environments only); anything else means auto.
 *
 * Judges every segment of a chain, not just the first. Refusals carry a
 * retry recipe because the message is what changes model behavior.
 */
import type { ExtensionAPI } from "@earendil-works/pi-coding-agent";
import { judgeBash } from "./lib/shared.ts";

const MODE = process.env.SCAFFOLD_PERMIT ?? "auto";
const ENABLED = MODE !== "accept-all";

export default function (pi: ExtensionAPI) {
  if (!ENABLED) return;
  pi.on("tool_call", async (event) => {
    if (event.toolName !== "bash") return;
    const input = event.input as Record<string, unknown>;
    if (typeof input.command !== "string") return;
    const j = judgeBash(input.command);
    if (!j.allow) return { block: true as const, reason: j.reason ?? "Refused." };
  });
}
