#!/usr/bin/env python3
"""Write dashboard/pull-requests-data.js: the open pull requests of the user with what each one needs, and the approved ones of Pharo and its external projects.

The data comes from GitHub through the `gh` command, which must be logged in.
backlog/watch-view.py runs this regularly. Run it by hand to refresh the data at once.
"""

import datetime
import json
import os
import shutil
import subprocess
from concurrent.futures import ThreadPoolExecutor
from typing import Any

DASHBOARD_DIRECTORY = os.path.dirname(os.path.abspath(__file__))
DATA_PATH = os.path.join(DASHBOARD_DIRECTORY, "pull-requests-data.js")
DATA_PREFIX = "window.pullRequestData = "
# The projects of the page of approved pull requests. Add a line to follow another one.
# The external projects are those that the class side of BaselineOfPharo declares with the pragma <externalProject>.
APPROVED_PROJECTS = [
	"pharo-project/pharo",
	"pharo-graphics/Roassal",
	"pharo-graphics/Toplo",
	"pharo-spec/NewTools",
	"pharo-spec/NewTools-DocumentBrowser",
	"pharo-spec/ScriptableDebugger",
	"pharo-spec/Spec",
	"pharo-vcs/iceberg",
	"pillar-markup/Microdown",
]
PARALLEL_READS = 4
# A launch agent does not get the PATH of the shell, so the usual places of gh are added.
COMMAND_PATH = os.pathsep.join([os.environ.get("PATH", ""), "/opt/homebrew/bin", "/usr/local/bin"])
COMMAND_TIMEOUT_SECONDS = 90
SILENT_DAYS = 30
FAILED_CHECK_RESULTS = ("FAILURE", "ERROR", "TIMED_OUT", "CANCELLED", "ACTION_REQUIRED", "STARTUP_FAILURE")
PASSED_CHECK_RESULTS = ("SUCCESS", "NEUTRAL", "SKIPPED")
MERGE_PERMISSIONS = ("ADMIN", "MAINTAIN", "WRITE")
# GitHub declares these accounts as normal users although they are bots.
BOT_LOGINS = ("coveralls",)
QUERY = """
query($cursor: String) {
	viewer {
		login
		pullRequests(states: OPEN, first: 25, after: $cursor, orderBy: {field: UPDATED_AT, direction: DESC}) {
			pageInfo { hasNextPage endCursor }
			nodes {
				number title url isDraft createdAt updatedAt mergeable mergeStateStatus reviewDecision
				repository { nameWithOwner viewerPermission }
				reviewRequests(first: 10) { nodes { requestedReviewer { ... on User { login } ... on Team { name } } } }
				latestReviews(first: 20) { nodes { state submittedAt bodyText url author { __typename login } } }
				reviews(last: 50, states: [APPROVED, CHANGES_REQUESTED, DISMISSED]) { nodes { state submittedAt url author { __typename login } } }
				reviewThreads(first: 50) { nodes { isResolved comments(last: 1) { nodes { createdAt url author { __typename login } } } } }
				comments(last: 20) { nodes { createdAt url author { __typename login } } }
				recentCommits: commits(last: 20) { nodes { commit { committedDate parents { totalCount } } } }
				commits(last: 1) { nodes { commit { committedDate statusCheckRollup { contexts(first: 100) { nodes {
					... on CheckRun { name status conclusion detailsUrl }
					... on StatusContext { context state targetUrl }
				} } } } } }
			}
		}
	}
}
"""

# The search of GitHub is not used: its status and review filters miss pull requests in several of these projects.
# latestOpinionatedReviews is not used either: it leaves out the reviews of the people who cannot write in the repository.
# mergeStateStatus is not asked either, GitHub fails to compute it for so many pull requests.
PROJECT_QUERY = """
query($owner: String!, $name: String!, $cursor: String) {
	repository(owner: $owner, name: $name) {
		pullRequests(states: OPEN, first: 100, after: $cursor, orderBy: {field: UPDATED_AT, direction: DESC}) {
			pageInfo { hasNextPage endCursor }
			nodes {
				number title url isDraft updatedAt createdAt mergeable reviewDecision
				author { login }
				repository { nameWithOwner }
				reviews(last: 50, states: [APPROVED, CHANGES_REQUESTED, DISMISSED]) { nodes { state url author { login } } }
				commits(last: 1) { nodes { commit { statusCheckRollup { state } } } }
			}
		}
	}
}
"""


def count_label(count: int, noun: str) -> str:
	return f"{count} {noun}" + ("" if count == 1 else "s")


class PullRequest:
	"""One open pull request, as GitHub describes it, with the rules that decide whose turn it is.

	A commit answers the comments and reviews written before it: the user does not have to comment to announce it.
	`todo` lists what the user has to do, `waiting` what others or the CI have to do. Each item is a dictionary with a text and an optional url.
	"""

	def __init__(self, node: dict[str, Any], viewer: str) -> None:
		self.node = node
		self.viewer = viewer
		self.todo: list[dict[str, str | None]] = []
		self.waiting: list[dict[str, str | None]] = []
		self.find_next_steps()

	def add_todo(self, text: str, url: str | None = None) -> None:
		self.todo.append({"text": text, "url": url})

	def add_waiting(self, text: str, url: str | None = None) -> None:
		self.waiting.append({"text": text, "url": url})

	def login_of(self, contribution: dict[str, Any]) -> str:
		"""GitHub answers no author when the account was deleted."""
		return (contribution["author"] or {}).get("login", "ghost")

	def is_from_reviewer(self, contribution: dict[str, Any]) -> bool:
		login = self.login_of(contribution)
		is_bot = (contribution["author"] or {}).get("__typename") == "Bot" or login in BOT_LOGINS or login.endswith("-bot")
		return login != self.viewer and not is_bot

	@property
	def last_commit(self) -> dict[str, Any]:
		return self.node["commits"]["nodes"][0]["commit"]

	@property
	def checks(self) -> list[dict[str, str | None]]:
		rollup = self.last_commit["statusCheckRollup"]
		return [self.check_from(context) for context in rollup["contexts"]["nodes"]] if rollup else []

	def check_from(self, context: dict[str, Any]) -> dict[str, str | None]:
		result = context.get("conclusion") or context.get("state")
		state = "failed" if result in FAILED_CHECK_RESULTS else "passed" if result in PASSED_CHECK_RESULTS else "running"
		return {"name": context.get("name") or context.get("context"), "state": state, "url": context.get("detailsUrl") or context.get("targetUrl")}

	def checks_in(self, state: str) -> list[dict[str, str | None]]:
		return [check for check in self.checks if check["state"] == state]

	@property
	def reviews(self) -> list[dict[str, Any]]:
		"""The last review of each person other than the user. A comment is also a review for GitHub, but it does not replace the approval or the change request that the same person gave before."""
		last_reviews = {self.login_of(review): review for review in self.node["latestReviews"]["nodes"] + self.node["reviews"]["nodes"]}
		return [review for review in last_reviews.values() if self.is_from_reviewer(review)]

	def reviewers_in(self, state: str) -> list[str]:
		return [self.login_of(review) for review in self.reviews if review["state"] == state]

	@property
	def requested_reviewers(self) -> list[str]:
		reviewers = [request["requestedReviewer"] or {} for request in self.node["reviewRequests"]["nodes"]]
		return [reviewer.get("login") or reviewer.get("name") or "someone" for reviewer in reviewers]

	@property
	def open_thread_comments(self) -> list[dict[str, Any]]:
		"""The last comment of each unresolved review thread."""
		threads = self.node["reviewThreads"]["nodes"]
		return [thread["comments"]["nodes"][0] for thread in threads if not thread["isResolved"] and thread["comments"]["nodes"]]

	@property
	def last_change_date(self) -> str:
		"""The date of the last commit that is not a merge, since updating the branch answers nobody. ISO dates of GitHub are all in UTC, so they compare as strings."""
		commits = [node["commit"] for node in self.node["recentCommits"]["nodes"]]
		return max((commit["committedDate"] for commit in commits if commit["parents"]["totalCount"] < 2), default="")

	@property
	def threads_to_answer(self) -> list[dict[str, Any]]:
		return [comment for comment in self.open_thread_comments if self.is_from_reviewer(comment) and comment["createdAt"] > self.last_change_date]

	@property
	def change_requests(self) -> list[dict[str, Any]]:
		return [review for review in self.reviews if review["state"] == "CHANGES_REQUESTED" and self.login_of(review) not in self.requested_reviewers]

	@property
	def change_requests_to_address(self) -> list[dict[str, Any]]:
		return [review for review in self.change_requests if review["submittedAt"] > self.last_change_date]

	@property
	def last_activity_of_user(self) -> str:
		dates = [comment["createdAt"] for comment in self.node["comments"]["nodes"] + self.open_thread_comments if self.login_of(comment) == self.viewer]
		return max(dates + [self.last_change_date])

	@property
	def unanswered_messages(self) -> list[dict[str, Any]]:
		"""Comments and review texts written after the last comment or commit of the user. An approval asks for no answer."""
		messages = [(comment["createdAt"], comment) for comment in self.node["comments"]["nodes"]]
		messages += [(review["submittedAt"], review) for review in self.node["latestReviews"]["nodes"] if review["state"] == "COMMENTED" and review["bodyText"]]
		return [message for date, message in messages if self.is_from_reviewer(message) and date > self.last_activity_of_user]

	@property
	def silent_days(self) -> int:
		updated = datetime.datetime.fromisoformat(self.node["updatedAt"].replace("Z", "+00:00"))
		return (datetime.datetime.now(datetime.timezone.utc) - updated).days

	@property
	def can_merge(self) -> bool:
		return self.node["repository"]["viewerPermission"] in MERGE_PERMISSIONS

	@property
	def is_approved(self) -> bool:
		return bool(self.reviewers_in("APPROVED")) and not self.reviewers_in("CHANGES_REQUESTED") and self.node["reviewDecision"] in (None, "APPROVED")

	def find_next_steps(self) -> None:
		self.check_conflicts()
		self.check_ci()
		self.check_discussions()
		self.check_reviews()
		if not self.todo:
			self.check_merge()
		if not self.todo and not self.node["isDraft"] and self.silent_days >= SILENT_DAYS:
			self.add_todo(f"No news for {count_label(self.silent_days, 'day')}: ask again or close it")

	def check_conflicts(self) -> None:
		if self.node["mergeable"] == "CONFLICTING":
			self.add_todo("Resolve the conflicts")
		elif self.node["mergeable"] == "UNKNOWN":
			self.add_waiting("GitHub is still looking for conflicts")

	def check_ci(self) -> None:
		failed = self.checks_in("failed")
		if failed:
			self.add_todo("Look at the " + count_label(len(failed), "failed check"), failed[0]["url"])
		if self.checks_in("running"):
			self.add_waiting("Checks are running")

	def check_reviews(self) -> None:
		requested = self.requested_reviewers
		for review in self.change_requests:
			if review in self.change_requests_to_address:
				self.add_todo("Make the changes " + self.login_of(review) + " requested", review["url"])
			else:
				self.add_waiting("You committed after the review of " + self.login_of(review), review["url"])
		if requested:
			self.add_waiting("Review asked to " + ", ".join(requested))
		elif self.node["reviewDecision"] == "REVIEW_REQUIRED":
			self.add_waiting("Needs the approval of a maintainer")
		elif not self.reviews and not self.todo:
			self.add_waiting("No review yet, and nobody is asked for one")

	def check_discussions(self) -> None:
		to_answer = self.threads_to_answer
		answered = [comment for comment in self.open_thread_comments if comment not in to_answer]
		if to_answer:
			self.add_todo("Answer or resolve " + count_label(len(to_answer), "review thread"), to_answer[0]["url"])
		if answered:
			self.add_waiting("You answered or committed after " + count_label(len(answered), "open review thread"), answered[0]["url"])
		if self.unanswered_messages:
			authors = dict.fromkeys(self.login_of(message) for message in self.unanswered_messages)
			self.add_todo("Read the last message of " + ", ".join(authors), self.unanswered_messages[0]["url"])

	def check_merge(self) -> None:
		if not self.is_approved or self.node["isDraft"] or self.node["mergeable"] != "MERGEABLE" or self.checks_in("running") or self.requested_reviewers:
			return
		if not self.can_merge:
			self.add_waiting("Approved: a maintainer has to merge it")
		elif self.node["mergeStateStatus"] == "BEHIND":
			self.add_todo("Update the branch, then merge it")
		elif self.node["mergeStateStatus"] == "BLOCKED":
			self.add_todo("Approved, but GitHub blocks the merge: see why")
		else:
			self.add_todo("Merge it: approved and nothing blocks it" if self.checks else "Merge it: approved, but no check ran")

	@property
	def group(self) -> str:
		if self.node["isDraft"]:
			return "draft"
		return "todo" if self.todo else "waiting"

	@property
	def needs_answer(self) -> bool:
		return bool(self.change_requests_to_address or self.unanswered_messages or self.threads_to_answer)

	@property
	def status(self) -> str:
		"""The one status that gives its color to the line of the page. The first that applies wins, so what blocks the pull request comes first."""
		if self.node["isDraft"]:
			return "other"
		if self.node["mergeable"] == "CONFLICTING":
			return "conflict"
		if self.checks_in("failed"):
			return "failed"
		if self.needs_answer:
			return "answer"
		if self.checks_in("running"):
			return "running"
		if self.is_approved and self.node["mergeable"] == "MERGEABLE" and self.node["mergeStateStatus"] != "BLOCKED":
			return "ready"
		return "unreviewed" if self.checks and not self.is_approved else "other"

	def as_dictionary(self) -> dict[str, Any]:
		return {
			"number": self.node["number"],
			"title": self.node["title"],
			"url": self.node["url"],
			"repository": self.node["repository"]["nameWithOwner"],
			"createdAt": self.node["createdAt"],
			"updatedAt": self.node["updatedAt"],
			"group": self.group,
			"status": self.status,
			"todo": self.todo,
			"waiting": self.waiting,
			"checks": self.checks,
			"reviews": [{"author": self.login_of(review), "state": review["state"], "url": review["url"]} for review in self.reviews],
		}


class ProjectPullRequest:
	"""One open pull request of a followed project, whoever wrote it."""

	def __init__(self, node: dict[str, Any]) -> None:
		self.node = node

	def login_of(self, contribution: dict[str, Any]) -> str:
		"""GitHub answers no author when the account was deleted."""
		return (contribution["author"] or {}).get("login", "ghost")

	def reviews_in(self, state: str) -> list[dict[str, Any]]:
		"""Only the last approval or change request of each person counts, and a comment written after it changes nothing. GitHub answers the oldest reviews first."""
		last_reviews = {self.login_of(review): review for review in self.node["reviews"]["nodes"]}
		return [review for review in last_reviews.values() if review["state"] == state]

	@property
	def is_approved(self) -> bool:
		return bool(self.reviews_in("APPROVED")) and not self.reviews_in("CHANGES_REQUESTED") and self.node["reviewDecision"] in (None, "APPROVED")

	@property
	def has_green_ci(self) -> bool:
		"""A pull request on which no check ran has no rollup, and is not green."""
		rollup = self.node["commits"]["nodes"][0]["commit"]["statusCheckRollup"]
		return rollup is not None and rollup["state"] == "SUCCESS"

	def as_dictionary(self) -> dict[str, Any]:
		return {
			"number": self.node["number"],
			"title": self.node["title"],
			"url": self.node["url"],
			"repository": self.node["repository"]["nameWithOwner"],
			"author": self.login_of(self.node),
			"createdAt": self.node["createdAt"],
			"updatedAt": self.node["updatedAt"],
			"isDraft": self.node["isDraft"],
			"mergeable": self.node["mergeable"],
			"approvals": [{"author": self.login_of(review), "url": review["url"]} for review in self.reviews_in("APPROVED")],
		}


class PullRequestFetcher:
	"""Reads the open pull requests of the logged in user and the approved ones of the followed projects, and writes the data file of the pages."""

	def read_query(self, query: str, **variables: str | None) -> dict[str, Any]:
		command = shutil.which("gh", path=COMMAND_PATH)
		if command is None:
			raise RuntimeError("the gh command is not installed")
		arguments = [command, "api", "graphql", "-f", "query=" + query]
		for name, value in variables.items():
			if value is not None:
				arguments += ["-f", name + "=" + value]
		result = subprocess.run(arguments, capture_output=True, text=True, timeout=COMMAND_TIMEOUT_SECONDS)
		if result.returncode != 0:
			raise RuntimeError(result.stderr.strip() or "gh failed")
		return json.loads(result.stdout)["data"]

	def read_pull_requests(self) -> list[dict[str, Any]]:
		pull_requests = []
		cursor = None
		while True:
			viewer = self.read_query(QUERY, cursor=cursor)["viewer"]
			page = viewer["pullRequests"]
			pull_requests += [PullRequest(node, viewer["login"]).as_dictionary() for node in page["nodes"]]
			if not page["pageInfo"]["hasNextPage"]:
				return pull_requests
			cursor = page["pageInfo"]["endCursor"]

	def read_approved_of(self, project: str) -> list[dict[str, Any]]:
		"""The pull requests of the project that are approved and have a green CI."""
		owner, name = project.split("/")
		approved = []
		cursor = None
		while True:
			page = self.read_query(PROJECT_QUERY, owner=owner, name=name, cursor=cursor)["repository"]["pullRequests"]
			pull_requests = [ProjectPullRequest(node) for node in page["nodes"]]
			approved += [pull_request.as_dictionary() for pull_request in pull_requests if pull_request.is_approved and pull_request.has_green_ci]
			if not page["pageInfo"]["hasNextPage"]:
				return approved
			cursor = page["pageInfo"]["endCursor"]

	def read_data(self) -> dict[str, Any]:
		with ThreadPoolExecutor(PARALLEL_READS) as executor:
			pull_requests = executor.submit(self.read_pull_requests)
			approved = [pull_request for members in executor.map(self.read_approved_of, APPROVED_PROJECTS) for pull_request in members]
			return {
				"fetchedAt": datetime.datetime.now(datetime.timezone.utc).isoformat(),
				"pullRequests": pull_requests.result(),
				"approvedProjects": APPROVED_PROJECTS,
				"approvedPullRequests": sorted(approved, key=lambda pull_request: pull_request["updatedAt"], reverse=True),
				"error": None,
			}

	def read_previous_data(self) -> dict[str, Any]:
		try:
			with open(DATA_PATH, encoding="utf-8") as file:
				return json.loads(file.read().removeprefix(DATA_PREFIX).rstrip().removesuffix(";"))
		except (OSError, ValueError):
			return {"fetchedAt": None, "pullRequests": []}

	def write_data(self, data: dict[str, Any]) -> None:
		temporary_path = DATA_PATH + ".tmp"
		with open(temporary_path, "w", encoding="utf-8") as file:
			file.write(DATA_PREFIX + json.dumps(data, ensure_ascii=False) + ";\n")
		os.replace(temporary_path, DATA_PATH)

	def refresh(self) -> str | None:
		"""Update the data file. When GitHub cannot be read, keep the previous pull requests, and store and return the error."""
		try:
			data = self.read_data()
		except (RuntimeError, OSError, ValueError, KeyError, TypeError, subprocess.SubprocessError) as error:
			data = {**self.read_previous_data(), "error": str(error) or type(error).__name__}
		self.write_data(data)
		return data["error"]


def main() -> None:
	error = PullRequestFetcher().refresh()
	print("GitHub could not be read: " + error if error else "wrote " + DATA_PATH)


if __name__ == "__main__":
	main()
