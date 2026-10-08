## state-sync

A compact task state lives in .ai/minicpm-state.json (goal, phase, action, inspected, changed, decisions, failedAttempts, testStatus, blocker, nextAction). Read it at task start and after compaction. Trust it over fuzzy memory; update nextAction when the situation changes.
