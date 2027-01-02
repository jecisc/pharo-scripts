#!/usr/bin/env python3
"""Run the tests of a project in new Pharo images, one for each version that you ask, and print only what failed.

The images are made like those of pharo-image, from the files of your clone, a branch or a pull request. They are deleted at the end.
The tests are run by the tool test_run of the Pharo MCP, in the images without a window, and the images work at the same time.
By default, all the test packages of the project that the baseline loads are run. The filters of the continuous integration (#include and #exclude of .smalltalk.ston) are not read.
When a test stops an image, the image is started again to run the other tests.
For a project that Pharo already contains, such as Spec, only its packages are updated. Many failures on a method that does not exist can then mean that the branch is older than the rest of the image: merge the main branch first.

Usage:
	pharo-test                                     (the project of the current folder, in the newest Pharo)
	pharo-test Chanel my-branch                    (a branch, or the number or address of a pull request)
	pharo-test Chanel --template 13 --template 15  (in several versions)
	pharo-test Bloc --package Bloc-Layout-Tests    (only this package. Can be repeated)
	pharo-test Chanel --test ChanelTest            (only this class, or this method with "ChanelTest>>testName". Can be repeated)
	pharo-test Chanel my-branch --compare          (also test the commit where the branch started, and print only the failures that are new)
	pharo-test Chanel --keep                       (keep the images to look at the failures)

The exit status is 0 when all the tests pass, 1 when some fail and 2 when some could not be run. With --compare, only the new failures count as failures.
"""
import argparse
import json
import os
import re
import sys
import tempfile
import time
from collections.abc import Iterator, Sequence
from concurrent.futures import ThreadPoolExecutor
from contextlib import contextmanager
from dataclasses import dataclass, field
from pathlib import Path
from threading import Event

from pharo_image import Checkout, Clone, ImageError, ProjectImage, smalltalk_string

# Each image takes about one processor and up to 1 GB of memory
IMAGES_AT_ONCE = 4
# Enough to see the cause of an error of Pharo, without its whole stack
ERROR_LINES = 12
# The names of tests printed for one cause
NAMES_SHOWN = 5
# Set by Ctrl-C, so that the images do not go on with their next tests
interrupted = Event()


@dataclass(frozen=True)
class Failure:
	"""A cause of failure, with all the tests that it hit."""
	kind: str
	tests: tuple[str, ...]
	cause: str

	@classmethod
	def from_line(cls, line: str) -> "Failure | None":
		"""Read a line of test_run, such as: error ATest>>#testOne, ATest>>#testTwo (ZeroDivide): message"""
		# The name of a parameterized test also has its parameters
		name = r"\w+>>#[\w:]*\w(?: with .*?)?(?: \(\d+ cases\))?(?=, \w+>>#| \(\w+\)|: |, in |$)"
		found = re.match(rf"(failed|error) ({name}(?:, {name})*)(.*)", line)
		return cls(found[1], tuple(re.split(r", (?=\w+>>#)", found[2])), found[3]) if found else None

	def only(self, tests: set[str]) -> "Failure":
		return Failure(self.kind, tuple(test for test in self.tests if test in tests), self.cause)

	def __str__(self) -> str:
		return f"{self.kind} {shortened(self.tests)}{self.cause}"


def shortened(tests: Sequence[str]) -> str:
	more = len(tests) - NAMES_SHOWN
	return ", ".join(tests[:NAMES_SHOWN]) + (f" and {more} more" if more > 0 else "")


@dataclass
class TestResult:
	"""What the tests gave in one image."""
	template: str
	commit: str = ""
	"""The commit that the tests are compared with, or nothing for the checkout to test."""
	passed: int = 0
	failed: int = 0
	skipped: int = 0
	seconds: float = 0
	failures: list[Failure] = field(default_factory=list)
	problems: list[str] = field(default_factory=list)
	"""Why some tests could not be run."""

	def add(self, selection: str, answer: str) -> None:
		"""Read the answer of test_run: a line with the counts, then one line for each cause of failure."""
		summary, *lines = answer.splitlines()
		ran = re.match(r"Ran (\d+) tests? \((\d+) passed\)", summary)
		if not ran:
			# What the branch adds is not in the commit where it started
			if self.commit and "does not exist" in answer:
				return
			self.problems.append(f"{selection}: {answer.strip()}")
			return
		skipped = re.search(r"(\d+) skipped", summary)
		self.passed += int(ran[2])
		self.failed += sum(int(count) for count in re.findall(r"(\d+) (?:failure|error)", summary))
		self.skipped += int(skipped[1]) if skipped else 0
		for line in lines:
			if failure := Failure.from_line(line):
				self.failures.append(failure)
			elif line.startswith(("failed ", "error ")):
				self.problems.append(f"{selection}: this failure is not understood: {line}")
		if timeout := re.search(r"Timed out.*?not run", summary):
			self.problems.append(f"{selection}: {timeout[0]}. Use --timeout to wait longer.")
		elif ran[1] == "0":
			self.problems.append(f"{selection}: no test was run.")

	@property
	def failing_tests(self) -> set[str]:
		return {test for failure in self.failures for test in failure.tests}

	@property
	def title(self) -> str:
		return f"{self.template} at {self.commit}" if self.commit else self.template

	@property
	def summary(self) -> str:
		counts = [f"{self.passed} passed", f"{self.failed} failed", *([f"{self.skipped} skipped"] if self.skipped else [])]
		return f"{self.title}: {', '.join(counts)}, in {self.seconds:.0f} s"


class TestRun:
	"""Runs the tests of a checkout in a new image."""

	def __init__(self, clone: Clone, checkout: Checkout, template: str, commit: str, number: int, options: argparse.Namespace) -> None:
		self.options = options
		self.result = TestResult(template, commit)
		# The process makes the name unique, so a run never touches an image that it did not make
		self.image = ProjectImage(clone, checkout, f"test-{os.getpid()}-{number}")

	def run(self) -> TestResult:
		start = time.monotonic()
		try:
			try:
				self.image.create(self.result.template, self.options.fresh, replace=False)
				self.load_and_test()
			finally:
				self.close_image()
		except ImageError as error:
			self.result.problems.append("\n".join(str(error).splitlines()[:ERROR_LINES]))
		self.result.seconds = time.monotonic() - start
		return self.result

	def load_and_test(self) -> None:
		loaded = self.image.load(self.options.group)
		if loaded["different"]:
			self.result.problems.append(f"These packages are not the same as the files: {', '.join(loaded['different'])}")
		self.start_image()
		packages = self.options.package or ([] if self.options.test else self.test_packages(loaded["absent"]))
		for package in packages:
			self.run_package(package)
		for test in self.options.test:
			self.run_selection("methods" if ">>" in test else "classes", test)
		if not packages and not self.options.test:
			self.result.problems.append("The image has no test of the project. Use --group if the baseline does not load them by default.")

	def test_packages(self, absent: list[str]) -> list[str]:
		sources = self.image.checkout.folder / self.image.checkout.source_folder
		names = sorted({file.parent.name for file in sources.glob("*/package.st")} - set(absent))
		return [name for name in names if self.test_classes(name)]

	def test_classes(self, package: str) -> list[str]:
		classes = f"(PackageOrganizer default packageNamed: {smalltalk_string(package)}) definedClasses select: [ :class | class isTestCase and: [ class isAbstract not ] ]"
		return self.image.plexus.evaluate(self.image.name, f"STONJSON toString: (({classes}) collect: [ :class | class name asString ] as: Array) sort")

	def run_package(self, package: str) -> None:
		"""Run all the tests of a package at once. If one of them stops the image, run each class alone to find it."""
		answer = self.answer_of("packages", package)
		if answer is not None:
			self.result.add(package, answer)
			return
		for test_class in self.test_classes(package):
			self.run_selection("classes", test_class)

	def run_selection(self, kind: str, name: str) -> None:
		answer = self.answer_of(kind, name)
		if answer is None:
			self.result.problems.append(f"{name} stops the image.")
		else:
			self.result.add(name, answer)

	def answer_of(self, kind: str, name: str) -> str | None:
		"""The answer of test_run or the reason of its refusal, or None when a test stopped the image, which is then started again."""
		if interrupted.is_set():
			raise ImageError("Interrupted")
		plexus = self.image.plexus
		try:
			return plexus.run_on(self.image.name, "call", "test_run", json.dumps({kind: [name], "timeoutSeconds": self.options.timeout}))
		except ImageError as error:
			if plexus.state_of(self.image.name) != "stopped":
				return str(error)
			self.start_image()
			return None

	def start_image(self) -> None:
		self.image.start(with_window=False)
		# The tool test_run only names the first tests of each cause, but a comparison needs them all. The image is not saved with this change.
		self.image.plexus.evaluate(self.image.name, "MCPToolRunTests compile: 'testNamesShown ^ SmallInteger maxVal' classified: 'metadata'. '0'")

	def close_image(self) -> None:
		plexus = self.image.plexus
		state = plexus.state_of(self.image.name)
		if state and state != "stopped":
			plexus.run_on(self.image.name, "stop")
		if state and not self.options.keep:
			plexus.run_on(self.image.name, "delete")


@dataclass
class Comparison:
	"""The result of a checkout beside the one of the commit where it started, in the same version of Pharo."""
	result: TestResult
	base: TestResult

	@property
	def new_tests(self) -> set[str]:
		return self.result.failing_tests - self.base.failing_tests

	@property
	def new_failures(self) -> list[Failure]:
		return [failure for cause in self.result.failures if (failure := cause.only(self.new_tests)).tests]

	@property
	def summary(self) -> str:
		fixed = sorted(self.base.failing_tests - self.result.failing_tests)
		both = len(self.result.failing_tests & self.base.failing_tests)
		return f"{self.result.template}: new failures: {len(self.new_tests)}, failing in both: {both}, no longer failing: {len(fixed)}{f' ({shortened(fixed)})' if fixed else ''}"


def print_failures(failures: dict[str, list[Failure]]) -> None:
	"""Print the failures of each template. One that happens in several is printed once."""
	templates: dict[Failure, list[str]] = {}
	for template, found in failures.items():
		for failure in found:
			templates.setdefault(failure, []).append(template)
	for failure, where in templates.items():
		print(f"{failure}   [{', '.join(where)}]" if len(failures) > 1 else failure)


@contextmanager
def temporary_checkout(clone: Clone, commit: str) -> Iterator[Checkout]:
	"""A worktree of the clone at a commit, without a branch, which is removed at the end."""
	with tempfile.TemporaryDirectory(prefix="pharo-test-") as parent:
		folder = Path(parent).resolve() / clone.main_folder.name
		clone.git("worktree", "add", "--quiet", "--detach", str(folder), commit)
		try:
			yield Checkout(folder)
		finally:
			clone.git("worktree", "remove", "--force", str(folder))


def run_all(runs: list[TestRun]) -> list[TestResult]:
	executor = ThreadPoolExecutor(IMAGES_AT_ONCE)
	try:
		return list(executor.map(TestRun.run, runs))
	except KeyboardInterrupt:
		print("Interrupted, deleting the images", file=sys.stderr)
		interrupted.set()
		executor.shutdown(cancel_futures=True)
		raise


def report(results: list[TestResult], comparisons: list[Comparison]) -> int:
	"""Print the results and answer the exit status."""
	failures = {comparison.result.template: comparison.new_failures for comparison in comparisons} or {result.template: result.failures for result in results}
	print_failures(failures)
	for result in results:
		for problem in result.problems:
			print(f"{result.title}: {problem}")
	for line in [*results, *comparisons]:
		print(line.summary)
	if any(result.problems for result in results):
		return 2
	return 1 if any(failures.values()) else 0


def main() -> int:
	parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
	parser.add_argument("project", nargs="?", default=".", help="name, owner/name or path of a clone. By default, the one of the current folder")
	parser.add_argument("revision", nargs="?", help="branch, or number or address of a pull request. By default, the files as they are")
	parser.add_argument("--template", action="append", help="version of Pharo, or name of another template. By default, the newest Pharo, or the newest Moose for a project with the tag Moose")
	parser.add_argument("--fresh", action="store_true", help="download the templates again instead of using the copies that PLexus keeps")
	parser.add_argument("--group", action="append", default=[], help="group or package of the baseline to load")
	parser.add_argument("--package", action="append", default=[], help="package to test")
	parser.add_argument("--test", action="append", default=[], help="test class, or test method such as ChanelTest>>testName")
	parser.add_argument("--timeout", type=int, default=300, help="longest time for the tests of a package, in seconds. By default, 300")
	parser.add_argument("--keep", action="store_true", help="keep the images, stopped")
	parser.add_argument("--compare", action="store_true", help="also test the commit where the branch started, and print only the failures that are new")
	parser.add_argument("--base", help="branch or commit to compare with. The tests run at the last commit that it shares with the tested one. By default, the main branch of the project")
	options = parser.parse_args()
	try:
		clone = Clone.named(options.project)
		checkout = clone.checkout(options.revision) if options.revision else clone
		templates = list(dict.fromkeys(options.template or [ProjectImage(clone, checkout, None).default_template]))
		print(f"Testing {checkout.description}", flush=True)
		if not (options.compare or options.base):
			runs = [TestRun(clone, checkout, template, "", number, options) for number, template in enumerate(templates, 1)]
			status = report(run_all(runs), [])
		else:
			with temporary_checkout(clone, checkout.starting_commit(options.base)) as base:
				print(f"Comparing with {base.git('log', '-1', '--format=%h %s')}", flush=True)
				sides = [(template, side, commit) for template in templates for side, commit in ((checkout, ""), (base, base.branch))]
				runs = [TestRun(clone, side, template, commit, number, options) for number, (template, side, commit) in enumerate(sides, 1)]
				results = run_all(runs)
				status = report(results, [Comparison(*pair) for pair in zip(results[::2], results[1::2])])
	except ImageError as error:
		print(error, file=sys.stderr)
		return 2
	except KeyboardInterrupt:
		return 2
	if options.keep:
		for run in runs:
			print(f"Kept image for {run.result.title}: {run.image.name}, of the project {run.image.project_name}")
	return status


if __name__ == "__main__":
	sys.exit(main())
