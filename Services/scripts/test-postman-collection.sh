#!/usr/bin/env bash
set -Eeuo pipefail

BASE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
COLLECTION="$BASE_DIR/Lending_Microservices_Demo.postman_collection.json"
GENERATOR="$BASE_DIR/scripts/generate-postman-collection.py"
PASS=0
FAIL=0

assert_contains() {
  local name="$1" needle="$2" haystack="$3"
  if [[ "$haystack" == *"$needle"* ]]; then
    echo "PASS: $name"
    PASS=$((PASS + 1))
  else
    echo "FAIL: $name"
    echo "  expected content to contain: $needle"
    FAIL=$((FAIL + 1))
  fi
}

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

echo "Running Postman collection unit tests..."
python3 -m json.tool "$COLLECTION" >/dev/null
echo "PASS: collection JSON syntax"
PASS=$((PASS + 1))
python3 -m py_compile "$GENERATOR"
echo "PASS: generator Python syntax"
PASS=$((PASS + 1))

SUMMARY="$(python3 - "$COLLECTION" <<'PY'
import json, sys
from pathlib import Path
collection = json.loads(Path(sys.argv[1]).read_text())
flat = []
def walk(items):
    for it in items:
        if 'item' in it:
            walk(it['item'])
        else:
            flat.append(it)
walk(collection['item'])
headers = json.dumps(collection)
print('name=' + collection['info']['name'])
print('request_count=' + str(len(flat)))
print('has_login=' + str(any(i['name'] == '00.1 Login as credit approver' for i in flat)))
print('has_gateway=' + str(any('Gateway - loan products' in i['name'] for i in flat)))
print('has_auth_header=' + str('Bearer {{token}}' in headers))
print('has_run_national_id=' + str('{{runNationalId}}' in headers))
print('has_tests=' + str('pm.test' in headers))
print('has_final_repayment=' + str(any(i['name'] == '17.1 Execute repayment' for i in flat)))
PY
)"

assert_contains "collection name full workflow" "Full Workflow With Tests" "$SUMMARY"
assert_contains "has login request" "has_login=True" "$SUMMARY"
assert_contains "has gateway check" "has_gateway=True" "$SUMMARY"
assert_contains "has bearer headers" "has_auth_header=True" "$SUMMARY"
assert_contains "has dynamic national id" "has_run_national_id=True" "$SUMMARY"
assert_contains "has postman tests" "has_tests=True" "$SUMMARY"
assert_contains "has final repayment" "has_final_repayment=True" "$SUMMARY"
REQUEST_COUNT="$(awk -F= '/^request_count=/{print $2}' <<<"$SUMMARY")"
assert_equals "request count" "32" "$REQUEST_COUNT"

echo
echo "Tests completed: PASS=$PASS FAIL=$FAIL"
if (( FAIL > 0 )); then
  exit 1
fi
