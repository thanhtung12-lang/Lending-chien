# n8n Lending Microservices Workflow

Import `Lending_Microservices_Demo_n8n_workflow.json` into n8n.

## Purpose

This workflow visualizes and executes the same local lending API flow as the Postman collection:

- Customer onboarding
- Product and quote
- Application and document verification
- Scoring, risk, and approval
- Contract and disbursement
- Loan servicing and repayment

Each main HTTP block includes notes describing:

- Input
- Output
- Endpoint purpose

Sticky notes group the workflow into lifecycle phases similar to `ImagesFlow/FlowWeight-LENDING.png`.

## Prerequisites

Start local services first:

```bash
cd /home/hcm/Downloads/Group2_MCS/Projects/Services
./lending-ui.sh
```

Use option `1` to start all services or option `10` to check health.

## Import in n8n

1. Open local n8n.
2. Choose **Import from File**.
3. Select `Services/n8n/Lending_Microservices_Demo_n8n_workflow.json`.
4. Click **Execute workflow** on the manual trigger.

## Expected final output

The final node `24 Flow Summary - IDs and final status` returns all important IDs:

- `customerId`
- `productId`
- `applicationId`
- `documentId`
- `scoreRequestId`
- `riskAssessmentId`
- `approvalRequestId`
- `contractId`
- `disbursementId`
- `loanAccountId`
- `repaymentId`

and final repayment execution status.
