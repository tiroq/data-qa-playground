#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"
core=(docker compose --profile clickhouse)
stream=(docker compose -f compose.yaml -f labs/unified/compose.streaming.yaml --profile clickhouse --profile streaming)
usage() {
  cat <<'HELP'
Usage:
  ./lab.sh core up|status|check|stop|pg|ch
  ./lab.sh core load 04|09|10 --reset
  ./lab.sh unified up|status|logs|smoke|down
  ./lab.sh unified seed [clean|replay|out_of_order|missing|conflict|corrupt]
  ./lab.sh unified check RUN_ID [PASS|FAIL|INDETERMINATE] [required_rule]
  ./lab.sh unified unsealed
Core and Unified share PostgreSQL and ClickHouse. Stop Unified before Core.
The load command recreates ONLY the selected lab schema; --reset is mandatory.
No command deletes Docker volumes. See INTERVIEW.md.
HELP
}
pg_sql() { "${core[@]}" exec -T postgres psql -U qa -d trading -v ON_ERROR_STOP=1 "$@"; }
ch_sql() { "${core[@]}" exec -T clickhouse clickhouse-client --user qa --password qa --multiquery "$@"; }
case "${1:-}" in
  core)
    case "${2:-}" in
      up)
        "${core[@]}" up -d --wait postgres clickhouse
        "${core[@]}" up -d postgres-lab02-init
        "${core[@]}" wait postgres-lab02-init
        ;;
      status) "${core[@]}" ps -a ;;
      check)
        pg_sql < postgres/checks/smoke.sql
        ch_sql < clickhouse/checks/smoke.sql
        ;;
      stop)
        echo "Stopping shared Core databases (also used by Unified)." >&2
        "${core[@]}" stop postgres clickhouse
        ;;
      pg) "${core[@]}" exec postgres psql -U qa -d trading ;;
      ch) "${core[@]}" exec clickhouse clickhouse-client --user qa --password qa --database lab03 ;;
      load)
        if [[ "$#" -ne 4 || "$4" != "--reset" ]]; then
          echo "Use: ./lab.sh core load 04|09|10 --reset (recreates selected schema)" >&2
          exit 2
        fi
        case "$3" in
          04)
            for f in exercises/04-reconciliation/sql/0{1,2,3,4}-*.sql; do
              pg_sql < "$f"
            done
            ;;
          09)
            ch_sql < clickhouse/fixtures/09-advanced.sql
            ch_sql < clickhouse/checks/09-advanced-smoke.sql
            ;;
          10)
            pg_sql < postgres/fixtures/10-sql-mock.sql
            pg_sql < postgres/checks/lab10-smoke.sql
            ;;
          *) usage >&2; exit 2 ;;
        esac
        ;;
      *) usage >&2; exit 2 ;;
    esac
    ;;
  unified)
    case "${2:-}" in
      up)
        mkdir -p labs/unified/artifacts
        "${stream[@]}" up -d --build
        python3 labs/unified/wait_for_flink.py --timeout 120
        ;;
      status) "${stream[@]}" ps -a ;;
      logs) "${stream[@]}" logs --no-color --tail=100 flink-sql-submit flink-jobmanager flink-taskmanager streaming-sink ;;
      smoke) bash labs/unified/scripts/smoke.sh ;;
      down)
        echo "Stopping Unified and shared Core services; volumes retained." >&2
        "${stream[@]}" down
        ;;
      seed)
        "${stream[@]}" run --rm streaming-tools python /app/producer.py --scenario "${3:-clean}"
        ;;
      check)
        if [[ "$#" -lt 3 || "$#" -gt 5 ]]; then usage >&2; exit 2; fi
        args=(--run-id "$3" --expect "${4:-PASS}" --wait-seconds 45)
        if [[ -n "${5:-}" ]]; then args+=(--require-rule "$5"); fi
        "${stream[@]}" run --rm streaming-tools python /app/check.py "${args[@]}"
        ;;
      unsealed) "${stream[@]}" run --rm streaming-tools python /app/producer.py --scenario clean --manifest-only ;;
      *) usage >&2; exit 2 ;;
    esac
    ;;
  help|-h|--help|"") usage ;;
  *) usage >&2; exit 2 ;;
esac
