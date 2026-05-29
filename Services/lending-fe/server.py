#!/usr/bin/env python3
import os
import sys
import json
import glob
import time
import signal
import subprocess
import urllib.request
import urllib.error
import urllib.parse
from http.server import HTTPServer, SimpleHTTPRequestHandler

# ─── Service Management Config ────────────────────────────────────────────────
JAVA_BIN = '/usr/lib/jvm/java-17-openjdk-amd64/bin/java'
SVC_BASE = '/home/hcm/lab02-lending/Services'
PID_DIR  = f'{SVC_BASE}/pids'
LOG_DIR  = f'{SVC_BASE}/logs'

SERVICES_CFG = [
    ('auth-service',         8093),
    ('customer-service',     8081),
    ('product-service',      8082),
    ('los-service',          8083),
    ('document-service',     8084),
    ('scoring-service',      8085),
    ('risk-service',         8086),
    ('collateral-service',   8092),
    ('approval-service',     8087),
    ('contract-service',     8088),
    ('disbursement-service', 8089),
    ('lms-service',          8090),
    ('repayment-service',    8091),
]

# ─── Admin Helpers ─────────────────────────────────────────────────────────────
def _pid_status(name):
    pf = f'{PID_DIR}/{name}.pid'
    if not os.path.exists(pf):
        return None, False
    try:
        pid = int(open(pf).read().strip())
        os.kill(pid, 0)
        return pid, True
    except Exception:
        return None, False

def _health(port):
    try:
        req = urllib.request.Request(f'http://localhost:{port}/actuator/health')
        with urllib.request.urlopen(req, timeout=1) as r:
            return json.loads(r.read()).get('status', 'DOWN')
    except Exception:
        return 'DOWN'

def _find_jar(name):
    jars = [j for j in glob.glob(f'{SVC_BASE}/{name}/build/libs/*.jar') if 'plain' not in j]
    return sorted(jars)[-1] if jars else None

def admin_status_all():
    result = []
    for name, port in SERVICES_CFG:
        pid, running = _pid_status(name)
        jar = _find_jar(name)
        result.append({
            'name': name,
            'port': port,
            'running': running,
            'pid': pid,
            'health': _health(port),
            'has_jar': jar is not None,
            'jar': os.path.basename(jar) if jar else None,
        })
    return result

def admin_start(name):
    cfg = next((s for s in SERVICES_CFG if s[0] == name), None)
    if not cfg:
        return {'ok': False, 'error': 'Unknown service'}
    jar = _find_jar(name)
    if not jar:
        return {'ok': False, 'error': 'JAR not found — build the service first'}
    pid, running = _pid_status(name)
    if running:
        return {'ok': False, 'error': f'Already running (pid={pid})'}
    log_file = f'{LOG_DIR}/{name}.log'
    os.makedirs(LOG_DIR, exist_ok=True)
    with open(log_file, 'a') as lf:
        proc = subprocess.Popen(
            [JAVA_BIN, '-jar', jar],
            stdout=lf, stderr=subprocess.STDOUT,
            stdin=subprocess.DEVNULL,
            start_new_session=True,
        )
    open(f'{PID_DIR}/{name}.pid', 'w').write(str(proc.pid))
    return {'ok': True, 'pid': proc.pid, 'message': f'{name} starting...'}

def admin_stop(name):
    pid, running = _pid_status(name)
    if not running:
        return {'ok': False, 'error': 'Not running'}
    try:
        os.kill(pid, signal.SIGTERM)
        time.sleep(1.5)
        try:
            os.kill(pid, 0)
            os.kill(pid, signal.SIGKILL)
        except ProcessLookupError:
            pass
        pf = f'{PID_DIR}/{name}.pid'
        if os.path.exists(pf):
            os.remove(pf)
        return {'ok': True, 'message': f'{name} stopped'}
    except Exception as e:
        return {'ok': False, 'error': str(e)}

def admin_restart(name):
    admin_stop(name)
    time.sleep(1)
    return admin_start(name)

def admin_logs(name, lines=150):
    log_file = f'{LOG_DIR}/{name}.log'
    if not os.path.exists(log_file):
        return {'ok': True, 'content': f'[No log file: {log_file}]'}
    try:
        result = subprocess.run(['tail', f'-{lines}', log_file],
                                capture_output=True, text=True, timeout=3)
        return {'ok': True, 'content': result.stdout or '(empty log)'}
    except Exception as e:
        return {'ok': False, 'error': str(e)}

# ─── HTTP Handler ──────────────────────────────────────────────────────────────
class MyHTTPRequestHandler(SimpleHTTPRequestHandler):

    def end_headers(self):
        self.send_header('Cache-Control', 'no-store, no-cache, must-revalidate')
        self.send_header('Pragma', 'no-cache')
        self.send_header('Expires', '0')
        self.send_header('Access-Control-Allow-Origin', '*')
        self.send_header('Access-Control-Allow-Methods', 'GET, POST, PUT, DELETE, OPTIONS')
        self.send_header('Access-Control-Allow-Headers', 'Content-Type, Authorization')
        super().end_headers()

    def do_OPTIONS(self):
        self.send_response(200)
        self.end_headers()

    def do_GET(self):
        if self.path.startswith('/admin/'):
            return self.handle_admin()
        if self.path.startswith('/proxy/'):
            return self.handle_proxy()
        if self.path in ('/', '/index.html', '/index.htm') or self.path.endswith('/'):
            self.path = '/app.html'
        return super().do_GET()

    def do_POST(self):
        if self.path.startswith('/admin/'):
            return self.handle_admin()
        if self.path.startswith('/proxy/'):
            return self.handle_proxy()
        return super().do_POST()

    def do_PUT(self):
        if self.path.startswith('/proxy/'):
            return self.handle_proxy()
        return self.send_error(501)

    def do_DELETE(self):
        if self.path.startswith('/proxy/'):
            return self.handle_proxy()
        return self.send_error(501)

    def handle_admin(self):
        raw_path = self.path.split('?')[0]
        query = {}
        if '?' in self.path:
            query = dict(urllib.parse.parse_qsl(self.path.split('?')[1]))
        parts = [p for p in raw_path.split('/') if p]
        # parts: ['admin','services'] or ['admin','services',name,action]
        try:
            if self.command == 'GET':
                if len(parts) == 2:                          # /admin/services
                    result = admin_status_all()
                elif len(parts) == 4 and parts[3] == 'logs': # /admin/services/{name}/logs
                    result = admin_logs(parts[2], int(query.get('lines', '150')))
                else:
                    result = {'error': 'Not found'}
            elif self.command == 'POST':
                if len(parts) == 4:                          # /admin/services/{name}/{action}
                    name, action = parts[2], parts[3]
                    if action == 'start':
                        result = admin_start(name)
                    elif action == 'stop':
                        result = admin_stop(name)
                    elif action == 'restart':
                        result = admin_restart(name)
                    else:
                        result = {'error': f'Unknown action: {action}'}
                else:
                    result = {'error': 'Not found'}
            else:
                result = {'error': 'Method not allowed'}
        except Exception as e:
            result = {'error': str(e)}

        body = json.dumps(result, default=str).encode()
        self.send_response(200)
        self.send_header('Content-Type', 'application/json')
        self.send_header('Content-Length', str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def handle_proxy(self):
        target_path = self.path.replace('/proxy/', '', 1)
        if '/' in target_path:
            host_part, api_path = target_path.split('/', 1)
            api_path = '/' + api_path
        else:
            host_part = target_path
            api_path = '/'
        target_url = f'http://{host_part}{api_path}'

        content_length = int(self.headers.get('Content-Length', 0))
        body = self.rfile.read(content_length) if content_length > 0 else None

        try:
            headers = {k: v for k, v in self.headers.items()
                       if k.lower() not in ('host', 'content-length', 'accept-encoding', 'connection')}
            if 'Content-Type' not in headers and body is not None:
                headers['Content-Type'] = 'application/json'
            req = urllib.request.Request(target_url, data=body, method=self.command, headers=headers)
            with urllib.request.urlopen(req) as response:
                rb = response.read()
                self.send_response(response.status)
                self.send_header('Content-Type', 'application/json')
                self.send_header('Access-Control-Allow-Origin', '*')
                self.end_headers()
                self.wfile.write(rb)
        except urllib.error.HTTPError as e:
            rb = e.read()
            self.send_response(e.code)
            self.send_header('Content-Type', 'application/json')
            self.send_header('Access-Control-Allow-Origin', '*')
            self.end_headers()
            self.wfile.write(rb)
        except Exception as e:
            self.send_response(500)
            self.send_header('Content-Type', 'application/json')
            self.send_header('Access-Control-Allow-Origin', '*')
            self.end_headers()
            self.wfile.write(json.dumps({'error': str(e)}).encode())

    def log_message(self, format, *args):
        print(f"[{self.log_date_time_string()}] {format % args}")


if __name__ == '__main__':
    os.chdir(os.path.dirname(os.path.abspath(__file__)))
    port = 5173
    server_address = ('0.0.0.0', port)
    httpd = HTTPServer(server_address, MyHTTPRequestHandler)
    print(f"Serving on http://0.0.0.0:{port}")
    print(f"Open http://localhost:{port}/app.html in your browser")
    print(f"Admin API: http://localhost:{port}/admin/services")
    httpd.serve_forever()
