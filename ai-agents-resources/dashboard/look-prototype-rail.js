// PROTOTYPE, look A: the pages and their filters in a rail at the side, and compact lists with one line for each pull request or task.
class RailLook extends Look {
	build() {
		const main = create("main", this.page.name);
		const rail = create("aside", "", this.navigation("pages"));
		if (this.list) {
			this.filters = create("div", "filters");
			this.heading = create("h1");
			this.tools = create("div", "tools");
			this.content = create("div", "content");
			const foldedFilters = create("details", "", create("summary", "", "Filters"), this.filters);
			foldedFilters.open = matchMedia("(min-width: 900px)").matches;
			rail.append(foldedFilters);
			main.append(create("header", "", this.heading, this.tools, this.searchField()), this.content);
		} else main.append(this.monitorFrame());
		if (this.showsGitHub) rail.append(this.freshness());
		this.root.replaceChildren(rail, main);
	}

	update() {
		const views = { "pull-requests": this.showPullRequests, "approved-pull-requests": this.showApproved, backlog: this.showTasks };
		views[this.page.name].call(this);
		if (this.content.childElementCount === 0) this.content.append(this.emptyMessage());
	}

	filterList(label, key, options, labelOf) {
		return create("section", "", create("h2", "", label), ...this.filterButtons("filter", key, options, labelOf));
	}

	statusFilter(options) {
		return this.filterList("Status", "status", options, status => [statusMark(status), create("span", "label", statusLabels[status])]);
	}

	projectFilter(order) {
		return this.filterList("Project", "project", this.list.options("project", order), project => titled(project, create("span", "label", shortName(project))));
	}

	showPullRequests() {
		this.heading.textContent = "Pull requests";
		this.filters.replaceChildren(this.statusFilter(this.pullRequests.options("status", pullRequestStatuses)), this.projectFilter());
		this.content.replaceChildren(...this.groupedPullRequests.map(({ label, count, statuses }) => create("section", "", create("h2", "", label, countMark(count)), ...statuses.map(({ status, pullRequests }) =>
			create("div", "group status-" + status, create("h3", "", statusMark(status), statusLabels[status], countMark(pullRequests.length)), ...pullRequests.map(pullRequest => this.pullRequestRow(pullRequest)))))));
	}

	pullRequestRow(pullRequest) {
		return create("div", "row",
			create("div", "title", textOrLink(pullRequest.title, pullRequest.url), create("span", "reference", reference(pullRequest))),
			create("div", "notes", ...notesOf(pullRequest)),
			create("div", "reviews", ...pullRequest.reviews.map(reviewMark)),
			create("div", "checks", ...checkMarks(pullRequest)),
			ageMark(pullRequest));
	}

	showApproved() {
		this.heading.textContent = "Approved on Pharo";
		this.filters.replaceChildren(this.projectFilter(gitHub.approvedProjects));
		this.content.replaceChildren(...this.approved.visible.map(pullRequest => {
			const { status, label } = mergeState(pullRequest);
			const approvals = pullRequest.approvals.map(({ author, url }) => reviewMark({ author, url, state: "APPROVED" }));
			return create("div", "group status-" + status, create("div", "row",
				create("div", "title", textOrLink(pullRequest.title, pullRequest.url), create("span", "reference", reference(pullRequest))),
				create("div", "notes", create("span", "note", "by " + pullRequest.author)),
				create("div", "reviews", ...approvals),
				create("div", "checks", create("span", "state", statusMark(status), label)),
				ageMark(pullRequest)));
		}));
	}

	showTasks() {
		const visible = this.tasks.visible;
		const tree = this.tasks.treeOf(visible);
		const foldable = visible.filter(task => this.tasks.childrenOf(task).length > 0);
		const allFolded = foldable.every(task => this.tasks.collapsed.has(task.id));
		const foldAll = button("plain", () => { foldable.forEach(task => this.tasks.collapsed[allFolded ? "delete" : "add"](task.id)); this.update(); }, allFolded ? "Unfold all" : "Fold all");
		this.heading.replaceChildren(this.tasks.chosen.source, countMark(visible.length));
		this.tools.replaceChildren(...(foldable.length > 0 ? [foldAll] : []), this.sortField());
		const tags = this.tasks.options("tag");
		const shownTags = this.showsAllTags ? tags : tags.slice(0, 8);
		const tagFilter = this.filterList("Tag", "tag", shownTags, tag => [tagDot(tag), create("span", "label", tag)]);
		if (tags.length > 8) tagFilter.append(button("filter more", () => { this.showsAllTags = !this.showsAllTags; this.update(); }, this.showsAllTags ? "Show fewer" : "Show all " + tags.length));
		const levelFilter = kind => this.filterList(kind === "priority" ? "Priority" : "Difficulty", kind, this.tasks.options(kind, [...levels[kind]].reverse()), value => levelMark(kind, value));
		this.filters.replaceChildren(create("section", "", ...this.sourceButtons("filter")), this.statusFilter(this.tasks.usedOptions("status", taskStatuses)), levelFilter("priority"), levelFilter("difficulty"), tagFilter);
		this.content.replaceChildren(...this.taskRows(tree, 0));
	}

	taskRows(nodes, depth) {
		return nodes.flatMap(({ task, children }) => {
			const rows = [this.taskRow(task, children, depth)];
			if (this.openTask === task) rows.push(this.taskDetails(task));
			return this.tasks.collapsed.has(task.id) ? rows : [...rows, ...this.taskRows(children, depth + 1)];
		});
	}

	taskRow(task, children, depth) {
		const isCollapsed = this.tasks.collapsed.has(task.id);
		const fold = children.length === 0 ? create("span", "fold") : button("fold", () => { this.tasks.toggle(task); this.update(); }, icon("chevron"));
		if (children.length > 0) {
			fold.setAttribute("aria-expanded", String(!isCollapsed));
			fold.setAttribute("aria-label", "Subtasks of " + task.title);
		}
		const title = button("title", () => { this.openTask = this.openTask === task ? null : task; this.update(); }, create("span", "", richText(task.title)));
		title.setAttribute("aria-expanded", String(this.openTask === task));
		const row = create("div", "row task status-" + task.status + (this.openTask === task ? " opened" : ""),
			create("div", "name", fold, statusIcon(task.status), title, ...(this.tasks.childrenOf(task).length > 0 ? [this.progress(task)] : [])),
			create("div", "tags", ...this.tasks.ownTagsOf(task).map(tag => this.tagButton(tag))),
			levelMark("priority", task.priority),
			create("span", "difficulty", task.difficulty || ""),
			create("span", "identifier", task.id));
		row.style.setProperty("--depth", depth);
		return row;
	}

	taskDetails(task) {
		const otherFields = Object.keys(task).filter(name => !mainFields.includes(name) && !fieldsShownElsewhere.includes(name));
		return create("div", "details", create("div", "actions", ...this.statusButtons(task), this.todayButton(task)), create("div", "fields", fieldList("main-fields", task, mainFields), fieldList("other-fields", task, otherFields)));
	}
}

new RailLook().start();
