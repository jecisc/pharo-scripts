// The elements, icons and marks that the pages are made of.
function create(tag, className, ...children) {
	const element = document.createElement(tag);
	if (className) element.className = className;
	element.append(...children);
	return element;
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

// The addresses of the checks come from the CI services, so only web addresses become links.
function textOrLink(text, address, className) {
	if (!/^https?:/.test(address || "")) return create("span", className, text);
	const link = create("a", className, text);
	link.href = address;
	link.target = "_blank";
	link.rel = "noopener";
	return link;
}

function age(date) {
	const minutes = Math.max(0, Math.floor((Date.now() - new Date(date)) / 60000));
	if (minutes < 1) return "just now";
	if (minutes < 60) return minutes + " min ago";
	if (minutes < 1440) return Math.floor(minutes / 60) + " h ago";
	const days = Math.floor(minutes / 1440);
	return days === 1 ? "yesterday" : days + " days ago";
}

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
	ascending: { lines: "M8 13V3M4.25 6.75 8 3l3.75 3.75" },
	descending: { lines: "M8 3v10M4.25 9.25 8 13l3.75-3.75" },
	grip: { lines: "M3 4.5h10M3 8h10M3 11.5h10" }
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

// The parts of a text, with what is between backticks as code.
function withCode(text) {
	return text.split(/(`[^`]+`)/).map(part => /^`.+`$/.test(part) ? create("code", "", part.slice(1, -1)) : part);
}

// The same, with the addresses as links. Those of issues and of pull requests are shortened.
function withCodeAndLinks(text) {
	const shortened = address => address.replace(/^https:\/\/github\.com\/[^/]+\/([^/]+)\/(?:pull|issues)\/(\d+)$/, "$1#$2");
	const linkOrText = part => /^https?:/.test(part) ? textOrLink(shortened(part), part) : part;
	return withCode(text).flatMap(part => typeof part === "string" ? part.split(/(https?:\/\/[^\s),]*[^\s),.;:])/).map(linkOrText) : part);
}

function iconLink(iconName, text, address, className) {
	return textOrLink(create("span", "", icon(iconName), text), address, className);
}

const statusLabels = {
	ready: "Ready to merge", answer: "A reviewer waits for you", failed: "CI failed", conflict: "Conflicts", other: "Draft, no CI or blocked", unreviewed: "Needs a review", running: "CI running",
	open: "Open", "in-progress": "In progress", "waiting-review": "Waiting review", done: "Done", wontfix: "Won't fix"
};

// The icon of a status, for a place that shows its label too.
function statusMark(status) {
	return create("span", "status-icon status-" + status, icon(status));
}

function countMark(count) {
	return create("span", "count", String(count));
}
