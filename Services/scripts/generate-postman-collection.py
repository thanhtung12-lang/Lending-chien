#!/usr/bin/env python3
"""Generate the verified full-flow Postman collection for the lending demo."""
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "Lending_Microservices_Demo.postman_collection.json"


def header(auth=True):
    headers = [{"key": "Content-Type", "value": "application/json"}]
    if auth:
        headers.append({"key": "Authorization", "value": "Bearer {{token}}"})
    return headers


def test_script(lines):
    return [{"listen": "test", "script": {"type": "text/javascript", "exec": lines}}]


def item(name, method, url, body=None, tests=None, auth=True):
    req = {"method": method, "header": header(auth), "url": url}
    if body is not None:
        req["body"] = {"mode": "raw", "raw": json.dumps(body, indent=2)}
    out = {"name": name, "request": req}
    if tests:
        out["event"] = test_script(tests)
    return out


def ok_tests(expected_status, extra=None):
    lines = [
        f"pm.test('status is {expected_status}', function () {{ pm.response.to.have.status({expected_status}); }});",
        "pm.test('response is json', function () { pm.response.to.be.json; });",
    ]
    if extra:
        lines.extend(extra)
    return lines


collection = {
    "info": {
        "name": "Lending Microservices Demo - Full Workflow With Tests",
        "schema": "https://schema.getpostman.com/json/collection/v2.1.0/collection.json",
        "description": "Full lending workflow with login, bearer auth, direct service URLs, Kong Gateway checks, variable capture, and Postman tests for each critical step. Run from top to bottom.",
    },
    "item": [],
    "variable": [
        {"key": "gatewayUrl", "value": "http://localhost:8000/api/v1"},
        {"key": "authUrl", "value": "http://localhost:8093/api/v1"},
        {"key": "baseUrl", "value": "http://localhost:8081/api/v1"},
        {"key": "productUrl", "value": "http://localhost:8082/api/v1"},
        {"key": "losUrl", "value": "http://localhost:8083/api/v1"},
        {"key": "documentUrl", "value": "http://localhost:8084/api/v1"},
        {"key": "scoringUrl", "value": "http://localhost:8085/api/v1"},
        {"key": "riskUrl", "value": "http://localhost:8086/api/v1"},
        {"key": "collateralUrl", "value": "http://localhost:8092/api/v1"},
        {"key": "approvalUrl", "value": "http://localhost:8087/api/v1"},
        {"key": "contractUrl", "value": "http://localhost:8088/api/v1"},
        {"key": "disbursementUrl", "value": "http://localhost:8089/api/v1"},
        {"key": "lmsUrl", "value": "http://localhost:8090/api/v1"},
        {"key": "repaymentUrl", "value": "http://localhost:8091/api/v1"},
        {"key": "runNationalId", "value": "AUTO_SET_FROM_LOGIN"},
        {"key": "token", "value": "AUTO_SET_FROM_LOGIN"},
        {"key": "customerId", "value": "AUTO_SET_FROM_STEP_02"},
        {"key": "productId", "value": "AUTO_SET_FROM_STEP_03"},
        {"key": "applicationId", "value": "AUTO_SET_FROM_STEP_05"},
        {"key": "documentId", "value": "AUTO_SET_FROM_STEP_07"},
        {"key": "scoreRequestId", "value": "AUTO_SET_FROM_STEP_08"},
        {"key": "riskAssessmentId", "value": "AUTO_SET_FROM_STEP_09"},
        {"key": "collateralId", "value": "AUTO_SET_FROM_STEP_10"},
        {"key": "approvalRequestId", "value": "AUTO_SET_FROM_STEP_11"},
        {"key": "contractId", "value": "AUTO_SET_FROM_STEP_12"},
        {"key": "disbursementId", "value": "AUTO_SET_FROM_STEP_13"},
        {"key": "loanAccountId", "value": "AUTO_SET_FROM_STEP_15"},
        {"key": "repaymentId", "value": "AUTO_SET_FROM_STEP_17"},
    ],
}

collection["item"].append({
    "name": "00 Auth and Gateway Checks",
    "item": [
        item(
            "00.1 Login as credit approver",
            "POST",
            "{{authUrl}}/auth/login",
            {"username": "approver", "password": "123456"},
            ok_tests(200, [
                "const json = pm.response.json();",
                "pm.expect(json.token).to.be.a('string').and.not.empty;",
                "pm.expect(json.user.role).to.eql('CREDIT_MANAGER');",
                "pm.collectionVariables.set('token', json.token);",
                "pm.collectionVariables.set('runNationalId', String(Date.now()).slice(-12).padStart(12, '0'));",
            ]),
            auth=False,
        ),
        item("00.2 Auth me", "GET", "{{authUrl}}/auth/me", tests=ok_tests(200, ["pm.expect(pm.response.json().claims.role).to.eql('CREDIT_MANAGER');"])),
        {"name": "00.3 Kong Admin - status", "request": {"method": "GET", "header": [], "url": "http://localhost:8001/status"}, "event": test_script(["pm.test('kong admin status ok', function () { pm.expect(pm.response.code).to.be.oneOf([200, 404]); });"])},
        {"name": "00.4 Kong Admin - services", "request": {"method": "GET", "header": [], "url": "http://localhost:8001/services"}, "event": test_script(["pm.test('kong admin services reachable', function () { pm.response.to.have.status(200); });"])},
        item("00.5 Gateway - loan products via Kong", "GET", "{{gatewayUrl}}/loan-products", tests=ok_tests(200, ["pm.expect(pm.response.json()).to.be.an('array');"])),
    ],
})

steps = [
    item("01 Search customer by generated national id", "GET", "{{baseUrl}}/customers/search?nationalId={{runNationalId}}", tests=ok_tests(200, ["pm.expect(pm.response.json()).to.be.an('array');"])),
    item("02 Create customer", "POST", "{{baseUrl}}/customers", {
        "customer_type": "INDIVIDUAL", "full_name": "Nguyen Van Demo", "date_of_birth": "1990-01-01", "gender": "MALE", "national_id": "{{runNationalId}}", "phone_number": "0909000001", "email": "demo-{{runNationalId}}@example.com", "created_by": "postman"
    }, ok_tests(201, ["const json = pm.response.json();", "pm.expect(json.id).to.be.a('string');", "pm.expect(json.national_id).to.eql(pm.collectionVariables.get('runNationalId'));", "pm.collectionVariables.set('customerId', json.id);"])),
    item("03 View loan products", "GET", "{{productUrl}}/loan-products", tests=ok_tests(200, ["const products = pm.response.json();", "pm.expect(products).to.be.an('array').that.is.not.empty;", "pm.collectionVariables.set('productId', products[0].id);", "pm.collectionVariables.set('productCode', products[0].product_code);"])),
    item("04 Quote loan product", "POST", "{{productUrl}}/loan-products/{{productId}}/quote", {"amount": 100000000, "tenor_months": 12}, ok_tests(200, ["const json = pm.response.json();", "pm.expect(Number(json.amount)).to.eql(100000000);", "pm.expect(json.tenor_months).to.eql(12);", "pm.expect(json.estimated_monthly_payment).to.exist;"])),
    item("05 Create loan application", "POST", "{{losUrl}}/loan-applications", {"customer_id": "{{customerId}}", "product_id": "{{productId}}", "requested_amount": 100000000, "requested_tenor_months": 12, "loan_purpose": "Demo microservice course", "channel": "POSTMAN"}, ok_tests(201, ["const json = pm.response.json();", "pm.expect(json.status).to.eql('DRAFT');", "pm.collectionVariables.set('applicationId', json.id);"])),
    item("06 Submit loan application", "POST", "{{losUrl}}/loan-applications/{{applicationId}}/submit", tests=ok_tests(200, ["pm.expect(pm.response.json().status).to.eql('SUBMITTED');"])),
    item("07 Upload document metadata", "POST", "{{documentUrl}}/documents", {"application_id": "{{applicationId}}", "customer_id": "{{customerId}}", "document_type": "NATIONAL_ID", "document_name": "CCCD Demo", "document_no": "{{runNationalId}}"}, ok_tests(201, ["const json = pm.response.json();", "pm.expect(json.status).to.eql('UPLOADED');", "pm.collectionVariables.set('documentId', json.id);"])),
    item("07.1 Add document file", "POST", "{{documentUrl}}/documents/{{documentId}}/files", {"file_name": "cccd.pdf", "file_url": "local://cccd.pdf", "mime_type": "application/pdf", "file_size": 2048}, ok_tests(201, ["pm.expect(pm.response.json().document_id).to.eql(pm.collectionVariables.get('documentId'));"])),
    item("07.2 Verify document", "POST", "{{documentUrl}}/documents/{{documentId}}/verify", {"verification_status": "VERIFIED", "verified_by": "postman"}, ok_tests(200, ["pm.expect(pm.response.json().verification_status).to.eql('VERIFIED');"])),
    item("08 Create credit score request", "POST", "{{scoringUrl}}/credit-scores/requests", {"application_id": "{{applicationId}}", "customer_id": "{{customerId}}", "scoring_type": "APPLICATION"}, ok_tests(201, ["const json = pm.response.json();", "pm.expect(json.status).to.eql('PENDING');", "pm.collectionVariables.set('scoreRequestId', json.id);"])),
    item("08.1 Get credit score result", "GET", "{{scoringUrl}}/credit-scores/requests/{{scoreRequestId}}/result", tests=ok_tests(200, ["const json = pm.response.json();", "pm.expect(json.recommendation).to.eql('APPROVE');", "pm.expect(json.score).to.be.above(0);"])),
    item("09 Create risk assessment", "POST", "{{riskUrl}}/risk-assessments", {"application_id": "{{applicationId}}", "customer_id": "{{customerId}}"}, ok_tests(201, ["const json = pm.response.json();", "pm.expect(json.status).to.eql('PENDING');", "pm.collectionVariables.set('riskAssessmentId', json.id);"])),
    item("09.1 Evaluate risk", "POST", "{{riskUrl}}/risk-assessments/{{riskAssessmentId}}/evaluate", tests=ok_tests(200, ["const json = pm.response.json();", "pm.expect(json.status).to.eql('COMPLETED');", "pm.expect(json.decision).to.eql('APPROVE');"])),
    item("10 Create collateral", "POST", "{{collateralUrl}}/collaterals", {"application_id": "{{applicationId}}", "customer_id": "{{customerId}}", "collateral_type": "REAL_ESTATE", "collateral_name": "Demo house collateral", "description": "Collateral for secured lending demo", "estimated_value": 150000000, "currency": "VND"}, ok_tests(201, ["const json = pm.response.json();", "pm.expect(json.status).to.eql('PENDING');", "pm.collectionVariables.set('collateralId', json.id);"])),
    item("10.1 Add collateral owner", "POST", "{{collateralUrl}}/collaterals/{{collateralId}}/owners", {"owner_customer_id": "{{customerId}}", "owner_name": "Nguyen Van Demo", "owner_national_id": "{{runNationalId}}", "ownership_ratio": 100.00, "relationship": "SELF"}, ok_tests(201, ["pm.expect(pm.response.json().collateral_id).to.eql(pm.collectionVariables.get('collateralId'));"])),
    item("10.2 Add collateral valuation", "POST", "{{collateralUrl}}/collaterals/{{collateralId}}/valuations", {"valuation_provider": "POSTMAN_VALUATOR", "market_value": 150000000, "forced_sale_value": 120000000, "report_file_url": "local://collateral-valuation.pdf"}, ok_tests(201, ["pm.expect(Number(pm.response.json().forced_sale_value)).to.eql(120000000);"])),
    item("10.3 Collateral legal check", "POST", "{{collateralUrl}}/collaterals/{{collateralId}}/legal-check", {"legal_status": "CLEAR", "registration_no": "REG-DEMO-001", "check_result": "Collateral legal check passed", "checked_by": "postman"}, ok_tests(201, ["pm.expect(pm.response.json().legal_status).to.eql('CLEAR');"])),
    item("11 Create approval request", "POST", "{{approvalUrl}}/approval-requests", {"application_id": "{{applicationId}}", "requested_amount": 100000000, "total_steps": 1}, ok_tests(201, ["const json = pm.response.json();", "pm.expect(json.status).to.eql('PENDING');", "pm.collectionVariables.set('approvalRequestId', json.id);"])),
    item("11.1 Approve loan", "POST", "{{approvalUrl}}/approval-requests/{{approvalRequestId}}/actions", {"action": "APPROVE", "comment": "Approved for demo", "acted_by": "credit-manager"}, ok_tests(200, ["pm.expect(pm.response.json().status).to.eql('APPROVED');"])),
    item("12 Create contract", "POST", "{{contractUrl}}/contracts", {"application_id": "{{applicationId}}", "customer_id": "{{customerId}}", "loan_amount": 100000000, "tenor_months": 12, "interest_rate": 14.5}, ok_tests(201, ["const json = pm.response.json();", "pm.expect(json.status).to.eql('DRAFT');", "pm.collectionVariables.set('contractId', json.id);"])),
    item("12.1 Sign contract", "POST", "{{contractUrl}}/contracts/{{contractId}}/signatures", {"signer_type": "CUSTOMER", "signer_name": "Nguyen Van Demo", "signature_method": "OTP"}, ok_tests(200, ["pm.expect(pm.response.json().signature_status).to.eql('SIGNED');"])),
    item("13 Create disbursement request", "POST", "{{disbursementUrl}}/disbursements", {"application_id": "{{applicationId}}", "contract_id": "{{contractId}}", "customer_id": "{{customerId}}", "amount": 100000000}, ok_tests(201, ["const json = pm.response.json();", "pm.expect(json.status).to.eql('PENDING');", "pm.collectionVariables.set('disbursementId', json.id);"])),
    item("14 Execute disbursement", "POST", "{{disbursementUrl}}/disbursements/{{disbursementId}}/execute", tests=ok_tests(200, ["pm.expect(pm.response.json().status).to.eql('COMPLETED');"])),
    item("15 Create loan account", "POST", "{{lmsUrl}}/loan-accounts", {"application_id": "{{applicationId}}", "contract_id": "{{contractId}}", "customer_id": "{{customerId}}", "product_id": "{{productId}}", "principal_amount": 100000000, "interest_rate": 14.5, "tenor_months": 12}, ok_tests(201, ["const json = pm.response.json();", "pm.expect(json.status).to.eql('ACTIVE');", "pm.collectionVariables.set('loanAccountId', json.id);"])),
    item("16 View repayment schedules", "GET", "{{lmsUrl}}/loan-accounts/{{loanAccountId}}/schedules", tests=ok_tests(200, ["const json = pm.response.json();", "pm.expect(json.items).to.be.an('array').with.lengthOf(12);"])),
    item("17 Create repayment order", "POST", "{{repaymentUrl}}/repayments", {"loan_account_id": "{{loanAccountId}}", "customer_id": "{{customerId}}", "expected_amount": 8333333.33}, ok_tests(201, ["const json = pm.response.json();", "pm.expect(json.status).to.eql('PENDING');", "pm.collectionVariables.set('repaymentId', json.id);"])),
    item("17.1 Execute repayment", "POST", "{{repaymentUrl}}/repayments/{{repaymentId}}/execute", {"amount": 8333333.33}, ok_tests(200, ["pm.expect(pm.response.json().status).to.eql('PAID');"])),
]
collection["item"].extend(steps)

OUT.write_text(json.dumps(collection, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
print(f"Wrote {OUT}")
