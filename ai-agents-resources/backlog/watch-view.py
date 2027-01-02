#!/usr/bin/env python3
"""Keep the pages of the dashboard up to date: the backlogs and the open pull requests.

Runs in the background (launch agent com.cyril.backlog-view). It does five things:
- it writes backlog-data.js again when a backlog file changes;
- it reads the open pull requests from GitHub every PULL_REQUESTS_SECONDS;
- it serves the dashboard at http://127.0.0.1:8765/, on this machine only;
- it answers POST requests at the same address, so the pages can change a task or refresh the pull requests;
- it runs the relay that lets the dashboard embed the agent monitor (dashboard/agent-monitor-relay.py).
POST requests are accepted from the dashboard, from a page opened from disk (Origin "null") and from a command line without an Origin.
A web page on the internet can hide its origin and send "null" too: see A-381.
"""

import datetime
import importlib.util
import json
import os
import re
import subprocess
import sys
import threading
import time
import urllib.parse
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

POLL_SECONDS = 2
PULL_REQUESTS_SECONDS = 300
HOST = "127.0.0.1"
PORT = 8765
RELAY_PORT = 8766
DASHBOARD_ADDRESS = f"http://{HOST}:{PORT}"
ALLOWED_STATUSES = ("open", "in-progress", "waiting-review", "done", "wontfix")
CLOSED_STATUSES = ("done", "wontfix")
IDENTIFIER_PATTERN = re.compile(r"^[UA]-\d+$")
SOURCE_FILES = ["user-backlog.md", "agent-findings.md"]
BACKLOG_DIRECTORY = os.path.dirname(os.path.abspath(__file__))
GENERATOR_PATH = os.path.join(BACKLOG_DIRECTORY, "build-view.py")
ARCHIVE_SCRIPT_PATH = os.path.join(BACKLOG_DIRECTORY, "archive-resolved.py")
RESOURCES_DIRECTORY = os.path.dirname(BACKLOG_DIRECTORY)
PULL_REQUESTS_SCRIPT_PATH = os.path.join(RESOURCES_DIRECTORY, "dashboard", "fetch-pull-requests.py")
RELAY_SCRIPT_PATH = os.path.join(RESOURCES_DIRECTORY, "dashboard", "agent-monitor-relay.py")
HOME_PAGE = "/dashboard/index.html"
# Only the files of the pages are served: not the scripts, nor the backlogs themselves.
SERVED_PATH_PATTERN = re.compile(r"^/(dashboard|backlog)/([a-z-]+\.(html|css|js))$")
CONTENT_TYPES = {"html": "text/html", "css": "text/css", "js": "text/javascript"}
write_lock = threading.Lock()
pull_requests_lock = threading.Lock()


def load_script(name, path):
	"""The names of the scripts have dashes, so a normal import cannot load them."""
	specification = importlib.util.spec_from_file_location(name, path)
	module = importlib.util.module_from_spec(specification)
	specification.loader.exec_module(module)
	return module


def load_generator():
	return load_script("build_view", GENERATOR_PATH)


def watched_files(generator):
	files = [os.path.join(BACKLOG_DIRECTORY, name) for name in generator.SOURCE_LABELS]
	archive_directory = os.path.join(BACKLOG_DIRECTORY, "archive")
	files += [os.path.join(archive_directory, name) for name in sorted(os.listdir(archive_directory))]
	return files


def signature(paths):
	return tuple((path, os.path.getmtime(path) if os.path.exists(path) else 0) for path in paths)


def set_field(lines, field, value):
	prefix = "- **" + field + ":**"
	for index, line in enumerate(lines):
		if line.startswith(prefix):
			lines[index] = prefix + " " + value
			return
	lines.insert(len(lines), prefix + " " + value)


def mark_in_file(path, identifier, status, today):
	with open(path, encoding="utf-8") as file:
		lines = file.read().split("\n")
	heading = "## " + identifier + " "
	start = next((index for index, line in enumerate(lines) if line.startswith(heading)), None)
	if start is None:
		return False
	end = start + 1
	while end < len(lines) and lines[end].startswith("- **"):
		end += 1
	fields = lines[start + 1:end]
	set_field(fields, "Status", status)
	if status in CLOSED_STATUSES:
		set_field(fields, "Resolved", today)
	else:
		fields[:] = [line for line in fields if not line.startswith("- **Resolved:**")]
	lines[start + 1:end] = fields
	with open(path, "w", encoding="utf-8") as file:
		file.write("\n".join(lines))
	return True


def mark_status(identifier, status):
	today = datetime.date.today().isoformat()
	with write_lock:
		for name in SOURCE_FILES:
			if mark_in_file(os.path.join(BACKLOG_DIRECTORY, name), identifier, status, today):
				subprocess.run([sys.executable, ARCHIVE_SCRIPT_PATH], cwd=BACKLOG_DIRECTORY, check=True, capture_output=True)
				load_generator().write_page()
				return True
	return False


TODAY_TAG = "today"


def set_tag_in_file(path, identifier, tag, enabled):
	with open(path, encoding="utf-8") as file:
		lines = file.read().split("\n")
	heading = "## " + identifier + " "
	start = next((index for index, line in enumerate(lines) if line.startswith(heading)), None)
	if start is None:
		return False
	end = start + 1
	while end < len(lines) and lines[end].startswith("- **"):
		end += 1
	fields = lines[start + 1:end]
	prefix = "- **Tags:**"
	position = next((index for index, line in enumerate(fields) if line.startswith(prefix)), None)
	tags = []
	if position is not None:
		tags = [part.strip() for part in fields[position][len(prefix):].split(",") if part.strip()]
	if enabled and tag not in tags:
		tags.append(tag)
	if not enabled:
		tags = [existing for existing in tags if existing != tag]
	if position is not None:
		del fields[position]
	if tags:
		fields.append(prefix + " " + ", ".join(tags))
	lines[start + 1:end] = fields
	with open(path, "w", encoding="utf-8") as file:
		file.write("\n".join(lines))
	return True


def set_today(identifier, enabled):
	with write_lock:
		for name in SOURCE_FILES:
			if set_tag_in_file(os.path.join(BACKLOG_DIRECTORY, name), identifier, TODAY_TAG, enabled):
				load_generator().write_page()
				return True
	return False


HEADING_ID_PATTERN = re.compile(r"^## U-(\d+) ", re.M)
ID_MENTION_PATTERN = re.compile(r"\bU-(\d+)\b")


def backlog_paths():
	paths = [os.path.join(BACKLOG_DIRECTORY, name) for name in SOURCE_FILES]
	archive_directory = os.path.join(BACKLOG_DIRECTORY, "archive")
	paths += [os.path.join(archive_directory, name) for name in sorted(os.listdir(archive_directory)) if name.endswith(".md")]
	return paths


def entry_span(lines, identifier):
	start = next((index for index, line in enumerate(lines) if line.startswith("## " + identifier + " ")), None)
	if start is None:
		return None
	end = start + 1
	while end < len(lines) and lines[end].startswith("- **"):
		end += 1
	return start, end


def parent_in(texts, identifier):
	for text in texts.values():
		lines = text.split("\n")
		span = entry_span(lines, identifier)
		if span is None:
			continue
		for line in lines[span[0] + 1:span[1]]:
			if line.startswith("- **Parent:**"):
				return line[len("- **Parent:**"):].strip()
		return None
	return None


def set_parent_in(texts, identifier, parent):
	for path, text in texts.items():
		lines = text.split("\n")
		span = entry_span(lines, identifier)
		if span is None:
			continue
		start, end = span
		fields = [line for line in lines[start + 1:end] if not line.startswith("- **Parent:**")]
		if parent:
			line = "- **Parent:** " + parent
			guessed = next((index for index, field in enumerate(fields) if field.startswith("- **Guessed:**")), None)
			if guessed is None:
				fields.append(line)
			else:
				fields.insert(guessed, line)
		lines[start + 1:end] = fields
		texts[path] = "\n".join(lines)
		return


def is_under(texts, candidate, ancestor):
	"""True when candidate is ancestor itself or sits below it in the Parent chain."""
	seen = set()
	while candidate and candidate not in seen:
		if candidate == ancestor:
			return True
		seen.add(candidate)
		candidate = parent_in(texts, candidate)
	return False


def move_entry(identifier, target, position):
	"""Move a user task before or after another one, or inside it as a subtask.

	before and after keep the task in the target's group: its Parent becomes the target's Parent,
	so dropping on the edge of a top-level task takes the task out of its meta task. The IDs are
	shifted for before and after so the numbers stay in order; inside keeps the ID.
	Every mention of a renumbered ID is rewritten in the same pass, so references stay right.
	"""
	with write_lock:
		paths = backlog_paths()
		texts = {}
		for path in paths:
			with open(path, encoding="utf-8") as file:
				texts[path] = file.read()
		numbers = sorted({int(number) for text in texts.values() for number in HEADING_ID_PATTERN.findall(text)})
		source = int(identifier[2:])
		target_number = int(target[2:])
		if source not in numbers or target_number not in numbers or source == target_number:
			return None
		if position == "inside":
			new_parent = target
		else:
			new_parent = parent_in(texts, target)
		if new_parent and is_under(texts, new_parent, identifier):
			raise ValueError("a task cannot be its own subtask")
		renumbered = {}
		if position in ("before", "after"):
			order = [number for number in numbers if number != source]
			index = order.index(target_number) + (0 if position == "before" else 1)
			order.insert(index, source)
			new_number = {old: new for old, new in zip(order, numbers) if old != new}
			renumbered = {"U-%03d" % old: "U-%03d" % new for old, new in new_number.items()}
		else:
			new_number = {}
		if parent_in(texts, identifier) != (new_parent or None):
			set_parent_in(texts, identifier, new_parent)

		def renumber(match):
			number = int(match.group(1))
			return "U-%03d" % new_number[number] if number in new_number else match.group(0)

		changed_files = 0
		for path in paths:
			original = open(path, encoding="utf-8").read()
			updated = ID_MENTION_PATTERN.sub(renumber, texts[path])
			if updated != original:
				temporary = path + ".tmp"
				with open(temporary, "w", encoding="utf-8") as file:
					file.write(updated)
				os.replace(temporary, path)
				changed_files += 1
		load_generator().write_page()
		return {"files": changed_files, "renumbered": renumbered}


def refresh_pull_requests():
	"""Load the script each time, so a change of its rules needs no restart. Answer the error, or None."""
	with pull_requests_lock:
		try:
			return load_script("fetch_pull_requests", PULL_REQUESTS_SCRIPT_PATH).PullRequestFetcher().refresh()
		except Exception as error:
			return "fetch-pull-requests.py failed: " + str(error)


class StatusHandler(BaseHTTPRequestHandler):
	generator = None

	def origin_is_allowed(self):
		origin = self.headers.get("Origin")
		return origin in (None, "null", DASHBOARD_ADDRESS)

	def do_GET(self):
		# A web site can make its own name lead to this machine. Its name is then in Host.
		if self.headers.get("Host") != f"{HOST}:{PORT}":
			self.send_error(403, "Not this address")
			return
		path = urllib.parse.urlsplit(self.path).path
		if path == "/":
			self.send_response(302)
			self.send_header("Location", HOME_PAGE)
			self.end_headers()
			return
		match = SERVED_PATH_PATTERN.match(path)
		if match is None:
			self.send_error(404)
			return
		self.send_file(os.path.join(RESOURCES_DIRECTORY, match.group(1), match.group(2)), CONTENT_TYPES[match.group(3)])

	def send_file(self, path, content_type):
		"""The headers keep other web sites from embedding the pages and from running the data scripts to read them."""
		try:
			with open(path, "rb") as file:
				payload = file.read()
		except FileNotFoundError:
			self.send_error(404)
			return
		self.send_response(200)
		self.send_header("Content-Type", content_type + "; charset=utf-8")
		self.send_header("Content-Length", str(len(payload)))
		self.send_header("Cache-Control", "no-store")
		self.send_header("Content-Security-Policy", "frame-ancestors 'self'")
		self.send_header("Cross-Origin-Resource-Policy", "same-origin")
		self.send_header("X-Content-Type-Options", "nosniff")
		self.end_headers()
		self.wfile.write(payload)

	def send_json(self, code, body, origin):
		payload = json.dumps(body).encode("utf-8")
		self.send_response(code)
		if origin is not None:
			self.send_header("Access-Control-Allow-Origin", origin)
		self.send_header("Content-Type", "application/json; charset=utf-8")
		self.send_header("Content-Length", str(len(payload)))
		self.end_headers()
		self.wfile.write(payload)

	def do_OPTIONS(self):
		if not self.origin_is_allowed():
			self.send_json(403, {"error": "origin not allowed"}, None)
			return
		origin = self.headers.get("Origin")
		self.send_response(204)
		if origin is not None:
			self.send_header("Access-Control-Allow-Origin", origin)
			self.send_header("Access-Control-Allow-Methods", "POST, OPTIONS")
			self.send_header("Access-Control-Allow-Headers", "Content-Type")
		self.end_headers()

	def handle_move(self, request, origin):
		identifier = request.get("id", "")
		target = request.get("target", "")
		position = request.get("position", "")
		if not re.match(r"^U-\d+$", identifier) or not re.match(r"^U-\d+$", target):
			self.send_json(400, {"error": "need two user task ids like U-012"}, origin)
			return
		if position not in ("before", "after", "inside"):
			self.send_json(400, {"error": "position must be before, after or inside"}, origin)
			return
		try:
			result = move_entry(identifier, target, position)
		except ValueError as error:
			self.send_json(400, {"error": str(error)}, origin)
			return
		if result is None:
			self.send_json(404, {"error": "both tasks must exist and be different"}, origin)
			return
		self.send_json(200, {"ok": True, "id": identifier, "target": target, "position": position, **result}, origin)

	def do_POST(self):
		origin = self.headers.get("Origin")
		if not self.origin_is_allowed():
			self.send_json(403, {"error": "origin not allowed"}, None)
			return
		if self.path == "/pull-requests/refresh":
			error = refresh_pull_requests()
			self.send_json(502 if error else 200, {"error": error} if error else {"ok": True}, origin)
			return
		if self.path not in ("/status", "/today", "/move"):
			self.send_json(404, {"error": "unknown path"}, origin)
			return
		try:
			request = json.loads(self.rfile.read(int(self.headers.get("Content-Length", "0"))) or "{}")
		except ValueError:
			self.send_json(400, {"error": "body is not JSON"}, origin)
			return
		if self.path == "/move":
			self.handle_move(request, origin)
			return
		identifier = request.get("id", "")
		if not IDENTIFIER_PATTERN.match(identifier):
			self.send_json(400, {"error": "need an id like U-012"}, origin)
			return
		if self.path == "/status":
			status = request.get("status", "")
			if status not in ALLOWED_STATUSES:
				self.send_json(400, {"error": "need a status open, in-progress, waiting-review, done or wontfix"}, origin)
				return
			found = mark_status(identifier, status)
			body = {"ok": True, "id": identifier, "status": status}
		else:
			enabled = request.get("today")
			if not isinstance(enabled, bool):
				self.send_json(400, {"error": "need today true or false"}, origin)
				return
			found = set_today(identifier, enabled)
			body = {"ok": True, "id": identifier, "today": enabled}
		if found:
			self.send_json(200, body, origin)
		else:
			self.send_json(404, {"error": identifier + " not found"}, origin)

	def log_message(self, format_string, *arguments):
		return


def serve_status(generator):
	StatusHandler.generator = generator
	server = ThreadingHTTPServer((HOST, PORT), StatusHandler)
	server.serve_forever()


def serve_agent_monitor():
	load_script("agent_monitor_relay", RELAY_SCRIPT_PATH).AgentMonitorRelay(RELAY_PORT, DASHBOARD_ADDRESS).serve_forever()


def watch_pull_requests():
	while True:
		error = refresh_pull_requests()
		if error:
			print("pull requests not read at " + time.strftime("%H:%M:%S") + ": " + error, flush=True)
		time.sleep(PULL_REQUESTS_SECONDS)


def main():
	generator = load_generator()
	threading.Thread(target=watch_pull_requests, daemon=True).start()
	threading.Thread(target=serve_status, args=(generator,), daemon=True).start()
	threading.Thread(target=serve_agent_monitor, daemon=True).start()
	previous = None
	while True:
		current = signature(watched_files(generator))
		if current != previous:
			with write_lock:
				load_generator().write_page()
			previous = current
			print("rebuilt backlog-data.js at " + time.strftime("%H:%M:%S"), flush=True)
		time.sleep(POLL_SECONDS)


if __name__ == "__main__":
	main()
