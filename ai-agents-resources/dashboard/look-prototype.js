// PROTOTYPE, to delete with the other look-prototype files once a look is chosen.
// It holds what the three looks share: the data, the filters, the icons and the bar to switch. Each look builds its own layout in look-prototype-<name>.js.
// Nothing is saved: a changed status stays in this page, and the watcher gets no request.

const variants = [{ name: "rail", label: "Side rail" }, { name: "board", label: "Board" }, { name: "reader", label: "Reader" }];

const pages = [
	{ name: "pull-requests", label: "Pull requests", icon: "pull-request" },
	{ name: "approved-pull-requests", label: "Approved on Pharo", icon: "approved" },
	{ name: "backlog", label: "Backlog", icon: "backlog" },
	{ name: "agent-monitor", label: "Agent monitor", icon: "monitor" }
];

const pullRequestStatuses = ["ready", "answer", "failed", "conflict", "other", "unreviewed", "running"];
const pullRequestGroups = [{ name: "todo", label: "Your turn" }, { name: "waiting", label: "Waiting for others" }, { name: "draft", label: "Drafts" }];
const taskStatuses = ["open", "in-progress", "waiting-review", "done", "wontfix"];
const statusLabels = {
	ready: "Ready to merge", answer: "A reviewer waits for you", failed: "CI failed", conflict: "Conflicts", other: "Draft, no CI or blocked", unreviewed: "Needs a review", running: "CI running",
	open: "Open", "in-progress": "In progress", "waiting-review": "Waiting review", done: "Done", wontfix: "Won't fix"
};
const taskSources = ["Cross-session tasks", "Claude tasks", "Archive"];
const levels = { priority: ["low", "medium", "high"], difficulty: ["easy", "medium", "hard"] };
const sortLabels = { id: "Sorted by ID", priority: "High priority first", difficulty: "Easy first", status: "Sorted by status", tags: "Sorted by tag", title: "Sorted by title" };
const tagColors = { pharo: "#3fae60", perso: "#e0801c", moose: "#3b8be0", documentation: "#cbb58f", mcp: "#9a6ae6", claude: "#6f79ea", telescope: "#1f9aa0" };
const otherTagColors = ["#0f9fb0", "#b8963b", "#c65a3e", "#7c9f34", "#a5825f", "#7d8ea3"];
const mainFields = ["summary", "next step", "evidence", "details", "workaround", "fix", "resolution"];
const fieldsShownElsewhere = ["id", "title", "source", "archived", "status", "tags", "priority", "difficulty", "parent"];

// Lines on a grid of 16, drawn with the color of the text. A shape in "filled" is filled instead.
const circle = "M2.5 8a5.5 5.5 0 1 0 11 0a5.5 5.5 0 1 0-11 0";
const eye = "M1.25 8S3.75 3.75 8 3.75 14.75 8 14.75 8 12.25 12.25 8 12.25 1.25 8 1.25 8ZM6.25 8a1.75 1.75 0 1 0 3.5 0a1.75 1.75 0 1 0-3.5 0";
const branchEnds = "M2.25 3.75a1.75 1.75 0 1 0 3.5 0a1.75 1.75 0 1 0-3.5 0M2.25 12.25a1.75 1.75 0 1 0 3.5 0a1.75 1.75 0 1 0-3.5 0M4 5.5v5";
const iconShapes = {
	"pull-request": { lines: branchEnds + "M10.25 12.25a1.75 1.75 0 1 0 3.5 0a1.75 1.75 0 1 0-3.5 0M12 10.5V6a2.25 2.25 0 0 0-2.25-2.25h-2M9.5 2 7.75 3.75 9.5 5.5" },
	approved: { lines: circle + "M5.5 8.25l1.9 1.9 3.35-3.9" },
	backlog: { lines: "M6 3.75h7.5M6 8h7.5M6 12.25h7.5M2.75 3.75h.01M2.75 8h.01M2.75 12.25h.01" },
	monitor: { lines: "M1.5 8.5h2.75L6.5 3l3 10 2-4.5h3" },
	ready: { lines: branchEnds + "M10.25 8.5a1.75 1.75 0 1 0 3.5 0a1.75 1.75 0 1 0-3.5 0M4 5.5c0 2.25 2 3 6.25 3" },
	answer: { lines: "M2.5 3h11v7.75H7.25L4.5 13.25v-2.5h-2Z" },
	failed: { lines: "M4 4l8 8M12 4l-8 8" },
	passed: { lines: "M3 8.5l3.25 3.25L13 4.75" },
	running: { lines: circle + "M8 5v3l2 1.5" },
	conflict: { lines: "M1.5 8h4.5M4 5.75 6.25 8 4 10.25M14.5 8H10M12 5.75 9.75 8 12 10.25" },
	unreviewed: { lines: eye },
	other: { lines: "M4 8h8" },
	open: { lines: circle },
	"in-progress": { lines: circle, filled: "M8 5a3 3 0 0 1 0 6Z" },
	"waiting-review": { lines: eye },
	done: { lines: circle + "M5.5 8.25l1.9 1.9 3.35-3.9" },
	wontfix: { lines: circle + "M4.25 11.75l7.5-7.5" },
	changes: { lines: "M8 3v6M5 6h6M5 13h6" },
	search: { lines: "M2.5 7a4.5 4.5 0 1 0 9 0a4.5 4.5 0 1 0-9 0M10.25 10.25 14 14" },
	refresh: { lines: "M13.25 8a5.25 5.25 0 1 1-1.6-3.75M13.25 1.75v3h-3" },
	chevron: { lines: "M6 3.75 10.25 8 6 12.25" },
	back: { lines: "M10 3.75 5.75 8 10 12.25" },
	external: { lines: "M6.5 3.5h-3v9h9v-3M9.25 2.75h4v4M13 3 7.75 8.25" },
	close: { lines: "M4 4l8 8M12 4l-8 8" }
};

function icon(name) {
	const namespace = "http://www.w3.org/2000/svg";
	const picture = document.createElementNS(namespace, "svg");
	picture.setAttribute("viewBox", "0 0 16 16");
	picture.setAttribute("class", "icon");
	picture.setAttribute("aria-hidden", "true");
	Object.entries(iconShapes[name]).forEach(([kind, path]) => {
		const shape = document.createElementNS(namespace, "path");
		shape.setAttribute("d", path);
		shape.setAttribute("class", kind);
		picture.append(shape);
	});
	return picture;
}

function button(className, action, ...children) {
	const element = create("button", className, ...children);
	element.type = "button";
	element.addEventListener("click", action);
	return element;
}

function titled(title, element) {
	element.title = title;
	return element;
}

function iconLink(iconName, text, address, className) {
	return textOrLink(create("span", "", icon(iconName), text), address, className);
}

// The icon of a status, for a place that shows its label too.
function statusMark(status) {
	return create("span", "status-icon status-" + status, icon(status));
}

function statusIcon(status) {
	const mark = titled(statusLabels[status], statusMark(status));
	mark.append(create("span", "visually-hidden", statusLabels[status]));
	return mark;
}

function tagDot(tag) {
	const dot = create("span", "dot");
	dot.style.background = tagColors[tag.toLowerCase()] || otherTagColors[[...tag].reduce((sum, character) => sum + character.charCodeAt(0), 0) % otherTagColors.length];
	return dot;
}

function countMark(count) {
	return create("span", "count", String(count));
}

// A priority or a difficulty as one to three bars with its name. A few tasks have another text there, shown as it is.
function levelMark(kind, value) {
	const position = levels[kind].indexOf(value) + 1;
	if (position === 0) return create("span", "level-mark", value || "");
	return titled(value + " " + kind, create("span", "level-mark level-" + value, create("span", "level level-" + position, create("i"), create("i"), create("i")), value));
}

// Items with a search text, and for each key at most one chosen value.
class FilteredList {
	constructor(items, valuesOf, searchTextOf) {
		this.items = items;
		this.valuesOf = valuesOf;
		this.searchTextOf = searchTextOf;
		this.search = "";
		this.chosen = {};
	}

	matches(item, ignoredKey) {
		if (!this.searchTextOf(item).toLowerCase().includes(this.search.trim().toLowerCase())) return false;
		return Object.entries(this.chosen).every(([key, value]) => key === ignoredKey || value === null || this.valuesOf[key](item).includes(value));
	}

	get visible() {
		return this.items.filter(item => this.matches(item));
	}

	// The values of the key that have items, in this order.
	usedOptions(key, order) {
		return this.options(key, order).filter(({ value, count }) => count > 0 || this.chosen[key] === value);
	}

	// Each value of the key, with the number of items it would show while the other filters stay. With an order, its values are always there.
	options(key, order) {
		const counts = new Map((order || []).map(value => [value, 0]));
		this.items.filter(item => this.matches(item, key)).forEach(item => this.valuesOf[key](item).forEach(value => counts.set(value, (counts.get(value) || 0) + 1)));
		const options = [...counts].map(([value, count]) => ({ value, count }));
		return order ? options : options.sort((first, second) => second.count - first.count || first.value.localeCompare(second.value));
	}

	// A second choice of the same value shows all of them again.
	choose(key, value) {
		this.chosen[key] = this.chosen[key] === value ? null : value;
	}
}

// The tasks, with the tree made by their parents.
class TaskList extends FilteredList {
	constructor(tasks) {
		const tagsOf = task => (task.tags || "").split(",").map(tag => tag.trim()).filter(Boolean);
		super(tasks, {
			source: task => [task.source],
			status: task => [task.status],
			tag: tagsOf,
			priority: task => [task.priority].filter(Boolean),
			difficulty: task => [task.difficulty].filter(Boolean)
		}, task => [task.id, task.title, task.summary, task.area, task.tags].join(" "));
		this.chosen = { source: taskSources[0], status: null, tag: null, priority: null, difficulty: null };
		this.sortKey = "id";
		this.collapsed = new Set();
	}

	get visible() {
		return this.visibleWithout(null);
	}

	// The tasks to show when the filter on this key is not applied.
	visibleWithout(ignoredKey) {
		return this.sorted(this.items.filter(task => this.matches(task, ignoredKey)));
	}

	sorted(tasks) {
		return tasks.sort((first, second) => this.sortValue(first).localeCompare(this.sortValue(second)));
	}

	// The tasks without a parent among the given ones, each with its children.
	treeOf(tasks) {
		const identifiers = new Set(tasks.map(task => task.id));
		const nodeOf = task => ({ task, children: tasks.filter(other => other.parent === task.id).map(nodeOf) });
		return tasks.filter(task => !identifiers.has(task.parent)).map(nodeOf);
	}

	// A task without the value comes last.
	sortValue(task) {
		const identifier = task.id.charAt(0) + task.id.slice(2).padStart(4, "0");
		if (this.sortKey === "id") return identifier;
		if (this.sortKey === "status") return taskStatuses.indexOf(task.status) + identifier;
		if (this.sortKey === "priority") return 3 - levels.priority.indexOf(task.priority) + identifier;
		if (this.sortKey === "difficulty") return (levels.difficulty.indexOf(task.difficulty) + 4) % 4 + identifier;
		return (task[this.sortKey] || "~").toLowerCase() + identifier;
	}

	parentOf(task) {
		return this.items.find(other => other.id === task.parent);
	}

	childrenOf(task) {
		return this.sorted(this.items.filter(other => other.parent === task.id));
	}

	// The other filters would hide everything when their value is not in the new source.
	chooseSource(source) {
		this.chosen = { source, status: null, tag: null, priority: null, difficulty: null };
	}

	// The tags that a task does not share with its parent.
	ownTagsOf(task) {
		const parent = this.parentOf(task);
		return this.tagsOf(task).filter(tag => !parent || !this.tagsOf(parent).includes(tag));
	}

	toggle(task) {
		if (!this.collapsed.delete(task.id)) this.collapsed.add(task.id);
	}

	tagsOf(task) {
		return this.valuesOf.tag(task);
	}

	toggleToday(task) {
		const tags = this.tagsOf(task).filter(tag => tag !== "today");
		task.tags = (tags.length === this.tagsOf(task).length ? [...tags, "today"] : tags).join(", ");
	}
}

const isClosed = task => task.status === "done" || task.status === "wontfix";
const gitHub = window.pullRequestData || { fetchedAt: null, pullRequests: [], approvedPullRequests: [], approvedProjects: [] };
const shortName = repository => repository.split("/")[1];
const reference = pullRequest => shortName(pullRequest.repository) + "#" + pullRequest.number;
const shortAge = date => age(date).replace(" ago", "");

function ageMark(pullRequest) {
	return titled("Updated " + age(pullRequest.updatedAt) + ", opened " + age(pullRequest.createdAt), create("span", "age", shortAge(pullRequest.updatedAt)));
}

// The steps, without those that the marks of the checks already tell.
function notesOf(pullRequest) {
	return [...pullRequest.todo, ...pullRequest.waiting].filter(step => !/failed checks?$|^Checks are running$/.test(step.text)).map(step => {
		const text = step.text === "No review yet, and nobody is asked for one" ? "Nobody is asked to review" : step.text;
		return textOrLink(text, step.url, pullRequest.todo.includes(step) ? "note step" : "note");
	});
}

// The checks by state, each as an icon and a number that leads to them.
function checkMarks(pullRequest) {
	return ["failed", "running", "passed"].flatMap(state => {
		const checks = pullRequest.checks.filter(check => check.state === state);
		if (checks.length === 0) return [];
		const mark = iconLink(state, String(checks.length), checks.length === 1 ? checks[0].url : pullRequest.url + "/checks", "mark " + state);
		return [titled(checks.length + " " + state + ":\n" + checks.map(check => check.name).join("\n"), mark)];
	});
}

function reviewMark(review) {
	const [iconName, text] = { APPROVED: ["passed", "approved"], CHANGES_REQUESTED: ["changes", "requested changes"], COMMENTED: ["answer", "commented"] }[review.state] || ["other", "was dismissed"];
	return titled(review.author + " " + text, iconLink(iconName, review.author, review.url, "mark " + review.state.toLowerCase().replace("_", "-")));
}

function mergeState(pullRequest) {
	if (pullRequest.isDraft) return { status: "other", label: "Draft" };
	if (pullRequest.mergeable === "MERGEABLE") return { status: "ready", label: "No conflict" };
	return pullRequest.mergeable === "CONFLICTING" ? { status: "conflict", label: "Conflicts" } : { status: "running", label: "GitHub is still looking for conflicts" };
}

// A text of a task, where the code between backticks and the addresses are shown as such.
function richText(text) {
	const fragment = document.createDocumentFragment();
	text.split(/(`[^`]+`|https?:\/\/[^\s)`,]+)/).forEach(part => {
		const pullRequest = part.match(/^https:\/\/github\.com\/[^/]+\/([^/]+)\/(?:pull|issues)\/(\d+)$/);
		if (/^`.+`$/.test(part)) fragment.append(create("code", "", part.slice(1, -1)));
		else if (/^https?:/.test(part)) fragment.append(textOrLink(pullRequest ? pullRequest[1] + "#" + pullRequest[2] : part, part));
		else fragment.append(part);
	});
	return fragment;
}

function fieldList(className, task, names) {
	return create("dl", className, ...names.filter(name => task[name]).map(name => create("div", "", create("dt", "", name.charAt(0).toUpperCase() + name.slice(1)), create("dd", "", richText(task[name])))));
}

// The pages that every look shows, each with its own layout. A look redefines build for the frame of the page, and update for what the filters change.
class Look {
	constructor() {
		this.root = document.getElementById("look");
		const reviewersOf = pullRequest => pullRequest.reviews.map(review => review.author);
		this.pullRequests = new FilteredList(gitHub.pullRequests, { project: pullRequest => [pullRequest.repository], status: pullRequest => [pullRequest.status] },
			pullRequest => [pullRequest.title, pullRequest.repository + "#" + pullRequest.number, ...reviewersOf(pullRequest), ...pullRequest.waiting.map(step => step.text)].join(" "));
		this.pullRequests.items.sort((first, second) => pullRequestStatuses.indexOf(first.status) - pullRequestStatuses.indexOf(second.status) || second.updatedAt.localeCompare(first.updatedAt));
		this.approved = new FilteredList(gitHub.approvedPullRequests, { project: pullRequest => [pullRequest.repository] }, pullRequest => [pullRequest.title, pullRequest.repository + "#" + pullRequest.number, pullRequest.author].join(" "));
		this.tasks = new TaskList(window.backlogEntries || []);
	}

	get page() {
		return pages.find(({ name }) => "#" + name === location.hash) || pages[0];
	}

	get showsGitHub() {
		return this.page.name.endsWith("pull-requests");
	}

	get list() {
		return { "pull-requests": this.pullRequests, "approved-pull-requests": this.approved, backlog: this.tasks }[this.page.name];
	}

	start() {
		window.addEventListener("hashchange", () => this.open());
		this.open();
	}

	open() {
		this.build();
		if (this.list) this.update();
	}

	navigation(className) {
		const waitingForYou = gitHub.pullRequests.filter(pullRequest => pullRequest.group === "todo").length;
		return create("nav", className, ...pages.map(page => {
			const link = create("a", "", icon(page.icon), create("span", "label", page.label));
			if (page.name === "pull-requests") link.append(titled("Waiting for you", create("span", "badge", String(waitingForYou))));
			link.href = "#" + page.name;
			if (page === this.page) link.setAttribute("aria-current", "page");
			return link;
		}));
	}

	searchField() {
		const field = create("input");
		field.type = "search";
		field.placeholder = this.page.name === "backlog" ? "Search the tasks" : "Search by title, project or person";
		field.setAttribute("aria-label", field.placeholder);
		field.value = this.list.search;
		field.addEventListener("input", () => { this.list.search = field.value; this.update(); });
		return create("label", "search", icon("search"), field);
	}

	freshness() {
		const refresh = button("refresh", () => reloadData("pull-requests-data.js").then(() => location.reload()), icon("refresh"));
		refresh.setAttribute("aria-label", "Refresh now");
		return create("div", "freshness", "Read from GitHub " + age(gitHub.fetchedAt), titled("Refresh now", refresh));
	}

	monitorFrame() {
		const frame = create("iframe");
		frame.src = "http://127.0.0.1:8766/";
		frame.title = "Agent monitor";
		return frame;
	}

	// The buttons that filter on the values of a key.
	filterButtons(className, key, options, labelOf) {
		return options.map(({ value, count }) => {
			const option = button(className, () => { this.list.choose(key, value); this.update(); }, ...[labelOf(value)].flat(), create("span", "count", String(count)));
			option.setAttribute("aria-pressed", String(this.list.chosen[key] === value));
			return option;
		});
	}

	sourceButtons(className) {
		return taskSources.map(source => {
			const choice = button(className, () => { this.tasks.chooseSource(source); this.update(); }, create("span", "label", source), countMark(this.tasks.items.filter(task => task.source === source).length));
			choice.setAttribute("aria-pressed", String(this.tasks.chosen.source === source));
			return choice;
		});
	}

	// A list to choose the value of a key.
	filterField(key, label, order) {
		const options = this.list.options(key, order).map(({ value, count }) => new Option((statusLabels[value] || value) + " (" + count + ")", value));
		return this.choiceField(label, [new Option(label, ""), ...options], this.list.chosen[key] || "", value => { this.list.chosen[key] = value || null; });
	}

	sortField() {
		return this.choiceField("Order", Object.entries(sortLabels).map(([key, label]) => new Option(label, key)), this.tasks.sortKey, key => { this.tasks.sortKey = key; });
	}

	choiceField(label, options, value, action) {
		const field = create("select", "", ...options);
		field.setAttribute("aria-label", label);
		field.value = value;
		field.addEventListener("change", () => { action(field.value); this.update(); });
		return field;
	}

	// The visible pull requests, by group then by status, without the empty ones.
	get groupedPullRequests() {
		const visible = this.pullRequests.visible;
		return pullRequestGroups.map(({ name, label }) => {
			const inGroup = visible.filter(pullRequest => pullRequest.group === name);
			const statuses = pullRequestStatuses.map(status => ({ status, pullRequests: inGroup.filter(pullRequest => pullRequest.status === status) }));
			return { label, count: inGroup.length, statuses: statuses.filter(({ pullRequests }) => pullRequests.length > 0) };
		}).filter(({ count }) => count > 0);
	}

	emptyMessage() {
		const clear = button("plain", () => {
			Object.keys(this.list.chosen).filter(key => key !== "source").forEach(key => { this.list.chosen[key] = null; });
			this.list.search = "";
			this.open();
		}, "Show everything");
		return create("p", "empty", "Nothing matches the filters. ", clear);
	}

	// A click on a tag filters on it.
	tagButton(tag) {
		return titled("Show only " + tag, button("tag", event => { event.stopPropagation(); this.tasks.choose("tag", tag); this.update(); }, tagDot(tag), tag));
	}

	statusButtons(task) {
		return taskStatuses.map(status => {
			const choice = button("status-choice status-" + status, () => { task.status = status; this.update(); }, icon(status), statusLabels[status]);
			choice.setAttribute("aria-pressed", String(task.status === status));
			return choice;
		});
	}

	todayButton(task) {
		return button("today", () => { this.tasks.toggleToday(task); this.update(); }, this.tasks.tagsOf(task).includes("today") ? "Remove from today" : "Add to today");
	}

	progress(task) {
		const children = this.tasks.childrenOf(task);
		const closed = children.filter(isClosed).length;
		const bar = create("span", "bar", create("span"));
		bar.firstChild.style.width = closed / children.length * 100 + "%";
		return titled(closed + " of " + children.length + " subtasks closed", create("span", "progress", bar, closed + "/" + children.length));
	}
}

const variant = variants.find(({ name }) => name === new URLSearchParams(location.search).get("variant")) || variants[0];

function addSwitcher() {
	const addressOf = ({ name }) => "?variant=" + name + location.hash;
	const links = variants.map(other => {
		const link = create("a", "", other.label);
		link.href = addressOf(other);
		if (other === variant) link.setAttribute("aria-current", "true");
		return link;
	});
	window.addEventListener("hashchange", () => links.forEach((link, index) => { link.href = addressOf(variants[index]); }));
	document.addEventListener("keydown", event => {
		const step = { ArrowLeft: -1, ArrowRight: 1 }[event.key];
		if (!step || event.metaKey || event.altKey || event.target.closest("input, select, textarea")) return;
		location.href = addressOf(variants[(variants.indexOf(variant) + step + variants.length) % variants.length]);
	});
	const switcher = create("div", "", create("span", "", "Prototype, nothing is saved"), ...links);
	switcher.id = "switcher";
	document.body.append(switcher);
}

// The script of the look waits for its style, so that the page never shows without it.
const style = create("link");
style.rel = "stylesheet";
style.href = "look-prototype-" + variant.name + ".css";
style.addEventListener("load", () => {
	const script = create("script");
	script.src = "look-prototype-" + variant.name + ".js";
	document.body.append(script);
});
document.head.append(style);
addSwitcher();
