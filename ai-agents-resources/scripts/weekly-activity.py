#!/usr/bin/env python3
"""Print in Markdown the GitHub pull requests and releases I did during a week, from Monday to Sunday.

The output is meant to be the base of a weekly report. Without argument, the week is the one before the current week.
It needs the GitHub command line (gh) to be logged in.

Usage:
	./weekly-activity.py > report.md
	./weekly-activity.py --date 2026-11-25    (the week containing this day)
"""
import argparse
import json
import subprocess
import sys
from collections import defaultdict
from dataclasses import dataclass
from datetime import date, datetime, time, timedelta

PULL_REQUESTS_QUERY = """
query($searchQuery: String!, $endCursor: String) {
	search(type: ISSUE, query: $searchQuery, first: 100, after: $endCursor) {
		pageInfo { hasNextPage endCursor }
		nodes { ... on PullRequest { title url number createdAt mergedAt closedAt repository { nameWithOwner } } }
	}
}"""

RELEASES_QUERY = """
query($endCursor: String) {
	viewer {
		login
		repositories(first: 100, after: $endCursor, affiliations: [OWNER, COLLABORATOR, ORGANIZATION_MEMBER], ownerAffiliations: [OWNER, COLLABORATOR, ORGANIZATION_MEMBER]) {
			pageInfo { hasNextPage endCursor }
			nodes {
				nameWithOwner
				releases(first: 50, orderBy: {field: CREATED_AT, direction: DESC}) {
					pageInfo { hasNextPage }
					nodes { name tagName url publishedAt author { login } }
				}
			}
		}
	}
}"""


def parse_timestamp(timestamp: str | None) -> datetime | None:
	"""GitHub answers UTC timestamps. Convert them to the local timezone because the limits of the week are local."""
	return datetime.fromisoformat(timestamp).astimezone() if timestamp else None


class Week:
	"""A week from Monday 00:00 to the next Monday 00:00 (excluded), in the local timezone."""

	def __init__(self, day: date) -> None:
		self.monday = day - timedelta(days=day.weekday())
		self.sunday = self.monday + timedelta(days=6)
		self.start = datetime.combine(self.monday, time.min).astimezone()
		self.end = datetime.combine(self.monday + timedelta(days=7), time.min).astimezone()

	def includes(self, moment: datetime | None) -> bool:
		return moment is not None and self.start <= moment < self.end

	def search_range(self) -> str:
		"""The range in the syntax of the GitHub search, whose both limits are included."""
		return f"{self.start.isoformat()}..{(self.end - timedelta(seconds=1)).isoformat()}"


@dataclass(frozen=True)
class PullRequest:
	repository: str
	number: int
	title: str
	url: str
	created_at: datetime
	merged_at: datetime | None
	closed_at: datetime | None

	@classmethod
	def from_node(cls, node: dict) -> "PullRequest":
		return cls(node["repository"]["nameWithOwner"], node["number"], node["title"], node["url"], parse_timestamp(node["createdAt"]), parse_timestamp(node["mergedAt"]), parse_timestamp(node["closedAt"]))

	def sort_key(self) -> int:
		return self.number

	def to_markdown(self) -> str:
		return f"[#{self.number}]({self.url}) {self.title}"


@dataclass(frozen=True)
class Release:
	repository: str
	name: str
	tag: str
	url: str
	published_at: datetime

	def sort_key(self) -> datetime:
		return self.published_at

	def to_markdown(self) -> str:
		title = f" {self.name}" if self.name and self.name != self.tag else ""
		return f"[{self.tag}]({self.url}){title}"


class GitHub:
	"""Query GitHub through the gh command line, to reuse its authentication."""

	def pull_requests_of(self, week: Week) -> list[PullRequest]:
		"""My pull requests opened, merged or closed during the week."""
		pull_requests = set()
		for event in ("created", "closed"):
			for page in self._query(PULL_REQUESTS_QUERY, searchQuery=f"type:pr author:@me {event}:{week.search_range()}"):
				pull_requests.update(PullRequest.from_node(node) for node in page["search"]["nodes"])
		return list(pull_requests)

	def releases_of(self, week: Week) -> list[Release]:
		"""The releases I published during the week.

		GitHub cannot search releases by author and its activity feed is limited to the last 300 events, which can be less than a week. So we look at every repository I have access to.
		"""
		releases = []
		for page in self._query(RELEASES_QUERY):
			login = page["viewer"]["login"]
			for repository in page["viewer"]["repositories"]["nodes"]:
				releases.extend(self._releases_in(repository, login, week))
		return releases

	def _releases_in(self, repository: dict, login: str, week: Week) -> list[Release]:
		name = repository["nameWithOwner"]
		# Drafts have no publication date
		nodes = [node for node in repository["releases"]["nodes"] if node["publishedAt"]]
		if repository["releases"]["pageInfo"]["hasNextPage"] and all(parse_timestamp(node["publishedAt"]) >= week.start for node in nodes):
			print(f"Warning: {name} has too many recent releases, some releases of the week might be missing.", file=sys.stderr)
		return [
			Release(name, node["name"], node["tagName"], node["url"], parse_timestamp(node["publishedAt"]))
			for node in nodes
			if node["author"] and node["author"]["login"] == login and week.includes(parse_timestamp(node["publishedAt"]))
		]

	def _query(self, query: str, **variables: str) -> list[dict]:
		"""Answer the data of every page of results."""
		command = ["gh", "api", "graphql", "--paginate", "--slurp", "-f", f"query={query}"]
		for name, value in variables.items():
			command += ["-f", f"{name}={value}"]
		result = subprocess.run(command, stdout=subprocess.PIPE, text=True)
		if result.returncode != 0:
			sys.exit("The GitHub query failed. Check your connection and `gh auth status`.")
		return [page["data"] for page in json.loads(result.stdout)]


class WeeklyActivity:
	"""Sort the activity of a week by kind and repository, and print it in Markdown."""

	def __init__(self, week: Week, pull_requests: list[PullRequest], releases: list[Release]) -> None:
		self.week = week
		self.releases = releases
		self.merged = [pull_request for pull_request in pull_requests if week.includes(pull_request.merged_at)]
		self.abandoned = [pull_request for pull_request in pull_requests if pull_request.merged_at is None and week.includes(pull_request.closed_at)]
		# The state is the one at the end of the week: a pull request merged since then will be in the merged ones of the next report
		self.in_progress = [pull_request for pull_request in pull_requests if pull_request not in self.merged and pull_request not in self.abandoned]

	def to_markdown(self) -> str:
		sections = [
			f"# Week from {self.week.monday} to {self.week.sunday}",
			self._section("Releases", self.releases),
			self._section("Pull requests merged", self.merged),
			self._section("Pull requests opened and still open at the end of the week", self.in_progress),
			self._section("Pull requests closed without merge", self.abandoned),
		]
		return "\n\n".join(section for section in sections if section)

	def _section(self, title: str, items: list[PullRequest] | list[Release]) -> str:
		if not items:
			return ""
		items_by_repository = defaultdict(list)
		for item in items:
			items_by_repository[item.repository].append(item)
		lines = [f"## {title} ({len(items)})"]
		for repository in sorted(items_by_repository, key=str.lower):
			lines += ["", f"### {repository}", ""]
			lines += [f"- {item.to_markdown()}" for item in sorted(items_by_repository[repository], key=lambda item: item.sort_key())]
		return "\n".join(lines)


def main() -> None:
	parser = argparse.ArgumentParser(description="Print in Markdown the GitHub pull requests and releases I did during a week.")
	parser.add_argument("--date", type=date.fromisoformat, default=date.today() - timedelta(days=7), help="a day (YYYY-MM-DD) of the week to report, by default the previous week")
	week = Week(parser.parse_args().date)
	github = GitHub()
	print("Looking for the pull requests and releases, this takes around 40 seconds...", file=sys.stderr)
	print(WeeklyActivity(week, github.pull_requests_of(week), github.releases_of(week)).to_markdown())


if __name__ == "__main__":
	main()
