// Shared by the pages that list pull requests. They need live-data.js and the elements #refresh, #freshness and #error.
function create(tag, className, ...children) {
	const element = document.createElement(tag);
	if (className) element.className = className;
	element.append(...children);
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

function listOf(elements) {
	return create("ul", "", ...elements.map(element => create("li", "", element)));
}

function age(date) {
	const minutes = Math.max(0, Math.floor((Date.now() - new Date(date)) / 60000));
	if (minutes < 1) return "just now";
	if (minutes < 60) return minutes + " min ago";
	if (minutes < 1440) return Math.floor(minutes / 60) + " h ago";
	const days = Math.floor(minutes / 1440);
	return days === 1 ? "yesterday" : days + " days ago";
}

function titleCell(pullRequest) {
	return create("td", "title", textOrLink(pullRequest.title, pullRequest.url), create("div", "repository", pullRequest.repository + "#" + pullRequest.number));
}

function updatedCell(pullRequest) {
	const cell = create("td", "updated", age(pullRequest.updatedAt));
	cell.title = new Date(pullRequest.updatedAt).toLocaleString() + "\nOpened " + age(pullRequest.createdAt);
	return cell;
}

// The headers are pairs of a class name and a label.
function tableOf(headers, rows) {
	const head = create("thead", "", create("tr", "", ...headers.map(([className, label]) => create("th", className, label))));
	return create("div", "table-wrap", create("table", "", head, create("tbody", "", ...rows)));
}

// Keeps a page up to date with the data file, and shows the age of the data and the errors.
class PullRequestPage {
	static dataAddress = "pull-requests-data.js";
	static refreshAddress = "http://127.0.0.1:8765/pull-requests/refresh";
	static staleMinutes = 15;

	// The action gets the data and builds the content of the page.
	constructor(render) {
		this.render = render;
		this.renderedDate = undefined;
		this.refreshError = null;
		this.refreshButton = document.getElementById("refresh");
		this.errorElement = document.getElementById("error");
	}

	open() {
		this.refreshButton.addEventListener("click", () => this.refresh());
		this.update();
		keepDataFresh(PullRequestPage.dataAddress, () => this.update());
	}

	// The content is only built again when the data changed, to keep the focus and the selected text.
	update() {
		const data = window.pullRequestData || { fetchedAt: null, pullRequests: [], error: null };
		this.showStatus(data);
		if (this.renderedDate === data.fetchedAt) return;
		this.renderedDate = data.fetchedAt;
		this.render(data);
	}

	showStatus(data) {
		const isStale = data.fetchedAt && Date.now() - new Date(data.fetchedAt) > PullRequestPage.staleMinutes * 60000;
		document.getElementById("freshness").textContent = data.fetchedAt ? "Read from GitHub " + age(data.fetchedAt) : "Not read from GitHub yet";
		let message = this.refreshError;
		if (!message && data.error) message = "GitHub could not be read: " + data.error;
		if (!message && isStale) message = "These data are old. Is the launch agent com.cyril.backlog-view running?";
		this.errorElement.textContent = message || "";
		this.errorElement.hidden = !message;
	}

	async refresh() {
		this.refreshButton.disabled = true;
		this.refreshButton.textContent = "Refreshing...";
		this.refreshError = null;
		try {
			// An error of GitHub is stored in the data, so only an unreachable or outdated watcher is reported here.
			const response = await fetch(PullRequestPage.refreshAddress, { method: "POST" });
			if (!response.ok && response.status !== 502) throw new Error("the watcher answered " + response.status);
			await reloadData(PullRequestPage.dataAddress);
		} catch (error) {
			this.refreshError = "Not refreshed: " + error.message + ". Is the launch agent com.cyril.backlog-view running, and up to date?";
		}
		this.refreshButton.disabled = false;
		this.refreshButton.textContent = "Refresh now";
		this.update();
	}
}
