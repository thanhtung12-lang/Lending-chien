#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p logs pids
services=(auth-service customer-service product-service los-service document-service scoring-service risk-service collateral-service approval-service contract-service disbursement-service lms-service repayment-service)
ports=(8093 8081 8082 8083 8084 8085 8086 8092 8087 8088 8089 8090 8091)
JAVA_BIN="${JAVA_BIN:-/usr/lib/jvm/java-17-openjdk-amd64/bin/java}"
GRADLE_BIN="${GRADLE_BIN:-$(pwd)/../Tools/gradle-9.5.1/bin/gradle}"
MODE="${MODE:-jar}"
POSTGRES_DB="${POSTGRES_DB:-lending_platform}"
POSTGRES_USER="${POSTGRES_USER:-postgres}"
POSTGRES_PASSWORD="${POSTGRES_PASSWORD:-123456}"
export DB_USERNAME="${DB_USERNAME:-$POSTGRES_USER}"
export DB_PASSWORD="${DB_PASSWORD:-$POSTGRES_PASSWORD}"
export SPRING_DATASOURCE_HIKARI_MAXIMUM_POOL_SIZE="${SPRING_DATASOURCE_HIKARI_MAXIMUM_POOL_SIZE:-2}"
export SPRING_DATASOURCE_HIKARI_MINIMUM_IDLE="${SPRING_DATASOURCE_HIKARI_MINIMUM_IDLE:-0}"
export SPRING_DATASOURCE_HIKARI_CONNECTION_TIMEOUT="${SPRING_DATASOURCE_HIKARI_CONNECTION_TIMEOUT:-10000}"

ensure_postgres_initialized() {
  if command -v psql >/dev/null 2>&1; then
    if PGPASSWORD="$POSTGRES_PASSWORD" psql -h localhost -U "$POSTGRES_USER" -d "$POSTGRES_DB" -c "select 1" >/dev/null 2>&1; then
      echo "PostgreSQL ready for $POSTGRES_USER@$POSTGRES_DB"
      return 0
    fi
  fi

  if ! command -v sudo >/dev/null 2>&1; then
    echo "ERROR: PostgreSQL is not ready and sudo is unavailable to initialize it."
    return 1
  fi

  echo "Initializing local PostgreSQL user/database..."
  if sudo -u postgres psql -tc "select 1 from pg_roles where rolname='$POSTGRES_USER'" | grep -q 1; then
    echo "PostgreSQL user $POSTGRES_USER exists, updating password..."
    sudo -u postgres psql -c "alter user $POSTGRES_USER password '$POSTGRES_PASSWORD';"
  else
    sudo -u postgres psql -c "create user $POSTGRES_USER with superuser password '$POSTGRES_PASSWORD';"
  fi
  sudo -u postgres psql -tc "select 1 from pg_database where datname='$POSTGRES_DB'" | grep -q 1 || \
    sudo -u postgres createdb -O "$POSTGRES_USER" "$POSTGRES_DB"
  PGPASSWORD="$POSTGRES_PASSWORD" psql -h localhost -U "$POSTGRES_USER" -d "$POSTGRES_DB" -f "../MigrationSql/lending_microservices_postgres.sql" || true

  if PGPASSWORD="$POSTGRES_PASSWORD" psql -h localhost -U "$POSTGRES_USER" -d "$POSTGRES_DB" -c "select 1" >/dev/null 2>&1; then
    echo "PostgreSQL initialized and ready"
    return 0
  fi

  echo "ERROR: PostgreSQL initialization failed for $POSTGRES_USER@$POSTGRES_DB"
  return 1
}

ensure_postgres_initialized || exit 1
for svc in "${services[@]}"; do
  old_pid="$(cat "pids/$svc.pid" 2>/dev/null || true)"
  if [ -n "$old_pid" ] && kill -0 "$old_pid" >/dev/null 2>&1; then
    echo "$svc already running pid=$old_pid"
    continue
  fi
  echo "Starting $svc with MODE=$MODE"
  if [ "$MODE" = "bootRun" ]; then
    (cd "$svc" && JAVA_HOME="$(dirname "$(dirname "$JAVA_BIN")")" PATH="$(dirname "$JAVA_BIN"):$PATH" nohup "$GRADLE_BIN" bootRun --no-daemon > "../logs/$svc.log" 2>&1 & echo $! > "../pids/$svc.pid")
  else
    jar="$(find "$svc/build/libs" -maxdepth 1 -name '*SNAPSHOT.jar' ! -name '*plain.jar' | head -n 1)"
    nohup "$JAVA_BIN" -jar "$jar" > "logs/$svc.log" 2>&1 &
    echo $! > "pids/$svc.pid"
  fi
done
if [ "${WAIT_READY:-true}" = "true" ]; then
  echo "Waiting for service health endpoints..."
  for i in "${!services[@]}"; do
    svc="${services[$i]}"; port="${ports[$i]}"
    for attempt in $(seq 1 120); do
      if curl -fsS "http://localhost:$port/actuator/health" >/dev/null 2>&1; then
        echo "$svc ready on port $port"
        break
      fi
      if [ "$attempt" -eq 120 ]; then
        echo "$svc did not become ready on port $port. Last log lines:" >&2
        tail -n 80 "logs/$svc.log" >&2 || true
        exit 1
      fi
      sleep 2
    done
  done
fi
echo "All services start requested. Logs: Services/logs/*.log"
