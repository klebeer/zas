"""Probe CSS filtering in installed Safari using only a loopback fixture."""
from http.server import HTTPServer, BaseHTTPRequestHandler
from secrets import token_hex
import subprocess, time
token = "/" + token_hex(16)
class Probe(BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass
    def do_GET(self):
        if self.path == token:
            body = b"""<!doctype html><meta charset=utf-8><title>Prueba local de Zas</title>
            <h1>Prueba local de Safari</h1><div class="ad-banner">Anuncio de prueba</div>
            <p id="status">Comprobando...</p><script>
            setTimeout(() => {
              const hidden = document.querySelector('.ad-banner').offsetHeight === 0;
              const ok = hidden && document.querySelector('h1').offsetHeight > 0;
              document.getElementById('status').textContent = ok ? 'Filtro aplicado' : 'Filtro no aplicado';
              fetch(location.pathname + (ok ? '/ok' : '/visible'));
            }, 1000);</script>"""
            self.send_response(200)
            self.send_header('Content-Type','text/html; charset=utf-8')
            self.send_header('Cache-Control','no-store')
            self.send_header('Content-Security-Policy',"default-src 'none'; script-src 'unsafe-inline'; connect-src 'self'")
            self.end_headers()
            self.wfile.write(body)
        elif self.path in (token + '/visible', token + '/ok'):
            self.server.result = self.path.endswith('/ok')
            self.send_response(204)
            self.end_headers()
        else:
            self.send_error(404)
with HTTPServer(('127.0.0.1',0), Probe) as server:
    server.result = None
    server.timeout = 1
    subprocess.run(['open','-a','Safari',f'http://127.0.0.1:{server.server_port}{token}'],check=True)
    end = time.monotonic()+20
    while server.result is None and time.monotonic()<end:
        server.handle_request()
    print("Safari local:", {None:"sin respuesta", True:"filtro aplicado", False:"anuncio visible"}[server.result])
    raise SystemExit(0 if server.result else 1)
