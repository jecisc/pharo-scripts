// PROTOTYPE, look B: columns that say what to do, with a card for each pull request or task, and the details of a task in a window over the board.
class BoardLook extends Look {
	constructor() {
		super();
		this.unfolded = new Set();
		this.columnKey = null;
	}

	build() {
		const main = create("main", this.page.name);
		const header = create("header", "", this.navigation("pages"));
		if (this.list) {
			this.toolbar = create("div", "toolbar");
			this.content = create("div", "content");
			this.window = create("dialog");
			this.window.addEventListener("click", event => { if (event.target === this.window) this.window.close(); });
			this.window.addEventListener("close", () => { this.openTask = null; });
			header.append(this.searchField());
			main.append(this.toolbar, this.content, this.window);
		} else main.append(this.monitorFrame());
		if (this.showsGitHub) header.append(this.freshness());
		this.root.replaceChildren(header, main);
	}

	update() {
		const views = { "pull-requests": this.showPullRequests, "approved-pull-requests": this.showApproved, backlog: this.showTasks };
		views[this.page.name].call(this);
		if (!this.content.querySelector(".card")) this.content.replaceChildren(this.emptyMessage());
		if (this.openTask) this.showWindow(this.openTask);
	}

	projectChips(order) {
		const all = button("chip", () => { this.list.chosen.project = null; this.update(); }, "All projects");
		all.setAttribute("aria-pressed", String(!this.list.chosen.project));
		return create("div", "chips", all, ...this.filterButtons("chip", "project", this.list.options("project", order), shortName));
	}

	column(status, heading, cards, weight) {
		const column = create("section", "column status-" + status, create("h3", "", ...heading, countMark(cards.length)), create("div", "cards", ...cards));
		column.style.setProperty("--weight", weight || 1);
		return column;
	}

	showPullRequests() {
		this.toolbar.replaceChildren(this.projectChips());
		this.content.replaceChildren(...this.groupedPullRequests.map(({ label, count, statuses }) => {
			const columns = statuses.map(({ status, pullRequests }) => this.column(status, [statusMark(status), statusLabels[status]], pullRequests.map(pullRequest => this.pullRequestCard(pullRequest))));
			const half = create("section", "half", create("h2", "", label, countMark(count)), create("div", "columns", ...columns));
			half.style.setProperty("--columns", columns.length);
			return half;
		}));
	}

	pullRequestCard(pullRequest) {
		const people = pullRequest.reviews.map(review => this.person(review));
		const marks = create("div", "marks", ...people, ...checkMarks(pullRequest), ageMark(pullRequest));
		return create("article", "card status-" + pullRequest.status, create("p", "reference", reference(pullRequest)), create("h4", "", textOrLink(pullRequest.title, pullRequest.url)), create("div", "notes", ...notesOf(pullRequest)), marks);
	}

	// A reviewer as initials, with the verdict in the corner.
	person(review) {
		const mark = reviewMark(review);
		const initials = review.author.split(/[-_]/).map(part => part.charAt(0)).join("").toUpperCase();
		mark.className = "person " + review.state.toLowerCase().replace("_", "-");
		mark.replaceChildren(initials.length > 1 ? initials.slice(0, 2) : review.author.slice(0, 2), create("span", "verdict", mark.querySelector(".icon")), create("span", "visually-hidden", mark.title));
		return mark;
	}

	showApproved() {
		this.toolbar.replaceChildren(this.projectChips(gitHub.approvedProjects));
		const states = [["ready", "No conflict"], ["conflict", "Conflicts"], ["running", "GitHub is still looking for conflicts"], ["other", "Draft"]];
		const columns = states.flatMap(([status, label]) => {
			const pullRequests = this.approved.visible.filter(pullRequest => mergeState(pullRequest).status === status);
			if (pullRequests.length === 0 && !["ready", "conflict"].includes(status)) return [];
			return [this.column(status, [statusMark(status), label], pullRequests.map(pullRequest => {
				const people = pullRequest.approvals.map(({ author, url }) => this.person({ author, url, state: "APPROVED" }));
				return create("article", "card status-" + status, create("p", "reference", reference(pullRequest) + " by " + pullRequest.author), create("h4", "", textOrLink(pullRequest.title, pullRequest.url)), create("div", "marks", ...people, ageMark(pullRequest)));
			}))];
		});
		this.content.replaceChildren(create("div", "columns", ...columns));
	}

	// The cross-session tasks have few priorities, and nearly all the tasks of Claude are open.
	get taskColumns() {
		return this.columnKey || (this.tasks.chosen.source === "Claude tasks" ? "priority" : "status");
	}

	showTasks() {
		const key = this.taskColumns;
		const keyField = this.choiceField("Columns", [["status", "Columns by status"], ["priority", "Columns by priority"], ["difficulty", "Columns by difficulty"]].map(([value, label]) => new Option(label, value)), key, value => { this.columnKey = value; });
		const filters = [["status", "Any status", taskStatuses], ["tag", "Any tag"], ["priority", "Any priority", levels.priority], ["difficulty", "Any difficulty", levels.difficulty]].filter(([name]) => name !== key);
		this.toolbar.replaceChildren(create("div", "chips", ...this.sourceButtons("chip")), create("div", "fields", ...filters.map(([name, label, order]) => this.filterField(name, label, order)), this.sortField(), keyField));
		// The columns already show every value of their key: a filter on it, chosen before, is not applied.
		const visible = this.tasks.visibleWithout(key);
		const order = key === "status" ? taskStatuses : [...levels[key]].reverse();
		const values = this.tasks.options(key, order).map(({ value }) => value).concat("");
		const columns = values.flatMap(value => {
			const tasks = visible.filter(task => (task[key] || "") === value);
			if (tasks.length === 0 && value !== "done") return [];
			const status = key === "status" ? value : "other";
			const heading = key === "status" ? [statusMark(value), statusLabels[value]] : [value ? levelMark(key, value) : "No " + key];
			const column = this.column(status, heading, this.tasks.treeOf(tasks).map(node => this.taskCard(node, key)), Math.ceil(Math.min(tasks.length, 30) / 10));
			column.querySelector(".count").textContent = tasks.length;
			this.acceptDrops(column, task => { task[key] = value; });
			return [column];
		});
		this.content.replaceChildren(create("div", "columns", ...columns));
	}

	// A card dropped on a column takes the value of the column.
	acceptDrops(column, action) {
		column.addEventListener("dragover", event => { event.preventDefault(); column.classList.add("target"); });
		column.addEventListener("dragleave", event => { if (!column.contains(event.relatedTarget)) column.classList.remove("target"); });
		column.addEventListener("drop", event => { event.preventDefault(); action(this.draggedTask); this.update(); });
	}

	taskCard({ task, children }, key) {
		const parent = this.tasks.parentOf(task);
		const subtasks = this.tasks.childrenOf(task);
		const isUnfolded = this.unfolded.has(task.id);
		const title = button("open", () => this.showWindow(task), create("span", "", richText(task.title)));
		const details = [...this.tasks.ownTagsOf(task).map(tag => this.tagButton(tag)), ...(key === "priority" ? [] : [levelMark("priority", task.priority)]), ...(key === "difficulty" || !task.difficulty ? [] : [create("span", "difficulty", task.difficulty)])];
		const card = create("article", "card status-" + task.status, create("p", "reference", task.id, ...(parent ? [create("span", "parent", " in " + parent.title)] : [])), create("h4", "", ...(key === "status" ? [] : [statusIcon(task.status)]), title), create("div", "marks", ...details));
		if (subtasks.length > 0) {
			const fold = button("fold", () => { if (!this.unfolded.delete(task.id)) this.unfolded.add(task.id); this.update(); }, icon("chevron"), this.progress(task));
			fold.setAttribute("aria-expanded", String(isUnfolded));
			card.append(fold);
			if (isUnfolded) card.append(this.subtaskList(children));
		}
		card.draggable = true;
		card.addEventListener("dragstart", () => { this.draggedTask = task; });
		return card;
	}

	subtaskList(nodes) {
		return create("ul", "subtasks", ...nodes.map(({ task, children }) => {
			const line = create("li", "", statusIcon(task.status), button("open", () => this.showWindow(task), create("span", "", richText(task.title))));
			if (children.length > 0) line.append(this.subtaskList(children));
			return line;
		}));
	}

	showWindow(task) {
		this.openTask = task;
		const parent = this.tasks.parentOf(task);
		const otherFields = Object.keys(task).filter(name => !mainFields.includes(name) && !fieldsShownElsewhere.includes(name));
		const close = button("close", () => this.window.close(), icon("close"));
		close.setAttribute("aria-label", "Close");
		const facts = create("div", "marks", ...this.tasks.tagsOf(task).map(tag => create("span", "tag", tagDot(tag), tag)), levelMark("priority", task.priority), create("span", "difficulty", task.difficulty || ""));
		const subtasks = this.tasks.treeOf(this.tasks.childrenOf(task));
		this.window.replaceChildren(create("div", "sheet",
			create("p", "reference", task.id, ...(parent ? [" in ", button("open", () => this.showWindow(parent), parent.title)] : []), close),
			create("h2", "", richText(task.title)), facts, create("div", "actions", ...this.statusButtons(task), this.todayButton(task)),
			fieldList("main-fields", task, mainFields), fieldList("other-fields", task, otherFields),
			...(subtasks.length > 0 ? [create("h3", "", "Subtasks", this.progress(task)), this.subtaskList(subtasks)] : [])));
		if (!this.window.open) this.window.showModal();
	}
}

new BoardLook().start();
