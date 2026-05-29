#!/usr/bin/env bash

set -Eeuo pipefail

BASE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
UI_FILE="$BASE_DIR/lending-ui.sh"

PASS=0
FAIL=0

assert_equals() {
  local name="$1" expected="$2" actual="$3"
  if [[ "$expected" == "$actual" ]]; then
    echo "PASS: $name"
    PASS=$((PASS + 1))
  else
    echo "FAIL: $name"
    echo "  expected: $expected"
    echo "  actual:   $actual"
    FAIL=$((FAIL + 1))
  fi
}

assert_contains() {
  local name="$1" needle="$2" haystack="$3"
  if [[ "$haystack" == *"$needle"* ]]; then
    echo "PASS: $name"
    PASS=$((PASS + 1))
  else
    echo "FAIL: $name"
    echo "  expected output to contain: $needle"
    FAIL=$((FAIL + 1))
  fi
}

assert_file_exists() {
  local name="$1" file="$2"
  if [[ -f "$file" ]]; then
    echo "PASS: $name"
    PASS=$((PASS + 1))
  else
    echo "FAIL: $name"
    echo "  missing file: $file"
    FAIL=$((FAIL + 1))
  fi
}

echo "Running lending-ui.sh unit tests..."

bash -n "$UI_FILE"
echo "PASS: bash syntax"
PASS=$((PASS + 1))

# shellcheck is optional because it may not be installed on demo machines.
if command -v shellcheck >/dev/null 2>&1; then
  shellcheck "$UI_FILE"
  echo "PASS: shellcheck"
  PASS=$((PASS + 1))
else
  echo "SKIP: shellcheck is not installed"
fi

# shellcheck source=../lending-ui.sh
source "$UI_FILE"

assert_equals "service count" "11" "${#SERVICES[@]}"
assert_equals "customer-service port" "8081" "$(svc_port customer-service)"
assert_equals "repayment-service port" "8091" "$(svc_port repayment-service)"
assert_equals "customer-service schema" "customer_svc" "$(svc_schema customer-service)"
assert_equals "repayment-service schema" "repayment_svc" "$(svc_schema repayment-service)"
assert_equals "pid file path" "$BASE_DIR/pids/customer-service.pid" "$(pid_file customer-service)"
assert_equals "log file path" "$BASE_DIR/logs/customer-service.log" "$(log_file customer-service)"
assert_file_exists "customer jar exists" "$BASE_DIR/customer-service/build/libs/customer-service-0.0.1-SNAPSHOT.jar"

ENV_OUTPUT="$(print_env_help)"
assert_contains "env help has JAVA_BIN" "JAVA_BIN=" "$ENV_OUTPUT"
assert_contains "env help has K8S_NAMESPACE" "K8S_NAMESPACE=" "$ENV_OUTPUT"
assert_contains "env help has MINIKUBE_BIN" "MINIKUBE_BIN=" "$ENV_OUTPUT"
assert_contains "env help has K8S_DB_HOST" "K8S_DB_HOST=" "$ENV_OUTPUT"
assert_contains "env help has GRADLE_VERSION" "GRADLE_VERSION=" "$ENV_OUTPUT"

POSTMAN_OUTPUT="$(open_postman_path)"
assert_contains "postman path output" "Lending_Microservices_Demo.postman_collection.json" "$POSTMAN_OUTPUT"

MENU_OUTPUT="$(printf '999\n' | "$UI_FILE")"
assert_contains "menu has start all" "1. Start all service" "$MENU_OUTPUT"
assert_contains "menu has exit" "999. Exit" "$MENU_OUTPUT"
assert_contains "menu exits" "Bye" "$MENU_OUTPUT"

STATUS_OUTPUT="$(show_services)"
assert_contains "show services includes customer" "customer-service" "$STATUS_OUTPUT"
assert_contains "show services includes repayment" "repayment-service" "$STATUS_OUTPUT"

RUNNING_OUTPUT="$(show_running_services)"
assert_contains "show running services has title" "Running services" "$RUNNING_OUTPUT"

MENU_RUNNING_OUTPUT="$(printf '18\n\n999\n' | "$UI_FILE")"
assert_contains "menu has services running" "18. Services running" "$MENU_RUNNING_OUTPUT"
assert_contains "services running option executes" "Running services" "$MENU_RUNNING_OUTPUT"

MENU_K8S_OUTPUT="$(printf '999\n' | "$UI_FILE")"
assert_contains "menu has minikube image build" "19. Build all service to Minikube image" "$MENU_K8S_OUTPUT"
assert_contains "menu has k8s logs" "22. K8s logs one service" "$MENU_K8S_OUTPUT"
assert_contains "menu has k8s prerequisites" "25. Check k8s prerequisites" "$MENU_K8S_OUTPUT"
assert_contains "menu has deploy image all" "26. Build image and deploy all to Minikube" "$MENU_K8S_OUTPUT"
assert_contains "menu has deploy image one" "27. Build image and deploy one to Minikube" "$MENU_K8S_OUTPUT"
assert_contains "menu has shutdown all k8s" "28. Shutdown all service from k8s local" "$MENU_K8S_OUTPUT"
assert_contains "menu has shutdown one k8s" "29. Shutdown one service from k8s local" "$MENU_K8S_OUTPUT"
assert_contains "menu has dashboard" "30. Open Minikube dashboard" "$MENU_K8S_OUTPUT"
assert_contains "menu has system checker" "998. Check required system missing" "$MENU_K8S_OUTPUT"

K8S_FILE="$(generate_k8s_one customer-service)"
assert_file_exists "k8s manifest generated" "$K8S_FILE"
K8S_CONTENT="$(cat "$K8S_FILE")"
assert_contains "k8s manifest has deployment" "kind: Deployment" "$K8S_CONTENT"
assert_contains "k8s manifest uses db host variable" "$K8S_DB_HOST" "$K8S_CONTENT"

SYSTEM_CHECK_OUTPUT="$(AUTO_FIX_SYSTEM=no check_required_system_missing 2>&1 || true)"
assert_contains "system checker has title" "Required system checker" "$SYSTEM_CHECK_OUTPUT"
assert_contains "system checker checks gradle first" "Step 1: project-local Gradle in Tools" "$SYSTEM_CHECK_OUTPUT"
assert_contains "system checker checks project files" "Project files check" "$SYSTEM_CHECK_OUTPUT"
assert_contains "system checker recommends validation" "Recommended validation commands" "$SYSTEM_CHECK_OUTPUT"

CHOOSE_OUTPUT="$(printf '3\n1\n\n999\n' | "$UI_FILE" 2>&1 || true)"
assert_contains "start one service shows service list" "customer-service" "$CHOOSE_OUTPUT"
assert_contains "start one service shows prompt" "Choose service to start" "$CHOOSE_OUTPUT"

CHOOSE_KILL_OUTPUT="$(printf '4\n999\n\n999\n' | "$UI_FILE" 2>&1 || true)"
assert_contains "kill one service shows running list" "Running services" "$CHOOSE_KILL_OUTPUT"
assert_contains "kill one service shows prompt" "Choose running service to kill" "$CHOOSE_KILL_OUTPUT"

echo
echo "Tests completed: PASS=$PASS FAIL=$FAIL"

if (( FAIL > 0 )); then
  exit 1
fi
