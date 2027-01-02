const reloadMilliseconds = 15000;
const isOpenedFromDisk = window.location.protocol === "file:";

// A page opened from disk does not come from the watcher, so it has to name its address.
const watcherAddress = isOpenedFromDisk ? "http://127.0.0.1:8765" : "";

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

// Run the data script regularly, and call the action after each time, also when the script is missing: the action can then tell that the data are old.
function keepDataFresh(address, action) {
	setInterval(() => reloadData(address).then(action, action), reloadMilliseconds);
}

// Send a change to the watcher, and answer what it replies.
async function sendToWatcher(path, content) {
	const request = fetch(watcherAddress + path, { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify(content) });
	const response = await request.catch(() => { throw new Error("the watcher does not answer. Is the launch agent com.cyril.backlog-view running?"); });
	const reply = await response.json().catch(() => ({}));
	if (!response.ok) throw new Error(reply.error || "the watcher answered " + response.status);
	return reply;
}
