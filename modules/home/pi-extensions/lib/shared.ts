/**
 * minicpm-lib/shared.ts — pure, dependency-free logic for the MiniCPM5-2B
 * scaffold. No pi imports here so node --test can exercise everything.
 *
 * Sections: paths, tool-gating, loop detection, validators, phase,
 * state file, skill loading/selection, claim check, thinking nudge,
 * shell-gate (whitelist + chain + redirect + inline-code), inject dedupe.
 *
 * Shell-gate design adapted from little-coder's permission-gate
 * (Apache-2.0, github.com/itayinbarr/little-coder): a speed bump against
 * a small model taking a wrong turn, not a sandbox.
 */

// ---------------------------------------------------------------- paths ---

export function normalizePath(cwd: string, raw: string): string | undefined {
  if (typeof raw !== "string") return undefined;
  let p = raw.trim();
  if (!p) return undefined;
  if (p.startsWith("file://")) p = p.slice("file://".length);
  if (p === "~" || p.startsWith("~/")) p = (process.env.HOME || cwd) + p.slice(1);
  if (p.startsWith("@")) {
    const rest = p.slice(1).replace(/^\/+/, "");
    p = `${cwd}/${rest}`;
  }
  if (!p.startsWith("/")) p = `${cwd}/${p}`;
  const parts = p.split("/").filter((s) => s !== "" && s !== ".");
  const stack: string[] = [];
  for (const s of parts) {
    if (s === "..") stack.pop();
    else stack.push(s);
  }
  return "/" + stack.join("/");
}

// ---------------------------------------------------------- tool-gating ---

export interface ToolDecision {
  allow: boolean;
  reason?: string;
}

const PATH_TOOLS = new Set(["read", "edit", "write"]);

/** read-guard-edit core: block edits to existing files never read. */
export function decideEditNeedsRead(wasRead: boolean, targetExists: boolean, target: string): ToolDecision {
  if (!wasRead && targetExists) {
    return {
      allow: false,
      reason: `File must be read first before edit — ${target} has not been read in this session. Read it, then retry with exact old_string.`,
    };
  }
  return { allow: true };
}

/** write-guard core: block clobbering existing files via write. */
export function decideWriteClobber(targetExists: boolean, target: string): ToolDecision {
  if (targetExists) {
    return {
      allow: false,
      reason: `write refuses on existing files — ${target} already exists. Use edit with exact old_string instead.`,
    };
  }
  return { allow: true };
}

/** Required-argument + path-sanity check. Returns allow or a retry recipe. */
export function validateToolCall(toolName: string, input: unknown): ToolDecision {
  if (typeof input !== "object" || input === null || Array.isArray(input)) {
    return { allow: false, reason: `Malformed ${toolName} call: arguments must be an object. Retry with proper arguments.` };
  }
  const args = input as Record<string, unknown>;
  if (toolName === "bash") {
    if (typeof args.command !== "string" || args.command.trim() === "") {
      return { allow: false, reason: "Malformed bash call: 'command' must be a non-empty string. Retry." };
    }
    return { allow: true };
  }
  if (PATH_TOOLS.has(toolName)) {
    const p = (args as Record<string, unknown>).path;
    if (typeof p !== "string" || p.trim() === "") {
      return { allow: false, reason: `Malformed ${toolName} call: 'path' must be a non-empty string. Retry.` };
    }
    if (p.includes("\0")) {
      return { allow: false, reason: `Impossible path for ${toolName}: contains null bytes. Retry with a real path.` };
    }
    if (p.trim() === "/") {
      return { allow: false, reason: `Impossible path for ${toolName}: "/" is not a file. Retry with a real path.` };
    }
    return { allow: true };
  }
  return { allow: true };
}

export function stableKey(toolName: string, input: unknown): string {
  return `${toolName}:${JSON.stringify(input ?? null)}`;
}

/** Exact-consecutive-repeat detector. Fires on the Nth identical call. */
export function checkRepeat(history: string[], key: string, threshold = 3): ToolDecision {
  let n = 0;
  for (let i = history.length - 1; i >= 0; i--) {
    if (history[i] !== key) break;
    n++;
  }
  if (n + 1 >= threshold) {
    return {
      allow: false,
      reason: `Stuck: same ${key.split(":")[0]} call ${threshold} times in a row with no progress. Stop, re-read the error/output, and change approach (different file, narrower command, or verify an assumption first).`,
    };
  }
  return { allow: true };
}

/** Turn-cap core: true when the run must stop. */
export function checkTurnCap(turnsThisRun: number, cap: number): boolean {
  return cap > 0 && turnsThisRun > cap;
}

/** Context-watchdog core: compact once usage crosses threshold percent. */
export function shouldCompactNow(percent: number | null, threshold: number): boolean {
  if (threshold <= 0 || threshold >= 100) return false;
  if (percent === null || percent === undefined) return false;
  return percent >= threshold;
}

// ------------------------------------------------------------ validators ---

export function hasEmDash(s: string): boolean {
  return s.includes("—");
}

/** Strip ANSI escape sequences (colors, cursor moves, hyperlinks) from tool output. */
export function stripAnsi(s: string): string {
  return (
    s
      // CSI sequences: ESC [ ... letter
      .replace(/\x1b\[[0-9;?]*[a-zA-Z]/g, "")
      // OSC sequences: ESC ] ... BEL
      .replace(/\x1b\][^\x07]*\x07/g, "")
      // leftover carriage returns from progress spinners
      .replace(/\r/g, "")
  );
}

/** Repair em-dashes when safe (prose). Code spans are left to the model. */
export function repairEmDash(s: string): string {
  return s.split("—").join("-");
}

export function isValidJson(s: string): boolean {
  try {
    JSON.parse(s);
    return true;
  } catch {
    return false;
  }
}

export function isNonEmpty(s: string): boolean {
  return s.trim().length > 0;
}

export function missingFields(obj: unknown, fields: string[]): string[] {
  if (typeof obj !== "object" || obj === null) return [...fields];
  const o = obj as Record<string, unknown>;
  return fields.filter((f) => o[f] === undefined || o[f] === null || o[f] === "");
}

// ----------------------------------------------------------------- phase ---

export type Phase = "PLANNING" | "INSPECTING" | "EDITING" | "TESTING" | "RECOVERING" | "DONE";

export interface NormEvent {
  kind: "tool" | "text" | "error";
  name?: string;
  ok?: boolean;
  text?: string;
}

const TEST_CMD = /(npm test|pytest|vitest|go test|cargo test|make (test|check)|tsc --noEmit|nix build)/;

export function isTestCommand(cmd: string): boolean {
  return TEST_CMD.test(cmd);
}

/** Derive phase from recent normalized activity (stateless: recomputed per turn). */
export function derivePhase(recent: NormEvent[]): Phase {
  if (recent.length === 0) return "PLANNING";
  const tools = recent.filter((e) => e.kind === "tool").map((e) => e.name ?? "");
  const errors = recent.filter((e) => e.kind === "error").length;
  const lastTest = [...recent].reverse().find((e) => e.kind === "tool" && e.name === "bash" && e.text && isTestCommand(e.text));
  const edits = recent.filter((e) => e.kind === "tool" && (e.name === "edit" || e.name === "write")).length;
  const reads = recent.filter((e) => e.kind === "tool" && (e.name === "read" || e.name === "ls" || e.name === "grep" || e.name === "find")).length;
  if (errors > 0) return "RECOVERING";
  if (lastTest) return lastTest.ok === false ? "RECOVERING" : "TESTING";
  if (edits > 0) return "TESTING";
  if (tools.length > 0 && reads === tools.length) return "INSPECTING";
  if (tools.length > 0) return "EDITING";
  return "PLANNING";
}

// ----------------------------------------------------------------- state ---

export interface TaskState {
  goal: string;
  phase: Phase;
  action: string;
  inspected: string[];
  changed: string[];
  decisions: string[];
  failedAttempts: string[];
  testStatus: "unknown" | "pass" | "fail";
  blocker: string;
  nextAction: string;
}

export const STATE_FILE = "minicpm-state.json";

export function statePath(cwd: string): string {
  const slash = cwd.endsWith("/") ? "" : "/";
  return `${cwd}${slash}.ai/${STATE_FILE}`;
}

export function emptyState(): TaskState {
  return {
    goal: "", phase: "PLANNING", action: "", inspected: [], changed: [],
    decisions: [], failedAttempts: [], testStatus: "unknown", blocker: "", nextAction: "",
  };
}

export function pushUnique(list: string[], v: string, cap = 40): string[] {
  if (!list.includes(v)) list.push(v);
  return list.slice(-cap);
}

export async function loadStateFile(cwd: string): Promise<TaskState> {
  const { readFileSync } = await import("node:fs");
  try {
    const raw = readFileSync(statePath(cwd), "utf-8");
    const p = JSON.parse(raw) as Partial<TaskState>;
    return { ...emptyState(), ...p };
  } catch {
    return emptyState();
  }
}

export async function saveStateFile(cwd: string, st: TaskState): Promise<void> {
  const { mkdirSync, writeFileSync } = await import("node:fs");
  try {
    const slash = cwd.endsWith("/") ? "" : "/";
    mkdirSync(`${cwd}${slash}.ai`, { recursive: true });
    writeFileSync(statePath(cwd), JSON.stringify(st, null, 1));
  } catch {
    // state is best-effort; never break a run over it
  }
}

export function stateSummary(s: TaskState): string {
  if (!s.goal && s.inspected.length === 0 && s.changed.length === 0) return "";
  const lines = [`goal: ${s.goal || "-"}`, `phase: ${s.phase}`];
  if (s.action) lines.push(`action: ${s.action}`);
  if (s.blocker) lines.push(`blocker: ${s.blocker}`);
  if (s.nextAction) lines.push(`next: ${s.nextAction}`);
  lines.push(`test: ${s.testStatus}`);
  return lines.join("\n");
}

// ---------------------------------------------------------------- skills ---

export interface Skill {
  name: string;
  text: string;
}

export const FORCED_SKILLS = ["read-first", "small-diff", "test-it", "prove-it"];

export interface ComposeInput {
  task: string;
  phase: Phase;
  lastError: string;
  recentTools: string[];
  skills: Map<string, Skill>;
  dynamic: boolean;
  maxDynamic?: number;
  /** Skill names to force-include in addition to forced + dynamic picks. */
  extra?: string[];
  /** Tool card to append; consumes one dynamic slot. */
  toolCard?: Skill | undefined;
}

export interface ComposeOutput {
  /** Tail message for before_agent_start. Never touches the system prompt. */
  tail: string;
  injected: string[];
}

/** Assemble forced (+ optionally dynamic) skill texts. Pure; system prompt not involved. */
export function composeSkills(inp: ComposeInput): ComposeOutput {
  const parts: string[] = [];
  const injected: string[] = [];
  for (const name of FORCED_SKILLS) {
    const s = inp.skills.get(name);
    if (s) {
      parts.push(s.text);
      injected.push(name);
    }
  }
  if (inp.dynamic) {
    const picked = selectSkills({
      task: inp.task,
      phase: inp.phase,
      lastError: inp.lastError,
      recentTools: inp.recentTools,
      available: [...inp.skills.keys()].filter((k) => !FORCED_SKILLS.includes(k)),
      max: Math.max(0, (inp.maxDynamic ?? 2) - (inp.toolCard ? 1 : 0)),
    });
    for (const name of picked) {
      const s = inp.skills.get(name);
      if (s && estimateTokens(s.text) <= 300) {
        parts.push(s.text);
        injected.push(name);
      }
    }
  }
  for (const name of inp.extra ?? []) {
    if (injected.includes(name)) continue;
    const s = inp.skills.get(name);
    if (s) {
      parts.push(s.text);
      injected.push(name);
    }
  }
  if (inp.toolCard && estimateTokens(inp.toolCard.text) <= 300) {
    parts.push(inp.toolCard.text);
    injected.push(`tool:${inp.toolCard.name}`);
  }
  return { tail: parts.join("\n\n"), injected };
}

/** Shape returned to before_agent_start: message only, never systemPrompt. */
export function buildInjection(parts: string[], count: number): { message: { customType: string; content: string; display: boolean; details: { skills: number } } } | undefined {
  if (parts.length === 0) return undefined;
  return {
    message: {
      customType: "minicpm-skills",
      content: parts.join("\n\n"),
      display: false,
      details: { skills: count },
    },
  };
}

export function estimateTokens(s: string): number {
  return Math.ceil(s.length / 4);
}

const KEYWORDS: Record<string, string[]> = {
  "break-it-down": ["implement", "feature", "add ", "refactor", "migrate", "multi-step", "plan"],
  "state-sync": [],
  "fix-it": ["error", "fail", "traceback", "exception", "broken"],
  "one-call": [],
  "safe-shell": ["bash", "shell", "command", "run ", "exec"],
  "read-smart": ["large", "huge", "big file", "long file", "read"],
  "look-first": ["unfamiliar", "new repo", "explore", "where", "find", "structure"],
  "debug": ["bug", "debug", "wrong", "unexpected", "reproduc"],
  "review-diff": ["review", "diff", "audit", "check my"],
  "no-emdash": ["write", "document", "prose", "readme", "explain"],
  "be-brief": ["summar", "explain", "describe", "brief", "short"],
  "nixos-way": [".nix", "nixos", "flake", "home-manager", "rebuild", "declarative"],
  "take-apart": ["make me", "build me", "create", "website", "vague"],
  "prove-source": ["claim", "verify", "check my", "review", "audit"],
};

const PHASE_SKILLS: Record<Phase, string[]> = {
  PLANNING: ["break-it-down", "look-first", "take-apart"],
  INSPECTING: ["read-smart", "look-first"],
  EDITING: ["one-call"],
  TESTING: ["fix-it", "prove-source"],
  RECOVERING: ["fix-it", "debug"],
  DONE: ["review-diff", "prove-source"],
};

/** Score skills for this turn. Returns at most `max` names, deterministic order. */
export function selectSkills(opts: {
  task: string;
  phase: Phase;
  lastError: string;
  recentTools: string[];
  available: string[];
  max?: number;
}): string[] {
  const max = opts.max ?? 2;
  const hay = `${opts.task} ${opts.lastError} ${opts.recentTools.join(" ")}`.toLowerCase();
  const scored: Array<{ name: string; score: number }> = [];
  for (const name of opts.available) {
    let score = 0;
    if ((PHASE_SKILLS[opts.phase] ?? []).includes(name)) score += 2;
    for (const kw of KEYWORDS[name] ?? []) {
      if (kw && hay.includes(kw)) {
        score += 1;
        break;
      }
    }
    if (name === "fix-it" && opts.lastError) score += 3;
    if (name === "one-call" && opts.recentTools.length > 0) score += 1;
    if (score > 0) scored.push({ name, score });
  }
  scored.sort((a, b) => b.score - a.score || a.name.localeCompare(b.name));
  return scored.slice(0, max).map((s) => s.name);
}

/** Tool names with usage cards. Keep in sync with lib/skills/tools/*.md. */
export const TOOL_CARDS = ["read", "edit", "write", "bash", "grep", "find", "ls"];

/**
 * Pick at most one tool card: the tool named by the last error wins,
 * otherwise the most recently used tool with a card. Null when irrelevant.
 */
export function pickToolCard(recentTools: string[], lastError: string): string | null {
  const err = lastError.toLowerCase();
  for (const t of TOOL_CARDS) {
    if (err && err.includes(t)) return t;
  }
  for (let i = recentTools.length - 1; i >= 0; i--) {
    if (TOOL_CARDS.includes(recentTools[i])) return recentTools[i];
  }
  return null;
}

// ----------------------------------------------------------------- claim ---

const SUCCESS_CLAIM = /\b(fixed|working|tests?\s+pass(?:ed|ing)?|all\s+tests?\s+pass|build\s+passes)\b/i;

export function hasSuccessClaim(text: string): boolean {
  return SUCCESS_CLAIM.test(text);
}

export interface ClaimVerdict {
  ok: boolean;
  correction?: string;
}

/** A success claim is only supported by a passing test recorded after the last edit. */
export function checkClaim(text: string, st: { lastTestAt: number; lastEditAt: number; lastTestOk: boolean }): ClaimVerdict {
  if (!hasSuccessClaim(text)) return { ok: true };
  if (st.lastTestOk && st.lastTestAt >= st.lastEditAt && st.lastEditAt > 0) return { ok: true };
  return {
    ok: false,
    correction:
      "No passing test since the last edit — run the relevant test/build first, inspect the result, and only then report success.",
  };
}

// --------------------------------------------------------------- thinking ---

export interface ThinkDecision {
  nudge: boolean;
  reason?: string;
}

/** Nudge after idleTurns turns with heavy thinking and zero tool calls. */
export function decideNudge(idleTurns: number, thinkingChars: number, opts?: { maxIdleTurns?: number; budgetChars?: number }): ThinkDecision {
  const maxIdleTurns = opts?.maxIdleTurns ?? 2;
  const budgetChars = opts?.budgetChars ?? 7000;
  if (idleTurns >= maxIdleTurns && thinkingChars >= budgetChars) {
    return {
      nudge: true,
      reason: "Thinking budget exceeded with no action — commit now: make the single most useful tool call (read a file, run a command) or answer briefly.",
    };
  }
  return { nudge: false };
}

// ------------------------------------------------------------ shell-gate ---

/**
 * Whitelisted bash prefixes. Trailing space = word boundary ("nix " allows
 * "nix build" but not "nixfoo"). Everything else is refused with a recipe.
 * Tuned for this NixOS box: nix, logs, read-only systemd, dev tools.
 */
export const SAFE_PREFIXES: readonly string[] = [
  "ls", "cat", "head", "tail", "wc", "pwd", "echo", "printf", "date",
  "which", "type", "uname", "whoami", "id", "env", "printenv",
  "git log", "git status", "git diff", "git show", "git branch",
  "git remote", "git stash list", "git tag", "git ls-files", "git rev-parse",
  "find ", "grep ", "rg ", "fd ", "jq ", "yq ", "sed ",
  "sort", "uniq", "cut ", "tr ", "awk ", "diff ", "file ", "xargs ",
  "python ", "python3 ", "node ", "node --check ",
  "df ", "du ", "free", "ps ", "top -bn",
  "nix ", "journalctl", "coredumpctl", "readlink", "realpath", "stat ",
  "lsblk", "lscpu", "sensors", "uptime", "swapon",
  "curl -I", "curl --head",
  "cp ", "mv ", "mkdir ", "touch ", "ln -s ",
  "true", "false",
];

/** systemctl is allowed read-only; control verbs need the human. */
const SYSTEMCTL_RO = new Set(["status", "is-active", "is-enabled", "list-units", "list-unit-files", "cat", "show"]);

/** Interpreter flags that execute inline code instead of a file. */
const INLINE_CODE_FLAGS: Record<string, readonly string[]> = {
  python: ["-c"], python3: ["-c"],
  node: ["-e", "--eval", "-p", "--print"], nodejs: ["-e", "--eval", "-p", "--print"],
  ruby: ["-e"], perl: ["-e", "-E"],
};

/** find actions that act instead of searching. */
const FIND_ACTIONS = new Set(["-exec", "-execdir", "-ok", "-okdir", "-delete", "-fprint", "-fprintf", "-fls"]);

/** Split a command into argv words, respecting quotes and backslashes. */
export function tokenizeSegment(segment: string): string[] {
  const out: string[] = [];
  let cur = "";
  let quote: string | null = null;
  let esc = false;
  let started = false;
  for (const ch of segment) {
    if (esc) { cur += ch; esc = false; started = true; continue; }
    if (ch === "\\") { esc = true; continue; }
    if (quote) {
      if (ch === quote) quote = null;
      else { cur += ch; started = true; }
      continue;
    }
    if (ch === "'" || ch === '"') { quote = ch; started = true; continue; }
    if (/\s/.test(ch)) {
      if (started) out.push(cur);
      cur = ""; started = false; continue;
    }
    cur += ch; started = true;
  }
  if (started) out.push(cur);
  return out;
}

/** Split a shell line into chain segments on &&, ||, |, ; and newlines. */
export function splitChain(cmd: string): string[] {
  const segs: string[] = [];
  let cur = "";
  let quote: string | null = null;
  let i = 0;
  const push = () => { if (cur.trim()) segs.push(cur.trim()); cur = ""; };
  while (i < cmd.length) {
    const ch = cmd[i];
    if (quote) {
      cur += ch;
      if (ch === quote) quote = null;
      i++;
      continue;
    }
    if (ch === "'" || ch === '"') { quote = ch; cur += ch; i++; continue; }
    if ((ch === "&" && cmd[i + 1] === "&") || (ch === "|" && cmd[i + 1] === "|")) {
      push(); i += 2; continue;
    }
    if (ch === "|") { push(); i++; continue; }
    if (ch === ";" || ch === "\n") { push(); i++; continue; }
    cur += ch; i++;
  }
  push();
  return segs;
}

/** True when the segment writes through the shell (redirects, tee, dd of=).
 * No-op sinks are allowed: 2>&1, and any redirect into /dev/null. */
function writesThroughShell(segment: string): boolean {
  let quote: string | null = null;
  for (let i = 0; i < segment.length; i++) {
    const ch = segment[i];
    if (quote) { if (ch === quote) quote = null; continue; }
    if (ch === "'" || ch === '"') { quote = ch; continue; }
    if (ch === ">") {
      const back = segment[i - 1];
      if ((back === "2" || back === "1") && /^&\d/.test(segment.slice(i + 1))) { i += 2; continue; }
      if (/^>>?\s*\/dev\/null\b/.test(segment.slice(i))) {
        const m = /^>>?\s*\/dev\/null\b/.exec(segment.slice(i));
        i += (m?.[0].length ?? 1) - 1;
        continue;
      }
      return true;
    }
    if (/^\|\s*tee\b/.test(segment.slice(i))) return true;
    if (/\bdd\s+.*\bof=/.test(segment)) return true;
  }
  return false;
}

/**
 * Reason one chain segment must be refused, or null when it passes.
 * Every segment of a chain is judged, not just the first.
 */
export function judgeSegment(segment: string): string | null {
  if (writesThroughShell(segment)) {
    return "Writing through the shell (>, >>, tee, dd of=) is refused. Use the write tool for new files, edit for existing ones.";
  }
  const words = tokenizeSegment(segment);
  if (words.length === 0) return null;
  let i = 0;
  if (words[0] === "env" || words[0] === "/usr/bin/env") {
    i = 1;
    while (i < words.length && (/^[A-Za-z_][A-Za-z0-9_]*=/.test(words[i]) || words[i] === "-i")) i++;
    if (i < words.length) {
      return `env is whitelisted for printing the environment, not for launching "${words[i]}" through it. Run the command directly.`;
    }
    return null;
  }
  const binary = (words[i].split("/").pop() ?? words[i]).toLowerCase();
  if (binary === "sudo") return "sudo is refused. State what needs root and let the human run it.";
  if (binary === "rm") return "rm is refused. State what should be deleted and let the human confirm, or use a tool-scoped path.";
  if (binary === "git") {
    const sub = (words[i + 1] ?? "").toLowerCase();
    if (["push", "pull", "fetch", "clone"].includes(sub)) {
      return `git ${sub} touches the remote or the network. Repo policy forbids it without explicit permission. Ask first.`;
    }
  }
  if (binary === "systemctl") {
    const sub = (words[i + 1] ?? "").replace(/^--user\s*/, "").toLowerCase();
    const verb = words[i + 1] === "--user" ? (words[i + 2] ?? "").toLowerCase() : sub;
    if (!SYSTEMCTL_RO.has(verb)) {
      return `systemctl ${verb || "(control verb)"} changes system state. Read-only verbs (status, is-active, list-units) are fine; for the rest, state the command and let the human run it.`;
    }
    return null;
  }
  const inline = INLINE_CODE_FLAGS[binary];
  if (inline) {
    for (let j = i + 1; j < words.length; j++) {
      const w = words[j];
      if (!w.startsWith("-") || w === "--") break;
      if (inline.includes(w)) {
        return `"${binary} ${w}" runs inline code, which can do anything including the thing just refused. Run a script file instead (${binary} script.py).`;
      }
    }
    return null;
  }
  if (binary === "find") {
    for (let j = i + 1; j < words.length; j++) {
      if (FIND_ACTIONS.has(words[j])) {
        return `find ${words[j]} acts instead of searching. Locate with find, then act with an allowed tool.`;
      }
    }
    return null;
  }
  if (binary === "sed" && words.slice(i + 1).some((w) => w === "-i" || w.startsWith("-i.") || w === "--in-place" || w.startsWith("--in-place="))) {
    return "sed -i rewrites files invisibly. Use the edit tool so the diff shows.";
  }
  const seg = segment.trimStart().toLowerCase();
  const allowed = SAFE_PREFIXES.some((p) => seg === p.trimEnd().toLowerCase() || seg.startsWith(p.toLowerCase()));
  if (!allowed) {
    return `"${binary}" is not whitelisted. If it only reads, say what it does and ask for it to be allowed; if it changes state, let the human run it.`;
  }
  return null;
}

/** Judge a full bash command: every chain segment must pass. */
export function judgeBash(command: string): { allow: boolean; reason?: string } {
  const segs = splitChain(command);
  if (segs.length === 0) return { allow: false, reason: "Empty command. Retry with a real command." };
  for (const s of segs) {
    const reason = judgeSegment(s);
    if (reason) return { allow: false, reason };
  }
  return { allow: true };
}

// ---------------------------------------------------------- inject dedupe ---

/**
 * Suppress a tail block byte-identical to the last injected one. The block
 * persists in the conversation, so resending it every turn piles up copies
 * for nothing. Returns true when the block should be sent.
 */
export function makeDedupe(): { send: (block: string) => boolean; reset: () => void } {
  let last = "";
  return {
    send: (block: string) => {
      if (block === last) return false;
      last = block;
      return true;
    },
    reset: () => {
      last = "";
    },
  };
}
