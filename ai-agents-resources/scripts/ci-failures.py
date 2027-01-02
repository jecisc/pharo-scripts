#!/usr/bin/env python3
"""Print the failing tests of a continuous integration run, without opening its logs.

It reads the GitHub Actions runs that use smalltalkCI, and the Jenkins of Pharo. A job that failed without a failing test (load error, crash, timeout, cancelled machine) is listed with its reason and the useful lines of its log.
For a pull request, it also tells which tests already fail on the target branch.
It needs the GitHub command line (gh) to be logged in.

Usage:
	ci-failures                                   (the pull request of the current branch, else the last runs of this branch)
	ci-failures 21027 -R pharo-project/pharo      (a pull request. Without -R, it is the repository of the current folder)
	ci-failures Pharo15                           (the last runs of a branch)
	ci-failures 53212591594                       (a GitHub Actions run)
	ci-failures https://...                       (the address of a pull request, of a run, of a job or of a Jenkins build)
	ci-failures 21027 --stack                     (with the stack of each failing test)

The exit status is 0 when nothing failed, 1 when something failed and 2 when the answer could not be found.
"""
import argparse
import json
import re
import subprocess
import sys
import textwrap
import urllib.error
import urllib.parse
import urllib.request
from collections import defaultdict
from collections.abc import Callable, Iterable
from concurrent.futures import ThreadPoolExecutor
from dataclasses import dataclass, field

PHARO_REPOSITORY = "pharo-project/pharo"
PHARO_JENKINS = "https://ci.inria.fr/pharo-ci-jenkins2/job/Test%20pending%20pull%20request%20and%20branch%20Pipeline/job"
JENKINS_HOST = "https://ci.inria.fr/"

# GitHub numbers its runs for all the repositories together, so they are far bigger than the number of any pull request
SMALLEST_RUN_IDENTIFIER = 100_000_000
SUCCESSFUL_CONCLUSIONS = {"success", "skipped", "neutral"}
SIMULTANEOUS_REQUESTS = 8
LAST_LINES = 6
MESSAGE_WIDTH = 300


class ContinuousIntegrationError(Exception):
	"""The state of the continuous integration could not be read."""


def without_control_characters(text: str) -> str:
	"""The logs contain colors and can contain anything else, that should not reach the terminal."""
	return re.sub(r"[^\n\t\x20-\x7e\xa0-\U0010ffff]", "", re.sub(r"\x1b\[[0-9;]*[A-Za-z]", "", text))


STACK_LINE = re.compile(r"(?:\[.*\] in )?\w+(?: class)?(?:\(\w+(?: class)?\))?>>")
IGNORED_BEGINNINGS = ("\t", "##[", "DeprecationPerformedNotification")


def last_lines(text: str, count: int) -> list[str]:
	"""The last lines of a log. The stacks and the deprecations are ignored because they hide the message of the error, which is above them."""
	lines = without_control_characters(text).split("\n")
	return [line.rstrip() for line in lines if line.strip() and not line.startswith(IGNORED_BEGINNINGS) and not STACK_LINE.match(line)][-count:]


def in_parallel(function: Callable, items: Iterable) -> list:
	with ThreadPoolExecutor(SIMULTANEOUS_REQUESTS) as executor:
		return list(executor.map(function, items))


@dataclass(frozen=True)
class FailingTest:
	class_name: str
	selector: str
	message: str
	stack: str

	@property
	def name(self) -> str:
		return f"{self.class_name}>>{self.selector}"


@dataclass(frozen=True)
class FailedJob:
	"""A job that did not succeed. The reason explains what the failing tests do not."""

	name: str
	url: str
	failing_tests: list[FailingTest] = field(default_factory=list)
	reason: str = ""


@dataclass
class Result:
	"""What the continuous integration says about a pull request, a branch or a run."""

	title: str
	url: str
	failed_jobs: list[FailedJob] = field(default_factory=list)
	running: list[str] = field(default_factory=list)
	is_empty: bool = False
	"""True when nothing was ever run, which is not a success."""

	def add(self, other: "Result") -> None:
		self.failed_jobs += other.failed_jobs
		self.running += other.running

	def failing_test_names(self) -> set[str]:
		return {test.name for job in self.failed_jobs for test in job.failing_tests}


class SmalltalkCILog:
	"""The log of a GitHub Actions job. The failing tests are in the section that smalltalkCI prints after the list of all the tests.

	The colors are kept to parse this section, because they are the only thing that separates the message of a failure from its stack.
	"""

	SECTION = re.compile(r"# (\d+) tests? did not pass: #(.*?)(?:# Summary #|\Z)", re.DOTALL)
	COLOR = r"(?:\x1b\[[0-9;]*m)"
	CLASS_OR_TEST = re.compile(rf"^{COLOR}* ?(?P<class_name>\w+(?: class)?)\n(?={COLOR}* ✗ )|^{COLOR}* ✗ #?(?P<selector>\S+).*\n(?:\x1b\[1m(?P<message>[^\x1b]*)\x1b\[0m\n)?(?P<stack>[^\x1b]*)", re.MULTILINE)

	def __init__(self, text: str) -> None:
		self.text = re.sub(r"^\ufeff?\d{4}-\d\d-\d\dT[\d:.]+Z ?", "", text.replace("\r\n", "\n"), flags=re.MULTILINE)
		self.failing_tests: list[FailingTest] = []
		self.announced_failures = 0
		for section in self.SECTION.finditer(self.text):
			self.announced_failures += int(section[1])
			self._parse_section(section[2])

	def _parse_section(self, section: str) -> None:
		class_name = "?"
		for match in self.CLASS_OR_TEST.finditer(section):
			if match["class_name"]:
				class_name = match["class_name"]
			else:
				stack = without_control_characters(match["stack"]).strip()
				self.failing_tests.append(FailingTest(class_name, self._full_selector(match["selector"], stack), without_control_characters(match["message"] or "").strip(), stack))

	def _full_selector(self, selector: str, stack: str) -> str:
		"""SmalltalkCI replaces the middle of a long selector by three dots, but the stack has the full one."""
		beginning, dots, end = selector.partition("...")
		full_selector = re.search(rf">>({re.escape(beginning)}\w*{re.escape(end)})\b", stack) if dots else None
		return full_selector[1] if full_selector else selector

	def reason(self) -> str:
		"""What to know in addition to the failing tests."""
		if not self.failing_tests:
			return "\n".join(last_lines(self.text.partition("##[error]")[0], LAST_LINES))
		if len(self.failing_tests) != self.announced_failures:
			return f"The log announces {self.announced_failures} failing tests but {len(self.failing_tests)} were read."
		return ""


class GitHub:
	"""Read GitHub through the gh command line, to reuse its authentication."""

	def current_repository(self) -> str:
		return self._run("repo", "view", "--json", "nameWithOwner", "--jq", ".nameWithOwner").strip()

	def pull_request(self, repository: str, selector: str) -> dict:
		"""The selector is a number or the name of a branch."""
		return json.loads(self._run("pr", "view", selector, "-R", repository, "--json", "number,title,url,state,baseRefName,statusCheckRollup"))

	def has_pull_request(self, repository: str, branch: str) -> bool:
		return self._run("pr", "list", "-R", repository, "--head", branch, "--json", "number", "--jq", "length").strip() != "0"

	def last_runs(self, repository: str, branch: str, only_completed: bool = False) -> list[dict]:
		"""The last run of each workflow on a branch. The runs of pull requests are ignored because a fork can have a branch of the same name."""
		runs = self._api(f"repos/{repository}/actions/runs?per_page=100&branch={urllib.parse.quote(branch, safe='')}")["workflow_runs"]
		last_runs = {}
		for run in runs:
			if not run["event"].startswith("pull_request") and (run["status"] == "completed" or not only_completed):
				last_runs.setdefault(run["workflow_id"], run)
		return list(last_runs.values())

	def result_of_run(self, repository: str, identifier: int | str) -> Result:
		run = self._api(f"repos/{repository}/actions/runs/{identifier}")
		pages = json.loads(self._run("api", "--paginate", "--slurp", f"repos/{repository}/actions/runs/{identifier}/jobs?per_page=100"))
		result = self._result_of_jobs(repository, f"{repository}, {run['name']} on {run['head_branch']}", run["html_url"], [job for page in pages for job in page["jobs"]])
		if run["status"] == "completed" and run["conclusion"] not in SUCCESSFUL_CONCLUSIONS and not result.failed_jobs:
			result.failed_jobs.append(FailedJob(run["name"], run["html_url"], reason=f"The run ended with the conclusion {run['conclusion']}, without any failed job."))
		return result

	def result_of_job(self, repository: str, identifier: str) -> Result:
		job = self._api(f"repos/{repository}/actions/jobs/{identifier}")
		return self._result_of_jobs(repository, f"{repository}, {job['name']}", job["html_url"], [job])

	def _result_of_jobs(self, repository: str, title: str, url: str, jobs: list[dict]) -> Result:
		completed = [job for job in jobs if job["status"] == "completed"]
		failed = [job for job in completed if job["conclusion"] not in SUCCESSFUL_CONCLUSIONS]
		return Result(title, url, in_parallel(lambda job: self._failed_job(repository, job), failed), [self._job_name(job) for job in jobs if job not in completed])

	def _job_name(self, job: dict) -> str:
		"""Several workflows of a project often have the same names of jobs."""
		return f"{job['workflow_name']} / {job['name']}"

	def _failed_job(self, repository: str, job: dict) -> FailedJob:
		log = SmalltalkCILog(self._log(repository, job["id"]))
		reason = log.reason()
		if not log.failing_tests:
			steps = ", ".join(step["name"] for step in job["steps"] if step["conclusion"] not in SUCCESSFUL_CONCLUSIONS)
			headline = f"Conclusion: {job['conclusion']}" + (f", in the step: {steps}" if steps else "")
			reason = "\n".join(part for part in (headline, reason if log.text else self._annotations(repository, job["id"])) if part)
		return FailedJob(self._job_name(job), job["html_url"], log.failing_tests, reason)

	def _log(self, repository: str, job_identifier: int) -> str:
		"""A job that never got a machine, or that is too old, has no log."""
		try:
			return self._run("api", "--allow-escape-sequences", f"repos/{repository}/actions/jobs/{job_identifier}/logs")
		except ContinuousIntegrationError as error:
			if re.search(r"HTTP (404|410)", str(error)):
				return ""
			raise

	def _annotations(self, repository: str, job_identifier: int) -> str:
		annotations = self._api(f"repos/{repository}/check-runs/{job_identifier}/annotations")
		return without_control_characters("\n".join(annotation["message"] for annotation in annotations if annotation["annotation_level"] == "failure")) or "This job has no log."

	def _api(self, path: str) -> dict | list:
		return json.loads(self._run("api", path))

	def _run(self, *arguments: str) -> str:
		try:
			result = subprocess.run(["gh", *arguments], capture_output=True, text=True, encoding="utf-8", errors="replace")
		except FileNotFoundError:
			raise ContinuousIntegrationError("The GitHub command line is missing. Install gh, then run: gh auth login") from None
		if result.returncode != 0:
			raise ContinuousIntegrationError(f"gh {' '.join(arguments[:2])}: {result.stderr.strip()}")
		return result.stdout


class JenkinsStepLog:
	"""The log of a step of Jenkins that failed or that was interrupted."""

	FAILED_COMMAND_LINE_TEST = re.compile(r"^not ok .*(?:\n#.*)*", re.MULTILINE)
	"""The tests of the command line of Pharo print a line for each test, and explain a failure in the comments that follow it."""
	END_OF_USEFUL_PART = re.compile(r"^(?:C stack backtrace|Sending interrupt signal to process)", re.MULTILINE)
	"""The report of a crash of the virtual machine has hundreds of lines, and the message of the error is above it."""
	MAXIMUM_LINES = 30

	def __init__(self, url: str, text: str) -> None:
		self.url = url
		self.text = text.replace("\r\n", "\n")

	def explanation(self) -> str:
		"""The command line tests that failed, or else the last lines before the failure."""
		failed_tests = without_control_characters("\n".join(self.FAILED_COMMAND_LINE_TEST.findall(self.text)))
		lines = [line for line in failed_tests.split("\n") if line.strip("# -")]
		if len(lines) > self.MAXIMUM_LINES:
			lines = lines[: self.MAXIMUM_LINES] + ["[...]"]
		return "\n".join(self._shorten(line) for line in lines or self._last_useful_lines(LAST_LINES))

	def last_line(self) -> str:
		return "".join(self._shorten(line) for line in self._last_useful_lines(1))

	def _last_useful_lines(self, count: int) -> list[str]:
		return last_lines(self.END_OF_USEFUL_PART.split(self.text, maxsplit=1)[0], count)

	def _shorten(self, line: str) -> str:
		return line if len(line) <= MESSAGE_WIDTH else line[:MESSAGE_WIDTH] + " [...]"


class Jenkins:
	"""Read the Jenkins of Pharo, which is public."""

	FAILED_TEST_STATUSES = {"FAILED", "REGRESSION"}
	FAILED_STAGE_STATUSES = {"FAILED", "ABORTED"}

	def result_of_branch(self, name: str) -> Result | None:
		"""The result of the last completed build of a branch of Pharo, or None when Jenkins does not know this branch."""
		return self.result_of_build(f"{PHARO_JENKINS}/{urllib.parse.quote(urllib.parse.quote(name, safe=''), safe='')}/lastCompletedBuild")

	def result_of_build(self, url: str) -> Result | None:
		url = url.removesuffix("/display/redirect").rstrip("/")
		build = self._read(f"{url}/api/json?tree=building,result,url,fullDisplayName")
		if build is None:
			return None
		result = Result(f"Jenkins, {build['fullDisplayName'].split(' » ')[-1]}", build["url"])
		if build["building"]:
			result.running.append(result.title)
			return result
		if build["result"] == "SUCCESS":
			return result
		report, stages = in_parallel(self._read, [f"{url}/testReport/api/json?tree=suites[cases[className,name,status,errorDetails,errorStackTrace]]", f"{url}/wfapi/describe"])
		result.failed_jobs = self._jobs_with_failing_tests(report, build["url"]) + self._failed_stages(stages, build["url"])
		if not result.failed_jobs:
			result.failed_jobs.append(FailedJob(result.title, build["url"], reason=f"The build ended with the result {build['result']}, without any failing test or failed stage."))
		return result

	def _jobs_with_failing_tests(self, report: dict | None, url: str) -> list[FailedJob]:
		tests_by_job = defaultdict(list)
		for suite in (report or {"suites": []})["suites"]:
			for case in suite["cases"]:
				if case["status"] in self.FAILED_TEST_STATUSES:
					# Such as MacOSX64.Tests-osx-64.ReleaseTests.ReleaseTest
					path = case["className"].split(".")
					tests_by_job[path[1] if len(path) > 2 else "Tests"].append(FailingTest(path[-1], case["name"], without_control_characters(case["errorDetails"] or ""), without_control_characters(case["errorStackTrace"] or "").strip()))
		return [FailedJob(name, f"{url}testReport/", tests) for name, tests in tests_by_job.items()]

	def _failed_stages(self, description: dict | None, url: str) -> list[FailedJob]:
		"""A stage whose tests fail is unstable and not failed.

		The interrupted stages are together, because a timeout stops many of them at once. The last line of the log tells what each one was doing.
		"""
		stages = [stage for stage in (description or {"stages": []})["stages"] if stage["status"] in self.FAILED_STAGE_STATUSES]
		jobs, names_by_reason, last_lines_by_reason = [], defaultdict(list), defaultdict(list)
		for stage, log in zip(stages, in_parallel(lambda stage: self._log_of_failed_step(stage, url), stages)):
			reason = without_control_characters(stage.get("error", {}).get("message", stage["status"]))
			if log and stage["status"] == "FAILED":
				jobs.append(FailedJob(stage["name"], log.url, reason=f"{reason}\n{log.explanation()}".strip()))
				continue
			names_by_reason[reason].append(stage["name"])
			if log and log.last_line():
				last_lines_by_reason[reason].append(f"{stage['name']} stopped after: {log.last_line()}")
		return jobs + [FailedJob(", ".join(names), f"{url}console", reason="\n".join([reason, *last_lines_by_reason[reason]])) for reason, names in names_by_reason.items()]

	def _log_of_failed_step(self, stage: dict, url: str) -> JenkinsStepLog | None:
		"""None when no step of the stage failed, such as when a timeout stops a stage between two steps, or when the log cannot be read: the reason of the failure is still worth printing."""
		try:
			# The links that Jenkins gives are not used because they can lead to the last build instead of this one
			steps = (self._read(f"{url}execution/node/{stage['id']}/wfapi/describe") or {}).get("stageFlowNodes", [])
			step = next((step for step in steps if step["status"] in self.FAILED_STAGE_STATUSES and "log" in step["_links"]), None)
			if step is None:
				return None
			log_url = f"{url}execution/node/{step['id']}/log/"
			content = self._read_content(f"{log_url}logText/progressiveText?start=0")
		except ContinuousIntegrationError:
			return None
		return JenkinsStepLog(log_url, content.decode("utf-8", errors="replace")) if content else None

	def _read(self, url: str) -> dict | None:
		content = self._read_content(url)
		return None if content is None else json.loads(content)

	def _read_content(self, url: str) -> bytes | None:
		try:
			with urllib.request.urlopen(url, timeout=60) as response:
				return response.read()
		except urllib.error.HTTPError as error:
			if error.code == 404:
				return None
			raise ContinuousIntegrationError(f"Jenkins answered {error.code} for {url}") from error
		except OSError as error:
			raise ContinuousIntegrationError(f"Jenkins cannot be reached: {error}") from error


class ContinuousIntegration:
	"""Find the result of what the user asked for, in GitHub Actions and in Jenkins."""

	def __init__(self, repository: str | None) -> None:
		self.github = GitHub()
		self.jenkins = Jenkins()
		self._repository = repository
		self.target_branch: str | None = None
		"""The branch a pull request will be merged in."""

	@property
	def repository(self) -> str:
		if self._repository is None:
			self._repository = self.github.current_repository()
		return self._repository

	def result_of(self, target: str | None) -> Result:
		if target is None:
			return self._result_of_current_branch()
		if target.startswith("https://"):
			return self._result_of_url(target)
		number = target.removeprefix("#")
		if not number.isdecimal():
			return self.result_of_branch(target)
		if int(number) >= SMALLEST_RUN_IDENTIFIER:
			return self.github.result_of_run(self.repository, number)
		return self._result_of_pull_request(number)

	def _result_of_current_branch(self) -> Result:
		branch = subprocess.run(["git", "branch", "--show-current"], capture_output=True, text=True).stdout.strip()
		if not branch:
			raise ContinuousIntegrationError("The current folder is not on a git branch. Give a pull request, a branch, a run or an address.")
		return self._result_of_pull_request(branch) if self.github.has_pull_request(self.repository, branch) else self.result_of_branch(branch)

	def _result_of_url(self, url: str) -> Result:
		if url.startswith(JENKINS_HOST):
			if result := self.jenkins.result_of_build(url):
				return result
			raise ContinuousIntegrationError(f"Jenkins does not know {url}. Give the address of a build.")
		match = re.match(r"https://github\.com/([^/]+/[^/]+)/(?:pull/(?P<pull_request>\d+)|actions/runs/(?P<run>\d+)(?:/attempts/\d+)?(?:/job/(?P<job>\d+))?)", url)
		if match is None:
			raise ContinuousIntegrationError(f"{url} is not the address of a pull request, of a run, of a job or of a build of the Jenkins of Pharo.")
		self._repository = match[1]
		if match["pull_request"]:
			return self._result_of_pull_request(match["pull_request"])
		return self.github.result_of_job(self.repository, match["job"]) if match["job"] else self.github.result_of_run(self.repository, match["run"])

	def _result_of_pull_request(self, selector: str) -> Result:
		pull_request = self.github.pull_request(self.repository, selector)
		checks = pull_request["statusCheckRollup"]
		result = Result(without_control_characters(f"{self.repository}#{pull_request['number']} {pull_request['title']}"), pull_request["url"], is_empty=not checks)
		self.target_branch = pull_request["baseRefName"]
		runs = set()
		for check in checks:
			# GitHub Actions gives check runs, and the other services give status contexts
			name, url = check.get("name") or check.get("context"), check.get("detailsUrl") or check.get("targetUrl") or ""
			state = (check.get("conclusion") or check.get("state") or "PENDING").lower()
			if state in SUCCESSFUL_CONCLUSIONS:
				continue
			if run := re.match(r"https://github\.com/[^/]+/[^/]+/actions/runs/(\d+)", url):
				runs.add(run[1])
			elif state in ("pending", "expected"):
				result.running.append(name)
			elif url.startswith(JENKINS_HOST) and (build := self.jenkins.result_of_build(url)):
				result.add(build)
			else:
				result.failed_jobs.append(FailedJob(name, url, reason=f"State: {state}. This service is not read by this command."))
		for run_result in in_parallel(lambda run: self.github.result_of_run(self.repository, run), sorted(runs)):
			result.add(run_result)
		return result

	def result_of_branch(self, branch: str, only_completed: bool = False) -> Result:
		"""The last run of each workflow of a branch."""
		result = Result(f"{self.repository}, branch {branch}", f"https://github.com/{self.repository}/tree/{branch}")
		results = in_parallel(lambda run: self.github.result_of_run(self.repository, run["id"]), self.github.last_runs(self.repository, branch, only_completed))
		if self.repository == PHARO_REPOSITORY and (build := self.jenkins.result_of_branch(branch)):
			results.append(build)
		for other in results:
			result.add(other)
		result.is_empty = not results
		return result


class Report:
	"""Print a result, with each failing test once even when it fails in several jobs."""

	def __init__(self, result: Result, target_branch: str | None, target_result: Result | None, with_stack: bool) -> None:
		self.result = result
		self.target_branch = target_branch
		self.target_result = target_result
		self.with_stack = with_stack

	def to_text(self) -> str:
		sections = [f"{self.result.title}\n{self.result.url}", self._failing_tests(), self._jobs_to_explain(), self._running(), self._conclusion()]
		return "\n\n".join(section for section in sections if section)

	def _failing_tests(self) -> str:
		tests, jobs = {}, defaultdict(list)
		for job in self.result.failed_jobs:
			for test in job.failing_tests:
				tests.setdefault(test.name, test)
				if job not in jobs[test.name]:
					jobs[test.name].append(job)
		if not tests:
			return ""
		known_failures = self.target_result.failing_test_names() if self.target_result else set()
		lines = [f"Failing tests ({len(tests)})"]
		for name in sorted(tests):
			lines += ["", name + (f"    (also fails on {self.target_branch})" if name in known_failures else "")]
			lines.append(f"  in {', '.join(job.name for job in jobs[name])}")
			if tests[name].message:
				lines.append(f"  {textwrap.shorten(tests[name].message, MESSAGE_WIDTH, placeholder=' [...]')}")
			if self.with_stack:
				lines.append(textwrap.indent(tests[name].stack, "    "))
		lines += ["", "Details"] + [f"  {job.name}: {job.url}" for job in self.result.failed_jobs if job.failing_tests]
		if self.target_result:
			comparison = "has no completed run to compare with" if self.target_result.is_empty else f"has {len(known_failures & tests.keys())} of these failures in its last completed runs"
			lines += ["", f"The target branch {self.target_branch} {comparison}."]
		return "\n".join(lines)

	def _jobs_to_explain(self) -> str:
		jobs = [job for job in self.result.failed_jobs if job.reason]
		if not jobs:
			return ""
		return "\n\n".join([f"Jobs to look at ({len(jobs)})"] + [f"{job.name}\n  {job.url}\n{textwrap.indent(job.reason, '    ')}" for job in jobs])

	def _running(self) -> str:
		return f"Not finished yet: {', '.join(self.result.running)}" if self.result.running else ""

	def _conclusion(self) -> str:
		if self.result.failed_jobs:
			return ""
		if self.result.is_empty:
			return "No run was found."
		return "No failure for now." if self.result.running else "Everything passed."


def main() -> int:
	parser = argparse.ArgumentParser(description="Print the failing tests of a continuous integration run, from GitHub Actions (smalltalkCI) or the Jenkins of Pharo.")
	parser.add_argument("target", nargs="?", help="a pull request, a branch, a run, or the address of a pull request, run, job or Jenkins build. By default, the current branch")
	parser.add_argument("-R", "--repository", help="the GitHub repository (owner/name), by default the one of the current folder")
	parser.add_argument("--stack", action="store_true", help="print the stack of each failing test")
	arguments = parser.parse_args()
	integration = ContinuousIntegration(arguments.repository)
	try:
		result = integration.result_of(arguments.target)
		has_to_compare = integration.target_branch is not None and result.failing_test_names()
		target_result = integration.result_of_branch(integration.target_branch, only_completed=True) if has_to_compare else None
	except ContinuousIntegrationError as error:
		print(error, file=sys.stderr)
		return 2
	print(Report(result, integration.target_branch, target_result, arguments.stack).to_text())
	if result.failed_jobs:
		return 1
	return 2 if result.is_empty else 0


if __name__ == "__main__":
	sys.exit(main())
