#!/usr/bin/env python3
"""Make a Pharo image with a project loaded from your clone, then check that the code in the image is the code of the files.

The image is made with PLexus, so the Pharo tools of the agents see it too. Its project is the clone.
Without a branch, the files of the clone are loaded as they are, with the changes that are not committed.
With a branch or a pull request, your clone is not touched: the branch is used where it is already checked out, else it is checked out in a new worktree beside the clone.
If the image already contains the project (such as Spec in Pharo or Famix in Moose), only the packages it contains are updated. Else the baseline of the project is loaded with its dependencies.
It needs the pharo-agent plugin of Claude Code, which tells which version of PLexus to run, and Node.js.

Usage:
	pharo-image                                (the project of the current folder)
	pharo-image Chanel                         (a clone of the GitRepositories folder. Use jecisc/Chanel if several owners have one)
	pharo-image Spec my-branch                 (a branch, local or remote)
	pharo-image Spec 1234                      (a pull request)
	pharo-image Chanel --template 13           (in another Pharo. It can also be another template, such as "moose 13")
	pharo-image Chanel --template 13 --fresh   (from a new download. Use it when an image does not start: PLexus keeps a copy made with your older preferences)
	pharo-image Chanel --group Tooling         (with a group of the baseline. Can be repeated)
	pharo-image Chanel --open                  (with the window of the image)
	pharo-image Chanel --replace               (delete the image of the same name first)

The exit status is 0 when the image has the code of the files, 1 when some packages differ and 2 when the image could not be made.
"""
import argparse
import json
import re
import shlex
import subprocess
import sys
from dataclasses import dataclass
from functools import cached_property
from pathlib import Path
from typing import Any

REPOSITORIES = Path.home() / "Library/Preferences/pharo/GitRepositories"
LOADING_SCRIPT = Path(__file__).resolve().parent.parent / "skills/pharo-recipes/scripts/load-project.st"
INSTALLED_PLUGINS = Path.home() / ".claude/plugins/installed_plugins.json"
PHARO_PLUGIN = "pharo-agent@evref-bl"
# The longest time that an evaluation can take in an image
LOADING_SECONDS = 600


class ImageError(Exception):
	"""The image could not be made."""


def smalltalk_string(text: str) -> str:
	return "'" + text.replace("'", "''") + "'"


def image_name(text: str) -> str:
	return re.sub(r"[^A-Za-z0-9]+", "-", text).strip("-")


@dataclass(frozen=True)
class Checkout:
	"""A folder with the files of a project at some commit: a clone or one of its worktrees."""
	folder: Path

	def git(self, *arguments: str) -> str:
		result = subprocess.run(["git", "-C", str(self.folder), *arguments], capture_output=True, text=True)
		if result.returncode:
			raise ImageError(f"git {' '.join(arguments)} failed in {self.folder}:\n{result.stderr.strip()}")
		return result.stdout.strip()

	@cached_property
	def project_file(self) -> str:
		file = self.folder / ".project"
		if not file.exists():
			raise ImageError(f"{self.folder} is not a Pharo project: it has no .project file.")
		return file.read_text()

	@property
	def source_folder(self) -> str:
		found = re.search(r"#?'?srcDirectory'?\s*:\s*'([^']*)'", self.project_file)
		return found[1] if found else ""

	@property
	def is_moose_project(self) -> bool:
		return re.search(r"#Moose\b", self.project_file) is not None

	@property
	def branch(self) -> str:
		"""The name of the branch, or the short commit when no branch is checked out."""
		return self.git("branch", "--show-current") or self.git("rev-parse", "--short", "HEAD")

	@property
	def description(self) -> str:
		changes = len(self.git("status", "--porcelain").splitlines())
		return f"{self.folder}, {self.branch}, {self.git('log', '-1', '--format=%h %s')}" + (f", uncommitted files: {changes}" if changes else "")

	def has_changes(self) -> bool:
		return bool(self.git("status", "--porcelain"))

	def starting_commit(self, base: str | None) -> str:
		"""The commit where the work of this checkout started from a branch: the one given, else the main branch of the project."""
		references = [base] if base else self.main_branches()
		commit = self.git("merge-base", "HEAD", *references)
		if commit == self.git("rev-parse", "HEAD") and not self.has_changes():
			raise ImageError(f"{self.branch} has nothing to compare: it is already in {', '.join(references)}. Use --base to give an older commit, such as {self.branch}~1.")
		return commit

	def main_branches(self) -> list[str]:
		"""The main branch in each remote that has it, up to date if the remote answers. The one of a fork can be late, so all of them count."""
		try:
			name = self.git("symbolic-ref", "--short", "refs/remotes/origin/HEAD").removeprefix("origin/")
		except ImageError as error:
			raise ImageError(f"{self.folder} does not know its main branch. Use --base to give it.") from error
		found = [remote for remote in self.git("remote").splitlines() if self.git("for-each-ref", f"refs/remotes/{remote}/{name}")]
		for remote in found:
			try:
				self.git("fetch", "--quiet", remote, name)
			except ImageError:
				print(f"{remote} does not answer, so its last known {name} is used.", file=sys.stderr)
		return [f"{remote}/{name}" for remote in found]

	def baseline(self, project_name: str) -> str:
		"""The baseline that the continuous integration loads, else the only one, else the one with the name of the project."""
		configurations = [self.folder / name for name in (".smalltalk.ston", ".pharo.ston")]
		configured = [found[1] for file in configurations if file.exists() and (found := re.search(r"#baseline\s*:\s*[#']*(\w+)", file.read_text()))]
		available = sorted(folder.name.removeprefix("BaselineOf") for folder in (self.folder / self.source_folder).glob("BaselineOf*"))
		for name in [*configured, *(available if len(available) == 1 else []), project_name]:
			if name in available:
				return name
		return ""


class Clone(Checkout):
	"""The clone of a project, that can give a checkout of its other branches."""

	@classmethod
	def named(cls, name: str) -> "Clone":
		"""The clone at a path, or the one with this name in the folder of the repositories."""
		folder = Path(name).expanduser()
		if name in (".", "..") or folder.is_absolute() or name.startswith(("./", "../", "~")):
			if not folder.is_dir():
				raise ImageError(f"{folder} is not a folder.")
			return cls(Path(Checkout(folder.resolve()).git("rev-parse", "--show-toplevel")))
		found = [clone for clone in sorted(REPOSITORIES.glob("*/*")) if clone.is_dir() and name.casefold() in (clone.name.casefold(), f"{clone.parent.name}/{clone.name}".casefold())]
		if not found:
			similar = [f"{clone.parent.name}/{clone.name}" for clone in sorted(REPOSITORIES.glob("*/*")) if name.casefold() in clone.name.casefold()]
			raise ImageError(f"There is no clone named {name} in {REPOSITORIES}." + (f" Similar names: {', '.join(similar)}." if similar else ""))
		if len(found) > 1:
			raise ImageError(f"Several clones are named {name}: {', '.join(f'{clone.parent.name}/{clone.name}' for clone in found)}.")
		return cls(found[0])

	@cached_property
	def main_folder(self) -> Path:
		"""The folder of the clone itself, when this one is a worktree."""
		return Path(self.git("worktree", "list", "--porcelain").splitlines()[0].removeprefix("worktree "))

	def checkout(self, revision: str) -> Checkout:
		"""A checkout of a branch or of a pull request, given by its number or its address."""
		pull_request = re.fullmatch(r"#?(\d+)|https://github\.com/.+/pull/(\d+).*", revision)
		return self.pull_request_checkout(pull_request[1] or pull_request[2]) if pull_request else self.branch_checkout(revision)

	def pull_request_checkout(self, number: str) -> Checkout:
		reference = f"pull/{number}/head"
		self.git("fetch", "--quiet", "origin", reference)
		same_commit = self.git("for-each-ref", "--points-at", "FETCH_HEAD", "--format=%(refname:lstrip=2)", "refs/heads").splitlines()
		if same_commit:
			return self.branch_checkout(same_commit[0])
		branch = f"pr-{number}"
		if existing := self.existing_checkout(branch):
			existing.git("merge", "--quiet", "--ff-only", self.git("rev-parse", "FETCH_HEAD"))
			return existing
		self.git("fetch", "--quiet", "origin", f"{reference}:{branch}")
		return self.branch_checkout(branch)

	def branch_checkout(self, branch: str) -> Checkout:
		"""A worktree for the branch. The one of the main branch is detached: git would refuse to check out this branch in the clone otherwise."""
		if existing := self.existing_checkout(branch):
			return existing
		folder = self.main_folder.with_name(f"{self.main_folder.name}-{branch.replace('/', '-')}")
		if self.is_main_branch(branch) and self.is_detached_worktree(folder):
			existing = Checkout(folder)
			existing.git("merge", "--quiet", "--ff-only", self.reference_of(branch))
			return existing
		if folder.exists():
			raise ImageError(f"{branch} needs a worktree, but {folder} already exists.")
		if self.is_main_branch(branch):
			self.git("worktree", "add", "--quiet", "--detach", str(folder), self.reference_of(branch))
		elif self.has_reference(f"refs/heads/{branch}"):
			self.git("worktree", "add", "--quiet", str(folder), branch)
		else:
			self.git("worktree", "add", "--quiet", "--track", "-b", branch, str(folder), self.remote_branch(branch))
		print(f"New worktree: {folder}", flush=True)
		return Checkout(folder)

	def existing_checkout(self, branch: str) -> Checkout | None:
		for folder, state in self.worktrees().items():
			if f"branch refs/heads/{branch}" in state and folder.exists():
				return Checkout(folder)
		return None

	def is_detached_worktree(self, folder: Path) -> bool:
		return folder.exists() and "detached" in self.worktrees().get(folder, [])

	def worktrees(self) -> dict[Path, list[str]]:
		"""The folder of each worktree, with the lines of git on its state."""
		descriptions = [worktree.splitlines() for worktree in self.git("worktree", "list", "--porcelain").split("\n\n")]
		return {Path(lines[0].removeprefix("worktree ")): lines[1:] for lines in descriptions}

	def is_main_branch(self, branch: str) -> bool:
		"""Whether the branch is the one that the pull requests target, as far as the clone knows."""
		return self.git("for-each-ref", "--format=%(symref:lstrip=3)", "refs/remotes/origin/HEAD") == branch

	def reference_of(self, branch: str) -> str:
		"""The local branch when there is one, else the one of the remotes."""
		return f"refs/heads/{branch}" if self.has_reference(f"refs/heads/{branch}") else self.remote_branch(branch)

	def remote_branch(self, branch: str) -> str:
		self.git("fetch", "--quiet", "--all")
		found = [f"{remote}/{branch}" for remote in self.git("remote").splitlines() if self.has_reference(f"refs/remotes/{remote}/{branch}")]
		if not found:
			raise ImageError(f"{self.folder} has no branch {branch}, nor do its remotes.")
		if len({self.git("rev-parse", name) for name in found}) > 1:
			raise ImageError(f"{branch} is not the same in {' and '.join(found)}. Create the local branch that you want first.")
		return found[0]

	def has_reference(self, reference: str) -> bool:
		return bool(self.git("for-each-ref", reference))


class Plexus:
	"""The program that makes and runs the images, with the version that the Pharo plugin uses."""

	def __init__(self, project: Path) -> None:
		self.project = project

	@cached_property
	def command(self) -> list[str]:
		try:
			plugin = json.loads(INSTALLED_PLUGINS.read_text())["plugins"][PHARO_PLUGIN][0]
			servers = json.loads((Path(plugin["installPath"]) / ".mcp.json").read_text())
			server = servers.get("mcpServers", servers)["pharo"]
			return [server["command"], *server["args"][:server["args"].index("mcp")]]
		except (OSError, LookupError, ValueError) as error:
			raise ImageError(f"The plugin {PHARO_PLUGIN} of Claude Code does not tell how to run PLexus ({error!r}).") from error

	def run(self, *arguments: str) -> str:
		try:
			result = subprocess.run([*self.command, "image", *arguments], capture_output=True, text=True)
		except FileNotFoundError as error:
			raise ImageError(f"{self.command[0]} is not installed.") from error
		if result.returncode:
			raise ImageError(self.error_message(result.stdout) or result.stderr.strip() or f"PLexus failed: image {arguments[0]}")
		return result.stdout

	def error_message(self, output: str) -> str:
		try:
			return json.loads(output)["error"]
		except (ValueError, LookupError, TypeError):
			return output.strip()

	def run_on(self, image: str, action: str, *arguments: str) -> str:
		return self.run(action, image, *arguments, "--project", str(self.project))

	def images(self) -> list[dict[str, Any]]:
		"""The images of the project, with their name, state and lastUsed."""
		return json.loads(self.run("list", "--project", str(self.project)))

	def state_of(self, name: str) -> str | None:
		"""Such as running or stopped, or None when there is no image with this name."""
		return next((image["state"] for image in self.images() if image["name"] == name), None)

	def stop_command(self, image: str) -> str:
		"""What to type in a shell to stop an image."""
		return shlex.join([*self.command, "image", "stop", image, "--project", str(self.project)])

	def newest_template(self, for_moose: bool) -> str:
		names = [template["name"] for template in json.loads(self.run("templates"))]
		start, mark = ("Moose Suite", "development") if for_moose else ("Pharo", "latest")
		found = next((name for name in names if name.startswith(start) and mark in name), None)
		if not found:
			raise ImageError(f"No template is the newest {start}. Choose one with --template: {', '.join(names)}.")
		return found

	def evaluate(self, image: str, code: str) -> Any:
		"""The answer of code that answers a JSON string."""
		output = self.run_on(image, "call", "evaluate", json.dumps({"code": code, "timeoutSeconds": LOADING_SECONDS}))
		# The first line is the answer, printed as a Smalltalk string. What the code wrote in the Transcript follows.
		return json.loads(output.splitlines()[0][1:-1].replace("''", "'"))


class ProjectImage:
	"""An image that has the code of a checkout."""

	def __init__(self, clone: Clone, checkout: Checkout, name: str | None) -> None:
		self.project_name = clone.main_folder.name
		self.checkout = checkout
		self.name = name or image_name(f"{self.project_name}-{checkout.branch}")
		self.plexus = Plexus(clone.main_folder)

	@property
	def default_template(self) -> str:
		return self.plexus.newest_template(self.checkout.is_moose_project)

	def create(self, template: str, fresh: bool, replace: bool) -> None:
		if state := self.plexus.state_of(self.name):
			if not replace:
				raise ImageError(f"The image {self.name} already exists. Use --replace to delete it first, or --name to make another one.")
			if state != "stopped":
				raise ImageError(f"The image {self.name} is {state}, so it is not replaced. Make sure that nobody uses it, then stop it with:\n{self.plexus.stop_command(self.name)}")
			self.plexus.run_on(self.name, "delete")
		self.plexus.run_on(self.name, "create", "--template", template, *(["--fresh"] if fresh else []))

	def load(self, groups: list[str]) -> dict[str, Any]:
		"""Load the project and save the image, which is then stopped, also when the project cannot be loaded."""
		arguments = [smalltalk_string(text) for text in (str(self.checkout.folder), self.checkout.source_folder, self.checkout.baseline(self.project_name))]
		script = f"(OpalCompiler new source: {smalltalk_string(str(LOADING_SCRIPT))} asFileReference contents withInternalLineEndings; evaluate)"
		code = f"STONJSON toString: ({script} value: {' value: '.join(arguments)} value: {{ {'. '.join(map(smalltalk_string, groups))} }})"
		self.plexus.run_on(self.name, "start")
		try:
			result = self.plexus.evaluate(self.name, code)
		except (ImageError, KeyboardInterrupt):
			self.plexus.run_on(self.name, "stop")
			raise
		self.plexus.run_on(self.name, "stop", "--save")
		return result

	def start(self, with_window: bool) -> None:
		self.plexus.run_on(self.name, "start", *(["--display", "interactive"] if with_window else []))


def print_result(image: ProjectImage, result: dict[str, Any]) -> None:
	if result["absent"]:
		print(f"Not in the image ({len(result['absent'])}): {', '.join(result['absent'])}")
	if result["different"]:
		print(f"{image.name} is saved and runs, but {len(result['different'])} of its {result['numberOfPackages']} packages differ from the files: {', '.join(result['different'])}")
	else:
		print(f"{image.name} is saved and runs. Its {result['numberOfPackages']} packages are the same as the files.")


def main() -> int:
	parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
	parser.add_argument("project", nargs="?", default=".", help="name, owner/name or path of a clone. By default, the one of the current folder")
	parser.add_argument("revision", nargs="?", help="branch, or number or address of a pull request. By default, the files as they are")
	parser.add_argument("--template", help="version of Pharo, or name of another template. By default, the newest Pharo, or the newest Moose for a project with the tag Moose")
	parser.add_argument("--fresh", action="store_true", help="download the template again instead of using the copy that PLexus keeps")
	parser.add_argument("--group", action="append", default=[], help="group or package of the baseline to load")
	parser.add_argument("--name", help="name of the image. By default, the project and the branch")
	parser.add_argument("--open", action="store_true", help="open the window of the image")
	parser.add_argument("--replace", action="store_true", help="delete the stopped image that has the same name first")
	options = parser.parse_args()
	try:
		clone = Clone.named(options.project)
		image = ProjectImage(clone, clone.checkout(options.revision) if options.revision else clone, options.name)
		template = options.template or image.default_template
		print(f"Creating {image.name} from {template}", flush=True)
		image.create(template, options.fresh, options.replace)
		print(f"Loading {image.checkout.description}", flush=True)
		try:
			result = image.load(options.group)
		except (ImageError, KeyboardInterrupt):
			print(f"The project is not loaded. {image.name} is kept, use --replace to try again.", file=sys.stderr)
			raise
		image.start(options.open)
	except ImageError as error:
		print(error, file=sys.stderr)
		return 2
	except KeyboardInterrupt:
		return 2
	print_result(image, result)
	if not options.open:
		print(f"It has no window. To stop it without saving:\n{image.plexus.stop_command(image.name)}")
	return 1 if result["different"] else 0


if __name__ == "__main__":
	sys.exit(main())
