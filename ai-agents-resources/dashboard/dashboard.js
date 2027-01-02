const gitHub = new GitHubData();

// To add a page, add it here. Write its class as a subclass of Page, or of ListPage for a list with a search and filters, in a script that index.html runs.
const pages = [
	new PullRequestsPage("pull-requests", "Pull requests", "pull-request", gitHub),
	new ApprovedPullRequestsPage("approved-pull-requests", "Approved on Pharo", "approved", gitHub),
	new BacklogPage("backlog", "Backlog", "backlog"),
	new EmbeddedPage("agent-monitor", "Agent monitor", "monitor", "http://127.0.0.1:8766/")
];

// The links of the rail, and the page that the address names.
class Dashboard {
	constructor(pages) {
		this.pages = pages;
		this.links = new Map(pages.map(page => [page, this.linkTo(page)]));
	}

	linkTo(page) {
		const link = create("a", "", icon(page.iconName), create("span", "label", page.label), titled("Waiting for you", create("span", "badge")));
		link.href = "#" + page.name;
		return link;
	}

	start() {
		document.querySelector("nav").append(...this.links.values());
		document.querySelector("aside").append(...this.pages.map(({ panel }) => panel));
		document.querySelector("main").append(...this.pages.map(({ element }) => element));
		window.addEventListener("hashchange", () => this.showSelectedPage());
		this.showSelectedPage();
	}

	showSelectedPage() {
		const selected = this.pages.find(({ name }) => "#" + name === window.location.hash) || this.pages[0];
		this.pages.filter(page => page !== selected).forEach(page => page.hide());
		this.links.forEach((link, page) => { link.ariaCurrent = page === selected ? "page" : null; });
		this.links.get(selected).scrollIntoView({ block: "nearest", inline: "nearest" });
		document.title = selected.label + " · Dashboard";
		selected.show();
	}

	updateBadges() {
		this.links.forEach((link, { badge }) => {
			link.lastChild.textContent = badge;
			link.lastChild.hidden = badge === 0;
		});
	}
}

const dashboard = new Dashboard(pages);
dashboard.start();
gitHub.whenRead(() => dashboard.updateBadges());
