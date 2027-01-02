#!/usr/bin/env python3
"""Delete what merged branches left on this computer: the local branches, their worktrees and their stopped images.

It first lists all that it would delete, then asks you. Nothing changes before your answer, and the branches of GitHub are never deleted.
A branch is merged when GitHub knows a merged pull request with its name that contains its last commit. This also finds the pull requests merged with a squash or a rebase.
If a merged branch is checked out in your clone, the clone goes to the main branch of the project, updated. An image opened on this clone then shows in Iceberg that it is out of sync.

These are always kept:
	- the main branch, the branches that pull requests target and those named like a version, such as Pharo14, dev or release
	- a branch with a commit that is not in the pull request, or that is also in an open one
	- a folder with files that are not committed (for a worktree, ignored files count too), and its branch
	- a running image and its branch. While an image of the project runs, the branches that are checked out are kept too
The images are those of the project named like the branch, as pharo-image does. An image can contain code that was never committed, and this program cannot see it: read the list.

Usage:
	after-merge                          (the project of the current folder)
	after-merge Spec Chanel              (clones of the GitRepositories folder)
	after-merge --all                    (all the clones of this folder)
	after-merge Spec --keep my-branch    (keep this branch with its worktree and its image. Can be repeated)
	after-merge Spec --yes               (do not ask)

It needs the command gh, connected to your account.
The exit status is 0 when all went well, also if you answer no, and 2 when a project could not be checked or cleaned.
"""
import argparse
import json
import re
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor
from dataclasses import dataclass, field
from typing import Any

from pharo_image import REPOSITORIES, Checkout, Clone, ImageError, Plexus, image_name

PROJECTS_AT_ONCE = 8
VERSION_BRANCH = re.compile(r"master|main|stable|releases?|dev(elop(ment)?)?([-_.]?v?\d.*)?|(pharo|moose|v)[-_.]?\d.*", re.IGNORECASE)


class GitHubRepository:
	"""A repository of GitHub, asked once about all the branches of a clone."""

	def __init__(self, owner: str, name: str, commits: dict[str, str]) -> None:
		"""The commits are the last ones of the local branches, by name of branch."""
		self.aliases = {branch: f"branch{number}" for number, branch in enumerate(commits)}
		questions = [f'''{alias}: object(oid: "{commits[branch]}") {{ ... on Commit {{ associatedPullRequests(first: 20) {{ nodes {{ number state headRefName baseRefName baseRepository {{ nameWithOwner }} }} }} }} }}
			{alias}Target: pullRequests(baseRefName: {json.dumps(branch)}) {{ totalCount }}''' for branch, alias in self.aliases.items()]
		query = f"{{ repository(owner: {json.dumps(owner)}, name: {json.dumps(name)}) {{ nameWithOwner parent {{ nameWithOwner }} defaultBranchRef {{ name }} {' '.join(questions)} }} }}"
		result = subprocess.run(["gh", "api", "graphql", "-f", f"query={query}"], capture_output=True, text=True)
		try:
			self.answer: dict[str, Any] = json.loads(result.stdout)["data"]["repository"]
			self.main_branch: str = self.answer["defaultBranchRef"]["name"]
		except (ValueError, LookupError, TypeError) as error:
			raise ImageError(f"GitHub does not answer about {owner}/{name}: {result.stderr.strip()}") from error

	def pull_requests(self, branch: str) -> list[dict[str, Any]]:
		"""Those that contain the last commit of the local branch."""
		commit = self.answer[self.aliases[branch]]
		return commit["associatedPullRequests"]["nodes"] if commit else []

	def receives(self, pull_request: dict[str, Any]) -> bool:
		"""Whether the pull request goes to this repository or to the one it was forked from. GitHub also answers those to its other forks."""
		names = [repository["nameWithOwner"] for repository in (self.answer, self.answer["parent"]) if repository]
		return pull_request["baseRepository"] is not None and pull_request["baseRepository"]["nameWithOwner"] in names

	def is_target(self, branch: str) -> bool:
		return self.answer[f"{self.aliases[branch]}Target"]["totalCount"] > 0


@dataclass
class MergedBranch:
	"""A local branch whose pull request is merged, with what was made for it."""
	name: str
	commit: str
	pull_request: str
	checkout: Checkout | None
	images: list[dict[str, Any]]


@dataclass
class Cleaning:
	"""What can be deleted for a clone."""
	clone: Clone
	kept_names: list[str]
	branches: list[MergedBranch] = field(default_factory=list)
	kept: list[str] = field(default_factory=list)
	"""The merged branches that stay, with the reason."""
	main_branch: str = ""
	problem: str = ""

	@property
	def title(self) -> str:
		return f"{self.clone.main_folder.parent.name}/{self.clone.main_folder.name}"

	def find(self) -> "Cleaning":
		"""Find the merged branches, without any change."""
		try:
			self.find_branches()
		except ImageError as error:
			self.problem = str(error)
		return self

	def find_branches(self) -> None:
		commits = dict(line.split() for line in self.clone.git("for-each-ref", "refs/heads", "--format=%(refname:lstrip=2) %(objectname)").splitlines())
		address = re.search(r"github\.com[:/]([^/]+)/(.+?)(?:\.git)?/?$", self.clone.git("remote", "get-url", "origin"))
		if not address:
			raise ImageError("Its remote origin is not on GitHub.")
		repository = GitHubRepository(address[1], address[2], commits)
		self.main_branch = repository.main_branch
		merged = {branch: found for branch in commits if (found := self.merged_pull_request(branch, repository))}
		if not merged:
			return
		images = self.plexus.images()
		for name, pull_request in merged.items():
			names = (image_name(name), image_name(f"{self.clone.main_folder.name}-{name}"))
			branch = MergedBranch(name, commits[name], pull_request, self.clone.existing_checkout(name), [image for image in images if image["name"] in names])
			if reason := self.reason_to_keep(branch, images):
				self.kept.append(f"{name}: {reason}")
			else:
				self.branches.append(branch)

	def merged_pull_request(self, branch: str, repository: GitHubRepository) -> str:
		"""The pull request that merged the branch, or nothing when the branch must stay."""
		found = repository.pull_requests(branch)
		if VERSION_BRANCH.fullmatch(branch) or branch == repository.main_branch or repository.is_target(branch) or any(pull_request["state"] == "OPEN" for pull_request in found):
			return ""
		# pharo-image names pr-12 the branch that it makes for the pull request 12
		return next((f"{pull_request['baseRepository']['nameWithOwner']}#{pull_request['number']}, merged in {pull_request['baseRefName']}" for pull_request in found
			if pull_request["state"] == "MERGED" and repository.receives(pull_request) and branch in (pull_request["headRefName"], f"pr-{pull_request['number']}")), "")

	def reason_to_keep(self, branch: MergedBranch, images: list[dict[str, Any]]) -> str:
		if branch.name in self.kept_names:
			return "you asked to keep it"
		if running := [image["name"] for image in branch.images if image["state"] != "stopped"]:
			return f"its image {running[0]} is not stopped"
		if not branch.checkout:
			lost_folder = self.clone.git("for-each-ref", f"refs/heads/{branch.name}", "--format=%(worktreepath)")
			return f"its worktree {lost_folder} no longer exists. Run git worktree prune in the clone, then try again" if lost_folder else ""
		if running := [image["name"] for image in images if image["state"] != "stopped"]:
			return f"it is checked out in {branch.checkout.folder} and images of the project run, which may use it: {', '.join(running)}"
		ignored = [] if self.is_in_clone(branch) else ["--ignored"]
		if files := branch.checkout.git("status", "--porcelain", *ignored).splitlines():
			return f"{branch.checkout.folder} has uncommitted files: {len(files)}"
		return ""

	@property
	def plexus(self) -> Plexus:
		return Plexus(self.clone.main_folder)

	def is_in_clone(self, branch: MergedBranch) -> bool:
		"""Whether the branch is checked out in the clone itself and not in a worktree."""
		return branch.checkout is not None and branch.checkout.folder == self.clone.main_folder

	def print_list(self) -> None:
		if not (self.branches or self.kept or self.problem):
			return
		print(f"\n{self.title}")
		if self.problem:
			print(f"  Not checked: {self.problem}")
		for branch in self.branches:
			print(f"  {branch.name} ({branch.pull_request})")
			if self.is_in_clone(branch):
				print(f"    the clone goes to {self.main_branch}, updated")
			elif branch.checkout:
				print(f"    worktree {branch.checkout.folder}")
			for image in branch.images:
				print(f"    image {image['name']}, last used on {image['lastUsed'][:10]}")
		for kept in self.kept:
			print(f"  Kept: {kept}")

	def delete(self) -> bool:
		"""Delete what was listed, and answer whether all of it is deleted."""
		complete = True
		for branch in self.branches:
			try:
				self.delete_branch(branch)
				print(f"{self.title}: deleted {branch.name}. To get it back: git branch {branch.name} {branch.commit[:12]}", flush=True)
			except ImageError as error:
				complete = False
				print(f"{self.title}: {branch.name} is not completely deleted. {error}", file=sys.stderr)
		return complete

	def delete_branch(self, branch: MergedBranch) -> None:
		# You can have worked on it since the list was made
		if self.clone.git("rev-parse", f"refs/heads/{branch.name}") != branch.commit:
			raise ImageError("It has new commits.")
		if self.is_in_clone(branch):
			self.go_to_main_branch()
		elif branch.checkout:
			# Git refuses when some files are not committed
			self.clone.git("worktree", "remove", str(branch.checkout.folder))
		self.clone.git("branch", "--quiet", "-D", branch.name)
		for image in branch.images:
			# PLexus refuses when the image runs
			self.plexus.run_on(image["name"], "delete")

	def go_to_main_branch(self) -> None:
		clone = Checkout(self.clone.main_folder)
		if clone.has_changes():
			raise ImageError("The clone has files that are not committed.")
		if self.clone.has_reference(f"refs/heads/{self.main_branch}"):
			# Git refuses when the local main branch has commits that origin does not have, and then the clone stays as it is
			clone.git("fetch", "--quiet", "origin", f"{self.main_branch}:{self.main_branch}")
			clone.git("switch", "--quiet", self.main_branch)
		else:
			clone.git("fetch", "--quiet", "origin", self.main_branch)
			clone.git("switch", "--quiet", "--create", self.main_branch, "--track", f"origin/{self.main_branch}")


def print_running_images(cleanings: list[Cleaning]) -> None:
	"""An image made from another folder can use a clone, and PLexus does not know it."""
	if any(branch.checkout for cleaning in cleanings for branch in cleaning.branches):
		running = [image["name"] for image in json.loads(cleanings[0].plexus.run("list")) if image["state"] != "stopped"]
		if running:
			print(f"\nThese images run. If one uses a clone or a worktree of the list, stop here and use --keep: {', '.join(running)}")


def confirmed() -> bool:
	try:
		return input("\nDelete all this, except what is kept? [y/N] ").strip().casefold() in ("y", "yes")
	except EOFError:
		print()
		return False


def main() -> int:
	parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
	parser.add_argument("projects", nargs="*", default=["."], help="names, owner/name or paths of clones. By default, the one of the current folder")
	parser.add_argument("--all", action="store_true", help=f"all the clones of {REPOSITORIES}")
	parser.add_argument("--keep", action="append", default=[], metavar="BRANCH", help="merged branch to keep")
	parser.add_argument("--yes", action="store_true", help="delete without asking")
	options = parser.parse_args()
	try:
		clones = [Clone(folder.parent) for folder in sorted(REPOSITORIES.glob("*/*/.git")) if folder.is_dir()] if options.all else [Clone.named(name) for name in options.projects]
		if options.all:
			print(f"Checking {len(clones)} clones, this takes about a minute", flush=True)
		with ThreadPoolExecutor(PROJECTS_AT_ONCE) as executor:
			cleanings = list(executor.map(Cleaning.find, [Cleaning(clone, options.keep) for clone in clones]))
		for cleaning in cleanings:
			cleaning.print_list()
		status = 2 if any(cleaning.problem for cleaning in cleanings) else 0
		number = sum(len(cleaning.branches) for cleaning in cleanings)
		if not number:
			print("\nNothing to delete.")
			return status
		print_running_images(cleanings)
		print(f"\nBranches to delete: {number}")
		if not (options.yes or confirmed()):
			print("Nothing is deleted.")
			return status
		return status if all([cleaning.delete() for cleaning in cleanings]) else 2
	except ImageError as error:
		print(error, file=sys.stderr)
		return 2
	except KeyboardInterrupt:
		print("\nInterrupted", file=sys.stderr)
		return 2


if __name__ == "__main__":
	sys.exit(main())
