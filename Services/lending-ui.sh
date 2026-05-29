#!/usr/bin/env bash

set -Eeuo pipefail

BASE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LOG_DIR="$BASE_DIR/logs"
PID_DIR="$BASE_DIR/pids"
K8S_DIR="$BASE_DIR/k8s"
JAVA_BIN="${JAVA_BIN:-/usr/lib/jvm/java-17-openjdk-amd64/bin/java}"
GRADLE_BIN="${GRADLE_BIN:-$BASE_DIR/../Tools/gradle-9.5.1/bin/gradle}"
DOCKER_BIN="${DOCKER_BIN:-docker}"
KUBECTL_BIN="${KUBECTL_BIN:-kubectl}"
MINIKUBE_BIN="${MINIKUBE_BIN:-minikube}"
IMAGE_PREFIX="${IMAGE_PREFIX:-lending}"
IMAGE_TAG="${IMAGE_TAG:-local}"
K8S_NAMESPACE="${K8S_NAMESPACE:-lending-demo}"
K8S_DB_HOST="${K8S_DB_HOST:-host.minikube.internal}"
AUTO_FIX_SYSTEM="${AUTO_FIX_SYSTEM:-ask}"
GRADLE_VERSION="${GRADLE_VERSION:-9.5.1}"
POSTGRES_DB="${POSTGRES_DB:-lending_platform}"
POSTGRES_USER="${POSTGRES_USER:-postgres}"
POSTGRES_PASSWORD="${POSTGRES_PASSWORD:-123456}"

SERVICES=(
  auth-service
  customer-service
  product-service
  los-service
  document-service
  scoring-service
  risk-service
  collateral-service
  approval-service
  contract-service
  disbursement-service
  lms-service
  repayment-service
)

PORTS=(8093 8081 8082 8083 8084 8085 8086 8092 8087 8088 8089 8090 8091)
SCHEMAS=(auth_svc customer_svc product_svc los_svc document_svc scoring_svc risk_svc collateral_svc approval_svc contract_svc disbursement_svc lms_svc repayment_svc)

mkdir -p "$LOG_DIR" "$PID_DIR" "$K8S_DIR"

color() { printf '\033[%sm%s\033[0m' "$1" "$2"; }
green() { color 32 "$1"; }
red() { color 31 "$1"; }
yellow() { color 33 "$1"; }
blue() { color 34 "$1"; }
tick() { printf "✅ %s\n" "$1"; }
cross() { printf "❌ %s\n" "$1"; }
warn() { printf "⚠️  %s\n" "$1"; }

pause() {
  echo
  read -r -p "Press Enter to continue..." _
}

run_cmd() {
  echo "+ $*"
  "$@"
}

confirm() {
  local message="$1" answer
  if [[ "$AUTO_FIX_SYSTEM" == "yes" ]]; then
    return 0
  fi
  if [[ "$AUTO_FIX_SYSTEM" == "no" ]]; then
    return 1
  fi
  read -r -p "$message [y/N]: " answer
  [[ "$answer" == "y" || "$answer" == "Y" || "$answer" == "yes" || "$answer" == "YES" ]]
}

has_cmd() {
  command -v "$1" >/dev/null 2>&1
}

sudo_cmd() {
  if [[ "$(id -u)" == "0" ]]; then
    run_cmd "$@"
  elif has_cmd sudo; then
    run_cmd sudo "$@"
  else
    red "sudo is missing; please run as root or install sudo"
    echo
    return 1
  fi
}

apt_install_missing() {
  local packages=("$@")
  (( ${#packages[@]} > 0 )) || return 0
  if ! has_cmd apt-get; then
    yellow "apt-get not found; skipping package install: ${packages[*]}"
    echo
    return 1
  fi
  if confirm "Install missing apt packages: ${packages[*]}?"; then
    sudo_cmd apt-get update
    sudo_cmd apt-get install -y "${packages[@]}"
  else
    yellow "Skipped apt install: ${packages[*]}"
    echo
  fi
}

svc_port() {
  local svc="$1"
  for i in "${!SERVICES[@]}"; do
    [[ "${SERVICES[$i]}" == "$svc" ]] && echo "${PORTS[$i]}" && return 0
  done
  return 1
}

svc_schema() {
  local svc="$1"
  for i in "${!SERVICES[@]}"; do
    [[ "${SERVICES[$i]}" == "$svc" ]] && echo "${SCHEMAS[$i]}" && return 0
  done
  return 1
}

pid_file() { echo "$PID_DIR/$1.pid"; }
log_file() { echo "$LOG_DIR/$1.log"; }

is_running() {
  local svc="$1" pf pid
  pf="$(pid_file "$svc")"
  [[ -f "$pf" ]] || return 1
  pid="$(cat "$pf" 2>/dev/null || true)"
  [[ -n "$pid" ]] && kill -0 "$pid" >/dev/null 2>&1
}

status_line() {
  local svc="$1" port pid="-" health="DOWN"
  port="$(svc_port "$svc")"
  if is_running "$svc"; then
    pid="$(cat "$(pid_file "$svc")")"
  fi
  if curl -fsS "http://localhost:$port/actuator/health" >/dev/null 2>&1; then
    health="UP"
  fi
  printf "%-2s %-24s port=%-5s pid=%-8s health=%s\n" "$2" "$svc" "$port" "$pid" "$health"
}

show_services() {
  echo
  blue "Services"
  echo
  for i in "${!SERVICES[@]}"; do
    status_line "${SERVICES[$i]}" "$((i + 1))"
  done
}

show_running_services() {
  local count=0 svc
  echo
  blue "Running services"
  echo
  for i in "${!SERVICES[@]}"; do
    svc="${SERVICES[$i]}"
    if is_running "$svc"; then
      status_line "$svc" "$((i + 1))"
      count=$((count + 1))
    fi
  done
  if (( count == 0 )); then
    yellow "No services are currently running"
    echo
  fi
}

choose_service() {
  local prompt="${1:-Choose service number}" choice
  # Print the selectable list to stderr so it remains visible when this
  # function is used inside command substitution: svc="$(choose_service ...)".
  show_services >&2
  echo >&2
  printf "%s: " "$prompt" >&2
  read -r choice
  if ! [[ "$choice" =~ ^[0-9]+$ ]] || (( choice < 1 || choice > ${#SERVICES[@]} )); then
    red "Invalid service number" >&2
    echo >&2
    return 1
  fi
  echo "${SERVICES[$((choice - 1))]}"
}

choose_running_service() {
  local prompt="${1:-Choose running service number}" choice svc
  # Print the selectable list to stderr so it remains visible when this
  # function is used inside command substitution: svc="$(choose_running_service ...)".
  show_running_services >&2
  echo >&2
  printf "%s: " "$prompt" >&2
  read -r choice
  if ! [[ "$choice" =~ ^[0-9]+$ ]] || (( choice < 1 || choice > ${#SERVICES[@]} )); then
    red "Invalid service number" >&2
    echo >&2
    return 1
  fi
  svc="${SERVICES[$((choice - 1))]}"
  if ! is_running "$svc"; then
    red "$svc is not running" >&2
    echo >&2
    return 1
  fi
  echo "$svc"
}

build_one_service() {
  local svc="$1"
  echo "Building $svc ..."
  (cd "$BASE_DIR/$svc" && JAVA_HOME="$(dirname "$(dirname "$JAVA_BIN")")" PATH="$(dirname "$JAVA_BIN"):$PATH" "$GRADLE_BIN" clean build --no-daemon)
}

rebuild_one_service_by_name() {
  local svc="$1"
  echo "Rebuilding $svc from clean sources ..."
  kill_one_service_by_name "$svc" || true
  build_one_service "$svc"
  tick "$svc rebuild completed"
}

rebuild_all_services() {
  local svc
  echo "Rebuilding all services from clean sources ..."
  for svc in "${SERVICES[@]}"; do
    kill_one_service_by_name "$svc" || true
  done
  for svc in "${SERVICES[@]}"; do
    build_one_service "$svc"
  done
  tick "All services rebuild completed"
}

ensure_gradle() {
  local tools_dir="$BASE_DIR/../Tools"
  local gradle_dir="$tools_dir/gradle-$GRADLE_VERSION"
  local zip_path="$tools_dir/gradle-$GRADLE_VERSION-all.zip"
  local download_url="https://services.gradle.org/distributions/gradle-$GRADLE_VERSION-all.zip"

  # Keep GRADLE_BIN aligned with the expected project-local Tools structure.
  GRADLE_BIN="$gradle_dir/bin/gradle"

  if [[ -x "$GRADLE_BIN" ]]; then
    tick "Gradle OK: $GRADLE_BIN"
    return 0
  fi

  mkdir -p "$tools_dir"

  if [[ ! -d "$gradle_dir" ]]; then
    warn "Gradle directory missing: $gradle_dir"
  fi

  if [[ -f "$zip_path" ]]; then
    warn "Gradle executable missing but zip found: $zip_path"
    if confirm "Extract Gradle zip now?"; then
      run_cmd unzip -q -o "$zip_path" -d "$tools_dir"
      chmod +x "$GRADLE_BIN" || true
    fi
  else
    cross "Gradle zip missing: $zip_path"
    if confirm "Download Gradle $GRADLE_VERSION all distribution to Tools and extract?"; then
      if ! has_cmd curl; then
        apt_install_missing curl
      fi
      run_cmd curl -L -o "$zip_path" "$download_url"
      run_cmd unzip -q -o "$zip_path" -d "$tools_dir"
      chmod +x "$GRADLE_BIN" || true
    fi
  fi

  if [[ -x "$GRADLE_BIN" ]]; then
    tick "Gradle patched OK: $GRADLE_BIN"
    "$GRADLE_BIN" --version | grep 'Gradle ' | head -n 1 || true
  else
    cross "Gradle still missing after patch attempt: $GRADLE_BIN"
    return 1
  fi
}

ensure_executable_scripts() {
  chmod +x "$BASE_DIR/lending-ui.sh" "$BASE_DIR/scripts/start-local.sh" "$BASE_DIR/scripts/stop-local.sh" "$BASE_DIR/scripts/smoke-test.sh" "$BASE_DIR/scripts/test-lending-ui.sh" 2>/dev/null || true
  tick "Script permissions patched"
}

ensure_docker_permission_hint() {
  if ! has_cmd docker; then
    return 0
  fi
  if docker info >/dev/null 2>&1; then
    tick "Docker daemon access OK"
    return 0
  fi
  warn "Docker is installed but current user cannot access Docker daemon"
  if confirm "Add current user to docker group? Requires logout/login to take effect"; then
    sudo_cmd usermod -aG docker "$USER" || true
    warn "Docker group updated. Logout/login or reboot is required."
  fi
}

install_kubectl_if_missing() {
  if has_cmd kubectl; then
    tick "kubectl OK: $(command -v kubectl)"
    return 0
  fi
  warn "kubectl missing"
  if confirm "Install latest stable kubectl to /usr/local/bin?"; then
    local tmp="/tmp/kubectl"
    run_cmd curl -L -o "$tmp" "https://dl.k8s.io/release/$(curl -L -s https://dl.k8s.io/release/stable.txt)/bin/linux/amd64/kubectl"
    chmod +x "$tmp"
    sudo_cmd install -o root -g root -m 0755 "$tmp" /usr/local/bin/kubectl
  fi
}

install_minikube_if_missing() {
  if has_cmd minikube; then
    tick "minikube OK: $(command -v minikube)"
    return 0
  fi
  warn "minikube missing"
  if confirm "Install latest minikube to /usr/local/bin?"; then
    local tmp="/tmp/minikube-linux-amd64"
    run_cmd curl -L -o "$tmp" https://storage.googleapis.com/minikube/releases/latest/minikube-linux-amd64
    chmod +x "$tmp"
    sudo_cmd install "$tmp" /usr/local/bin/minikube
  fi
}

check_postgres_ready() {
  if ! has_cmd psql; then
    warn "psql missing"
    return 1
  fi
  if PGPASSWORD="$POSTGRES_PASSWORD" psql -h localhost -U "$POSTGRES_USER" -d "$POSTGRES_DB" -c "select 1" >/dev/null 2>&1; then
    tick "PostgreSQL $POSTGRES_DB connection OK"
    if PGPASSWORD="$POSTGRES_PASSWORD" psql -h localhost -U "$POSTGRES_USER" -d "$POSTGRES_DB" -c "select count(*) from product_svc.loan_products;" >/dev/null 2>&1; then
      tick "Database migration OK: product_svc.loan_products exists"
    else
      warn "Database exists but migration objects missing"
      if confirm "Run SQL migration now?"; then
        PGPASSWORD="$POSTGRES_PASSWORD" psql -h localhost -U "$POSTGRES_USER" -d "$POSTGRES_DB" -f "$BASE_DIR/../MigrationSql/lending_microservices_postgres.sql"
      fi
    fi
    return 0
  fi
  warn "Cannot connect to PostgreSQL $POSTGRES_DB using $POSTGRES_USER/$POSTGRES_PASSWORD"
  cat <<EOF
Manual DB setup if PostgreSQL server is already installed:
  createdb $POSTGRES_DB
  PGPASSWORD=$POSTGRES_PASSWORD psql -h localhost -U $POSTGRES_USER -d $POSTGRES_DB -f "$BASE_DIR/../MigrationSql/lending_microservices_postgres.sql"

If PostgreSQL server is missing, install it:
  sudo apt-get install -y postgresql postgresql-client
EOF
  if confirm "Install/start PostgreSQL server and initialize database now?"; then
    if has_cmd apt-get; then
      sudo_cmd apt-get update
      sudo_cmd apt-get install -y postgresql postgresql-client
      sudo_cmd systemctl enable postgresql || true
      sudo_cmd systemctl start postgresql || true
    fi
    sudo_cmd -u postgres psql -tc "select 1 from pg_roles where rolname='$POSTGRES_USER'" | grep -q 1 || sudo_cmd -u postgres psql -c "create user $POSTGRES_USER with superuser password '$POSTGRES_PASSWORD';" || true
    sudo_cmd -u postgres psql -tc "select 1 from pg_database where datname='$POSTGRES_DB'" | grep -q 1 || sudo_cmd -u postgres createdb -O "$POSTGRES_USER" "$POSTGRES_DB" || true
    PGPASSWORD="$POSTGRES_PASSWORD" psql -h localhost -U "$POSTGRES_USER" -d "$POSTGRES_DB" -f "$BASE_DIR/../MigrationSql/lending_microservices_postgres.sql" || true
  fi
}

check_required_system_missing() {
  local missing_apt=()
  blue "Required system checker + auto patch"
  echo

  blue "Step 1: project-local Gradle in Tools"
  echo
  if ! has_cmd unzip; then
    apt_install_missing unzip
  fi
  ensure_gradle || true

  blue "Step 2: Linux tools and runtime"
  echo

  has_cmd curl || missing_apt+=(curl)
  has_cmd unzip || missing_apt+=(unzip)
  has_cmd psql || missing_apt+=(postgresql-client)
  has_cmd javac || missing_apt+=(openjdk-17-jdk)
  has_cmd java || missing_apt+=(openjdk-17-jdk)
  has_cmd docker || missing_apt+=(docker.io)

  if (( ${#missing_apt[@]} > 0 )); then
    warn "Missing apt tools: ${missing_apt[*]}"
    apt_install_missing "${missing_apt[@]}"
  else
    tick "Core apt tools OK: curl unzip psql java javac docker"
  fi

  if has_cmd java; then java -version 2>&1 | head -n 1; fi
  if has_cmd javac; then javac -version 2>&1; fi
  ensure_executable_scripts
  ensure_docker_permission_hint
  install_kubectl_if_missing
  install_minikube_if_missing
  check_postgres_ready || true

  if has_cmd kubectl; then
    if kubectl get nodes >/dev/null 2>&1; then
      tick "Kubernetes cluster access OK"
      kubectl get nodes -o wide || true
    else
      warn "kubectl exists but no cluster access"
      if has_cmd minikube && confirm "Start minikube now?"; then
        run_cmd minikube start
      fi
    fi
  fi

  echo
  blue "Project files check"
  echo
  local svc missing=0
  for svc in "${SERVICES[@]}"; do
    [[ -f "$BASE_DIR/$svc/build.gradle" ]] || { cross "Missing $svc/build.gradle"; missing=1; }
    [[ -f "$BASE_DIR/$svc/Dockerfile" ]] || { cross "Missing $svc/Dockerfile"; missing=1; }
    [[ -f "$BASE_DIR/$svc/src/main/resources/application.yml" ]] || { cross "Missing $svc/application.yml"; missing=1; }
  done
  if (( missing == 0 )); then
    tick "All service project files OK"
  fi

  echo
  blue "Recommended validation commands"
  echo
  cat <<EOF
  "$BASE_DIR/scripts/test-lending-ui.sh"
  cd "$BASE_DIR/customer-service" && "$GRADLE_BIN" clean build --no-daemon
  "$BASE_DIR/lending-ui.sh"  # choose 25 for k8s check, 19/20 for minikube image build
EOF
}

start_one_service_by_name() {
  local svc="$1" jar port
  if is_running "$svc"; then
    yellow "$svc is already running with pid $(cat "$(pid_file "$svc")")"
    echo
    return 0
  fi

  jar="$(find "$BASE_DIR/$svc/build/libs" -maxdepth 1 -name '*SNAPSHOT.jar' ! -name '*plain.jar' | head -n 1 || true)"
  if [[ -z "$jar" ]]; then
    yellow "Jar not found for $svc. Building first..."
    echo
    build_one_service "$svc"
    jar="$(find "$BASE_DIR/$svc/build/libs" -maxdepth 1 -name '*SNAPSHOT.jar' ! -name '*plain.jar' | head -n 1 || true)"
  fi

  port="$(svc_port "$svc")"
  echo "Starting $svc on port $port ..."
  SPRING_DATASOURCE_HIKARI_MAXIMUM_POOL_SIZE="${SPRING_DATASOURCE_HIKARI_MAXIMUM_POOL_SIZE:-2}" \
  SPRING_DATASOURCE_HIKARI_MINIMUM_IDLE="${SPRING_DATASOURCE_HIKARI_MINIMUM_IDLE:-0}" \
  SPRING_DATASOURCE_HIKARI_CONNECTION_TIMEOUT="${SPRING_DATASOURCE_HIKARI_CONNECTION_TIMEOUT:-10000}" \
  nohup "$JAVA_BIN" -jar "$jar" > "$(log_file "$svc")" 2>&1 &
  echo $! > "$(pid_file "$svc")"
  sleep 2
  green "$svc start requested. PID $(cat "$(pid_file "$svc")")"
  echo
}

kill_one_service_by_name() {
  local svc="$1" pid pf
  pf="$(pid_file "$svc")"
  if ! is_running "$svc"; then
    yellow "$svc is not running"
    echo
    rm -f "$pf"
    return 0
  fi
  pid="$(cat "$pf")"
  echo "Killing $svc pid=$pid ..."
  kill "$pid" >/dev/null 2>&1 || true
  sleep 2
  if kill -0 "$pid" >/dev/null 2>&1; then
    yellow "Force killing $svc pid=$pid ..."
    echo
    kill -9 "$pid" >/dev/null 2>&1 || true
  fi
  rm -f "$pf"
  green "$svc stopped"
  echo
}

start_all_services() {
  for svc in "${SERVICES[@]}"; do
    start_one_service_by_name "$svc"
  done
  check_health_all
}

kill_all_services() {
  for svc in "${SERVICES[@]}"; do
    kill_one_service_by_name "$svc"
  done
}

check_health_all() {
  show_services
}

check_logs() {
  local svc lines
  svc="$(choose_service "Choose service to view logs")" || return 0
  read -r -p "Lines to show [default 120]: " lines
  lines="${lines:-120}"
  echo
  blue "Logs: $svc"
  echo
  if [[ -f "$(log_file "$svc")" ]]; then
    tail -n "$lines" "$(log_file "$svc")"
  else
    yellow "No log file found: $(log_file "$svc")"
    echo
  fi
}

follow_logs() {
  local svc
  svc="$(choose_service "Choose service to follow logs")" || return 0
  echo "Press Ctrl+C to stop following logs."
  [[ -f "$(log_file "$svc")" ]] || touch "$(log_file "$svc")"
  tail -f "$(log_file "$svc")"
}

build_docker_one_by_name() {
  local svc="$1" image="$IMAGE_PREFIX/$svc:$IMAGE_TAG"
  echo "Building Docker image $image ..."
  "$DOCKER_BIN" build -t "$image" "$BASE_DIR/$svc"
}

deploy_image_one_by_name() {
  local svc="$1"
  build_minikube_image_one_by_name "$svc"
  deploy_k8s_one_by_name "$svc"
}

deploy_image_all() {
  for svc in "${SERVICES[@]}"; do
    deploy_image_one_by_name "$svc"
  done
}

build_minikube_image_one_by_name() {
  local svc="$1" image="$IMAGE_PREFIX/$svc:$IMAGE_TAG"
  echo "Building Docker image inside Minikube: $image ..."
  "$MINIKUBE_BIN" image build -t "$image" "$BASE_DIR/$svc"
}

build_minikube_image_all() {
  for svc in "${SERVICES[@]}"; do
    build_minikube_image_one_by_name "$svc"
  done
}

build_docker_all() {
  for svc in "${SERVICES[@]}"; do
    build_docker_one_by_name "$svc"
  done
}

generate_k8s_one() {
  local svc="$1" port schema file image
  port="$(svc_port "$svc")"
  schema="$(svc_schema "$svc")"
  image="$IMAGE_PREFIX/$svc:$IMAGE_TAG"
  file="$K8S_DIR/$svc.yaml"
  cat > "$file" <<YAML
apiVersion: apps/v1
kind: Deployment
metadata:
  name: $svc
  namespace: $K8S_NAMESPACE
spec:
  replicas: 1
  selector:
    matchLabels:
      app: $svc
  template:
    metadata:
      labels:
        app: $svc
    spec:
      containers:
        - name: $svc
          image: $image
          imagePullPolicy: IfNotPresent
          ports:
            - containerPort: $port
          env:
            - name: SERVER_PORT
              value: "$port"
            - name: DB_URL
              value: "jdbc:postgresql://$K8S_DB_HOST:5432/lending_platform?currentSchema=$schema"
            - name: DB_USERNAME
              value: "tungtt6"
            - name: DB_PASSWORD
              value: "123456"
          readinessProbe:
            httpGet:
              path: /actuator/health/readiness
              port: $port
            initialDelaySeconds: 20
            periodSeconds: 10
          livenessProbe:
            httpGet:
              path: /actuator/health/liveness
              port: $port
            initialDelaySeconds: 40
            periodSeconds: 20
---
apiVersion: v1
kind: Service
metadata:
  name: $svc
  namespace: $K8S_NAMESPACE
spec:
  type: NodePort
  selector:
    app: $svc
  ports:
    - port: $port
      targetPort: $port
YAML
  echo "$file"
}

ensure_k8s_namespace() {
  "$KUBECTL_BIN" get namespace "$K8S_NAMESPACE" >/dev/null 2>&1 || "$KUBECTL_BIN" create namespace "$K8S_NAMESPACE"
}

deploy_k8s_one_by_name() {
  local svc="$1" file
  ensure_k8s_namespace
  file="$(generate_k8s_one "$svc")"
  "$KUBECTL_BIN" apply -f "$file"
  "$KUBECTL_BIN" rollout status "deployment/$svc" -n "$K8S_NAMESPACE" --timeout=180s || true
}

deploy_k8s_all() {
  ensure_k8s_namespace
  for svc in "${SERVICES[@]}"; do
    deploy_k8s_one_by_name "$svc"
  done
}

k8s_status() {
  "$KUBECTL_BIN" get pods,svc -n "$K8S_NAMESPACE" -o wide
}

delete_k8s_all() {
  if "$KUBECTL_BIN" get namespace "$K8S_NAMESPACE" >/dev/null 2>&1; then
    "$KUBECTL_BIN" delete namespace "$K8S_NAMESPACE"
  else
    yellow "Namespace $K8S_NAMESPACE does not exist"
    echo
  fi
}

shutdown_k8s_all() { delete_k8s_all; }
shutdown_k8s_one_by_name() { delete_k8s_one_by_name "$1"; }

open_k8s_dashboard() {
  "$MINIKUBE_BIN" dashboard
}

delete_k8s_one_by_name() {
  local svc="$1"
  if "$KUBECTL_BIN" get namespace "$K8S_NAMESPACE" >/dev/null 2>&1; then
    "$KUBECTL_BIN" delete deployment "$svc" -n "$K8S_NAMESPACE" --ignore-not-found=true
    "$KUBECTL_BIN" delete service "$svc" -n "$K8S_NAMESPACE" --ignore-not-found=true
  else
    yellow "Namespace $K8S_NAMESPACE does not exist"
    echo
  fi
}

k8s_logs_one_by_name() {
  local svc="$1"
  "$KUBECTL_BIN" logs -n "$K8S_NAMESPACE" "deployment/$svc" --tail=150
}

k8s_describe_one_by_name() {
  local svc="$1"
  "$KUBECTL_BIN" describe pod -n "$K8S_NAMESPACE" -l "app=$svc"
}

k8s_port_forward_one_by_name() {
  local svc="$1" port
  port="$(svc_port "$svc")"
  echo "Port-forwarding $svc: http://localhost:$port -> service/$svc:$port"
  echo "Press Ctrl+C to stop port-forward."
  "$KUBECTL_BIN" port-forward -n "$K8S_NAMESPACE" "service/$svc" "$port:$port"
}

check_k8s_prerequisites() {
  echo "Checking Kubernetes prerequisites..."
  command -v "$KUBECTL_BIN" >/dev/null 2>&1 && green "kubectl found" || red "kubectl not found"
  echo
  command -v "$MINIKUBE_BIN" >/dev/null 2>&1 && green "minikube found" || yellow "minikube not found"
  echo
  "$KUBECTL_BIN" get nodes -o wide || true
  if command -v "$MINIKUBE_BIN" >/dev/null 2>&1; then
    "$MINIKUBE_BIN" status || true
  fi
}

open_man_path() {
  echo "Postman collection: $BASE_DIR/Lending_Microservices_Demo.postman_collection.json"
}

print_env_help() {
  cat <<EOF
Environment variables:
  JAVA_BIN=$JAVA_BIN
  GRADLE_BIN=$GRADLE_BIN
  DOCKER_BIN=$DOCKER_BIN
  KUBECTL_BIN=$KUBECTL_BIN
  MINIKUBE_BIN=$MINIKUBE_BIN
  IMAGE_PREFIX=$IMAGE_PREFIX
  IMAGE_TAG=$IMAGE_TAG
  K8S_NAMESPACE=$K8S_NAMESPACE
  K8S_DB_HOST=$K8S_DB_HOST
  GRADLE_VERSION=$GRADLE_VERSION
  POSTGRES_DB=$POSTGRES_DB
  POSTGRES_USER=$POSTGRES_USER
  POSTGRES_PASSWORD=$POSTGRES_PASSWORD

Examples:
  IMAGE_PREFIX=localhost:5000/lending IMAGE_TAG=v1 ./lending-ui.sh
  JAVA_BIN=/usr/lib/jvm/java-17-openjdk-amd64/bin/java ./lending-ui.sh
EOF
}

menu() {
  [[ -t 1 ]] && clear || true
  blue "=============================================="
  echo
  blue " Lending Microservices Terminal UI"
  echo
  blue "=============================================="
  echo
  echo "[Local services]"
  echo "1. Check health all services"
  echo "2. Show running services"
  echo "3. Start all services"
  echo "4. Start one service (show list and choose)"
  echo "5. Kill one service (show running list and choose)"
  echo "6. Kill all services"
  echo "7. Check service log"
  echo "8. Follow service log"
  echo
  echo "[Build JAR]"
  echo "10. Build all services jar"
  echo "11. Build one service jar"
  echo "12. Rebuild all services jar (clean build)"
  echo "13. Rebuild one service jar (show list and choose)"
  echo
  echo "[Docker images]"
  echo "20. Build all services to Docker image"
  echo "21. Build one service to Docker image"
  echo
  echo "[Kubernetes / Minikube]"
  echo "30. Check k8s prerequisites"
  echo "31. K8s status"
  echo "32. Deploy all services to k8s local"
  echo "33. Deploy one service to k8s local"
  echo "34. Delete one service from k8s local"
  echo "35. Delete all k8s resources"
  echo "36. K8s logs one service"
  echo "37. K8s describe one service"
  echo "38. K8s port-forward one service"
  echo "39. Build all services to Minikube image"
  echo "40. Build one service to Minikube image"
  echo "41. Build image and deploy all to Minikube"
  echo "42. Build image and deploy one to Minikube"
  echo "43. Shutdown all services from k8s local"
  echo "44. Shutdown one service from k8s local"
  echo "45. Open Minikube dashboard"
  echo
  echo "[Docs / Config]"
  echo "90. Show Postman collection path"
  echo "91. Show environment config"
  echo "998. Check required system missing + auto patch"
  echo "999. Exit"
  echo
}

main_loop() {
  local choice svc
  while true; do
    menu
    read -r -p "Choose: " choice
    case "$choice" in
      1) check_health_all; pause ;;
      2) show_running_services; pause ;;
      3) start_all_services; pause ;;
      4) svc="$(choose_service "Choose service to start")" && start_one_service_by_name "$svc"; pause ;;
      5) svc="$(choose_running_service "Choose running service to kill")" && kill_one_service_by_name "$svc"; pause ;;
      6) kill_all_services; pause ;;
      7) check_logs; pause ;;
      8) follow_logs ;;
      10) for svc in "${SERVICES[@]}"; do build_one_service "$svc"; done; pause ;;
      11) svc="$(choose_service "Choose service to build jar")" && build_one_service "$svc"; pause ;;
      12) rebuild_all_services; pause ;;
      13) svc="$(choose_service "Choose service to rebuild jar")" && rebuild_one_service_by_name "$svc"; pause ;;
      20) build_docker_all; pause ;;
      21) svc="$(choose_service "Choose service to build Docker image")" && build_docker_one_by_name "$svc"; pause ;;
      30) check_k8s_prerequisites; pause ;;
      31) k8s_status; pause ;;
      32) deploy_k8s_all; pause ;;
      33) svc="$(choose_service "Choose service to deploy to k8s")" && deploy_k8s_one_by_name "$svc"; pause ;;
      34) svc="$(choose_service "Choose service to delete from k8s")" && delete_k8s_one_by_name "$svc"; pause ;;
      35) delete_k8s_all; pause ;;
      36) svc="$(choose_service "Choose service to view k8s logs")" && k8s_logs_one_by_name "$svc"; pause ;;
      37) svc="$(choose_service "Choose service to describe in k8s")" && k8s_describe_one_by_name "$svc"; pause ;;
      38) svc="$(choose_service "Choose service to port-forward")" && k8s_port_forward_one_by_name "$svc" ;;
      39) build_minikube_image_all; pause ;;
      40) svc="$(choose_service "Choose service to build Minikube image")" && build_minikube_image_one_by_name "$svc"; pause ;;
      41) deploy_image_all; pause ;;
      42) svc="$(choose_service "Choose service to build image and deploy")" && deploy_image_one_by_name "$svc"; pause ;;
      43) shutdown_k8s_all; pause ;;
      44) svc="$(choose_service "Choose service to shutdown from k8s")" && shutdown_k8s_one_by_name "$svc"; pause ;;
      45) open_k8s_dashboard ;;
      90) open_postman_path; pause ;;
      91) print_env_help; pause ;;
      998) check_required_system_missing; pause ;;
      999) echo "Bye"; exit 0 ;;
      *) red "Invalid choice"; echo; pause ;;
    esac
  done
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  main_loop
fi
