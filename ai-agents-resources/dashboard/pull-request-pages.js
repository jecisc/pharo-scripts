// What the watcher read from GitHub, shared by the pages of pull requests and by the badge.
class GitHubData {
	static address = "pull-requests-data.js";
	static staleMinutes = 15;

	constructor() {
		this.actions = [];
		this.isRefreshing = false;
		this.refreshError = null;
		keepDataFresh(GitHubData.address, () => this.announce());
	}

	get content() {
		return { fetchedAt: null, error: null, pullRequests: [], approvedProjects: [], approvedPullRequests: [], ...window.pullRequestData };
	}

	// Call the action now, then each time the data are read again.
	whenRead(action) {
		this.actions.push(action);
		action();
	}

	announce() {
		this.actions.forEach(action => action());
	}

	// What is wrong with these data, or an empty text.
	get problem() {
		const { fetchedAt, error } = this.content;
		if (this.refreshError) return "Not refreshed: " + this.refreshError + ". Is the launch agent com.cyril.backlog-view running, and up to date?";
		if (error) return "GitHub could not be read: " + error;
		if (fetchedAt && Date.now() - new Date(fetchedAt) > GitHubData.staleMinutes * 60000) return "These data are old. Is the launch agent com.cyril.backlog-view running?";
		return "";
	}

	// Ask the watcher to read GitHub now.
	async refresh() {
		this.isRefreshing = true;
		this.refreshError = null;
		this.announce();
		try {
			// An error of GitHub is stored in the data, so only an unreachable or outdated watcher is reported here.
			const response = await fetch(watcherAddress + "/pull-requests/refresh", { method: "POST" });
			if (!response.ok && response.status !== 502) throw new Error("the watcher answered " + response.status);
			await reloadData(GitHubData.address);
		} catch (error) {
			this.refreshError = error.message;
		}
		this.isRefreshing = false;
		this.announce();
	}
}

// A page that lists pull requests, with one card for each of their states. A subclass answers its states, and what a line says of a pull request.
class GitHubPage extends ListPage {
	constructor(name, label, iconName, gitHub, list) {
		super(name, label, iconName, list, "Search pull requests");
		this.gitHub = gitHub;
		this.shownProblem = "";
	}

	build() {
		super.build();
		this.freshness = create("span");
		this.refreshButton = titled("Refresh now", button("refresh", () => this.gitHub.refresh(), icon("refresh"), create("span", "visually-hidden", "Refresh now")));
		this.panel.append(create("div", "freshness", this.freshness, this.refreshButton));
		this.gitHub.whenRead(() => this.showData());
	}

	// The list is only drawn again when the data changed, to keep the selected text.
	showData() {
		const { fetchedAt } = this.gitHub.content;
		this.refreshButton.disabled = this.gitHub.isRefreshing;
		this.freshness.textContent = fetchedAt ? "Read from GitHub " + age(fetchedAt) : "Not read from GitHub yet";
		if (this.gitHub.isRefreshing) this.freshness.textContent = "Refreshing...";
		if (this.gitHub.problem !== this.shownProblem) {
			this.shownProblem = this.gitHub.problem;
			this.showMessage(this.shownProblem, this.shownProblem !== "");
		}
		if (this.shownDate === fetchedAt) return;
		this.shownDate = fetchedAt;
		this.list.items = this.sorted(this.pullRequests);
		this.list.forgetMissingValues(this.list.items);
		this.update();
	}

	// The projects that the filter always shows.
	get followedProjects() {
		return [];
	}

	stateOf(pullRequest) {
		return this.states.find(({ name }) => name === this.stateNameOf(pullRequest));
	}

	// In the order of the states, then the last updated first.
	sorted(pullRequests) {
		const rank = pullRequest => this.states.indexOf(this.stateOf(pullRequest));
		return pullRequests.toSorted((first, second) => rank(first) - rank(second) || second.updatedAt.localeCompare(first.updatedAt));
	}

	// The name without the owner, except when two owners have a project of this name.
	projectName(project) {
		const name = project.split("/")[1];
		const projects = new Set([...this.followedProjects, ...this.list.items.map(({ repository }) => repository)]);
		return [...projects].some(other => other !== project && other.endsWith("/" + name)) ? project : name;
	}

	projectFilter() {
		return this.filterSection("Project", "project", this.list.options("project", this.followedProjects), project => [titled(project, create("span", "label", this.projectName(project)))]);
	}

	cards(pullRequests) {
		return [...Map.groupBy(pullRequests, pullRequest => this.stateOf(pullRequest))].map(([{ status, label }, members]) =>
			create("div", "group status-" + status, create("h3", "", statusMark(status), label, countMark(members.length)), ...members.map(pullRequest => this.row(pullRequest))));
	}

	row(pullRequest) {
		const reference = create("span", "reference", this.referenceOf(pullRequest));
		const dates = new Date(pullRequest.updatedAt).toLocaleString() + "\nOpened " + age(pullRequest.createdAt);
		return create("div", "row",
			create("div", "title", titled(pullRequest.title, textOrLink(pullRequest.title, pullRequest.url)), titled(pullRequest.repository + "#" + pullRequest.number, reference)),
			...this.cells(pullRequest),
			titled(dates, create("span", "age", age(pullRequest.updatedAt).replace(" ago", ""))));
	}

	referenceOf({ repository, number }) {
		return this.projectName(repository) + "#" + number;
	}

	reviewMark({ author, state, url }) {
		const [iconName, text] = { APPROVED: ["passed", "approved"], CHANGES_REQUESTED: ["changes", "requested changes"], COMMENTED: ["answer", "commented"] }[state] || ["other", "was dismissed"];
		return titled(author + " " + text, iconLink(iconName, author, url, "mark " + state.toLowerCase().replace("_", "-")));
	}
}

// The open pull requests of the user, with what to do next for each of them.
class PullRequestsPage extends GitHubPage {
	emptyText = "No open pull request.";
	states = ["ready", "answer", "failed", "conflict", "other", "unreviewed", "running"].map(status => ({ name: status, status, label: statusLabels[status] }));
	groups = [{ name: "todo", label: "Your turn" }, { name: "waiting", label: "Waiting for others" }, { name: "draft", label: "Drafts" }];

	constructor(name, label, iconName, gitHub) {
		super(name, label, iconName, gitHub, new FilteredList(
			{ status: ({ status }) => [status], project: ({ repository }) => [repository] },
			({ title, repository, number, reviews, todo, waiting }) => [title, repository + "#" + number, ...reviews.map(({ author }) => author), ...[...todo, ...waiting].map(({ text }) => text)].join(" ")));
	}

	get badge() {
		return this.pullRequests.filter(({ group }) => group === "todo").length;
	}

	get pullRequests() {
		return this.gitHub.content.pullRequests;
	}

	stateNameOf({ status }) {
		return status;
	}

	// All the statuses are always there: they are also the legend of the colors.
	filterSections() {
		return [this.statusFilter(this.list.options("status", this.states.map(({ name }) => name))), this.projectFilter()];
	}

	rows(pullRequests) {
		const members = Map.groupBy(pullRequests, ({ group }) => group);
		return this.groups.filter(({ name }) => members.has(name)).map(({ name, label }) => create("section", "", create("h2", "", label, countMark(members.get(name).length)), ...this.cards(members.get(name))));
	}

	cells(pullRequest) {
		return [
			create("div", "notes", ...this.notesOf(pullRequest)),
			create("div", "reviews", ...pullRequest.reviews.map(review => this.reviewMark(review))),
			create("div", "checks", ...this.checkMarks(pullRequest))
		];
	}

	// The next steps, without those that the marks of the checks already tell.
	notesOf(pullRequest) {
		const isUseful = ({ text }) => !/failed checks?$|^Checks are running$/.test(text);
		return [
			...pullRequest.todo.filter(isUseful).map(({ text, url }) => titled(text, textOrLink(text, url || pullRequest.url, "note step"))),
			...pullRequest.waiting.filter(isUseful).map(({ text, url }) => titled(text, textOrLink(text, url, "note")))
		];
	}

	// The checks by state, each as an icon and a number that leads to them.
	checkMarks(pullRequest) {
		if (pullRequest.checks.length === 0) return ["No check"];
		const checksByState = Map.groupBy(pullRequest.checks, ({ state }) => state);
		return ["failed", "running", "passed"].filter(state => checksByState.has(state)).map(state => {
			const checks = checksByState.get(state);
			const address = checks.length === 1 ? checks[0].url : pullRequest.url + "/checks";
			return titled(checks.length + " " + state + ":\n" + checks.map(({ name }) => name).join("\n"), iconLink(state, String(checks.length), address, "mark " + state));
		});
	}
}

// The pull requests of the followed projects that are approved and whose CI is green.
class ApprovedPullRequestsPage extends GitHubPage {
	emptyText = "No open pull request is approved with a green CI.";
	states = [
		{ name: "MERGEABLE", status: "ready", label: "No conflict" },
		{ name: "CONFLICTING", status: "conflict", label: "Conflicts" },
		{ name: "DRAFT", status: "other", label: "Draft" },
		{ name: "UNKNOWN", status: "other", label: "GitHub is still looking for conflicts" }
	];

	constructor(name, label, iconName, gitHub) {
		super(name, label, iconName, gitHub, new FilteredList(
			{ project: ({ repository }) => [repository] },
			({ title, repository, number, author, approvals }) => [title, repository + "#" + number, author, ...approvals.map(approval => approval.author)].join(" ")));
	}

	get pullRequests() {
		return this.gitHub.content.approvedPullRequests;
	}

	get followedProjects() {
		return this.gitHub.content.approvedProjects;
	}

	stateNameOf({ isDraft, mergeable }) {
		return isDraft ? "DRAFT" : mergeable;
	}

	filterSections() {
		return [this.projectFilter()];
	}

	rows(pullRequests) {
		return this.cards(pullRequests);
	}

	// The project has its own column.
	referenceOf({ number }) {
		return "#" + number;
	}

	cells({ repository, author, approvals }) {
		return [
			titled(repository, create("div", "project", this.projectName(repository))),
			create("div", "notes", "by " + author),
			create("div", "reviews", ...approvals.map(approval => this.reviewMark({ ...approval, state: "APPROVED" })))
		];
	}
}
