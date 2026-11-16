#!/usr/bin/env bash
# Publish fresh clean batches into the independent interview backup pipeline.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"

usage() {
  cat <<'HELP'
Usage: ./seed-clean.sh [INTERVAL_SECONDS] [BATCH_COUNT]
  INTERVAL_SECONDS  Pause between batches (positive integer, default 3)
  BATCH_COUNT       Number of batches (nonnegative integer, default 0 = continuous)
Start the interview backup first: ./interview.sh up
Each batch publishes six synthetic events with a fresh run ID.
Ctrl+C stops the worker. Publication errors stop it with a nonzero exit.
HELP
}

if [[ "${1:-}" == "--help" || "${1:-}" == "-h" ]]; then usage; exit 0; fi
interval="${1:-3}"
limit="${2:-0}"
if [[ "$#" -gt 2 || ! "$interval" =~ ^[1-9][0-9]{0,5}$ || ! "$limit" =~ ^(0|[1-9][0-9]{0,8})$ ]]; then
  usage >&2
  exit 2
fi
trap 'echo "Clean seed worker stopped." >&2; exit 130' INT
trap 'echo "Clean seed worker terminated." >&2; exit 143' TERM

n=0
while (( limit == 0 || n < limit )); do
  printf '[seed-clean] batch=%s\n' "$((n + 1))"
  bash ./interview.sh seed clean
  n=$((n + 1))
  if (( limit == 0 || n < limit )); then sleep "$interval"; fi
done
printf '[seed-clean] completed %s batches\n' "$n"
