#!/usr/bin/env python3
"""Write backlog/backlog-data.js, the entries of the backlogs for the Backlog page of the dashboard.

watch-view.py runs it each time a backlog changes.
"""

import glob
import json
import os
import re

BACKLOG_DIRECTORY = os.path.dirname(os.path.abspath(__file__))
DATA_PATH = os.path.join(BACKLOG_DIRECTORY, "backlog-data.js")
HEADING_PATTERN = re.compile(r"^## ([UA]-\d+) — (.*)$")
FIELD_PATTERN = re.compile(r"^- \*\*([A-Za-z ]+):\*\* ?(.*)$")
SOURCE_LABELS = {
	"user-backlog.md": "Cross-session tasks",
	"agent-findings.md": "Claude tasks",
}


def parse_entries(path, source_label, archived):
	entries = []
	current = None
	with open(path, encoding="utf-8") as file:
		for line in file:
			line = line.rstrip("\n")
			heading = HEADING_PATTERN.match(line)
			if heading:
				current = {"id": heading.group(1), "title": heading.group(2), "source": source_label, "archived": archived}
				entries.append(current)
				continue
			field = FIELD_PATTERN.match(line)
			if current is not None and field:
				current[field.group(1).strip().lower()] = field.group(2).strip()
	return entries


def collect_entries():
	entries = []
	for name, label in SOURCE_LABELS.items():
		entries += parse_entries(os.path.join(BACKLOG_DIRECTORY, name), label, archived=False)
	for path in sorted(glob.glob(os.path.join(BACKLOG_DIRECTORY, "archive", "*.md"))):
		entries += parse_entries(path, "Archive", archived=True)
	return entries


def data_script(entries):
	return "window.backlogEntries = " + json.dumps(entries, ensure_ascii=False) + ";\n"


def write_page():
	entries = collect_entries()
	with open(DATA_PATH, "w", encoding="utf-8") as file:
		file.write(data_script(entries))


def main():
	write_page()
	print("wrote " + DATA_PATH)


if __name__ == "__main__":
	main()
