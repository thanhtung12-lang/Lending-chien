-- =============================================================
-- Lending Microservices Database - PostgreSQL Localhost Script
-- Version: 1.0
-- Target: PostgreSQL 15+
-- Usage:
--   createdb lending_platform
--   psql -h localhost -U postgres -d lending_platform -f lending_microservices_postgres.sql
--
-- Design note:
--   Localhost/demo uses ONE PostgreSQL database with MANY schemas to simulate
--   Database-per-Service. In production, each schema can become a separate DB.
--   Cross-service references are UUID values only. Do NOT create FK across schemas.
-- =============================================================

CREATE EXTENSION IF NOT EXISTS pgcrypto;
CREATE EXTENSION IF NOT EXISTS citext;

-- =============================================================
-- SCHEMAS
-- =============================================================
CREATE SCHEMA IF NOT EXISTS customer_svc;
CREATE SCHEMA IF NOT EXISTS product_svc;
CREATE SCHEMA IF NOT EXISTS los_svc;
CREATE SCHEMA IF NOT EXISTS document_svc;
CREATE SCHEMA IF NOT EXISTS scoring_svc;
CREATE SCHEMA IF NOT EXISTS risk_svc;
CREATE SCHEMA IF NOT EXISTS collateral_svc;
CREATE SCHEMA IF NOT EXISTS approval_svc;
CREATE SCHEMA IF NOT EXISTS contract_svc;
CREATE SCHEMA IF NOT EXISTS disbursement_svc;
CREATE SCHEMA IF NOT EXISTS lms_svc;
CREATE SCHEMA IF NOT EXISTS repayment_svc;
CREATE SCHEMA IF NOT EXISTS collection_svc;
CREATE SCHEMA IF NOT EXISTS notification_svc;
CREATE SCHEMA IF NOT EXISTS platform_svc;

-- =============================================================
-- COMMON UPDATED_AT TRIGGER
-- =============================================================
CREATE OR REPLACE FUNCTION platform_svc.set_updated_at()
RETURNS TRIGGER AS $$
BEGIN
  NEW.updated_at = now();
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

-- =============================================================
-- 1. CUSTOMER SERVICE DB
-- =============================================================
CREATE TABLE IF NOT EXISTS customer_svc.customers (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  cif_no VARCHAR(50) UNIQUE,
  customer_type VARCHAR(30) NOT NULL CHECK (customer_type IN ('INDIVIDUAL','SME','CORPORATE')),
  full_name VARCHAR(255) NOT NULL,
  date_of_birth DATE,
  gender VARCHAR(20),
  national_id VARCHAR(50),
  tax_code VARCHAR(50),
  phone_number VARCHAR(30),
  email CITEXT,
  status VARCHAR(30) NOT NULL DEFAULT 'ACTIVE',
  created_by VARCHAR(100),
  updated_by VARCHAR(100),
  created_at TIMESTAMP NOT NULL DEFAULT now(),
  updated_at TIMESTAMP NOT NULL DEFAULT now(),
  deleted_at TIMESTAMP
);
CREATE INDEX IF NOT EXISTS idx_customers_cif_no ON customer_svc.customers(cif_no);
CREATE INDEX IF NOT EXISTS idx_customers_national_id ON customer_svc.customers(national_id);
CREATE INDEX IF NOT EXISTS idx_customers_phone_number ON customer_svc.customers(phone_number);
CREATE INDEX IF NOT EXISTS idx_customers_status ON customer_svc.customers(status);
CREATE TRIGGER trg_customers_updated_at BEFORE UPDATE ON customer_svc.customers FOR EACH ROW EXECUTE FUNCTION platform_svc.set_updated_at();

CREATE TABLE IF NOT EXISTS customer_svc.customer_profiles (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  customer_id UUID NOT NULL REFERENCES customer_svc.customers(id),
  marital_status VARCHAR(30),
  education_level VARCHAR(50),
  occupation VARCHAR(100),
  employer_name VARCHAR(255),
  monthly_income NUMERIC(18,2),
  income_currency VARCHAR(10) DEFAULT 'VND',
  customer_segment VARCHAR(50),
  created_at TIMESTAMP NOT NULL DEFAULT now(),
  updated_at TIMESTAMP NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_customer_profiles_customer_id ON customer_svc.customer_profiles(customer_id);
CREATE TRIGGER trg_customer_profiles_updated_at BEFORE UPDATE ON customer_svc.customer_profiles FOR EACH ROW EXECUTE FUNCTION platform_svc.set_updated_at();

CREATE TABLE IF NOT EXISTS customer_svc.customer_kyc (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  customer_id UUID NOT NULL REFERENCES customer_svc.customers(id),
  kyc_level VARCHAR(30),
  kyc_status VARCHAR(30) NOT NULL DEFAULT 'PENDING',
  id_document_type VARCHAR(50),
  id_document_no VARCHAR(50),
  issued_date DATE,
  expired_date DATE,
  issued_place VARCHAR(255),
  verified_by VARCHAR(100),
  verified_at TIMESTAMP,
  created_at TIMESTAMP NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_customer_kyc_customer_id ON customer_svc.customer_kyc(customer_id);
CREATE INDEX IF NOT EXISTS idx_customer_kyc_status ON customer_svc.customer_kyc(kyc_status);

CREATE TABLE IF NOT EXISTS customer_svc.customer_addresses (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  customer_id UUID NOT NULL REFERENCES customer_svc.customers(id),
  address_type VARCHAR(30) NOT NULL,
  address_line VARCHAR(500),
  ward VARCHAR(100),
  district VARCHAR(100),
  province VARCHAR(100),
  country VARCHAR(100) DEFAULT 'VN',
  is_primary BOOLEAN DEFAULT false,
  created_at TIMESTAMP NOT NULL DEFAULT now(),
  updated_at TIMESTAMP NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_customer_addresses_customer_id ON customer_svc.customer_addresses(customer_id);
CREATE TRIGGER trg_customer_addresses_updated_at BEFORE UPDATE ON customer_svc.customer_addresses FOR EACH ROW EXECUTE FUNCTION platform_svc.set_updated_at();

CREATE TABLE IF NOT EXISTS customer_svc.customer_contacts (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  customer_id UUID NOT NULL REFERENCES customer_svc.customers(id),
  contact_type VARCHAR(30) NOT NULL,
  contact_name VARCHAR(255),
  contact_value VARCHAR(255) NOT NULL,
  relationship VARCHAR(50),
  is_primary BOOLEAN DEFAULT false,
  created_at TIMESTAMP NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_customer_contacts_customer_id ON customer_svc.customer_contacts(customer_id);

-- =============================================================
-- 2. PRODUCT SERVICE DB
-- =============================================================
CREATE TABLE IF NOT EXISTS product_svc.loan_products (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  product_code VARCHAR(50) UNIQUE NOT NULL,
  product_name VARCHAR(255) NOT NULL,
  product_type VARCHAR(50) NOT NULL,
  description TEXT,
  min_amount NUMERIC(18,2) NOT NULL DEFAULT 0,
  max_amount NUMERIC(18,2) NOT NULL DEFAULT 0,
  min_tenor_months INT NOT NULL DEFAULT 1,
  max_tenor_months INT NOT NULL DEFAULT 12,
  currency VARCHAR(10) NOT NULL DEFAULT 'VND',
  status VARCHAR(30) NOT NULL DEFAULT 'ACTIVE',
  created_by VARCHAR(100),
  updated_by VARCHAR(100),
  created_at TIMESTAMP NOT NULL DEFAULT now(),
  updated_at TIMESTAMP NOT NULL DEFAULT now(),
  CONSTRAINT chk_product_amount CHECK (max_amount >= min_amount),
  CONSTRAINT chk_product_tenor CHECK (max_tenor_months >= min_tenor_months)
);
CREATE INDEX IF NOT EXISTS idx_loan_products_type ON product_svc.loan_products(product_type);
CREATE INDEX IF NOT EXISTS idx_loan_products_status ON product_svc.loan_products(status);
CREATE TRIGGER trg_loan_products_updated_at BEFORE UPDATE ON product_svc.loan_products FOR EACH ROW EXECUTE FUNCTION platform_svc.set_updated_at();

CREATE TABLE IF NOT EXISTS product_svc.product_interest_rates (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  product_id UUID NOT NULL REFERENCES product_svc.loan_products(id),
  rate_type VARCHAR(30) NOT NULL,
  annual_rate NUMERIC(8,4) NOT NULL,
  base_rate_code VARCHAR(50),
  margin_rate NUMERIC(8,4),
  effective_from DATE NOT NULL,
  effective_to DATE,
  status VARCHAR(30) NOT NULL DEFAULT 'ACTIVE',
  created_at TIMESTAMP NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_product_interest_rates_product_id ON product_svc.product_interest_rates(product_id);
CREATE INDEX IF NOT EXISTS idx_product_interest_rates_effective ON product_svc.product_interest_rates(effective_from, effective_to);

CREATE TABLE IF NOT EXISTS product_svc.product_fees (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  product_id UUID NOT NULL REFERENCES product_svc.loan_products(id),
  fee_code VARCHAR(50) NOT NULL,
  fee_name VARCHAR(255) NOT NULL,
  fee_type VARCHAR(30) NOT NULL,
  fee_value NUMERIC(18,4) NOT NULL DEFAULT 0,
  min_fee NUMERIC(18,2),
  max_fee NUMERIC(18,2),
  charge_timing VARCHAR(30),
  status VARCHAR(30) NOT NULL DEFAULT 'ACTIVE',
  created_at TIMESTAMP NOT NULL DEFAULT now(),
  UNIQUE(product_id, fee_code)
);
CREATE INDEX IF NOT EXISTS idx_product_fees_product_id ON product_svc.product_fees(product_id);

CREATE TABLE IF NOT EXISTS product_svc.product_eligibility_rules (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  product_id UUID NOT NULL REFERENCES product_svc.loan_products(id),
  rule_code VARCHAR(50) NOT NULL,
  rule_name VARCHAR(255) NOT NULL,
  rule_type VARCHAR(50) NOT NULL,
  operator VARCHAR(20),
  rule_value VARCHAR(255),
  is_required BOOLEAN DEFAULT true,
  status VARCHAR(30) NOT NULL DEFAULT 'ACTIVE',
  created_at TIMESTAMP NOT NULL DEFAULT now(),
  UNIQUE(product_id, rule_code)
);
CREATE INDEX IF NOT EXISTS idx_product_rules_product_id ON product_svc.product_eligibility_rules(product_id);

-- =============================================================
-- 3. LOAN ORIGINATION SERVICE - LOS DB
-- Cross-service ids: customer_id, product_id are references only. No FK.
-- =============================================================
CREATE TABLE IF NOT EXISTS los_svc.loan_applications (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  application_no VARCHAR(50) UNIQUE NOT NULL,
  customer_id UUID NOT NULL,
  product_id UUID NOT NULL,
  requested_amount NUMERIC(18,2) NOT NULL,
  approved_amount NUMERIC(18,2),
  requested_tenor_months INT NOT NULL,
  approved_tenor_months INT,
  currency VARCHAR(10) NOT NULL DEFAULT 'VND',
  loan_purpose VARCHAR(255),
  channel VARCHAR(50) NOT NULL,
  status VARCHAR(50) NOT NULL DEFAULT 'DRAFT',
  submitted_at TIMESTAMP,
  approved_at TIMESTAMP,
  rejected_at TIMESTAMP,
  created_by VARCHAR(100),
  updated_by VARCHAR(100),
  created_at TIMESTAMP NOT NULL DEFAULT now(),
  updated_at TIMESTAMP NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_loan_app_customer_id ON los_svc.loan_applications(customer_id);
CREATE INDEX IF NOT EXISTS idx_loan_app_product_id ON los_svc.loan_applications(product_id);
CREATE INDEX IF NOT EXISTS idx_loan_app_status ON los_svc.loan_applications(status);
CREATE INDEX IF NOT EXISTS idx_loan_app_created_at ON los_svc.loan_applications(created_at);
CREATE TRIGGER trg_loan_applications_updated_at BEFORE UPDATE ON los_svc.loan_applications FOR EACH ROW EXECUTE FUNCTION platform_svc.set_updated_at();

CREATE TABLE IF NOT EXISTS los_svc.loan_applicant_snapshot (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  application_id UUID NOT NULL REFERENCES los_svc.loan_applications(id),
  customer_id UUID NOT NULL,
  cif_no VARCHAR(50),
  full_name VARCHAR(255),
  national_id VARCHAR(50),
  phone_number VARCHAR(30),
  email CITEXT,
  monthly_income NUMERIC(18,2),
  kyc_status VARCHAR(30),
  customer_segment VARCHAR(50),
  snapshot_data JSONB,
  captured_at TIMESTAMP NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_applicant_snapshot_application_id ON los_svc.loan_applicant_snapshot(application_id);
CREATE INDEX IF NOT EXISTS idx_applicant_snapshot_customer_id ON los_svc.loan_applicant_snapshot(customer_id);

CREATE TABLE IF NOT EXISTS los_svc.loan_application_status_history (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  application_id UUID NOT NULL REFERENCES los_svc.loan_applications(id),
  old_status VARCHAR(50),
  new_status VARCHAR(50) NOT NULL,
  reason_code VARCHAR(50),
  reason TEXT,
  changed_by VARCHAR(100),
  changed_at TIMESTAMP NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_loan_app_status_hist_application_id ON los_svc.loan_application_status_history(application_id);

CREATE TABLE IF NOT EXISTS los_svc.loan_application_conditions (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  application_id UUID NOT NULL REFERENCES los_svc.loan_applications(id),
  condition_code VARCHAR(50) NOT NULL,
  condition_name VARCHAR(255),
  condition_type VARCHAR(50),
  is_mandatory BOOLEAN DEFAULT true,
  is_satisfied BOOLEAN DEFAULT false,
  satisfied_at TIMESTAMP,
  created_at TIMESTAMP NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_loan_app_conditions_application_id ON los_svc.loan_application_conditions(application_id);

CREATE TABLE IF NOT EXISTS los_svc.loan_application_notes (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  application_id UUID NOT NULL REFERENCES los_svc.loan_applications(id),
  note_type VARCHAR(50),
  note_content TEXT NOT NULL,
  created_by VARCHAR(100),
  created_at TIMESTAMP NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_loan_app_notes_application_id ON los_svc.loan_application_notes(application_id);

-- =============================================================
-- 4. DOCUMENT SERVICE DB
-- =============================================================
CREATE TABLE IF NOT EXISTS document_svc.documents (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  application_id UUID,
  customer_id UUID,
  document_type VARCHAR(100) NOT NULL,
  document_name VARCHAR(255),
  document_no VARCHAR(100),
  issue_date DATE,
  expiry_date DATE,
  status VARCHAR(30) NOT NULL DEFAULT 'UPLOADED',
  created_at TIMESTAMP NOT NULL DEFAULT now(),
  updated_at TIMESTAMP NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_documents_application_id ON document_svc.documents(application_id);
CREATE INDEX IF NOT EXISTS idx_documents_customer_id ON document_svc.documents(customer_id);
CREATE INDEX IF NOT EXISTS idx_documents_status ON document_svc.documents(status);
CREATE TRIGGER trg_documents_updated_at BEFORE UPDATE ON document_svc.documents FOR EACH ROW EXECUTE FUNCTION platform_svc.set_updated_at();

CREATE TABLE IF NOT EXISTS document_svc.document_files (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  document_id UUID NOT NULL REFERENCES document_svc.documents(id),
  file_name VARCHAR(255) NOT NULL,
  file_url TEXT NOT NULL,
  file_hash VARCHAR(255),
  mime_type VARCHAR(100),
  file_size BIGINT,
  storage_provider VARCHAR(50),
  uploaded_by VARCHAR(100),
  uploaded_at TIMESTAMP NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_document_files_document_id ON document_svc.document_files(document_id);

CREATE TABLE IF NOT EXISTS document_svc.document_ocr_results (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  document_id UUID NOT NULL REFERENCES document_svc.documents(id),
  ocr_text TEXT,
  confidence_score NUMERIC(5,2),
  extracted_data JSONB,
  ocr_provider VARCHAR(100),
  processed_at TIMESTAMP,
  created_at TIMESTAMP NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_document_ocr_document_id ON document_svc.document_ocr_results(document_id);

CREATE TABLE IF NOT EXISTS document_svc.document_verification (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  document_id UUID NOT NULL REFERENCES document_svc.documents(id),
  verification_status VARCHAR(30) NOT NULL,
  verified_by VARCHAR(100),
  verified_at TIMESTAMP,
  rejection_reason TEXT,
  remarks TEXT
);
CREATE INDEX IF NOT EXISTS idx_document_verification_document_id ON document_svc.document_verification(document_id);

-- =============================================================
-- 5. CREDIT SCORING SERVICE DB
-- =============================================================
CREATE TABLE IF NOT EXISTS scoring_svc.credit_score_requests (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  application_id UUID NOT NULL,
  customer_id UUID NOT NULL,
  request_no VARCHAR(50) UNIQUE NOT NULL,
  scoring_type VARCHAR(50),
  status VARCHAR(30) NOT NULL DEFAULT 'PENDING',
  requested_at TIMESTAMP NOT NULL DEFAULT now(),
  completed_at TIMESTAMP
);
CREATE INDEX IF NOT EXISTS idx_score_req_application_id ON scoring_svc.credit_score_requests(application_id);
CREATE INDEX IF NOT EXISTS idx_score_req_customer_id ON scoring_svc.credit_score_requests(customer_id);
CREATE INDEX IF NOT EXISTS idx_score_req_status ON scoring_svc.credit_score_requests(status);

CREATE TABLE IF NOT EXISTS scoring_svc.credit_score_results (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  request_id UUID NOT NULL REFERENCES scoring_svc.credit_score_requests(id),
  application_id UUID NOT NULL,
  customer_id UUID NOT NULL,
  score INT,
  score_grade VARCHAR(10),
  pd NUMERIC(8,6),
  recommendation VARCHAR(30),
  model_code VARCHAR(50),
  model_version VARCHAR(50),
  created_at TIMESTAMP NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_score_result_request_id ON scoring_svc.credit_score_results(request_id);
CREATE INDEX IF NOT EXISTS idx_score_result_application_id ON scoring_svc.credit_score_results(application_id);

CREATE TABLE IF NOT EXISTS scoring_svc.credit_score_factors (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  score_result_id UUID NOT NULL REFERENCES scoring_svc.credit_score_results(id),
  factor_code VARCHAR(100) NOT NULL,
  factor_name VARCHAR(255),
  factor_value VARCHAR(255),
  impact VARCHAR(30),
  weight NUMERIC(8,4),
  created_at TIMESTAMP NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_score_factors_result_id ON scoring_svc.credit_score_factors(score_result_id);

CREATE TABLE IF NOT EXISTS scoring_svc.bureau_reports (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  application_id UUID NOT NULL,
  customer_id UUID NOT NULL,
  provider VARCHAR(100),
  report_ref_no VARCHAR(100),
  credit_history_score INT,
  total_outstanding NUMERIC(18,2),
  overdue_amount NUMERIC(18,2),
  max_dpd INT,
  report_data JSONB,
  checked_at TIMESTAMP NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_bureau_reports_application_id ON scoring_svc.bureau_reports(application_id);
CREATE INDEX IF NOT EXISTS idx_bureau_reports_customer_id ON scoring_svc.bureau_reports(customer_id);

-- =============================================================
-- 6. RISK SERVICE DB
-- =============================================================
CREATE TABLE IF NOT EXISTS risk_svc.risk_assessments (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  application_id UUID NOT NULL,
  customer_id UUID NOT NULL,
  risk_level VARCHAR(30),
  decision VARCHAR(30),
  status VARCHAR(30) NOT NULL DEFAULT 'PENDING',
  reason TEXT,
  assessed_at TIMESTAMP,
  created_at TIMESTAMP NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_risk_assessments_application_id ON risk_svc.risk_assessments(application_id);
CREATE INDEX IF NOT EXISTS idx_risk_assessments_customer_id ON risk_svc.risk_assessments(customer_id);

CREATE TABLE IF NOT EXISTS risk_svc.risk_rule_results (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  risk_assessment_id UUID NOT NULL REFERENCES risk_svc.risk_assessments(id),
  rule_code VARCHAR(100) NOT NULL,
  rule_name VARCHAR(255),
  rule_category VARCHAR(50),
  result VARCHAR(30),
  score NUMERIC(10,2),
  reason TEXT,
  created_at TIMESTAMP NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_risk_rule_results_assessment_id ON risk_svc.risk_rule_results(risk_assessment_id);

CREATE TABLE IF NOT EXISTS risk_svc.aml_checks (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  application_id UUID,
  customer_id UUID NOT NULL,
  provider VARCHAR(100),
  aml_status VARCHAR(30),
  matched_name VARCHAR(255),
  matched_type VARCHAR(100),
  response_data JSONB,
  checked_at TIMESTAMP NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_aml_checks_customer_id ON risk_svc.aml_checks(customer_id);
CREATE INDEX IF NOT EXISTS idx_aml_checks_application_id ON risk_svc.aml_checks(application_id);

CREATE TABLE IF NOT EXISTS risk_svc.fraud_checks (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  application_id UUID,
  customer_id UUID NOT NULL,
  fraud_score NUMERIC(10,2),
  fraud_level VARCHAR(30),
  device_id VARCHAR(255),
  ip_address VARCHAR(100),
  rule_hits JSONB,
  decision VARCHAR(30),
  checked_at TIMESTAMP NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_fraud_checks_customer_id ON risk_svc.fraud_checks(customer_id);
CREATE INDEX IF NOT EXISTS idx_fraud_checks_application_id ON risk_svc.fraud_checks(application_id);

-- =============================================================
-- 7. COLLATERAL SERVICE DB
-- =============================================================
CREATE TABLE IF NOT EXISTS collateral_svc.collaterals (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  application_id UUID NOT NULL,
  customer_id UUID NOT NULL,
  collateral_type VARCHAR(50) NOT NULL,
  collateral_name VARCHAR(255),
  description TEXT,
  estimated_value NUMERIC(18,2),
  accepted_value NUMERIC(18,2),
  currency VARCHAR(10) DEFAULT 'VND',
  status VARCHAR(30) NOT NULL DEFAULT 'PENDING',
  created_at TIMESTAMP NOT NULL DEFAULT now(),
  updated_at TIMESTAMP NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_collaterals_application_id ON collateral_svc.collaterals(application_id);
CREATE INDEX IF NOT EXISTS idx_collaterals_customer_id ON collateral_svc.collaterals(customer_id);
CREATE INDEX IF NOT EXISTS idx_collaterals_status ON collateral_svc.collaterals(status);
CREATE TRIGGER trg_collaterals_updated_at BEFORE UPDATE ON collateral_svc.collaterals FOR EACH ROW EXECUTE FUNCTION platform_svc.set_updated_at();

CREATE TABLE IF NOT EXISTS collateral_svc.collateral_owners (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  collateral_id UUID NOT NULL REFERENCES collateral_svc.collaterals(id),
  owner_customer_id UUID,
  owner_name VARCHAR(255),
  owner_national_id VARCHAR(50),
  ownership_ratio NUMERIC(5,2),
  relationship VARCHAR(50),
  created_at TIMESTAMP NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_collateral_owners_collateral_id ON collateral_svc.collateral_owners(collateral_id);

CREATE TABLE IF NOT EXISTS collateral_svc.collateral_valuations (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  collateral_id UUID NOT NULL REFERENCES collateral_svc.collaterals(id),
  valuation_provider VARCHAR(255),
  market_value NUMERIC(18,2),
  forced_sale_value NUMERIC(18,2),
  valuation_date DATE,
  valuation_expiry_date DATE,
  report_file_url TEXT,
  created_at TIMESTAMP NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_collateral_valuations_collateral_id ON collateral_svc.collateral_valuations(collateral_id);

CREATE TABLE IF NOT EXISTS collateral_svc.collateral_legal_checks (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  collateral_id UUID NOT NULL REFERENCES collateral_svc.collaterals(id),
  legal_status VARCHAR(30),
  registration_no VARCHAR(100),
  check_result TEXT,
  checked_by VARCHAR(100),
  checked_at TIMESTAMP NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_collateral_legal_checks_collateral_id ON collateral_svc.collateral_legal_checks(collateral_id);

-- =============================================================
-- 8. APPROVAL WORKFLOW SERVICE DB
-- =============================================================
CREATE TABLE IF NOT EXISTS approval_svc.approval_requests (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  application_id UUID NOT NULL,
  approval_no VARCHAR(50) UNIQUE NOT NULL,
  current_step INT DEFAULT 1,
  total_steps INT DEFAULT 1,
  status VARCHAR(30) NOT NULL DEFAULT 'PENDING',
  requested_amount NUMERIC(18,2),
  created_at TIMESTAMP NOT NULL DEFAULT now(),
  completed_at TIMESTAMP
);
CREATE INDEX IF NOT EXISTS idx_approval_requests_application_id ON approval_svc.approval_requests(application_id);
CREATE INDEX IF NOT EXISTS idx_approval_requests_status ON approval_svc.approval_requests(status);

CREATE TABLE IF NOT EXISTS approval_svc.approval_steps (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  approval_request_id UUID NOT NULL REFERENCES approval_svc.approval_requests(id),
  step_no INT NOT NULL,
  step_name VARCHAR(255),
  approver_role VARCHAR(100),
  approver_user_id VARCHAR(100),
  approval_limit NUMERIC(18,2),
  status VARCHAR(30) NOT NULL DEFAULT 'WAITING',
  assigned_at TIMESTAMP,
  completed_at TIMESTAMP,
  UNIQUE(approval_request_id, step_no)
);
CREATE INDEX IF NOT EXISTS idx_approval_steps_request_id ON approval_svc.approval_steps(approval_request_id);
CREATE INDEX IF NOT EXISTS idx_approval_steps_status ON approval_svc.approval_steps(status);

CREATE TABLE IF NOT EXISTS approval_svc.approval_actions (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  approval_step_id UUID NOT NULL REFERENCES approval_svc.approval_steps(id),
  approval_request_id UUID NOT NULL REFERENCES approval_svc.approval_requests(id),
  action VARCHAR(30) NOT NULL,
  comment TEXT,
  acted_by VARCHAR(100),
  acted_at TIMESTAMP NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_approval_actions_request_id ON approval_svc.approval_actions(approval_request_id);
CREATE INDEX IF NOT EXISTS idx_approval_actions_step_id ON approval_svc.approval_actions(approval_step_id);

CREATE TABLE IF NOT EXISTS approval_svc.approval_policies (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  policy_code VARCHAR(50) UNIQUE NOT NULL,
  product_id UUID,
  min_amount NUMERIC(18,2),
  max_amount NUMERIC(18,2),
  required_role VARCHAR(100),
  approval_level INT,
  status VARCHAR(30) NOT NULL DEFAULT 'ACTIVE',
  created_at TIMESTAMP NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_approval_policies_product_id ON approval_svc.approval_policies(product_id);

-- =============================================================
-- 9. CONTRACT SERVICE DB
-- =============================================================
CREATE TABLE IF NOT EXISTS contract_svc.loan_contracts (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  application_id UUID NOT NULL,
  customer_id UUID NOT NULL,
  contract_no VARCHAR(50) UNIQUE NOT NULL,
  loan_amount NUMERIC(18,2),
  tenor_months INT,
  interest_rate NUMERIC(8,4),
  currency VARCHAR(10) DEFAULT 'VND',
  contract_date DATE,
  status VARCHAR(30) NOT NULL DEFAULT 'DRAFT',
  generated_at TIMESTAMP,
  signed_at TIMESTAMP,
  created_at TIMESTAMP NOT NULL DEFAULT now(),
  updated_at TIMESTAMP NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_loan_contracts_application_id ON contract_svc.loan_contracts(application_id);
CREATE INDEX IF NOT EXISTS idx_loan_contracts_customer_id ON contract_svc.loan_contracts(customer_id);
CREATE INDEX IF NOT EXISTS idx_loan_contracts_status ON contract_svc.loan_contracts(status);
CREATE TRIGGER trg_loan_contracts_updated_at BEFORE UPDATE ON contract_svc.loan_contracts FOR EACH ROW EXECUTE FUNCTION platform_svc.set_updated_at();

CREATE TABLE IF NOT EXISTS contract_svc.contract_versions (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  contract_id UUID NOT NULL REFERENCES contract_svc.loan_contracts(id),
  version_no INT NOT NULL,
  file_url TEXT,
  file_hash VARCHAR(255),
  template_code VARCHAR(100),
  generated_by VARCHAR(100),
  generated_at TIMESTAMP NOT NULL DEFAULT now(),
  UNIQUE(contract_id, version_no)
);
CREATE INDEX IF NOT EXISTS idx_contract_versions_contract_id ON contract_svc.contract_versions(contract_id);

CREATE TABLE IF NOT EXISTS contract_svc.contract_signatures (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  contract_id UUID NOT NULL REFERENCES contract_svc.loan_contracts(id),
  signer_type VARCHAR(30),
  signer_id VARCHAR(100),
  signer_name VARCHAR(255),
  signature_method VARCHAR(50),
  signature_status VARCHAR(30) NOT NULL DEFAULT 'PENDING',
  signed_at TIMESTAMP
);
CREATE INDEX IF NOT EXISTS idx_contract_signatures_contract_id ON contract_svc.contract_signatures(contract_id);

CREATE TABLE IF NOT EXISTS contract_svc.contract_terms (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  contract_id UUID NOT NULL REFERENCES contract_svc.loan_contracts(id),
  term_code VARCHAR(100) NOT NULL,
  term_name VARCHAR(255),
  term_value TEXT,
  created_at TIMESTAMP NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_contract_terms_contract_id ON contract_svc.contract_terms(contract_id);

-- =============================================================
-- 10. DISBURSEMENT SERVICE DB
-- =============================================================
CREATE TABLE IF NOT EXISTS disbursement_svc.disbursement_requests (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  application_id UUID NOT NULL,
  contract_id UUID NOT NULL,
  customer_id UUID NOT NULL,
  disbursement_no VARCHAR(50) UNIQUE NOT NULL,
  amount NUMERIC(18,2) NOT NULL,
  currency VARCHAR(10) DEFAULT 'VND',
  disbursement_method VARCHAR(50),
  status VARCHAR(30) NOT NULL DEFAULT 'PENDING',
  requested_at TIMESTAMP NOT NULL DEFAULT now(),
  completed_at TIMESTAMP
);
CREATE INDEX IF NOT EXISTS idx_disbursement_requests_application_id ON disbursement_svc.disbursement_requests(application_id);
CREATE INDEX IF NOT EXISTS idx_disbursement_requests_contract_id ON disbursement_svc.disbursement_requests(contract_id);
CREATE INDEX IF NOT EXISTS idx_disbursement_requests_status ON disbursement_svc.disbursement_requests(status);

CREATE TABLE IF NOT EXISTS disbursement_svc.disbursement_accounts (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  disbursement_id UUID NOT NULL REFERENCES disbursement_svc.disbursement_requests(id),
  account_no VARCHAR(50),
  account_name VARCHAR(255),
  bank_code VARCHAR(50),
  bank_name VARCHAR(255),
  amount NUMERIC(18,2),
  purpose VARCHAR(255),
  created_at TIMESTAMP NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_disbursement_accounts_disbursement_id ON disbursement_svc.disbursement_accounts(disbursement_id);

CREATE TABLE IF NOT EXISTS disbursement_svc.disbursement_transactions (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  disbursement_id UUID NOT NULL REFERENCES disbursement_svc.disbursement_requests(id),
  core_ref_no VARCHAR(100),
  payment_ref_no VARCHAR(100),
  transaction_status VARCHAR(30),
  response_code VARCHAR(50),
  response_message TEXT,
  transaction_time TIMESTAMP,
  created_at TIMESTAMP NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_disbursement_tx_disbursement_id ON disbursement_svc.disbursement_transactions(disbursement_id);
CREATE INDEX IF NOT EXISTS idx_disbursement_tx_core_ref_no ON disbursement_svc.disbursement_transactions(core_ref_no);

-- =============================================================
-- 11. LOAN ACCOUNT SERVICE / LMS DB
-- =============================================================
CREATE TABLE IF NOT EXISTS lms_svc.loan_accounts (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  loan_account_no VARCHAR(50) UNIQUE NOT NULL,
  application_id UUID NOT NULL,
  contract_id UUID NOT NULL,
  customer_id UUID NOT NULL,
  product_id UUID NOT NULL,
  principal_amount NUMERIC(18,2) NOT NULL,
  outstanding_principal NUMERIC(18,2) NOT NULL DEFAULT 0,
  interest_rate NUMERIC(8,4),
  tenor_months INT,
  currency VARCHAR(10) DEFAULT 'VND',
  start_date DATE,
  maturity_date DATE,
  status VARCHAR(30) NOT NULL DEFAULT 'ACTIVE',
  created_at TIMESTAMP NOT NULL DEFAULT now(),
  updated_at TIMESTAMP NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_loan_accounts_customer_id ON lms_svc.loan_accounts(customer_id);
CREATE INDEX IF NOT EXISTS idx_loan_accounts_application_id ON lms_svc.loan_accounts(application_id);
CREATE INDEX IF NOT EXISTS idx_loan_accounts_status ON lms_svc.loan_accounts(status);
CREATE TRIGGER trg_loan_accounts_updated_at BEFORE UPDATE ON lms_svc.loan_accounts FOR EACH ROW EXECUTE FUNCTION platform_svc.set_updated_at();

CREATE TABLE IF NOT EXISTS lms_svc.loan_schedules (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  loan_account_id UUID NOT NULL REFERENCES lms_svc.loan_accounts(id),
  schedule_no VARCHAR(50) UNIQUE,
  repayment_frequency VARCHAR(30),
  total_periods INT,
  schedule_type VARCHAR(50),
  created_at TIMESTAMP NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_loan_schedules_account_id ON lms_svc.loan_schedules(loan_account_id);

CREATE TABLE IF NOT EXISTS lms_svc.loan_schedule_items (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  schedule_id UUID NOT NULL REFERENCES lms_svc.loan_schedules(id),
  loan_account_id UUID NOT NULL REFERENCES lms_svc.loan_accounts(id),
  period_no INT NOT NULL,
  due_date DATE NOT NULL,
  principal_due NUMERIC(18,2) DEFAULT 0,
  interest_due NUMERIC(18,2) DEFAULT 0,
  fee_due NUMERIC(18,2) DEFAULT 0,
  penalty_due NUMERIC(18,2) DEFAULT 0,
  total_due NUMERIC(18,2) DEFAULT 0,
  paid_amount NUMERIC(18,2) DEFAULT 0,
  remaining_amount NUMERIC(18,2) DEFAULT 0,
  status VARCHAR(30) NOT NULL DEFAULT 'UNPAID',
  created_at TIMESTAMP NOT NULL DEFAULT now(),
  UNIQUE(schedule_id, period_no)
);
CREATE INDEX IF NOT EXISTS idx_schedule_items_account_id ON lms_svc.loan_schedule_items(loan_account_id);
CREATE INDEX IF NOT EXISTS idx_schedule_items_due_date ON lms_svc.loan_schedule_items(due_date);
CREATE INDEX IF NOT EXISTS idx_schedule_items_status ON lms_svc.loan_schedule_items(status);

CREATE TABLE IF NOT EXISTS lms_svc.loan_balances (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  loan_account_id UUID NOT NULL REFERENCES lms_svc.loan_accounts(id),
  outstanding_principal NUMERIC(18,2) DEFAULT 0,
  outstanding_interest NUMERIC(18,2) DEFAULT 0,
  outstanding_fee NUMERIC(18,2) DEFAULT 0,
  outstanding_penalty NUMERIC(18,2) DEFAULT 0,
  total_outstanding NUMERIC(18,2) DEFAULT 0,
  balance_date DATE NOT NULL,
  created_at TIMESTAMP NOT NULL DEFAULT now(),
  UNIQUE(loan_account_id, balance_date)
);
CREATE INDEX IF NOT EXISTS idx_loan_balances_account_id ON lms_svc.loan_balances(loan_account_id);
CREATE INDEX IF NOT EXISTS idx_loan_balances_date ON lms_svc.loan_balances(balance_date);

CREATE TABLE IF NOT EXISTS lms_svc.loan_transactions (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  loan_account_id UUID NOT NULL REFERENCES lms_svc.loan_accounts(id),
  transaction_ref_no VARCHAR(100) UNIQUE,
  transaction_type VARCHAR(50) NOT NULL,
  amount NUMERIC(18,2) NOT NULL,
  currency VARCHAR(10) DEFAULT 'VND',
  drcr_ind VARCHAR(2) CHECK (drcr_ind IN ('DR','CR')),
  value_date DATE,
  posting_date DATE,
  description TEXT,
  created_at TIMESTAMP NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_loan_transactions_account_id ON lms_svc.loan_transactions(loan_account_id);
CREATE INDEX IF NOT EXISTS idx_loan_transactions_type ON lms_svc.loan_transactions(transaction_type);
CREATE INDEX IF NOT EXISTS idx_loan_transactions_created_at ON lms_svc.loan_transactions(created_at);

-- =============================================================
-- 12. REPAYMENT SERVICE DB
-- =============================================================
CREATE TABLE IF NOT EXISTS repayment_svc.repayment_orders (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  loan_account_id UUID NOT NULL,
  customer_id UUID NOT NULL,
  repayment_no VARCHAR(50) UNIQUE NOT NULL,
  expected_amount NUMERIC(18,2) NOT NULL,
  paid_amount NUMERIC(18,2) DEFAULT 0,
  currency VARCHAR(10) DEFAULT 'VND',
  payment_method VARCHAR(50),
  status VARCHAR(30) NOT NULL DEFAULT 'PENDING',
  created_at TIMESTAMP NOT NULL DEFAULT now(),
  paid_at TIMESTAMP
);
CREATE INDEX IF NOT EXISTS idx_repayment_orders_loan_account_id ON repayment_svc.repayment_orders(loan_account_id);
CREATE INDEX IF NOT EXISTS idx_repayment_orders_customer_id ON repayment_svc.repayment_orders(customer_id);
CREATE INDEX IF NOT EXISTS idx_repayment_orders_status ON repayment_svc.repayment_orders(status);

CREATE TABLE IF NOT EXISTS repayment_svc.repayment_transactions (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  repayment_order_id UUID NOT NULL REFERENCES repayment_svc.repayment_orders(id),
  payment_ref_no VARCHAR(100),
  core_ref_no VARCHAR(100),
  amount NUMERIC(18,2) NOT NULL,
  currency VARCHAR(10) DEFAULT 'VND',
  transaction_status VARCHAR(30),
  response_code VARCHAR(50),
  response_message TEXT,
  transaction_time TIMESTAMP
);
CREATE INDEX IF NOT EXISTS idx_repayment_tx_order_id ON repayment_svc.repayment_transactions(repayment_order_id);
CREATE INDEX IF NOT EXISTS idx_repayment_tx_payment_ref_no ON repayment_svc.repayment_transactions(payment_ref_no);

CREATE TABLE IF NOT EXISTS repayment_svc.repayment_allocations (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  repayment_order_id UUID NOT NULL REFERENCES repayment_svc.repayment_orders(id),
  loan_account_id UUID NOT NULL,
  principal_paid NUMERIC(18,2) DEFAULT 0,
  interest_paid NUMERIC(18,2) DEFAULT 0,
  fee_paid NUMERIC(18,2) DEFAULT 0,
  penalty_paid NUMERIC(18,2) DEFAULT 0,
  total_allocated NUMERIC(18,2) DEFAULT 0,
  allocated_at TIMESTAMP NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_repayment_allocations_order_id ON repayment_svc.repayment_allocations(repayment_order_id);
CREATE INDEX IF NOT EXISTS idx_repayment_allocations_account_id ON repayment_svc.repayment_allocations(loan_account_id);

CREATE TABLE IF NOT EXISTS repayment_svc.repayment_reconciliation (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  repayment_transaction_id UUID NOT NULL REFERENCES repayment_svc.repayment_transactions(id),
  source_system VARCHAR(50),
  reconciliation_status VARCHAR(30),
  difference_amount NUMERIC(18,2),
  reconciled_at TIMESTAMP,
  remarks TEXT
);
CREATE INDEX IF NOT EXISTS idx_repayment_recon_tx_id ON repayment_svc.repayment_reconciliation(repayment_transaction_id);

-- =============================================================
-- 13. COLLECTION SERVICE DB
-- =============================================================
CREATE TABLE IF NOT EXISTS collection_svc.collection_cases (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  loan_account_id UUID NOT NULL,
  customer_id UUID NOT NULL,
  overdue_days INT NOT NULL DEFAULT 0,
  overdue_amount NUMERIC(18,2) DEFAULT 0,
  bucket VARCHAR(30),
  priority VARCHAR(30),
  status VARCHAR(30) NOT NULL DEFAULT 'OPEN',
  assigned_to VARCHAR(100),
  created_at TIMESTAMP NOT NULL DEFAULT now(),
  updated_at TIMESTAMP NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_collection_cases_loan_account_id ON collection_svc.collection_cases(loan_account_id);
CREATE INDEX IF NOT EXISTS idx_collection_cases_customer_id ON collection_svc.collection_cases(customer_id);
CREATE INDEX IF NOT EXISTS idx_collection_cases_bucket ON collection_svc.collection_cases(bucket);
CREATE INDEX IF NOT EXISTS idx_collection_cases_status ON collection_svc.collection_cases(status);
CREATE TRIGGER trg_collection_cases_updated_at BEFORE UPDATE ON collection_svc.collection_cases FOR EACH ROW EXECUTE FUNCTION platform_svc.set_updated_at();

CREATE TABLE IF NOT EXISTS collection_svc.collection_actions (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  collection_case_id UUID NOT NULL REFERENCES collection_svc.collection_cases(id),
  action_type VARCHAR(50) NOT NULL,
  action_result VARCHAR(50),
  note TEXT,
  next_action_date DATE,
  action_by VARCHAR(100),
  action_at TIMESTAMP NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_collection_actions_case_id ON collection_svc.collection_actions(collection_case_id);
CREATE INDEX IF NOT EXISTS idx_collection_actions_next_action_date ON collection_svc.collection_actions(next_action_date);

CREATE TABLE IF NOT EXISTS collection_svc.collection_promises (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  collection_case_id UUID NOT NULL REFERENCES collection_svc.collection_cases(id),
  promised_amount NUMERIC(18,2),
  promised_date DATE,
  promise_status VARCHAR(30) NOT NULL DEFAULT 'PROMISED',
  created_by VARCHAR(100),
  created_at TIMESTAMP NOT NULL DEFAULT now(),
  updated_at TIMESTAMP NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_collection_promises_case_id ON collection_svc.collection_promises(collection_case_id);
CREATE INDEX IF NOT EXISTS idx_collection_promises_date ON collection_svc.collection_promises(promised_date);
CREATE TRIGGER trg_collection_promises_updated_at BEFORE UPDATE ON collection_svc.collection_promises FOR EACH ROW EXECUTE FUNCTION platform_svc.set_updated_at();

CREATE TABLE IF NOT EXISTS collection_svc.collection_assignments (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  collection_case_id UUID NOT NULL REFERENCES collection_svc.collection_cases(id),
  assigned_to VARCHAR(100),
  assigned_team VARCHAR(100),
  assigned_at TIMESTAMP NOT NULL DEFAULT now(),
  unassigned_at TIMESTAMP,
  status VARCHAR(30) NOT NULL DEFAULT 'ACTIVE'
);
CREATE INDEX IF NOT EXISTS idx_collection_assignments_case_id ON collection_svc.collection_assignments(collection_case_id);

-- =============================================================
-- 14. NOTIFICATION SERVICE DB
-- =============================================================
CREATE TABLE IF NOT EXISTS notification_svc.notification_templates (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  template_code VARCHAR(100) UNIQUE NOT NULL,
  template_name VARCHAR(255),
  channel VARCHAR(30) NOT NULL,
  subject VARCHAR(255),
  body_template TEXT NOT NULL,
  language VARCHAR(10) DEFAULT 'vi',
  status VARCHAR(30) NOT NULL DEFAULT 'ACTIVE',
  created_at TIMESTAMP NOT NULL DEFAULT now(),
  updated_at TIMESTAMP NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_notification_templates_channel ON notification_svc.notification_templates(channel);
CREATE TRIGGER trg_notification_templates_updated_at BEFORE UPDATE ON notification_svc.notification_templates FOR EACH ROW EXECUTE FUNCTION platform_svc.set_updated_at();

CREATE TABLE IF NOT EXISTS notification_svc.notification_requests (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  customer_id UUID,
  application_id UUID,
  loan_account_id UUID,
  template_code VARCHAR(100),
  channel VARCHAR(30) NOT NULL,
  recipient VARCHAR(255) NOT NULL,
  subject VARCHAR(255),
  content TEXT,
  status VARCHAR(30) NOT NULL DEFAULT 'PENDING',
  created_at TIMESTAMP NOT NULL DEFAULT now(),
  sent_at TIMESTAMP
);
CREATE INDEX IF NOT EXISTS idx_notification_requests_customer_id ON notification_svc.notification_requests(customer_id);
CREATE INDEX IF NOT EXISTS idx_notification_requests_application_id ON notification_svc.notification_requests(application_id);
CREATE INDEX IF NOT EXISTS idx_notification_requests_loan_account_id ON notification_svc.notification_requests(loan_account_id);
CREATE INDEX IF NOT EXISTS idx_notification_requests_status ON notification_svc.notification_requests(status);

CREATE TABLE IF NOT EXISTS notification_svc.notification_logs (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  notification_id UUID NOT NULL REFERENCES notification_svc.notification_requests(id),
  provider VARCHAR(100),
  provider_ref_no VARCHAR(100),
  response_code VARCHAR(50),
  response_message TEXT,
  sent_status VARCHAR(30),
  created_at TIMESTAMP NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_notification_logs_notification_id ON notification_svc.notification_logs(notification_id);

-- =============================================================
-- 15. PLATFORM / COMMON TABLES
-- These can be copied into each service DB in production.
-- =============================================================
CREATE TABLE IF NOT EXISTS platform_svc.outbox_events (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  service_name VARCHAR(100) NOT NULL,
  aggregate_type VARCHAR(100),
  aggregate_id UUID,
  event_type VARCHAR(100) NOT NULL,
  payload JSONB NOT NULL,
  status VARCHAR(30) NOT NULL DEFAULT 'NEW',
  retry_count INT NOT NULL DEFAULT 0,
  error_message TEXT,
  created_at TIMESTAMP NOT NULL DEFAULT now(),
  published_at TIMESTAMP
);
CREATE INDEX IF NOT EXISTS idx_outbox_events_status ON platform_svc.outbox_events(status);
CREATE INDEX IF NOT EXISTS idx_outbox_events_service_name ON platform_svc.outbox_events(service_name);
CREATE INDEX IF NOT EXISTS idx_outbox_events_created_at ON platform_svc.outbox_events(created_at);
CREATE INDEX IF NOT EXISTS idx_outbox_events_payload_gin ON platform_svc.outbox_events USING GIN (payload);

CREATE TABLE IF NOT EXISTS platform_svc.audit_logs (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  service_name VARCHAR(100) NOT NULL,
  entity_name VARCHAR(100) NOT NULL,
  entity_id UUID,
  action VARCHAR(50) NOT NULL,
  old_data JSONB,
  new_data JSONB,
  performed_by VARCHAR(100),
  performed_at TIMESTAMP NOT NULL DEFAULT now(),
  request_id VARCHAR(100),
  ip_address VARCHAR(100)
);
CREATE INDEX IF NOT EXISTS idx_audit_logs_service_name ON platform_svc.audit_logs(service_name);
CREATE INDEX IF NOT EXISTS idx_audit_logs_entity ON platform_svc.audit_logs(entity_name, entity_id);
CREATE INDEX IF NOT EXISTS idx_audit_logs_performed_at ON platform_svc.audit_logs(performed_at);

CREATE TABLE IF NOT EXISTS platform_svc.idempotency_keys (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  service_name VARCHAR(100) NOT NULL,
  idempotency_key VARCHAR(255) NOT NULL,
  request_hash VARCHAR(255),
  response_body JSONB,
  status_code INT,
  created_at TIMESTAMP NOT NULL DEFAULT now(),
  expired_at TIMESTAMP,
  UNIQUE(service_name, idempotency_key)
);
CREATE INDEX IF NOT EXISTS idx_idempotency_keys_expired_at ON platform_svc.idempotency_keys(expired_at);

-- =============================================================
-- SAMPLE MASTER DATA
-- =============================================================
INSERT INTO product_svc.loan_products (
  product_code, product_name, product_type, description,
  min_amount, max_amount, min_tenor_months, max_tenor_months, currency, status
) VALUES
('PL001', 'Vay tín chấp cá nhân', 'PERSONAL', 'Khoản vay tín chấp cho khách hàng cá nhân', 10000000, 500000000, 6, 60, 'VND', 'ACTIVE'),
('HL001', 'Vay mua nhà', 'MORTGAGE', 'Khoản vay mua nhà có tài sản bảo đảm', 100000000, 10000000000, 12, 300, 'VND', 'ACTIVE'),
('AL001', 'Vay mua ô tô', 'AUTO', 'Khoản vay mua ô tô', 50000000, 3000000000, 12, 96, 'VND', 'ACTIVE')
ON CONFLICT (product_code) DO NOTHING;

INSERT INTO product_svc.product_interest_rates (product_id, rate_type, annual_rate, effective_from, status)
SELECT id, 'FIXED',
  CASE product_code WHEN 'PL001' THEN 14.5000 WHEN 'HL001' THEN 9.5000 ELSE 10.9000 END,
  CURRENT_DATE,
  'ACTIVE'
FROM product_svc.loan_products
ON CONFLICT DO NOTHING;

INSERT INTO notification_svc.notification_templates (template_code, template_name, channel, subject, body_template, language, status)
VALUES
('LOAN_SUBMITTED_SMS', 'Thông báo nộp hồ sơ vay', 'SMS', NULL, 'Ho so vay {{application_no}} da duoc tiep nhan.', 'vi', 'ACTIVE'),
('LOAN_APPROVED_EMAIL', 'Thông báo phê duyệt khoản vay', 'EMAIL', 'Khoan vay da duoc phe duyet', 'Khoan vay {{application_no}} da duoc phe duyet.', 'vi', 'ACTIVE'),
('REPAYMENT_DUE_SMS', 'Thông báo đến hạn trả nợ', 'SMS', NULL, 'Khoan vay {{loan_account_no}} den han thanh toan {{amount}} VND.', 'vi', 'ACTIVE')
ON CONFLICT (template_code) DO NOTHING;

-- =============================================================
-- HELPFUL VIEWS FOR DEMO / REPORTING
-- =============================================================
CREATE OR REPLACE VIEW platform_svc.v_lending_application_overview AS
SELECT
  la.id AS application_id,
  la.application_no,
  la.customer_id,
  la.product_id,
  la.requested_amount,
  la.approved_amount,
  la.currency,
  la.status AS application_status,
  la.channel,
  la.created_at,
  las.full_name AS customer_name,
  las.national_id,
  las.kyc_status
FROM los_svc.loan_applications la
LEFT JOIN los_svc.loan_applicant_snapshot las ON las.application_id = la.id;

CREATE OR REPLACE VIEW platform_svc.v_loan_account_overview AS
SELECT
  la.id AS loan_account_id,
  la.loan_account_no,
  la.customer_id,
  la.application_id,
  la.principal_amount,
  la.outstanding_principal,
  la.interest_rate,
  la.status,
  la.start_date,
  la.maturity_date,
  lb.total_outstanding,
  lb.balance_date
FROM lms_svc.loan_accounts la
LEFT JOIN LATERAL (
  SELECT b.*
  FROM lms_svc.loan_balances b
  WHERE b.loan_account_id = la.id
  ORDER BY b.balance_date DESC
  LIMIT 1
) lb ON true;

-- =============================================================
-- QUICK VALIDATION
-- =============================================================
DO $$
BEGIN
  RAISE NOTICE 'Lending microservices database schemas created successfully.';
END $$;

-- =============================================================
-- 16. AUTH SERVICE + AUDIT COLUMNS (Big Update)
-- =============================================================
CREATE SCHEMA IF NOT EXISTS auth_svc;

CREATE TABLE IF NOT EXISTS auth_svc.users (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  username VARCHAR(100) UNIQUE NOT NULL,
  password_hash VARCHAR(255) NOT NULL,
  full_name VARCHAR(255) NOT NULL,
  email CITEXT,
  role VARCHAR(50) NOT NULL CHECK (role IN ('LOAN_OFFICER','CREDIT_MANAGER','ADMIN')),
  status VARCHAR(30) NOT NULL DEFAULT 'ACTIVE',
  created_at TIMESTAMP NOT NULL DEFAULT now(),
  updated_at TIMESTAMP NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_auth_users_username ON auth_svc.users(username);
CREATE INDEX IF NOT EXISTS idx_auth_users_role ON auth_svc.users(role);
CREATE TRIGGER trg_auth_users_updated_at BEFORE UPDATE ON auth_svc.users FOR EACH ROW EXECUTE FUNCTION platform_svc.set_updated_at();

CREATE TABLE IF NOT EXISTS auth_svc.login_audit (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID,
  username VARCHAR(100),
  login_status VARCHAR(30) NOT NULL,
  ip_address VARCHAR(100),
  logged_at TIMESTAMP NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_login_audit_user_id ON auth_svc.login_audit(user_id);
CREATE INDEX IF NOT EXISTS idx_login_audit_logged_at ON auth_svc.login_audit(logged_at);

INSERT INTO auth_svc.users(username,password_hash,full_name,email,role,status)
VALUES
('maker', '$2a$10$9Uwp6p.Y7GkS7.P4wGXx6OIA6p.Qi3o3LqqkfaY1Q4gwTnqfM8EjS', 'Loan Maker Demo', 'maker@example.com', 'LOAN_OFFICER', 'ACTIVE'),
('approver', '$2a$10$9Uwp6p.Y7GkS7.P4wGXx6OIA6p.Qi3o3LqqkfaY1Q4gwTnqfM8EjS', 'Credit Approver Demo', 'approver@example.com', 'CREDIT_MANAGER', 'ACTIVE')
ON CONFLICT (username) DO NOTHING;

DO $$
DECLARE
  r record;
BEGIN
  FOR r IN SELECT * FROM (VALUES
    ('customer_svc','customers'), ('product_svc','loan_products'), ('los_svc','loan_applications'),
    ('document_svc','documents'), ('scoring_svc','credit_score_requests'), ('risk_svc','risk_assessments'),
    ('collateral_svc','collaterals'), ('approval_svc','approval_requests'), ('contract_svc','loan_contracts'),
    ('disbursement_svc','disbursement_requests'), ('lms_svc','loan_accounts'), ('repayment_svc','repayment_orders')
  ) AS t(schema_name, table_name)
  LOOP
    EXECUTE format('ALTER TABLE %I.%I ADD COLUMN IF NOT EXISTS created_user_id UUID', r.schema_name, r.table_name);
    EXECUTE format('ALTER TABLE %I.%I ADD COLUMN IF NOT EXISTS created_username VARCHAR(100)', r.schema_name, r.table_name);
    EXECUTE format('ALTER TABLE %I.%I ADD COLUMN IF NOT EXISTS updated_user_id UUID', r.schema_name, r.table_name);
    EXECUTE format('ALTER TABLE %I.%I ADD COLUMN IF NOT EXISTS updated_username VARCHAR(100)', r.schema_name, r.table_name);
  END LOOP;
END $$;
