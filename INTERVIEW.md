# Interview test stand — runbook

**SQL reference:** [SQL hints — 102 commented atomic examples](sql-hints/README.md) (PostgreSQL and ClickHouse; JOIN, NULL, CTE, windows, Data Quality and SLA).

All data is synthetic. This is an interview demonstration and learning environment,
not an Exness deployment. Commands run from the repository root on macOS/Linux.

## 1. Interview-day quick start

```bash
./interview.sh offline
# macOS: open the fallback before any live setup
open labs/interview-backup/artifacts/offline-report.html
./interview.sh up
./interview.sh scenario clean
./interview.sh scenario corrupt
./interview.sh status
```

Open [Dashboard](http://127.0.0.1:28765) and [Flink UI](http://127.0.0.1:28081).
Use `./interview.sh demo` for a full advance rehearsal (six live scenarios,
incomplete publication, dashboard validation and offline report).
First-time image/connector downloads require network access. Do not build
during the timed interview. If the live stack is unavailable, use the static
HTML and label it **SIMULATION ONLY**.

### Continuous clean data worker

After starting the backup stack, run in a separate terminal:

```bash
./seed-clean.sh        # continuous, three-second pause between batches
./seed-clean.sh 1      # continuous, one-second pause
./seed-clean.sh 3 10   # ten clean batches, then exit
```

Each batch uses the existing producer and creates a new run ID with six
synthetic events. The worker publishes only; DQ inspection remains independent.
It stops on publication error or Ctrl+C and retains all persisted data.
Actual cadence includes Docker/producer overhead; this is not a load benchmark.
Stop the worker before shutting down the stack.

## 2. Root commands

| Command | Purpose |
|---|---|
| `./lab.sh core up` | PostgreSQL, Session 02 loader and ClickHouse |
| `./lab.sh core check` | Original seed checks |
| `./lab.sh core pg` / `./lab.sh core ch` | Interactive SQL clients |
| `./lab.sh core load 04 --reset` | Recreate lab04 and run guided reconciliation/SLA assertions |
| `./lab.sh core load 09 --reset` | Recreate ClickHouse lab09, verify fixture |
| `./lab.sh core load 10 --reset` | Recreate PostgreSQL lab10, verify fixture |
| `./lab.sh unified up` | Main streaming stack; wait for Flink RUNNING |
| `./lab.sh unified smoke` | Full primary E2E: seven cases |
| `./lab.sh unified seed clean` | Publish a primary run, print RUN_ID |
| `./lab.sh unified check RUN_ID PASS` | Check primary run |
| `./lab.sh unified unsealed` | Create manifest without publishing |
| `./lab.sh unified status` / `./lab.sh unified logs` | Diagnose primary stack |
| `./interview.sh scenario missing` | Publish and check backup negative control |
| `./interview.sh pause-sink` / `./interview.sh resume-sink` | Controlled backup sink interruption |
| `./interview.sh seed clean` / `./interview.sh check RUN_ID PASS` | Manual backup steps |
| `./interview.sh offline` | Offline standalone HTML |
| `./seed-clean.sh [seconds] [count]` | Independent foreground clean batch worker (default 3s, continuous) |
| `./test.sh fast` | All fast Python suites (no Docker) |
| `./test.sh integration` | Real PG/CH Testcontainers and HTTP worker |
| `./test.sh kafka` | Real Kafka/CH Testcontainers |
| `./test.sh unified-e2e` / `./test.sh backup-e2e` | Live E2E suites |
| `./test.sh sql10` / `./test.sh dq-negative` | Reviewed SQL and expected DQ rejection (lab10 required) |

Run any root script with --help. Commands delegate to existing implementations;
no new stack is introduced. Replace RUN_ID with the actual printed ID.

## 3. Setups and session mapping

| Environment | Location | Sessions |
|---|---|---|
| Core SQL | [compose.yaml](compose.yaml), [postgres/](postgres/), [clickhouse/](clickhouse/) | 01–04, 09, 10, 13 |
| Python/DQ | [src/data_qa/](src/data_qa/), [tests/unit/](tests/unit/), [Session 06](exercises/06-data-quality-rules/) | 05–06 |
| Fake pipeline | [tests/session07/](tests/session07/) | 07 |
| Testcontainers | [tests/integration/](tests/integration/) | 07, 14 |
| Async | [Session 08](exercises/08-async-testing/) | Fake clock, polling |
| Streaming simulator | [labs/streaming/](labs/streaming/) | 11 |
| Primary live streaming | [labs/unified/](labs/unified/) | 10–15 |
| Independent backup | [labs/interview-backup/](labs/interview-backup/) | Live demonstration + offline fallback |
| Architecture and experience | [exercises/](exercises/) | 12, 16–17; no new setup |

See [five-block curriculum](labs/unified/CURRICULUM.md) and
[SQL tasks](labs/unified/SQL_TASKS.md). Do not open reviewed solutions before
independent practice.

## 4. Connection reference

| Service | Core / primary | Backup |
|---|---:|---:|
| PostgreSQL | 5433 | 15433 |
| Kafka | 19092 | 29092 |
| Flink UI | 18081 | 28081 |
| ClickHouse HTTP | 18123 | 28123 |
| ClickHouse native | 19000 | 29000 |
| Live dashboard | — | 28765 |

Host 127.0.0.1; local database credentials qa/qa; PostgreSQL database trading;
ClickHouse historical database lab03; streaming schema/database streaming_lab.

## 5. Demo cases and expected results

| Scenario | Expected gate | Evidence |
|---|---|---|
| clean | PASS | Immutable IDs and payloads match |
| replay | PASS with duplicate diagnostics | Physical vs distinct IDs |
| out_of_order | PASS | Business version vs delivery order |
| missing | FAIL / missing_event | Source ID absent |
| conflict | FAIL / conflict_same_version | Contradictory latest version |
| corrupt | FAIL / payload_mismatch | Changed PnL |
| Unfinished publication | INDETERMINATE | Unsealed source manifest |

The primary incomplete rule is source_batch_unsealed; backup uses
publication_incomplete. Backup demo tests this automatically.

```bash
./lab.sh unified up
./lab.sh unified unsealed
# Copy RUN_ID from output:
./lab.sh unified check RUN_ID INDETERMINATE source_batch_unsealed
```

For a live recovery demonstration:

```bash
./interview.sh pause-sink
./interview.sh seed clean
# Observe the incomplete run on the dashboard; retain the printed RUN_ID.
./interview.sh resume-sink
./interview.sh check RUN_ID PASS
```

An incomplete snapshot is not proof of permanent loss. Kafka lag=0 and a
green snapshot are not durable completion barriers.

## 6. Test architecture

```bash
uv sync --group dev
./test.sh fast
# Run independently, especially on memory-constrained machines:
./test.sh integration
./test.sh kafka
```

Individual fast targets: unit, fake, async, readiness, unified-unit,
backup-unit. Default pytest discovery covers only tests/unit; the launcher
selects explicit independent layers. Testcontainers create disposable containers
and require Docker but do not need a running Compose lab.

After an independent SQL mock (not before):

```bash
./lab.sh core up
./lab.sh core load 10 --reset
./test.sh sql10
./test.sh dq-negative
```

The last command succeeds only for the known business rejection with psql exit
3 and the expected diagnostic; a connection error is not a passing test.

CI: [readiness](.github/workflows/lab-readiness.yml),
[Session 05](.github/workflows/session05-unit-tests.yml),
[Session 07 fake](.github/workflows/session07-fake-tests.yml),
[Testcontainers](.github/workflows/session07-postgres-integration.yml),
[primary E2E](.github/workflows/unified-streaming-lab.yml),
[backup E2E](.github/workflows/interview-backup.yml).
Readiness is not E2E evidence. JSON reports from E2E are under each lab's
artifacts directory. See [tests/README.md](tests/README.md).

## 7. Safety and teardown

Requirements: Bash, Python 3.12+, uv for pytest, Docker Engine/Desktop
with Compose v2 for live tests; image registries and Maven for first build.
On a 16 GB laptop favor one live stack at a time. Core and primary share
PostgreSQL/ClickHouse; backup has independent ports, Compose project and volumes.

```bash
./interview.sh down       # stops only backup
./lab.sh unified down     # stops primary AND shared Core
# If only Core is running:
./lab.sh core stop
```

No launcher deletes volumes. Explicit --reset recreates only lab04, lab09
or lab10; save attempts first. Core stop also stops databases used by
Unified, so stop Unified first. No automatic fallback masks live failures.
The baseline uses at-least-once delivery; production atomic Kafka/ClickHouse
exactly-once, Flink stateful restore, CDC and a durable sink completion
protocol are not implemented. Distinguish source publication, raw history,
logical state, payload quality and observation time.
