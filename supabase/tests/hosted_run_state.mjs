// Catatan keadaan run smoke agar residu dapat dibersihkan per run.
// Tanpa kode mentah dan token; hanya ID dan identitas bucket.
import { mkdirSync, readFileSync, renameSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';

const runsDir = () => join(process.env.LOCALAPPDATA ?? '', 'Etoong', 'qa', 'runs');
export const runStatePath = (runId) => join(runsDir(), `${runId}.json`);

export function initRunState({ runId, suite, startedAt }) {
  writeState({
    runId, suite, startedAt, updatedAt: startedAt,
    branch: null, codes: [], devices: [], sessions: [], employees: [], buckets: [],
  });
}

export function readRunState(runId) {
  return JSON.parse(readFileSync(runStatePath(runId), 'utf8'));
}

const itemId = (key, value) => key === 'buckets'
  ? `${value.kind}|${value.key}|${value.window_seconds}|${value.window_start}`
  : value;

export function recordRunState(runId, patch) {
  let state;
  try {
    state = readRunState(runId);
  } catch {
    return;
  }
  for (const [key, value] of Object.entries(patch)) {
    if (Array.isArray(value)) {
      const seen = new Set(state[key].map((item) => itemId(key, item)));
      for (const item of value) {
        const id = itemId(key, item);
        if (seen.has(id)) continue;
        state[key].push(item);
        seen.add(id);
      }
    } else {
      state[key] = value;
    }
  }
  try { writeState(state); } catch {}
}

function writeState(state) {
  mkdirSync(runsDir(), { recursive: true });
  const path = runStatePath(state.runId);
  const temp = `${path}.tmp`;
  state.updatedAt = new Date().toISOString();
  writeFileSync(temp, JSON.stringify(state, null, 2), { mode: 0o600, flag: 'w' });
  renameSync(temp, path);
}