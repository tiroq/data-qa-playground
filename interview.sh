#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"
backup=labs/interview-backup/scripts/run.sh
usage() {
  cat <<'HELP'
Usage:
  ./interview.sh up|status|demo|offline|down|pause-sink|resume-sink
  ./interview.sh scenario clean|replay|out_of_order|missing|conflict|corrupt
  ./interview.sh seed SCENARIO
  ./interview.sh check RUN_ID [PASS|FAIL|INDETERMINATE] [required_rule]
Dashboard http://127.0.0.1:28765 | Flink http://127.0.0.1:28081
Offline HTML: labs/interview-backup/artifacts/offline-report.html
All data is synthetic. See INTERVIEW.md.
HELP
}
case "${1:-}" in
  scenario)
    if [[ "$#" -ne 2 ]]; then usage >&2; exit 2; fi
    scenario="$2"
    expected=PASS
    rule=""
    case "$scenario" in
      clean|replay|out_of_order) ;;
      missing) expected=FAIL; rule=missing_event ;;
      conflict) expected=FAIL; rule=conflict_same_version ;;
      corrupt) expected=FAIL; rule=payload_mismatch ;;
      *) usage >&2; exit 2 ;;
    esac
    output=$(bash "$backup" seed "$scenario")
    printf '%s\n' "$output"
    run_id=$(printf '%s\n' "$output" | sed -n 's/^RUN_ID=//p' | tail -1 | tr -d '\r')
    if [[ -z "$run_id" ]]; then
      echo "Producer returned no RUN_ID; cannot check this run." >&2
      exit 1
    fi
    args=(check "$run_id" "$expected")
    if [[ -n "$rule" ]]; then args+=("$rule"); fi
    bash "$backup" "${args[@]}"
    echo "Dashboard: http://127.0.0.1:28765 (RUN_ID=$run_id)"
    ;;
  up|status|demo|offline|down|pause-sink|resume-sink|seed|check)
    exec bash "$backup" "$@"
    ;;
  help|-h|--help|"") usage ;;
  *) usage >&2; exit 2 ;;
esac
