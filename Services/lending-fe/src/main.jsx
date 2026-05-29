import React, { useState } from 'react';
import { createRoot } from 'react-dom/client';
import './style.css';

// Service configuration
const SERVICES = {
  'auth-service': 'http://localhost:8093',
  'customer-service': 'http://localhost:8081',
  'product-service': 'http://localhost:8082',
  'los-service': 'http://localhost:8083',
  'document-service': 'http://localhost:8084',
  'scoring-service': 'http://localhost:8085',
  'risk-service': 'http://localhost:8086',
  'collateral-service': 'http://localhost:8092',
  'approval-service': 'http://localhost:8087',
  'contract-service': 'http://localhost:8088',
  'disbursement-service': 'http://localhost:8089',
  'lms-service': 'http://localhost:8090',
  'repayment-service': 'http://localhost:8091',
};

const WORKFLOW = [
  {
    name: 'Create Customer',
    service: 'customer-service',
    method: 'POST',
    path: '/customers',
    body: {
      customer_type: 'INDIVIDUAL',
      full_name: 'Demo Customer',
      national_id: String(Date.now()),
      phone_number: '0909000001',
    },
    contextKey: 'customerId',
  },
  {
    name: 'Get Products',
    service: 'product-service',
    method: 'GET',
    path: '/loan-products',
    body: null,
    contextKey: 'productId',
  },
  {
    name: 'Create Application',
    service: 'los-service',
    method: 'POST',
    path: '/loan-applications',
    body: {
      customer_id: '{customerId}',
      product_id: '{productId}',
      requested_amount: 100000000,
      requested_tenor_months: 12,
      channel: 'WEB',
    },
    contextKey: 'applicationId',
  },
  {
    name: 'Submit Application',
    service: 'los-service',
    method: 'POST',
    path: '/loan-applications/{applicationId}/submit',
    body: {},
    contextKey: null,
  },
  {
    name: 'Upload Document',
    service: 'document-service',
    method: 'POST',
    path: '/documents',
    body: {
      application_id: '{applicationId}',
      customer_id: '{customerId}',
      document_type: 'NATIONAL_ID',
    },
    contextKey: null,
  },
  {
    name: 'Credit Scoring',
    service: 'scoring-service',
    method: 'POST',
    path: '/credit-scores/requests',
    body: {
      application_id: '{applicationId}',
      customer_id: '{customerId}',
    },
    contextKey: null,
  },
  {
    name: 'Risk Assessment',
    service: 'risk-service',
    method: 'POST',
    path: '/risk-assessments',
    body: {
      application_id: '{applicationId}',
      customer_id: '{customerId}',
    },
    contextKey: null,
  },
  {
    name: 'Add Collateral',
    service: 'collateral-service',
    method: 'POST',
    path: '/collaterals',
    body: {
      application_id: '{applicationId}',
      customer_id: '{customerId}',
      estimated_value: 150000000,
    },
    contextKey: null,
  },
  {
    name: 'Approval Request',
    service: 'approval-service',
    method: 'POST',
    path: '/approval-requests',
    body: {
      application_id: '{applicationId}',
      requested_amount: 100000000,
    },
    contextKey: 'approvalId',
  },
  {
    name: 'Approve Loan',
    service: 'approval-service',
    method: 'POST',
    path: '/approval-requests/{approvalId}/actions',
    body: { action: 'APPROVE' },
    contextKey: null,
  },
  {
    name: 'Create Contract',
    service: 'contract-service',
    method: 'POST',
    path: '/contracts',
    body: {
      application_id: '{applicationId}',
      customer_id: '{customerId}',
      loan_amount: 100000000,
      tenor_months: 12,
      interest_rate: 14.5,
    },
    contextKey: 'contractId',
  },
  {
    name: 'Disburse Loan',
    service: 'disbursement-service',
    method: 'POST',
    path: '/disbursements',
    body: {
      application_id: '{applicationId}',
      contract_id: '{contractId}',
      customer_id: '{customerId}',
      amount: 100000000,
    },
    contextKey: null,
  },
  {
    name: 'Create Loan Account',
    service: 'lms-service',
    method: 'POST',
    path: '/loan-accounts',
    body: {
      application_id: '{applicationId}',
      contract_id: '{contractId}',
      customer_id: '{customerId}',
      product_id: '{productId}',
      principal_amount: 100000000,
      tenor_months: 12,
    },
    contextKey: 'loanAccountId',
  },
  {
    name: 'Create Repayment',
    service: 'repayment-service',
    method: 'POST',
    path: '/repayments',
    body: {
      loan_account_id: '{loanAccountId}',
      customer_id: '{customerId}',
      expected_amount: 8333333.33,
    },
    contextKey: null,
  },
];

function App() {
  const [isLoggedIn, setIsLoggedIn] = useState(false);
  const [currentUser, setCurrentUser] = useState(null);
  const [context, setContext] = useState({});
  const [logs, setLogs] = useState([]);
  const [activeService, setActiveService] = useState(null);
  const [isLoading, setIsLoading] = useState(false);

  function replaceVariables(obj) {
    if (typeof obj === 'string' && obj.startsWith('{') && obj.endsWith('}')) {
      const key = obj.slice(1, -1);
      return context[key] || obj;
    }
    if (Array.isArray(obj)) {
      return obj.map(replaceVariables);
    }
    if (obj && typeof obj === 'object') {
      return Object.fromEntries(
        Object.entries(obj).map(([key, value]) => [key, replaceVariables(value)])
      );
    }
    return obj;
  }

  async function executeStep(step) {
    setIsLoading(true);
    setActiveService(step.service);

    try {
      const url = `${SERVICES[step.service]}${step.path.replace(
        /{(\w+)}/g,
        (_, key) => context[key] || ''
      )}`;

      const headers = { 'Content-Type': 'application/json' };
      const options = {
        method: step.method,
        headers,
      };

      if (step.method !== 'GET' && step.body) {
        options.body = JSON.stringify(replaceVariables(step.body));
      }

      const response = await fetch(url, options);
      const data = await response.json();

      const logEntry = {
        timestamp: new Date().toLocaleTimeString(),
        step: step.name,
        service: step.service,
        method: step.method,
        url,
        status: response.status,
        request: step.body,
        response: data,
        success: response.ok,
      };

      setLogs((prev) => [logEntry, ...prev]);

      if (response.ok && step.contextKey) {
        if (step.name === 'Get Products' && Array.isArray(data)) {
          setContext((prev) => ({ ...prev, [step.contextKey]: data[0]?.id }));
        } else if (data.id) {
          setContext((prev) => ({ ...prev, [step.contextKey]: data.id }));
        }
      }

      if (!response.ok) {
        alert(`Error: ${data.message || 'Request failed'}`);
      }
    } catch (error) {
      alert(`Error: ${error.message}`);
    } finally {
      setIsLoading(false);
    }
  }

  function handleLogin(username) {
    setCurrentUser({ username, role: username === 'maker' ? 'Maker' : 'Approver' });
    setIsLoggedIn(true);
  }

  function handleLogout() {
    setIsLoggedIn(false);
    setCurrentUser(null);
    setContext({});
    setLogs([]);
  }

  function handleReset() {
    setContext({});
    setLogs([]);
    setActiveService(null);
  }

  if (!isLoggedIn) {
    return (
      <div className="login-container">
        <div className="login-card">
          <h1>💼 Lending Microservices Platform</h1>
          <p>Complete Loan Management System with 13 Microservices</p>
          <div className="login-buttons">
            <button onClick={() => handleLogin('maker')} className="btn-primary">
              Login as Maker
            </button>
            <button onClick={() => handleLogin('approver')} className="btn-secondary">
              Login as Approver
            </button>
          </div>
        </div>
      </div>
    );
  }

  return (
    <div className="app-container">
      <header className="app-header">
        <div className="header-left">
          <h2>💰 Lending Platform</h2>
          <span className="user-info">{currentUser?.username} • {currentUser?.role}</span>
        </div>
        <div className="header-right">
          <button onClick={handleReset} className="btn-reset">Reset</button>
          <button onClick={handleLogout} className="btn-logout">Logout</button>
        </div>
      </header>

      <div className="main-container">
        <div className="workflow-panel">
          <h3>🔄 Loan Processing Workflow</h3>
          <div className="workflow-buttons">
            {WORKFLOW.map((step, idx) => (
              <button
                key={idx}
                onClick={() => executeStep(step)}
                disabled={isLoading}
                className={`workflow-btn ${activeService === step.service ? 'active' : ''}`}
              >
                {step.name}
                <span className="service-label">{step.service}</span>
              </button>
            ))}
          </div>
        </div>

        <div className="info-panel">
          <div className="context-box">
            <h4>📋 Execution Context</h4>
            <pre>{JSON.stringify(context, null, 2)}</pre>
          </div>

          <div className="services-box">
            <h4>🔗 Connected Services</h4>
            <div className="services-grid">
              {Object.entries(SERVICES).map(([name, url]) => (
                <div
                  key={name}
                  className={`service-item ${
                    activeService === name ? 'active' : ''
                  }`}
                >
                  <span className="service-name">{name}</span>
                  <span className="service-status">●</span>
                </div>
              ))}
            </div>
          </div>
        </div>
      </div>

      <div className="logs-panel">
        <h3>📝 API Call Logs ({logs.length})</h3>
        <div className="logs-container">
          {logs.length === 0 ? (
            <div className="empty-state">No API calls yet. Start the workflow above.</div>
          ) : (
            logs.map((log, idx) => (
              <div
                key={idx}
                className={`log-entry ${log.success ? 'success' : 'error'}`}
              >
                <div className="log-header">
                  <span className="log-time">{log.timestamp}</span>
                  <span className={`log-status ${log.status >= 200 && log.status < 300 ? 'ok' : 'err'}`}>
                    {log.method} {log.status}
                  </span>
                  <span className="log-step">{log.step}</span>
                </div>
                <div className="log-body">
                  <details>
                    <summary>📍 {log.url}</summary>
                    <pre>{JSON.stringify({ request: log.request, response: log.response }, null, 2)}</pre>
                  </details>
                </div>
              </div>
            ))
          )}
        </div>
      </div>
    </div>
  );
}

createRoot(document.getElementById('root')).render(<App />);
