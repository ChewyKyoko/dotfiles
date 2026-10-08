/**
 * snapshot.ts — pre-edit file backups for MiniCPM5-2B.
 * Port of little-coder's checkpoint (Apache-2.0), trimmed: no session
 * tracking map, just first-write-wins per process run.
 *
 * Before the first edit/write of a file, its contents go to
 * ~/.pi/snapshots/<basename>_<mtime>.bak. Small models mangle files;
 * this makes every mangling reversible in one cp.
 * Set SCAFFOLD_SNAPSHOT=0 to disable.
 */
import type { ExtensionAPI } from "@earendil-works/pi-coding-agent";
import { existsSync, mkdirSync, readFileSync, writeFileSync, statSync } from "node:fs";
import { join, basename } from "node:path";
import { homedir } from "node:os";
import { normalizePath } from "./lib/shared.ts";

const ENABLED = process.env.SCAFFOLD_SNAPSHOT !== "0";

function snapDir(): string {
  const d = join(homedir(), ".pi", "snapshots");
  if (!existsSync(d)) mkdirSync(d, { recursive: true });
  return d;
}

export default function (pi: ExtensionAPI) {
  if (!ENABLED) return;
  const done = new Set<string>();
  pi.on("session_start", async () => {
    done.clear();
  });
  pi.on("tool_call", async (event, ctx) => {
    if (event.toolName !== "edit" && event.toolName !== "write") return;
    const raw = (event.input as Record<string, unknown>).path;
    if (typeof raw !== "string") return;
    const abs = normalizePath(ctx.cwd, raw);
    if (!abs || done.has(abs) || !existsSync(abs)) return;
    done.add(abs);
    try {
      const body = readFileSync(abs);
      const stamp = statSync(abs).mtimeMs.toString(36).replace(".", "");
      const name = `${basename(abs)}_${stamp}.bak`.slice(-120);
      writeFileSync(join(snapDir(), name), body);
    } catch {
      // backup best-effort only; never block the edit for it
    }
  });
}
