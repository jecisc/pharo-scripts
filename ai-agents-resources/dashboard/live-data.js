const reloadMilliseconds = 15000;

// A page opened from disk cannot fetch a file, but it can run a data script again.
function reloadData(address) {
	return new Promise((resolve, reject) => {
		const script = document.createElement("script");
		script.src = address + "?" + Date.now();
		script.onload = () => { script.remove(); resolve(); };
		script.onerror = () => { script.remove(); reject(new Error(address + " is missing")); };
		document.head.append(script);
	});
}

// Run the data script regularly, and call the action after each time.
function keepDataFresh(address, action) {
	setInterval(() => reloadData(address).then(action, () => {}), reloadMilliseconds);
}
