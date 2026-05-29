#!/usr/bin/env bash
set -euo pipefail
RUN_ID=$(date +%s%N)
AUTH_URL=${AUTH_URL:-http://localhost:8093/api/v1}
CUSTOMER_URL=${CUSTOMER_URL:-http://localhost:8081/api/v1}
PRODUCT_URL=${PRODUCT_URL:-http://localhost:8082/api/v1}
LOS_URL=${LOS_URL:-http://localhost:8083/api/v1}
DOCUMENT_URL=${DOCUMENT_URL:-http://localhost:8084/api/v1}
SCORING_URL=${SCORING_URL:-http://localhost:8085/api/v1}
RISK_URL=${RISK_URL:-http://localhost:8086/api/v1}
COLLATERAL_URL=${COLLATERAL_URL:-http://localhost:8092/api/v1}
APPROVAL_URL=${APPROVAL_URL:-http://localhost:8087/api/v1}
CONTRACT_URL=${CONTRACT_URL:-http://localhost:8088/api/v1}
DISBURSEMENT_URL=${DISBURSEMENT_URL:-http://localhost:8089/api/v1}
LMS_URL=${LMS_URL:-http://localhost:8090/api/v1}
REPAYMENT_URL=${REPAYMENT_URL:-http://localhost:8091/api/v1}
TMP_BODY="${TMPDIR:-/tmp}/lending-smoke-body-$$.json"
trap 'rm -f "$TMP_BODY"' EXIT
request(){
  local expected="$1" method="$2" url="$3" body="${4:-}"
  local status
  if [[ "$method" == "GET" ]]; then
    if [[ -n "${AUTH_TOKEN:-}" ]]; then
      status=$(curl -sS -o "$TMP_BODY" -w '%{http_code}' -H "Authorization: Bearer $AUTH_TOKEN" "$url")
    else
      status=$(curl -sS -o "$TMP_BODY" -w '%{http_code}' "$url")
    fi
  else
    if [[ -n "${AUTH_TOKEN:-}" ]]; then
      status=$(curl -sS -o "$TMP_BODY" -w '%{http_code}' -H 'Content-Type: application/json' -H "Authorization: Bearer $AUTH_TOKEN" -X "$method" "$url" -d "$body")
    else
      status=$(curl -sS -o "$TMP_BODY" -w '%{http_code}' -H 'Content-Type: application/json' -X "$method" "$url" -d "$body")
    fi
  fi
  if [[ "$status" != "$expected" ]]; then
    echo "Expected HTTP $expected but got $status for $method $url" >&2
    cat "$TMP_BODY" >&2
    exit 1
  fi
  cat "$TMP_BODY"
}
AUTH_TOKEN=${AUTH_TOKEN:-$(request 200 POST "$AUTH_URL/auth/login" '{"username":"maker","password":"123456"}' | python3 -c 'import sys,json; print(json.load(sys.stdin)["token"])')}
MAKER_TOKEN="$AUTH_TOKEN"
APPROVER_TOKEN=${APPROVER_TOKEN:-$(AUTH_TOKEN= request 200 POST "$AUTH_URL/auth/login" '{"username":"approver","password":"123456"}' | python3 -c 'import sys,json; print(json.load(sys.stdin)["token"])')}
json_post(){ request 201 POST "$1" "$2"; }
json_post_ok(){ request 200 POST "$1" "$2"; }
json_get(){ request 200 GET "$1"; }
expect_status(){ request "$1" "$2" "$3" "${4:-}" >/dev/null; echo "OK HTTP $1 $2 $3"; }
extract_id(){ python3 -c 'import sys,json; data=json.load(sys.stdin); assert "id" in data, data; print(data["id"])'; }
assert_json_field(){ python3 -c 'import sys,json; data=json.load(sys.stdin); assert str(data.get(sys.argv[1])) == sys.argv[2], data; print(f"OK {sys.argv[1]}={sys.argv[2]}")' "$1" "$2"; }
assert_json_bool(){ python3 -c 'import sys,json; data=json.load(sys.stdin); expected=sys.argv[2].lower()=="true"; assert data.get(sys.argv[1]) is expected, data; print(f"OK {sys.argv[1]}={expected}")' "$1" "$2"; }
assert_json_array_non_empty(){ python3 -c 'import sys,json; data=json.load(sys.stdin); assert isinstance(data,list) and len(data)>0, data; print(f"OK array size={len(data)}")'; }

echo "1. Create customer"
customer_id=$(json_post "$CUSTOMER_URL/customers" "{\"customer_type\":\"INDIVIDUAL\",\"full_name\":\"Smoke Test $RUN_ID\",\"national_id\":\"$RUN_ID\",\"phone_number\":\"09${RUN_ID:0:8}\"}" | extract_id)
json_get "$CUSTOMER_URL/customers?national_id=$RUN_ID&exists=true" | assert_json_bool exists true
expect_status 409 POST "$CUSTOMER_URL/customers" "{\"customer_type\":\"INDIVIDUAL\",\"full_name\":\"Smoke Duplicate\",\"national_id\":\"$RUN_ID\",\"phone_number\":\"09${RUN_ID:0:8}\"}"

echo "2. Get product and quote"
product_id=$(json_get "$PRODUCT_URL/loan-products" | python3 -c 'import sys,json; data=json.load(sys.stdin); assert data, data; print(data[0]["id"])')
json_post_ok "$PRODUCT_URL/loan-products/$product_id/quote" '{"amount":100000000,"tenor_months":12}' | assert_json_field currency VND
expect_status 400 POST "$PRODUCT_URL/loan-products/$product_id/quote" '{"amount":-1,"tenor_months":12}'

echo "3. Create and submit loan application"
application_id=$(json_post "$LOS_URL/loan-applications" "{\"customer_id\":\"$customer_id\",\"product_id\":\"$product_id\",\"requested_amount\":100000000,\"requested_tenor_months\":12,\"channel\":\"SMOKE\"}" | extract_id)
json_post_ok "$LOS_URL/loan-applications/$application_id/submit" '{}' | assert_json_field status SUBMITTED
expect_status 409 POST "$LOS_URL/loan-applications/$application_id/submit" '{}'

echo "4. Upload and verify document"
document_id=$(json_post "$DOCUMENT_URL/documents" "{\"application_id\":\"$application_id\",\"customer_id\":\"$customer_id\",\"document_type\":\"NATIONAL_ID\"}" | extract_id)
json_post "$DOCUMENT_URL/documents/$document_id/files" '{"file_name":"smoke.pdf","file_url":"local://smoke.pdf"}' | assert_json_field file_name smoke.pdf
json_post_ok "$DOCUMENT_URL/documents/$document_id/verify" '{"verification_status":"VERIFIED"}' | assert_json_field verification_status VERIFIED

echo "5. Score application"
score_id=$(json_post "$SCORING_URL/credit-scores/requests" "{\"application_id\":\"$application_id\",\"customer_id\":\"$customer_id\"}" | extract_id)
json_get "$SCORING_URL/credit-scores/requests/$score_id/result" | assert_json_field recommendation APPROVE

echo "6. Evaluate risk"
risk_id=$(json_post "$RISK_URL/risk-assessments" "{\"application_id\":\"$application_id\",\"customer_id\":\"$customer_id\"}" | extract_id)
json_post_ok "$RISK_URL/risk-assessments/$risk_id/evaluate" '{}' | assert_json_field decision APPROVE
expect_status 409 POST "$RISK_URL/risk-assessments/$risk_id/evaluate" '{}'

echo "7. Register, value, and legal-check collateral"
collateral_id=$(json_post "$COLLATERAL_URL/collaterals" "{\"application_id\":\"$application_id\",\"customer_id\":\"$customer_id\",\"collateral_type\":\"REAL_ESTATE\",\"collateral_name\":\"Smoke House Collateral\",\"estimated_value\":150000000}" | extract_id)
json_post "$COLLATERAL_URL/collaterals/$collateral_id/owners" "{\"owner_customer_id\":\"$customer_id\",\"owner_name\":\"Smoke Test\",\"owner_national_id\":\"$RUN_ID\",\"ownership_ratio\":100.00,\"relationship\":\"SELF\"}" | assert_json_field relationship SELF
expect_status 400 POST "$COLLATERAL_URL/collaterals/$collateral_id/owners" '{"ownership_ratio":101}'
json_post "$COLLATERAL_URL/collaterals/$collateral_id/valuations" '{"valuation_provider":"SMOKE_VALUATOR","market_value":150000000,"forced_sale_value":120000000}' | assert_json_field valuation_provider SMOKE_VALUATOR
json_post "$COLLATERAL_URL/collaterals/$collateral_id/legal-check" '{"legal_status":"CLEAR","registration_no":"SMOKE-REG","check_result":"Collateral legal check passed"}' | assert_json_field legal_status CLEAR

echo "8. Approve loan"
approval_id=$(json_post "$APPROVAL_URL/approval-requests" "{\"application_id\":\"$application_id\",\"requested_amount\":100000000}" | extract_id)
AUTH_TOKEN="$APPROVER_TOKEN"
json_post_ok "$APPROVAL_URL/approval-requests/$approval_id/actions" '{"action":"APPROVE"}' | assert_json_field status APPROVED
expect_status 409 POST "$APPROVAL_URL/approval-requests/$approval_id/actions" '{"action":"APPROVE"}'
AUTH_TOKEN="$MAKER_TOKEN"

echo "9. Create and sign contract"
contract_id=$(json_post "$CONTRACT_URL/contracts" "{\"application_id\":\"$application_id\",\"customer_id\":\"$customer_id\",\"loan_amount\":100000000,\"tenor_months\":12,\"interest_rate\":14.5}" | extract_id)
json_post_ok "$CONTRACT_URL/contracts/$contract_id/signatures" '{"signer_name":"Smoke Test"}' | assert_json_field signature_status SIGNED
expect_status 409 POST "$CONTRACT_URL/contracts/$contract_id/signatures" '{"signer_name":"Smoke Test"}'

echo "10. Create and execute disbursement"
disbursement_id=$(json_post "$DISBURSEMENT_URL/disbursements" "{\"application_id\":\"$application_id\",\"contract_id\":\"$contract_id\",\"customer_id\":\"$customer_id\",\"amount\":100000000}" | extract_id)
json_post_ok "$DISBURSEMENT_URL/disbursements/$disbursement_id/execute" '{}' | assert_json_field status COMPLETED
expect_status 409 POST "$DISBURSEMENT_URL/disbursements/$disbursement_id/execute" '{}'

echo "11. Create loan account and schedules"
loan_account_id=$(json_post "$LMS_URL/loan-accounts" "{\"application_id\":\"$application_id\",\"contract_id\":\"$contract_id\",\"customer_id\":\"$customer_id\",\"product_id\":\"$product_id\",\"principal_amount\":100000000,\"interest_rate\":14.5,\"tenor_months\":12}" | extract_id)
json_get "$LMS_URL/loan-accounts/$loan_account_id/schedules" | python3 -c 'import sys,json; data=json.load(sys.stdin); assert len(data["items"]) == 12, data; print("OK schedule_items=12")'

echo "12. Create and execute repayment"
repayment_id=$(json_post "$REPAYMENT_URL/repayments" "{\"loan_account_id\":\"$loan_account_id\",\"customer_id\":\"$customer_id\",\"expected_amount\":8333333.33}" | extract_id)
expect_status 400 POST "$REPAYMENT_URL/repayments/$repayment_id/execute" '{"amount":999999999}'
json_post_ok "$REPAYMENT_URL/repayments/$repayment_id/execute" '{"amount":8333333.33}' | assert_json_field status PAID
expect_status 409 POST "$REPAYMENT_URL/repayments/$repayment_id/execute" '{"amount":8333333.33}'

echo "Smoke flow OK: customer=$customer_id application=$application_id loanAccount=$loan_account_id"
