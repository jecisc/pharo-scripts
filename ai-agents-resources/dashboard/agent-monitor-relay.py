"""Pass the page of pharo-agent-monitor on, so that the dashboard can embed it.

The monitor forbids every page to embed it. The relay keeps this protection, but makes one exception: the address of the dashboard.
Everything else the monitor sends is passed on unchanged, its stream of live events included.
The watcher of the backlogs (backlog/watch-view.py) runs it in a thread.
"""

import http.client
import re
import socket
import threading
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

HOST = "127.0.0.1"
MONITOR_PORT = 4350
ANSWER_TIMEOUT_SECONDS = 10
READ_SIZE = 65536
# They describe one connection, or are written by the relay itself.
CONNECTION_HEADERS = ("connection", "keep-alive", "transfer-encoding", "date", "server")
MONITOR_MISSING_PAGE = """<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta http-equiv="refresh" content="10">
<meta name="color-scheme" content="light dark">
<title>Agent monitor</title>
</head>
<body>
<p>The agent monitor does not answer on port %d. Start pharo-agent-monitor: this page tries again every 10 seconds.</p>
</body>
</html>
"""


class RelayHandler(BaseHTTPRequestHandler):
	"""Answers one request of the page with what the monitor answers."""

	def do_GET(self) -> None:
		if self.headers.get("Host") != f"{HOST}:{self.server.server_port}":
			self.send_error(403, "Not this address")
			return
		monitor = http.client.HTTPConnection(HOST, self.server.monitor_port, timeout=ANSWER_TIMEOUT_SECONDS)
		try:
			monitor.connect()
			monitor_socket = monitor.sock
			monitor.request("GET", self.path, headers={"Connection": "close"})
			answer = monitor.getresponse()
		except (OSError, http.client.HTTPException):
			monitor.close()
			self.send_monitor_missing()
			return
		with answer:
			# The stream of events is silent as long as nothing changes.
			monitor_socket.settimeout(None)
			self.pass_on(answer, monitor_socket)

	def send_monitor_missing(self) -> None:
		payload = (MONITOR_MISSING_PAGE % self.server.monitor_port).encode("utf-8")
		self.send_response(502)
		self.send_header("Content-Type", "text/html; charset=utf-8")
		self.send_header("Content-Security-Policy", "default-src 'none'; " + self.allowed_ancestors())
		self.send_header("Content-Length", str(len(payload)))
		self.end_headers()
		self.wfile.write(payload)

	def pass_on(self, answer: http.client.HTTPResponse, monitor_socket: socket.socket) -> None:
		departure = threading.Thread(target=self.stop_when_page_leaves, args=(monitor_socket,), daemon=True)
		departure.start()
		try:
			self.send_response(answer.status)
			for name, value in answer.getheaders():
				if name.lower() == "content-security-policy":
					value = re.sub(r"frame-ancestors [^;]*", self.allowed_ancestors(), value)
				if name.lower() not in CONNECTION_HEADERS:
					self.send_header(name, value)
			self.end_headers()
			while chunk := answer.read1(READ_SIZE):
				self.wfile.write(chunk)
		except (OSError, http.client.HTTPException):
			pass  # The page or the monitor left in the middle of an answer. The page connects again by itself.
		finally:
			self.shut_down(self.connection)
			departure.join()

	def stop_when_page_leaves(self, monitor_socket: socket.socket) -> None:
		"""Without this, the stream of a closed page would stay open, and the monitor would keep working for it, until its next event."""
		try:
			while self.connection.recv(READ_SIZE):
				pass
		except OSError:
			pass
		self.shut_down(monitor_socket)

	def shut_down(self, connected_socket: socket.socket) -> None:
		try:
			connected_socket.shutdown(socket.SHUT_RDWR)
		except OSError:
			pass  # The other side was faster.

	def allowed_ancestors(self) -> str:
		return "frame-ancestors " + self.server.dashboard_address

	def log_message(self, format_string: str, *arguments) -> None:
		return


class AgentMonitorRelay(ThreadingHTTPServer):
	"""Listens on this machine only. dashboard_address is the only address allowed to embed the monitor."""

	daemon_threads = True

	def __init__(self, port: int, dashboard_address: str, monitor_port: int = MONITOR_PORT) -> None:
		super().__init__((HOST, port), RelayHandler)
		self.dashboard_address = dashboard_address
		self.monitor_port = monitor_port
