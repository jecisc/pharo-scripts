// A page of the dashboard. It is built when it is first shown, then it stays alive, so that its search, its filters and its scroll position are kept.
class Page {
	constructor(name, label, iconName) {
		this.name = name;
		this.label = label;
		this.iconName = iconName;
		this.element = create("section", "page " + name);
		this.panel = create("div", "panel");
		this.isBuilt = false;
		this.isShown = false;
	}

	// The number that the rail shows next to the label, or 0 for none.
	get badge() {
		return 0;
	}

	get isShown() {
		return !this.panel.hidden;
	}

	// The element stays in the layout when it is not shown, because "display: none" would lose its scroll position.
	set isShown(isShown) {
		this.element.classList.toggle("inactive", !isShown);
		this.panel.hidden = !isShown;
	}

	show() {
		if (!this.isBuilt) this.build();
		this.isBuilt = true;
		this.isShown = true;
		this.opened();
	}

	hide() {
		this.isShown = false;
	}

	// Fill the element of the page, and its panel, which is what the rail shows under the links.
	build() {}

	// Called each time the page is shown.
	opened() {}
}

// Another web page, shown as it is.
class EmbeddedPage extends Page {
	constructor(name, label, iconName, address) {
		super(name, label, iconName);
		this.address = address;
	}

	// The relay of the agent monitor lets only the served dashboard embed it, so a dashboard opened from disk leads to the served one.
	build() {
		if (isOpenedFromDisk) {
			window.location.replace(watcherAddress + "/dashboard/index.html#" + this.name);
			return;
		}
		const frame = create("iframe");
		frame.title = this.label;
		frame.src = this.address;
		this.element.append(frame);
	}
}

// Items with a text to search and filters to choose from. valuesOf has one function by filter, which answers the values of an item.
class FilteredList {
	constructor(valuesOf, searchTextOf) {
		this.valuesOf = valuesOf;
		this.searchTextOf = searchTextOf;
		this.items = [];
		this.search = "";
		this.chosen = {};
	}

	get filterKeys() {
		return Object.keys(this.valuesOf);
	}

	get total() {
		return this.items.length;
	}

	get visible() {
		return this.items.filter(item => this.matches(item));
	}

	get searchedText() {
		return this.search.trim().toLowerCase();
	}

	get chosenCount() {
		return this.filterKeys.filter(key => this.chosen[key]).length;
	}

	get isFiltered() {
		return this.chosenCount > 0 || this.searchedText !== "";
	}

	matches(item, ignoredKey) {
		const hasChosenValues = Object.keys(this.valuesOf).every(key => key === ignoredKey || !this.chosen[key] || this.valuesOf[key](item).includes(this.chosen[key]));
		return hasChosenValues && this.searchTextOf(item).toLowerCase().includes(this.searchedText);
	}

	// A second choice of the same value shows all of them again.
	choose(key, value) {
		this.chosen[key] = this.chosen[key] === value ? "" : value;
	}

	clear() {
		this.search = "";
		this.filterKeys.forEach(key => { this.chosen[key] = ""; });
	}

	// The values of a filter, each with the number of items it would show. The ordered ones are always there, even without any item, and the others follow by count.
	options(key, order = []) {
		const counts = new Map(order.map(value => [value, 0]));
		if (this.chosen[key] && !counts.has(this.chosen[key])) counts.set(this.chosen[key], 0);
		this.items.filter(item => this.matches(item, key)).flatMap(item => this.valuesOf[key](item)).forEach(value => counts.set(value, (counts.get(value) || 0) + 1));
		const others = [...counts.keys()].filter(value => !order.includes(value));
		others.sort((first, second) => counts.get(second) - counts.get(first) || first.localeCompare(second));
		return [...order, ...others].map(value => ({ value, count: counts.get(value) }));
	}

	// A choice that none of these items has would only show an empty list.
	forgetMissingValues(items) {
		this.filterKeys.filter(key => !items.some(item => this.valuesOf[key](item).includes(this.chosen[key]))).forEach(key => { this.chosen[key] = ""; });
	}
}

// A page that lists items, with a search at the top and the filters in the rail. A subclass answers its heading, its filters and its rows.
class ListPage extends Page {
	static messageMilliseconds = 6000;

	constructor(name, label, iconName, list, searchLabel) {
		super(name, label, iconName);
		this.list = list;
		this.searchLabel = searchLabel;
	}

	build() {
		this.heading = create("h1");
		this.tools = create("div", "tools");
		this.content = create("div", "content");
		this.content.tabIndex = -1;
		this.messageLine = create("p", "message");
		this.messageLine.setAttribute("role", "status");
		this.element.append(create("header", "", this.heading, this.tools, this.createSearch()), this.content, this.messageLine);
		this.filters = create("div", "filters");
		this.unfoldButton = button("unfold", () => this.toggleFilters());
		this.unfoldButton.setAttribute("aria-expanded", "false");
		this.panel.append(this.unfoldButton, this.filters);
	}

	createSearch() {
		this.searchField = create("input");
		this.searchField.type = "search";
		this.searchField.placeholder = this.searchLabel;
		this.searchField.setAttribute("aria-label", this.searchLabel);
		this.searchField.addEventListener("input", () => { this.list.search = this.searchField.value; this.showFromStart(); });
		return create("label", "search", icon("search"), this.searchField);
	}

	// Only a narrow window folds the filters.
	toggleFilters() {
		this.unfoldButton.setAttribute("aria-expanded", String(this.panel.classList.toggle("unfolded")));
	}

	// Show what depends on the items and on the filters. An element drawn again loses the focus, so its replacement takes it.
	update() {
		const focused = document.activeElement;
		const { visible, total, chosenCount } = this.list;
		this.heading.replaceChildren(this.title, countMark(visible.length === total ? total : visible.length + " of " + total));
		this.unfoldButton.replaceChildren(icon("chevron"), "Filters", ...(chosenCount > 0 ? [create("span", "badge", String(chosenCount))] : []));
		this.filters.replaceChildren(...this.filterSections());
		this.content.replaceChildren(...(visible.length > 0 ? this.rows(visible) : [this.emptyMessage()]));
		if (!focused.isConnected) (document.getElementById(focused.id) || this.content).focus({ preventScroll: true });
	}

	// After a change of the search, of a filter or of the order, the first items are the ones to look at.
	showFromStart() {
		this.update();
		this.content.scrollTop = 0;
	}

	get title() {
		return this.label;
	}

	choose(key, value) {
		this.list.choose(key, value);
		this.showFromStart();
	}

	// Name an element after what it stands for, so that it can get the focus back.
	identified(element, ...parts) {
		element.id = [this.name, ...parts].join("-").replaceAll(" ", "-");
		return element;
	}

	// A value of a filter, with the number of items that it would show. It is pressed when it is the chosen one.
	filterButton(key, value, count, content) {
		const filter = button("filter", () => this.choose(key, value), ...content, countMark(count));
		filter.setAttribute("aria-pressed", String(this.list.chosen[key] === value));
		return this.identified(filter, key, value);
	}

	// The values of a filter under its title. contentOf answers the elements that show a value.
	filterSection(label, key, options, contentOf) {
		const buttons = options.map(({ value, count }) => this.filterButton(key, value, count, contentOf(value)));
		const title = create("div", "filter-title", create("h2", "", label));
		const chosen = buttons.find(filter => filter.getAttribute("aria-pressed") === "true");
		if (chosen) title.append(titled("Show every " + label.toLowerCase(), button("clear", () => { chosen.focus(); chosen.click(); }, "Clear")));
		return create("section", "", title, ...buttons);
	}

	statusFilter(options) {
		return this.filterSection("Status", "status", options, status => [statusMark(status), create("span", "label", statusLabels[status])]);
	}

	emptyMessage() {
		if (!this.list.isFiltered) return create("p", "empty", this.emptyText);
		return create("p", "empty", "Nothing matches the filters. ", button("plain", () => this.showEverything(), "Show everything"));
	}

	showEverything() {
		this.list.clear();
		this.searchField.value = "";
		this.showFromStart();
	}

	// An error stays until the next message, and another message goes away.
	showMessage(text, isError = false) {
		clearTimeout(this.messageTimer);
		this.messageLine.textContent = text;
		this.messageLine.classList.toggle("error", isError);
		if (!isError) this.messageTimer = setTimeout(() => { this.messageLine.textContent = ""; }, ListPage.messageMilliseconds);
	}
}
