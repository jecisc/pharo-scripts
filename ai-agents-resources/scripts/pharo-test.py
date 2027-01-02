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
	pharo-test Chanel --keep                       (keep the images to look at the failures)

The exit status is 0 when all the tests pass, 1 when some fail and 2 when some could not be run.
"""
import argparse
import json
import os
import re
import sys
import time
from concurrent.futures import ThreadPoolExecutor
from dataclasses import dataclass, field
from threading import Event

from pharo_image import Checkout, Clone, ImageError, ProjectImage, smalltalk_string

# Each image takes about one processor and up to 1 GB of memory
IMAGES_AT_ONCE = 4
# Enough to see the cause of an error of Pharo, without its whole stack
ERROR_LINES = 12
# Set by Ctrl-C, so that the images do not go on with their next tests
interrupted = Event()


@dataclass
class TestResult:
	"""What the tests gave in one image."""
	template: str
	passed: int = 0
	failed: int = 0
	skipped: int = 0
	seconds: float = 0
	failures: list[str] = field(default_factory=list)
	problems: list[str] = field(default_factory=list)
	"""Why some tests could not be run."""

	def add(self, selection: str, answer: str) -> None:
		"""Read the answer of test_run: a line with the counts, then one line for each cause of failure."""
		summary, *lines = answer.splitlines()
		ran = re.match(r"Ran (\d+) tests? \((\d+) passed\)", summary)
		if not ran:
			self.problems.append(f"{selection}: {answer.strip()}")
			return
		skipped = re.search(r"(\d+) skipped", summary)
		self.passed += int(ran[2])
		self.failed += sum(int(count) for count in re.findall(r"(\d+) (?:failure|error)", summary))
		self.skipped += int(skipped[1]) if skipped else 0
		self.failures += [line for line in lines if line.startswith(("failed ", "error "))]
		if timeout := re.search(r"Timed out.*?not run", summary):
			self.problems.append(f"{selection}: {timeout[0]}. Use --timeout to wait longer.")
		elif ran[1] == "0":
			self.problems.append(f"{selection}: no test was run.")

	@property
	def summary(self) -> str:
		counts = [f"{self.passed} passed", f"{self.failed} failed", *([f"{self.skipped} skipped"] if self.skipped else [])]
		return f"{self.template}: {', '.join(counts)}, in {self.seconds:.0f} s"


class TestRun:
	"""Runs the tests of a checkout in a new image."""

	def __init__(self, clone: Clone, checkout: Checkout, template: str, number: int, options: argparse.Namespace) -> None:
		self.options = options
		self.result = TestResult(template)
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
		self.image.start(with_window=False)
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
			self.image.start(with_window=False)
			return None

	def close_image(self) -> None:
		plexus = self.image.plexus
		state = plexus.state_of(self.image.name)
		if state and state != "stopped":
			plexus.run_on(self.image.name, "stop")
		if state and not self.options.keep:
			plexus.run_on(self.image.name, "delete")


def print_failures(results: list[TestResult]) -> None:
	"""Print once a failure that happens in several images."""
	templates: dict[str, list[str]] = {}
	for result in results:
		for failure in result.failures:
			templates.setdefault(failure, []).append(result.template)
	for failure, where in templates.items():
		print(f"{failure}   [{', '.join(where)}]" if len(results) > 1 else failure)
	for result in results:
		for problem in result.problems:
			print(f"{result.template}: {problem}")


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
	options = parser.parse_args()
	try:
		clone = Clone.named(options.project)
		checkout = clone.checkout(options.revision) if options.revision else clone
		templates = list(dict.fromkeys(options.template or [ProjectImage(clone, checkout, None).default_template]))
		runs = [TestRun(clone, checkout, template, number, options) for number, template in enumerate(templates, 1)]
		print(f"Testing {checkout.description}", flush=True)
	except ImageError as error:
		print(error, file=sys.stderr)
		return 2
	executor = ThreadPoolExecutor(IMAGES_AT_ONCE)
	try:
		results = list(executor.map(TestRun.run, runs))
	except KeyboardInterrupt:
		print("Interrupted, deleting the images", file=sys.stderr)
		interrupted.set()
		executor.shutdown(cancel_futures=True)
		return 2
	print_failures(results)
	for result in results:
		print(result.summary)
	if options.keep:
		for run in runs:
			print(f"Kept image for {run.result.template}: {run.image.name}, of the project {run.image.project_name}")
	if any(result.problems for result in results):
		return 2
	return 1 if any(result.failed for result in results) else 0


if __name__ == "__main__":
	sys.exit(main())
