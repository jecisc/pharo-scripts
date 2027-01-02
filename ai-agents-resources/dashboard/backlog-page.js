const taskSources = ["Cross-session tasks", "Claude tasks", "Archive"];
const taskStatuses = ["open", "in-progress", "waiting-review", "done", "wontfix"];
const levels = { priority: ["low", "medium", "high"], difficulty: ["easy", "medium", "hard"] };
const sortLabels = { id: "Sort by ID", title: "Sort by title", status: "Sort by status", tags: "Sort by tag", priority: "Sort by priority", difficulty: "Sort by difficulty" };

// The tasks of the backlogs, as a tree: a task is under its parent when both are visible.
class TaskList extends FilteredList {
	constructor() {
		super({
			source: ({ source }) => [source],
			status: ({ status }) => [status],
			priority: ({ priority }) => [priority].filter(Boolean),
			difficulty: ({ difficulty }) => [difficulty].filter(Boolean),
			tag: ({ tags }) => (tags || "").split(",").map(tag => tag.trim()).filter(Boolean)
		}, ({ id, title, summary, area, tags }) => [id, title, summary, area, tags].join(" "));
		this.chosen.source = taskSources[0];
		this.sort = { key: "id", direction: "asc" };
		this.opened = new Set();
		this.folded = new Set();
	}

	// There is always a source, so it does not count as a filter.
	get filterKeys() {
		return super.filterKeys.filter(key => key !== "source");
	}

	get sourceTasks() {
		return this.items.filter(({ source }) => source === this.chosen.source);
	}

	get total() {
		return this.sourceTasks.length;
	}

	get isSearching() {
		return this.searchedText !== "";
	}

	// Another source keeps the other filters, except a value that none of its tasks has.
	choose(key, value) {
		if (key !== "source") {
			super.choose(key, value);
			return;
		}
		this.chosen.source = value;
		this.forgetMissingValues(this.sourceTasks);
	}

	tagsOf(task) {
		return this.valuesOf.tag(task);
	}

	// The tags that a task does not share with its parent.
	ownTagsOf(task) {
		const parent = this.items.find(({ id }) => id === task.parent);
		return this.tagsOf(task).filter(tag => !parent || !this.tagsOf(parent).includes(tag));
	}

	// All of them, also those that are in another source or not visible.
	subtasksOf(task) {
		return this.items.filter(({ parent }) => parent === task.id);
	}

	isClosed({ status }) {
		return status === "done" || status === "wontfix";
	}

	// The visible tasks with a visible subtask.
	get visibleParents() {
		const parents = new Set(this.visible.map(({ parent }) => parent));
		return this.visible.filter(({ id }) => parents.has(id));
	}

	// A search shows everything that it finds, also under a folded task.
	isFolded({ id }) {
		return this.folded.has(id) && !this.isSearching;
	}

	get isAllFolded() {
		return this.visibleParents.every(task => this.isFolded(task));
	}

	toggleAllFolds() {
		this.folded = new Set(this.isAllFolded ? [] : this.items.map(({ parent }) => parent).filter(Boolean));
	}

	// The visible tasks that are under no other one, each with its children. A task without the value of the sort goes where its first child goes.
	get tree() {
		const { visible } = this;
		const identifiers = new Set(visible.map(({ id }) => id));
		const childrenOf = identifier => this.sorted(visible.filter(({ parent }) => (identifiers.has(parent) ? parent : null) === identifier).map(task => {
			const children = childrenOf(task.id);
			return { task, children, rank: this.rankOf(task) ?? children[0]?.rank ?? null };
		}));
		return childrenOf(null);
	}

	// What the sort compares, or null when the task does not have it.
	rankOf(task) {
		const { key } = this.sort;
		if (key === "id") return this.identifierRank(task);
		if (key === "status") return taskStatuses.indexOf(task.status);
		if (key === "tags") return this.tagsOf(task)[0] ?? null;
		if (levels[key]) return levels[key].includes(task[key]) ? levels[key].indexOf(task[key]) : null;
		return task[key];
	}

	// With four digits, so that U-999 comes before U-1000.
	identifierRank({ id }) {
		return id.slice(0, 2) + id.slice(2).padStart(4, "0");
	}

	// Those without a rank are last in both directions, and the same ranks are in the order of the IDs.
	sorted(nodes) {
		const sign = this.sort.direction === "desc" ? -1 : 1;
		const compare = (first, second) => typeof first === "string" ? first.localeCompare(second) : first - second;
		return nodes.sort((first, second) => (first.rank === null) - (second.rank === null)
			|| sign * compare(first.rank, second.rank)
			|| compare(this.identifierRank(first.task), this.identifierRank(second.task)));
	}

	// A move gives other IDs to some tasks. The opened and the folded ones stay the same.
	renumber(renumbered) {
		const renamed = identifiers => new Set([...identifiers].map(id => renumbered[id] || id));
		this.opened = renamed(this.opened);
		this.folded = renamed(this.folded);
	}
}

// Drags a row on another one: on its top quarter to go before it, on its bottom quarter to go after it, and between them to go inside it.
class RowDragging {
	// The rows are the draggable elements of the container. The action gets the IDs of the dragged row and of the target, then "before", "after" or "inside".
	constructor(container, action) {
		this.action = action;
		this.dragged = null;
		this.target = null;
		container.addEventListener("dragstart", event => this.start(event));
		container.addEventListener("dragover", event => this.moveOver(event));
		container.addEventListener("drop", () => this.drop());
		container.addEventListener("dragend", () => this.stop());
		// Without this, the browser can open what is dropped as a link. It comes before the listeners of the container, because they end the drag.
		["dragover", "drop"].forEach(name => window.addEventListener(name, event => { if (this.isActive) event.preventDefault(); }, true));
	}

	get isActive() {
		return this.dragged !== null;
	}

	rowAt(element) {
		return element.closest?.("[draggable=true]");
	}

	start(event) {
		const row = this.rowAt(event.target);
		if (!row) return;
		this.dragged = row;
		row.classList.add("dragging");
		event.dataTransfer.effectAllowed = "move";
		// A type of our own, so that no other application takes the ID as a text.
		event.dataTransfer.setData("application/x-backlog-id", row.dataset.id);
	}

	// The mark stays on the last row while the pointer is between two rows or on details.
	moveOver(event) {
		const row = this.rowAt(event.target);
		if (!this.isActive || !row) return;
		this.unmark();
		if (row === this.dragged) return;
		const { top, height } = row.getBoundingClientRect();
		const ratio = (event.clientY - top) / height;
		this.position = ratio < 0.25 ? "before" : ratio > 0.75 ? "after" : "inside";
		this.target = row;
		row.classList.add("drop-" + this.position);
	}

	unmark() {
		this.target?.classList.remove("drop-before", "drop-after", "drop-inside");
		this.target = null;
	}

	drop() {
		if (this.target) this.action(this.dragged.dataset.id, this.target.dataset.id, this.position);
		this.stop();
	}

	stop() {
		this.unmark();
		this.dragged?.classList.remove("dragging");
		this.dragged = null;
	}
}

// The tasks of the backlogs. Each change goes to the watcher, which writes it in the files, and then the page reads the tasks again.
class BacklogPage extends ListPage {
	static address = "../backlog/backlog-data.js";
	static reloadMilliseconds = 5000;
	static filtersKey = "backlog-view-filters";
	static sortKey = "backlog-view-sort";
	static shownTagCount = 8;
	static mainFields = ["summary", "next step", "evidence", "details", "workaround", "fix", "resolution"];
	static fieldsShownElsewhere = ["id", "title", "source", "archived", "status"];
	static tagColors = { pharo: "#3fae60", perso: "#e0801c", moose: "#3b8be0", documentation: "#cbb58f", mcp: "#9a6ae6", claude: "#6f79ea", telescope: "#1f9aa0" };
	static otherTagColors = ["#0f9fb0", "#b8963b", "#c65a3e", "#7c9f34", "#a5825f", "#7d8ea3"];
	emptyText = "No task here.";

	constructor(name, label, iconName) {
		super(name, label, iconName, new TaskList(), "Search tasks");
		this.showsAllTags = false;
		this.isUnreadable = false;
	}

	get title() {
		return this.list.chosen.source;
	}

	build() {
		super.build();
		this.recall();
		this.addTools();
		this.dragging = new RowDragging(this.content, (identifier, target, position) => this.move(identifier, target, position));
		window.addEventListener("pagehide", () => { if (this.shownTasks) this.remember(); });
		document.addEventListener("visibilitychange", () => this.reloadIfWatched());
		setInterval(() => this.reloadIfWatched(), BacklogPage.reloadMilliseconds);
	}

	opened() {
		this.reload();
	}

	reloadIfWatched() {
		if (this.isShown && !document.hidden) this.reload();
	}

	async reload() {
		try {
			await reloadData(BacklogPage.address);
		} catch {
			if (!this.isUnreadable) this.showMessage("The tasks could not be read. Is the launch agent com.cyril.backlog-view running?", true);
			this.isUnreadable = true;
			return;
		}
		if (this.isUnreadable) this.showMessage("");
		this.isUnreadable = false;
		this.showTasks();
	}

	// The list is only drawn again when the tasks changed, to keep the selected text, and never during a drag.
	showTasks() {
		const tasks = JSON.stringify(window.backlogEntries);
		if (tasks === this.shownTasks || this.dragging.isActive) return;
		const isFirstTime = this.shownTasks === undefined;
		this.shownTasks = tasks;
		this.list.items = window.backlogEntries;
		if (isFirstTime) this.list.forgetMissingValues(this.list.sourceTasks);
		this.update();
		if (isFirstTime) this.content.scrollTop = this.recalledScroll;
	}

	update() {
		super.update();
		this.updateTools();
		this.remember();
	}

	// The next visit starts with the same filters, and only the same tab of the browser with the same sort: a new one starts with the IDs.
	remember() {
		const { chosen, search, opened, folded, sort } = this.list;
		try {
			localStorage.setItem(BacklogPage.filtersKey, JSON.stringify({ ...chosen, search, expanded: [...opened], collapsed: [...folded], scroll: this.content.scrollTop }));
			sessionStorage.setItem(BacklogPage.sortKey, JSON.stringify(sort));
		} catch {
			// The browser refuses to keep them, so the next visit starts without any filter.
		}
	}

	get remembered() {
		try {
			return { filters: JSON.parse(localStorage.getItem(BacklogPage.filtersKey)), sort: JSON.parse(sessionStorage.getItem(BacklogPage.sortKey)) };
		} catch {
			return {};
		}
	}

	recall() {
		const { filters, sort } = this.remembered;
		const { search = "", expanded = [], collapsed = [], scroll = 0, ...chosen } = filters || {};
		if (taskSources.includes(chosen.source)) this.list.chosen = chosen;
		if (sort?.key in sortLabels) this.list.sort = sort;
		this.list.search = this.searchField.value = search;
		this.list.opened = new Set(expanded);
		this.list.folded = new Set(collapsed);
		this.recalledScroll = scroll;
	}

	addTools() {
		this.foldsButton = button("plain", () => { this.list.toggleAllFolds(); this.update(); });
		this.sortField = create("select", "", ...Object.entries(sortLabels).map(([key, label]) => new Option(label, key)));
		this.sortField.setAttribute("aria-label", "Sort");
		// The high priorities are the ones to look at, so they come first.
		this.sortField.addEventListener("change", () => this.sortBy(this.sortField.value, this.sortField.value === "priority" ? "desc" : "asc"));
		this.directionButton = button("plain", () => this.sortBy(this.list.sort.key, this.list.sort.direction === "asc" ? "desc" : "asc"));
		this.tools.append(this.foldsButton, this.sortField, this.directionButton);
	}

	updateTools() {
		const { key, direction } = this.list.sort;
		const directionName = direction === "asc" ? "ascending" : "descending";
		this.foldsButton.textContent = this.list.isAllFolded ? "Unfold all" : "Fold all";
		this.foldsButton.hidden = this.list.isSearching || this.list.visibleParents.length === 0;
		this.sortField.value = key;
		this.directionButton.replaceChildren(icon(directionName), create("span", "visually-hidden", "Turn the order around"));
		this.directionButton.title = "The order is " + directionName + ": turn it around";
	}

	sortBy(key, direction) {
		this.list.sort = { key, direction };
		this.showFromStart();
	}

	filterSections() {
		const sources = this.list.options("source", taskSources).map(({ value, count }) => this.filterButton("source", value, count, [create("span", "label", value)]));
		const statuses = this.list.options("status", taskStatuses).filter(({ value, count }) => count > 0 || value === this.list.chosen.status);
		return [create("section", "", ...sources), this.statusFilter(statuses), this.levelFilter("Priority", "priority"), this.levelFilter("Difficulty", "difficulty"), this.tagFilter()];
	}

	levelFilter(label, kind) {
		return this.filterSection(label, kind, this.list.options(kind, levels[kind].toReversed()), value => [this.levelMark(kind, value)]);
	}

	// The tag for today first when a task has it, then the most used ones.
	tagFilter() {
		const hasToday = this.list.sourceTasks.some(task => this.list.tagsOf(task).includes("today"));
		const options = this.list.options("tag", hasToday ? ["today"] : []);
		const shown = options.filter(({ value }, index) => this.showsAllTags || index < BacklogPage.shownTagCount || value === this.list.chosen.tag);
		const section = this.filterSection("Tag", "tag", shown, tag => [this.tagDot(tag), create("span", "label", tag)]);
		const more = button("filter", () => { this.showsAllTags = !this.showsAllTags; this.update(); }, this.showsAllTags ? "Show fewer" : "Show all " + options.length);
		if (options.length > BacklogPage.shownTagCount) section.append(this.identified(more, "more-tags"));
		return section;
	}

	tagDot(tag) {
		const { tagColors, otherTagColors } = BacklogPage;
		const dot = create("span", "dot");
		const sum = [...tag].reduce((total, character) => total + character.charCodeAt(0), 0);
		dot.style.background = tagColors[tag.toLowerCase()] || otherTagColors[sum % otherTagColors.length];
		return dot;
	}

	// One to three bars with the name of the level. A few tasks have another text there, shown as it is.
	levelMark(kind, value) {
		const position = levels[kind].indexOf(value) + 1;
		if (position === 0) return create("span", "level-mark", value);
		return create("span", "level-mark level-" + value, create("span", "level level-" + position, create("i"), create("i"), create("i")), value);
	}

	rows() {
		return this.taskRows(this.list.tree, 0);
	}

	taskRows(nodes, depth) {
		return nodes.flatMap(({ task, children }) => [
			this.taskRow(task, children, depth),
			...(this.list.opened.has(task.id) ? [this.detailsOf(task)] : []),
			...(this.list.isFolded(task) ? [] : this.taskRows(children, depth + 1))
		]);
	}

	taskRow(task, children, depth) {
		const { id, status, priority, difficulty } = task;
		const tags = depth > 0 ? this.list.ownTagsOf(task) : this.list.tagsOf(task);
		const row = create("div", "task status-" + status,
			create("div", "name", this.foldButton(task, children), this.cell(task, "status", status, [statusMark(status), create("span", "visually-hidden", statusLabels[status])]), this.titleButton(task), ...this.progressOf(task)),
			create("div", "tags", ...tags.map(tag => this.cell(task, "tag", tag, [this.tagDot(tag), tag]))),
			this.cell(task, "priority", priority, [this.levelMark("priority", priority)]),
			this.cell(task, "difficulty", difficulty, [difficulty]),
			create("span", "identifier", id));
		row.classList.toggle("opened", this.list.opened.has(id));
		row.style.setProperty("--depth", depth);
		row.addEventListener("click", event => { if (!event.target.closest("a, button")) this.toggle(this.list.opened, task); });
		if (id.startsWith("U-")) this.makeMovable(row, task);
		return row;
	}

	// Only the tasks of the user have an order to change: the watcher refuses to move the findings of the agents.
	makeMovable(row, { id }) {
		row.draggable = true;
		row.dataset.id = id;
		row.prepend(titled("Drag to move", create("span", "grip", icon("grip"))));
	}

	// A value of a row filters the list, and a second click shows all the tasks again.
	cell(task, key, value, content) {
		if (!value) return create("span", "cell " + key);
		const name = statusLabels[value] || (levels[key] ? value + " " + key : value);
		const title = name + (this.list.chosen[key] === value ? ": show the others again" : ": show only these");
		return this.identified(titled(title, button("cell " + key, () => this.choose(key, value), ...content)), task.id, key, value);
	}

	titleButton(task) {
		const title = button("title", () => this.toggle(this.list.opened, task), create("span", "", ...withCode(task.title)));
		title.title = task.summary || "";
		title.setAttribute("aria-expanded", String(this.list.opened.has(task.id)));
		return this.identified(title, task.id, "title");
	}

	foldButton(task, children) {
		if (children.length === 0 || this.list.isSearching) return create("span", "fold");
		const fold = button("fold", () => this.toggle(this.list.folded, task), icon("chevron"));
		fold.setAttribute("aria-label", "Subtasks of " + task.title);
		fold.setAttribute("aria-expanded", String(!this.list.isFolded(task)));
		return this.identified(fold, task.id, "fold");
	}

	// Add the task to the opened or to the folded ones, or remove it from them.
	toggle(identifiers, { id }) {
		if (!identifiers.delete(id)) identifiers.add(id);
		this.update();
	}

	// How many subtasks are closed, or nothing for a task without any.
	progressOf(task) {
		const subtasks = this.list.subtasksOf(task);
		if (subtasks.length === 0) return [];
		const closedCount = subtasks.filter(subtask => this.list.isClosed(subtask)).length;
		const share = create("span");
		share.style.width = closedCount / subtasks.length * 100 + "%";
		return [titled(closedCount + " of " + subtasks.length + " subtasks closed", create("span", "progress", create("span", "bar", share), closedCount + "/" + subtasks.length))];
	}

	detailsOf(task) {
		const { mainFields, fieldsShownElsewhere } = BacklogPage;
		const otherFields = Object.keys(task).filter(name => !mainFields.includes(name) && !fieldsShownElsewhere.includes(name));
		return create("div", "details",
			create("div", "actions", ...this.actionsOf(task)),
			create("div", "fields", this.fieldList("main-fields", task, mainFields), this.fieldList("other-fields", task, otherFields)));
	}

	// The watcher does not change archived tasks, so they only show their status.
	actionsOf(task) {
		if (task.archived) return [statusMark(task.status), statusLabels[task.status]];
		return [...taskStatuses.map(status => this.statusButton(task, status)), this.todayButton(task)];
	}

	fieldList(className, task, names) {
		return create("dl", className, ...names.filter(name => task[name]).map(name =>
			create("div", "", create("dt", "", name.charAt(0).toUpperCase() + name.slice(1)), create("dd", "", ...withCodeAndLinks(task[name])))));
	}

	statusButton(task, status) {
		const isCurrent = task.status === status;
		const text = task.id + " marked " + statusLabels[status].toLowerCase() + ".";
		const choice = button("status-" + status, () => { if (!isCurrent) this.send("/status", { id: task.id, status }, () => text); }, icon(status), statusLabels[status]);
		choice.setAttribute("aria-pressed", String(isCurrent));
		return this.identified(choice, task.id, "mark", status);
	}

	todayButton(task) {
		const isToday = this.list.tagsOf(task).includes("today");
		const text = task.id + (isToday ? " removed from today." : " added to today.");
		return this.identified(button("today", () => this.send("/today", { id: task.id, today: !isToday }, () => text), isToday ? "Remove from today" : "Add to today"), task.id, "today");
	}

	move(identifier, target, position) {
		this.send("/move", { id: identifier, target, position }, ({ renumbered }) => {
			const count = Object.keys(renumbered).length;
			this.list.renumber(renumbered);
			return identifier + " moved " + position + " " + target + "." + (count === 0 ? "" : " " + count + (count === 1 ? " task has" : " tasks have") + " a new ID.");
		});
	}

	// Send a change to the watcher, then read the tasks again. The action gets the reply, and answers what to say about it.
	async send(path, change, action) {
		this.showMessage("Saving...");
		try {
			this.showMessage(action(await sendToWatcher(path, change)));
		} catch (error) {
			this.showMessage("Not saved: " + error.message, true);
			return;
		}
		this.reload();
	}
}
