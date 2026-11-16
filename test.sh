#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"
usage() {
  cat <<'HELP'
Usage: ./test.sh TARGET
  fast          Unit + fake pipeline + async + readiness + both offline DQ suites
  unit          Session 05/06 Python and DQ
  fake          Session 07 deterministic fake and manifest
  async         Session 08 polling
  readiness     Prepared fixtures and root launcher checks (no Docker)
  integration   PostgreSQL/ClickHouse Testcontainers + localhost HTTP
  kafka         Kafka/ClickHouse Testcontainers (separate)
  unified-unit  Primary streaming DQ and offset commit tests
  backup-unit   Independent backup DQ and offline tests
  unified-e2e   Seven live streaming checks
  backup-e2e    Live backup + dashboard + offline validation
  sql10         Reviewed SQL assertions (requires loaded lab10)
  dq-negative   Expected Session 13 SQL gate failure (requires loaded lab10)
Run heavy Testcontainers targets separately if RAM is limited. See INTERVIEW.md.
HELP
}
pg=(docker compose exec -T postgres psql -U qa -d trading -v ON_ERROR_STOP=1)
case "${1:-}" in
  fast)
    for target in unit fake async readiness unified-unit backup-unit; do
      bash ./test.sh "$target"
    done
    ;;
  unit) uv run pytest -q tests/unit ;;
  fake) uv run pytest -q tests/session07 ;;
  async) uv run python -m pytest -q exercises/08-async-testing/test_wait_until.py ;;
  readiness) uv run pytest -q tests/labs ;;
  integration)
    uv run --with 'testcontainers[postgres,clickhouse]>=4.10,<5' \
      --with 'psycopg[binary]>=3.2,<4' --with 'clickhouse-driver>=0.2.9,<1' \
      pytest -v tests/integration/ -m 'not kafka'
    ;;
  kafka)
    uv run --with 'testcontainers[postgres,clickhouse,kafka]>=4.10,<5' \
      --with 'psycopg[binary]>=3.2,<4' --with 'clickhouse-driver>=0.2.9,<1' \
      --with 'confluent-kafka>=2.7,<3' \
      pytest -v tests/integration/test_kafka_sink_checkpoint.py -m kafka
    ;;
  unified-unit) python3 -m unittest discover -s labs/unified/tests -v ;;
  backup-unit) python3 -m unittest discover -s labs/interview-backup/tests -v ;;
  unified-e2e) bash labs/unified/scripts/smoke.sh ;;
  backup-e2e) bash labs/interview-backup/scripts/run.sh demo ;;
  sql10)
    cat exercises/10-sql-mock/REVIEWED_SQL.sql exercises/10-sql-mock/REVIEWED_CHECKS.sql | "${pg[@]}"
    ;;
  dq-negative)
    log="$(mktemp)"
    trap 'rm -f "$log"' EXIT
    code=0
    "${pg[@]}" < exercises/13-quality-gates-ci/REVIEWED_SQL.sql > "$log" 2>&1 || code=$?
    cat "$log"
    if [[ "$code" != 3 ]] || ! grep -q 'Session 13 DQ gate blocked' "$log"; then
      echo "Expected the specific Session 13 business gate failure; got exit=$code" >&2
      exit 1
    fi
    echo "Expected DQ rejection verified (psql exit 3)."
    ;;
  help|-h|--help|"") usage ;;
  *) usage >&2; exit 2 ;;
esac
