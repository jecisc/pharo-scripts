// PROTOTYPE, look C: a list at the left, and everything about the selected pull request or task at the right.
class ReaderLook extends Look {
	constructor() {
		super();
		this.selection = {};
		document.addEventListener("keydown", event => {
			const step = { ArrowUp: -1, ArrowDown: 1 }[event.key];
			if (!step || !this.list || event.target.closest("input, select")) return;
			event.preventDefault();
			const items = [...this.lineOf.keys()];
			const next = items[items.indexOf(this.selected) + step];
			if (next) this.select(next);
		});
	}

	build() {
		this.main = create("main", this.page.name);
		const header = create("header", "", this.navigation("pages"));
		if (this.showsGitHub) header.append(this.freshness());
		if (this.list) {
			this.toolbar = create("div", "toolbar");
			this.lines = create("div", "lines");
			this.detail = create("article", "detail");
			this.main.append(create("div", "finder", this.searchField(), ...(this.list === this.tasks ? [this.sortField()] : [])), this.toolbar, this.lines, this.detail);
		} else this.main.append(this.monitorFrame());
		this.root.replaceChildren(header, this.main);
	}

	update() {
		this.lineOf = new Map();
		const views = { "pull-requests": this.showPullRequests, "approved-pull-requests": this.showApproved, backlog: this.showTasks };
		views[this.page.name].call(this);
		if (this.lineOf.size === 0) this.lines.replaceChildren(this.emptyMessage());
		this.showSelected();
	}

	// The first line is selected when the filters hide the chosen one.
	get selected() {
		const chosen = this.selection[this.page.name];
		return this.lineOf.has(chosen) ? chosen : this.lineOf.keys().next().value;
	}

	select(item) {
		const isHidden = !this.lineOf.has(item);
		if (!isHidden) this.lineOf.get(this.selected).removeAttribute("aria-current");
		this.selection[this.page.name] = item;
		if (isHidden) this.reveal(item);
		else this.showSelected();
		this.detail.scrollTop = 0;
		this.main.classList.add("showing-detail");
	}

	// The parent or a subtask of the selected task can be out of the list.
	reveal(task) {
		this.tasks.chooseSource(task.source);
		this.tasks.search = "";
		this.tasks.collapsed.clear();
		this.open();
	}

	showSelected() {
		const item = this.selected;
		if (!item) return this.detail.replaceChildren();
		const line = this.lineOf.get(item);
		line.setAttribute("aria-current", "true");
		line.scrollIntoView({ block: "nearest" });
		const back = button("plain back", () => this.main.classList.remove("showing-detail"), icon("back"), "Back to the list");
		this.detail.replaceChildren(back, ...(item.repository ? this.pullRequestDetail(item) : this.taskDetail(item)));
	}

	projectChips(order) {
		const all = button("chip", () => { this.list.chosen.project = null; this.update(); }, "All projects");
		all.setAttribute("aria-pressed", String(!this.list.chosen.project));
		return [all, ...this.filterButtons("chip", "project", this.list.options("project", order), shortName)];
	}

	line(item, status, ...children) {
		const line = button("line status-" + status, () => this.select(item), statusIcon(status), ...children);
		this.lineOf.set(item, line);
		return line;
	}

	pullRequestLine(pullRequest, status, note) {
		return this.line(pullRequest, status, create("span", "title", pullRequest.title), create("span", "under", create("b", "", note), reference(pullRequest)), ageMark(pullRequest));
	}

	showPullRequests() {
		this.toolbar.replaceChildren(...this.projectChips());
		this.lines.replaceChildren(...this.groupedPullRequests.flatMap(({ label, count, statuses }) => [create("h2", "", label, countMark(count)), ...statuses.flatMap(({ status, pullRequests }) =>
			pullRequests.map(pullRequest => this.pullRequestLine(pullRequest, status, statusLabels[status])))]));
	}

	showApproved() {
		this.toolbar.replaceChildren(...this.projectChips(gitHub.approvedProjects));
		this.lines.replaceChildren(...this.approved.visible.map(pullRequest => this.pullRequestLine(pullRequest, mergeState(pullRequest).status, "by " + pullRequest.author)));
	}

	showTasks() {
		const filters = [["status", "Any status", taskStatuses], ["tag", "Any tag"], ["priority", "Any priority", levels.priority], ["difficulty", "Any difficulty", levels.difficulty]];
		this.toolbar.replaceChildren(...this.sourceButtons("chip"), ...filters.map(([key, label, order]) => this.filterField(key, label, order)));
		this.lines.replaceChildren(...this.taskLines(this.tasks.treeOf(this.tasks.visible), 0));
	}

	taskLines(nodes, depth) {
		return nodes.flatMap(({ task, children }) => {
			const isCollapsed = this.tasks.collapsed.has(task.id);
			const subtasks = this.tasks.childrenOf(task);
			const node = create("div", "node", this.line(task, task.status, create("span", "title", richText(task.title)), subtasks.length > 0 ? this.progress(task) : create("span", "under", task.id)));
			node.style.setProperty("--depth", depth);
			if (children.length > 0) {
				const fold = button("fold", () => { this.tasks.toggle(task); this.update(); }, icon("chevron"));
				fold.setAttribute("aria-expanded", String(!isCollapsed));
				fold.setAttribute("aria-label", "Subtasks of " + task.title);
				node.prepend(fold);
			}
			return isCollapsed ? [node] : [node, ...this.taskLines(children, depth + 1)];
		});
	}

	// A titled part of the detail, left out when it has no content.
	part(label, className, children) {
		return children.length === 0 ? [] : [create("section", "", create("h3", "", label), create("div", className, ...children))];
	}

	pullRequestDetail(pullRequest) {
		const isMine = Boolean(pullRequest.status);
		const { status, label } = isMine ? { status: pullRequest.status, label: statusLabels[pullRequest.status] } : mergeState(pullRequest);
		const approvals = (pullRequest.approvals || []).map(({ author, url }) => ({ author, url, state: "APPROVED" }));
		const checks = ["failed", "running", "passed"].flatMap(state => (pullRequest.checks || []).filter(check => check.state === state));
		const waiting = (pullRequest.waiting || []).map(step => textOrLink(step.text, step.url));
		const steps = (pullRequest.todo || []).map(step => textOrLink(step.text, step.url, "action"));
		return [
			create("p", "state", statusMark(status), label),
			create("h1", "", pullRequest.title),
			create("p", "facts", reference(pullRequest) + (isMine ? "" : " by " + pullRequest.author) + ", opened " + age(pullRequest.createdAt) + ", updated " + age(pullRequest.updatedAt)),
			create("div", "actions", ...steps, textOrLink(create("span", "", icon("external"), "Open on GitHub"), pullRequest.url, "action")),
			...this.part("Waiting for others", "sentences", waiting),
			...this.part("Reviews", "marks", [...(pullRequest.reviews || []), ...approvals].map(reviewMark)),
			...this.part("Checks", "checks", checks.map(check => iconLink(check.state, check.name, check.url, "mark " + check.state)))
		];
	}

	taskDetail(task) {
		const parent = this.tasks.parentOf(task);
		const subtasks = this.tasks.childrenOf(task);
		const otherFields = Object.keys(task).filter(name => !mainFields.includes(name) && !fieldsShownElsewhere.includes(name));
		return [
			create("p", "facts", task.id, ...(parent ? [" in ", button("relative", () => this.select(parent), parent.title)] : [])),
			create("h1", "", richText(task.title)),
			create("div", "marks", ...this.tasks.tagsOf(task).map(tag => this.tagButton(tag)), levelMark("priority", task.priority), create("span", "difficulty", task.difficulty || "")),
			create("div", "actions", ...this.statusButtons(task), this.todayButton(task)),
			fieldList("main-fields", task, mainFields),
			...this.part("Subtasks", "subtasks", subtasks.map(subtask => button("relative", () => this.select(subtask), statusIcon(subtask.status), create("span", "", richText(subtask.title))))),
			fieldList("other-fields", task, otherFields)
		];
	}
}

new ReaderLook().start();
