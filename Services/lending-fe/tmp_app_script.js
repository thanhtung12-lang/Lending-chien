
        // Ports from microservices
        const PORTS = {
            AUTH: '8093',
            CUSTOMER: '8081',
            PRODUCT: '8082',
            LOS: '8083',
            COLLATERAL: '8092',
            APPROVAL: '8087',
            LMS: '8090'
        };

        // Toggle mock mode for offline testing
        const MOCK_MODE = false; // set to true to use frontend offline mock data

        // In-memory mock state for offline testing
        const _mockState = {
            users: [
                { username: 'approver', full_name: 'Nguyen Approver', role: 'CREDIT_MANAGER' },
                { username: 'clerk', full_name: 'Nguyen Clerk', role: 'CLERK' }
            ],
            customers: [
                { id: 'c-1', full_name: 'Tran Van A', national_id: '012345678', status: 'ACTIVE' },
                { id: 'c-2', full_name: 'Le Thi B', national_id: '987654321', status: 'ACTIVE' }
            ],
            products: [
                { id: 'p-1', product_name: 'Vay Tiêu Dùng' },
                { id: 'p-2', product_name: 'Vay Kinh Doanh' }
            ],
            applications: [],
            approvals: [],
            loans: [],
            collaterals: [
                {
                    id: 'col-1',
                    customer_id: 'c-1',
                    collateral_type: 'Nhà ở',
                    estimated_value: 500000000,
                    notes: 'Đảm bảo chính'
                }
            ]
        };

        function wait(ms = 200) {
            return new Promise(r => setTimeout(r, ms));
        }

        async function mockApi(port, path, method = 'GET', body = null) {
            await wait(150);
            // normalize
            const p = path.split('?')[0];
            try {
                // Auth
                if (p === '/auth/login' && method === 'POST') {
                    const { username, password } = body || {};
                    const user = _mockState.users.find(u => u.username === username);
                    if (!user || password !== '123456') return Promise.reject({ message: 'Invalid credentials' });
                    return { token: 'mock-token-' + username, user };
                }

                // Customers search/list
                if (p === '/customers/search' && method === 'GET') {
                    return _mockState.customers;
                }
                if (p === '/customers' && method === 'POST') {
                    const id = 'c-' + (Date.now() % 100000);
                    const c = Object.assign({ id, status: 'ACTIVE' }, body);
                    _mockState.customers.push(c);
                    return c;
                }

                // Products
                if (p === '/loan-products' && method === 'GET') return _mockState.products;

                // Collaterals
                if (p === '/collaterals' && method === 'GET') return _mockState.collaterals;
                if (p === '/collaterals' && method === 'POST') {
                    if (!body.application_id || !body.customer_id) return Promise.reject({ message: 'application_id and customer_id are required' });
                    const id = 'col-' + (Date.now() % 100000);
                    const coll = Object.assign({ id, description: body.description || body.notes || '' }, body);
                    _mockState.collaterals.push(coll);
                    return coll;
                }
                if (p.startsWith('/collaterals/') && method === 'PUT') {
                    const id = p.split('/')[2];
                    const coll = _mockState.collaterals.find(c => c.id === id);
                    if (!coll) return Promise.reject({ message: 'Collateral not found' });
                    Object.assign(coll, body);
                    return coll;
                }
                if (p.startsWith('/collaterals/') && method === 'DELETE') {
                    const id = p.split('/')[2];
                    _mockState.collaterals = _mockState.collaterals.filter(c => c.id !== id);
                    return { ok: true };
                }

                // LOS applications
                if (p === '/loan-applications' && method === 'POST') {
                    const id = 'a-' + (Date.now() % 100000);
                    const app = Object.assign({ id, application_no: 'APP' + Date.now(), status: 'DRAFT' }, body);
                    _mockState.applications.push(app);
                    return app;
                }
                if (p === '/loan-applications' && method === 'GET') return _mockState.applications;
                if (p.startsWith('/loan-applications/') && p.endsWith('/submit') && method === 'POST') {
                    const id = p.split('/')[2];
                    const app = _mockState.applications.find(a => a.id === id);
                    if (!app) return Promise.reject({ message: 'Application not found' });
                    app.status = 'SUBMITTED';
                    return { ok: true };
                }

                // Approval
                if (p === '/approval-requests' && method === 'POST') {
                    const id = 'r-' + (Date.now() % 100000);
                    const req = Object.assign({ id, status: 'PENDING' }, body);
                    _mockState.approvals.push(req);
                    return req;
                }
                if (p.startsWith('/approval-requests/') && p.endsWith('/actions') && method === 'POST') {
                    const id = p.split('/')[2];
                    const ap = _mockState.approvals.find(r => r.id === id);
                    if (!ap) return Promise.reject({ message: 'Approval not found' });
                    const { action } = body || {};
                    ap.status = action === 'APPROVE' ? 'APPROVED' : 'REJECTED';
                    // if approved, find related application and set status
                    if (action === 'APPROVE' && ap.application_id) {
                        const app = _mockState.applications.find(a => a.id === ap.application_id);
                        if (app) app.status = 'APPROVED';
                    }
                    return { ok: true };
                }

                // LMS loans
                if (p === '/loan-accounts' && method === 'GET') return _mockState.loans;

                return Promise.reject({ message: 'Mock endpoint not implemented: ' + path });
            } catch (err) {
                return Promise.reject(err);
            }
        }

        let state = {
            token: '',
            user: null,
            customers: [],
            products: [],
            applications: [],
            collaterals: [],
            editingCollateralId: null
        };

        function saveAuth() {
            if (state.token) localStorage.setItem('fe_token', state.token);
            if (state.user) localStorage.setItem('fe_user', JSON.stringify(state.user));
        }

        function loadAuth() {
            const t = localStorage.getItem('fe_token');
            const u = localStorage.getItem('fe_user');
            if (t && u) {
                try {
                    state.token = t;
                    state.user = JSON.parse(u);
                    document.getElementById('login-overlay').classList.add('hidden');
                    document.getElementById('main-ui').classList.remove('hidden');
                    updateUserDisplay();
                    loadInitialData().catch(() => {});
                } catch (e) {
                    clearAuth();
                }
            }
        }

        function clearAuth() {
            localStorage.removeItem('fe_token');
            localStorage.removeItem('fe_user');
            state.token = '';
            state.user = null;
        }

        function hasRole(roles = []) {
            if (!state.user || !state.user.role) return false;
            const r = state.user.role.toString().toLowerCase();
            return roles.some(rr => r.includes(rr.toString().toLowerCase()));
        }

        function logout() {
            clearAuth();
            document.getElementById('login-overlay').classList.remove('hidden');
            document.getElementById('main-ui').classList.add('hidden');
            document.getElementById('login-password').value = '';
            document.getElementById('login-username').focus();
            document.getElementById('user-display').innerText = '...';
            document.getElementById('user-role').innerText = '';
            const statusBar = document.getElementById('status-bar');
            if (statusBar) statusBar.innerHTML = '';
        }

        function updateUserDisplay() {
            document.getElementById('user-display').innerText = state.user ? `${state.user.full_name} (${state.user.username})` : '...';
            document.getElementById('user-role').innerText = state.user ? `Vai trò: ${state.user.role}` : '';
            const statusBar = document.getElementById('status-bar');
            if (statusBar) statusBar.innerHTML = state.user ? `<span class="px-2 py-1 bg-blue-50 text-blue-700 rounded text-sm">${state.user.role}</span>` : '';
        }

        document.addEventListener('DOMContentLoaded', () => loadAuth());

        async function callApi(port, path, method = 'GET', body = null) {
            if (MOCK_MODE) {
                try {
                    return await mockApi(port, path, method, body);
                } catch (err) {
                    alert('Mock Lỗi: ' + (err.message || JSON.stringify(err)));
                    throw err;
                }
            }

            const url = `/proxy/localhost:${port}/api/v1${path}`;
            const headers = { 'Content-Type': 'application/json' };
            if (state.token) headers['Authorization'] = `Bearer ${state.token}`;
            
            try {
                const response = await fetch(url, {
                    method,
                    headers,
                    body: body ? JSON.stringify(body) : null
                });
                const data = await response.json();
                if (!response.ok) throw new Error(data.message || 'API Error');
                return data;
            } catch (err) {
                alert('Lỗi: ' + err.message);
                throw err;
            }
        }

        async function handleLogin() {
            const body = {
                username: document.getElementById('login-username').value,
                password: document.getElementById('login-password').value
            };
            const res = await callApi(PORTS.AUTH, '/auth/login', 'POST', body);
            state.token = res.token;
            state.user = res.user;
            saveAuth();

            document.getElementById('login-overlay').classList.add('hidden');
            document.getElementById('main-ui').classList.remove('hidden');
            updateUserDisplay();

            loadInitialData();
        }

        function showSection(name) {
            document.querySelectorAll('.step-content').forEach(el => el.classList.remove('active'));
            document.getElementById(`section-${name}`).classList.add('active');
            document.getElementById('section-title').innerText = 
                name === 'customer' ? 'Quản Lý Khách Hàng' : 
                name === 'los' ? 'Hồ Sơ Vay Vốn' : 
                name === 'collateral' ? 'Quản Lý Tài sản đảm bảo' : 'Quản Lý Khoản Vay';
            
            // Refresh data for the section
            if (name === 'customer') loadCustomers();
            if (name === 'los') { loadApplications(); loadProducts(); }
            if (name === 'collateral') { loadCustomers(); loadApplications(); loadCollaterals(); }
            if (name === 'lms') loadLoans();
        }

        async function loadInitialData() {
            await loadCustomers();
            await loadProducts();
            await loadApplications();
            await loadCollaterals();
        }

        async function loadCustomers() {
            // In a real app, this would be a search or list API
            // Here we assume search with empty query or a list endpoint exists
            const data = await callApi(PORTS.CUSTOMER, '/customers/search?nationalId=');
            state.customers = data;
            renderCustomers();
            
            const select = document.getElementById('los-cust-id');
            const collateralSelect = document.getElementById('collateral-cust-id');
            const options = '<option value="">Chọn khách hàng...</option>' + 
                data.map(c => `<option value="${c.id}">${c.full_name} - ${c.national_id}</option>`).join('');
            select.innerHTML = options;
            if (collateralSelect) collateralSelect.innerHTML = options;
        }

        function renderCustomers() {
            const tbody = document.getElementById('customer-list');
            tbody.innerHTML = state.customers.map(c => `
                <tr>
                    <td class="px-6 py-4">${c.full_name}</td>
                    <td class="px-6 py-4">${c.national_id}</td>
                    <td class="px-6 py-4"><span class="px-2 bg-green-100 text-green-800 rounded-full text-xs">${c.status}</span></td>
                    <td class="px-6 py-4"><button class="text-blue-600 hover:underline">Chi tiết</button></td>
                </tr>
            `).join('');
        }

        async function createCustomer() {
            const body = {
                customer_type: 'INDIVIDUAL',
                full_name: document.getElementById('cust-name').value,
                national_id: document.getElementById('cust-id').value,
                phone_number: document.getElementById('cust-phone').value,
                email: document.getElementById('cust-email').value,
                created_by: state.user.username
            };
            await callApi(PORTS.CUSTOMER, '/customers', 'POST', body);
            alert('Tạo khách hàng thành công!');
            loadCustomers();
        }

        async function loadCollaterals() {
            const data = await callApi(PORTS.COLLATERAL, '/collaterals');
            state.collaterals = data;
            renderCollaterals();
        }

        function renderCollaterals() {
            const tbody = document.getElementById('collateral-list');
            tbody.innerHTML = state.collaterals.map(c => {
                const customer = state.customers.find(x => x.id === c.customer_id);
                return `
                <tr>
                    <td class="px-6 py-4">${customer ? customer.full_name : c.customer_id}</td>
                    <td class="px-6 py-4">${c.collateral_type}</td>
                    <td class="px-6 py-4">${new Intl.NumberFormat().format(c.estimated_value)}</td>
                    <td class="px-6 py-4">${c.description || ''}</td>
                    <td class="px-6 py-4 space-x-2">
                        <button onclick="editCollateral('${c.id}')" class="text-xs bg-yellow-500 text-white px-2 py-1 rounded">Sửa</button>
                        <button onclick="deleteCollateral('${c.id}')" class="text-xs bg-red-500 text-white px-2 py-1 rounded">Xóa</button>
                    </td>
                </tr>
            `; }).join('');
        }

        function resetCollateralForm() {
            state.editingCollateralId = null;
            document.getElementById('collateral-id').value = '';
            document.getElementById('collateral-cust-id').value = '';
            document.getElementById('collateral-application-id').value = '';
            document.getElementById('collateral-type').value = '';
            document.getElementById('collateral-value').value = '';
            document.getElementById('collateral-notes').value = '';
            document.getElementById('collateral-save-btn').innerText = 'Thêm tài sản';
        }

        function editCollateral(id) {
            const coll = state.collaterals.find(c => c.id === id);
            if (!coll) return;
            state.editingCollateralId = id;
            document.getElementById('collateral-id').value = coll.id;
            document.getElementById('collateral-cust-id').value = coll.customer_id;
            document.getElementById('collateral-application-id').value = coll.application_id || '';
            document.getElementById('collateral-type').value = coll.collateral_type;
            document.getElementById('collateral-value').value = coll.estimated_value;
            document.getElementById('collateral-notes').value = coll.description || '';
            document.getElementById('collateral-save-btn').innerText = 'Cập nhật tài sản';
        }

        async function saveCollateral() {
            const id = document.getElementById('collateral-id').value;
            const body = {
                application_id: document.getElementById('collateral-application-id').value,
                customer_id: document.getElementById('collateral-cust-id').value,
                collateral_type: document.getElementById('collateral-type').value,
                collateral_name: document.getElementById('collateral-type').value,
                description: document.getElementById('collateral-notes').value,
                estimated_value: parseFloat(document.getElementById('collateral-value').value) || 0
            };
            if (!body.application_id || !body.customer_id || !body.collateral_type) {
                alert('Vui lòng chọn hồ sơ vay, khách hàng và loại tài sản.');
                return;
            }
            if (id) {
                await callApi(PORTS.COLLATERAL, `/collaterals/${id}`, 'PUT', body);
                alert('Cập nhật tài sản đảm bảo thành công.');
            } else {
                await callApi(PORTS.COLLATERAL, '/collaterals', 'POST', body);
                alert('Thêm tài sản đảm bảo thành công.');
            }
            resetCollateralForm();
            loadCollaterals();
        }

        async function deleteCollateral(id) {
            if (!confirm('Bạn có chắc muốn xóa tài sản đảm bảo này?')) return;
            await callApi(PORTS.COLLATERAL, `/collaterals/${id}`, 'DELETE');
            loadCollaterals();
        }

        async function loadProducts() {
            const data = await callApi(PORTS.PRODUCT, '/loan-products');
            state.products = data;
            const select = document.getElementById('los-product-id');
            select.innerHTML = '<option value="">Chọn sản phẩm...</option>' + 
                data.map(p => `<option value="${p.id}">${p.product_name}</option>`).join('');
        }

        async function createApplication() {
            const body = {
                customer_id: document.getElementById('los-cust-id').value,
                product_id: document.getElementById('los-product-id').value,
                requested_amount: parseFloat(document.getElementById('los-amount').value),
                requested_tenor_months: 12,
                channel: 'WEB_APP',
                loan_purpose: 'Vay tiêu dùng'
            };
            await callApi(PORTS.LOS, '/loan-applications', 'POST', body);
            alert('Đã tạo hồ sơ vay!');
            loadApplications();
        }

        async function loadApplications() {
            const res = await callApi(PORTS.LOS, '/loan-applications'); 
            state.applications = res;
            const select = document.getElementById('collateral-application-id');
            if (select) {
                select.innerHTML = '<option value="">Chọn hồ sơ vay...</option>' +
                    res.map(a => `<option value="${a.id}">${a.application_no || a.id}</option>`).join('');
            }
            const tbody = document.getElementById('app-list');
            tbody.innerHTML = res.map(a => `
                <tr>
                    <td class="px-6 py-4 font-mono text-sm">${a.application_no}</td>
                    <td class="px-6 py-4 font-bold text-blue-600">${new Intl.NumberFormat().format(a.requested_amount)}</td>
                    <td class="px-6 py-4">
                        <span class="px-2 py-1 rounded text-xs ${getStatusClass(a.status)}">${a.status}</span>
                    </td>
                    <td class="px-6 py-4">
                        ${a.status === 'DRAFT' ? `<button onclick="submitApp('${a.id}')" class="text-xs bg-blue-500 text-white px-2 py-1 rounded">Gửi hồ sơ</button>` : ''}
                        ${a.status === 'SUBMITTED' && hasRole(['APPROVER','CREDIT_MANAGER','MANAGER','APPROVAL']) ? `<button onclick="approveApp('${a.id}')" class="text-xs bg-orange-500 text-white px-2 py-1 rounded">Phê Duyệt</button>` : ''}
                    </td>
                </tr>
            `).join('');
        }

        function getStatusClass(status) {
            if (status === 'DRAFT') return 'bg-gray-100 text-gray-700';
            if (status === 'SUBMITTED') return 'bg-blue-100 text-blue-700';
            if (status === 'APPROVED') return 'bg-green-100 text-green-700';
            return 'bg-red-100 text-red-700';
        }

        async function submitApp(id) {
            await callApi(PORTS.LOS, `/loan-applications/${id}/submit`, 'POST');
            loadApplications();
        }

        async function approveApp(appId) {
            // 1. Create Approval Request
            const req = await callApi(PORTS.APPROVAL, '/approval-requests', 'POST', {
                application_id: appId,
                requested_amount: 10000000,
                total_steps: 1
            });
            
            // 2. Action Approve
            await callApi(PORTS.APPROVAL, `/approval-requests/${req.id}/actions`, 'POST', {
                action: 'APPROVE',
                comment: 'Phê duyệt nhanh từ UI',
                acted_by: state.user.username
            });
            
            alert('Hồ sơ đã được phê duyệt thành công!');
            loadApplications();
        }

        async function loadLoans() {
            // Mocking LMS list
            try {
                const res = await callApi(PORTS.LMS, '/loan-accounts');
                const tbody = document.getElementById('loan-list');
                tbody.innerHTML = res.map(l => `
                    <tr>
                        <td class="px-6 py-4 font-mono">${l.loan_account_no}</td>
                        <td class="px-6 py-4">${new Intl.NumberFormat().format(l.outstanding_principal)}</td>
                        <td class="px-6 py-4">${l.interest_rate}%</td>
                        <td class="px-6 py-4 text-green-600 font-bold">${l.status}</td>
                    </tr>
                `).join('');
            } catch(e) {
                document.getElementById('loan-list').innerHTML = '<tr><td colspan="4" class="p-4 text-center text-gray-400">Chưa có khoản vay nào được giải ngân</td></tr>';
            }
        }

    