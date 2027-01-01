// The guard around a preview that can only be looked at (`data-view-only`). Run with: node --test extensions/bonfire_ui_me/test/js/
import assert from "node:assert/strict";
import fs from "node:fs";
import test from "node:test";
import vm from "node:vm";

const hookUrl = new URL(
	"../../lib/components/settings/instance/site/site_studio_preview_live.hooks.js",
	import.meta.url
);

function loadHook() {
	const context = { clearTimeout, setTimeout };
	context.globalThis = context;
	vm.runInNewContext(fs.readFileSync(hookUrl, "utf8").replace(/export default \{/, "globalThis.__hook = {"), context);
	return context.__hook;
}

// a frame with the listeners put on it, its window and its document
function mount({ viewOnly = true, readyState = "loading" } = {}) {
	const target = (extra) => {
		const listeners = {};
		return {
			...extra,
			addEventListener: (type, fn) => (listeners[type] ||= []).push(fn),
			removeEventListener() {},
			fire: (type, event) => (listeners[type] || []).forEach((fn) => fn(event)),
		};
	};
	const doc = target({ readyState, location: { href: "http://localhost/preview" } });
	const win = target({});
	const frame = target({ contentDocument: doc, contentWindow: win, inert: viewOnly });
	const el = { dataset: viewOnly ? { viewOnly: "" } : {}, querySelector: () => frame };
	Object.assign(Object.create(loadHook()), { el, handleEvent() {} }).mounted();

	// whether a press on something in the page, matching none of the selectors asked about, is stopped
	const pressStopped = () => {
		let stopped = false;
		doc.fire("click", { target: { closest: () => null }, preventDefault() {}, stopPropagation: () => (stopped = true) });
		return stopped;
	};
	return { frame, win, pressStopped };
}

test("a view-only frame takes nothing until it has loaded and is guarded", () => {
	const { frame, pressStopped } = mount();
	assert.equal(frame.inert, true);

	frame.fire("load");
	assert.equal(frame.inert, false);
	assert.equal(pressStopped(), true);
});

test("one that had loaded before the hook is guarded at once", () => {
	const { frame, pressStopped } = mount({ readyState: "complete" });
	assert.equal(frame.inert, false);
	assert.equal(pressStopped(), true);
});

test("when its page goes, the next one waits for its own guard", () => {
	const { frame, win } = mount();
	frame.fire("load");
	win.fire("pagehide");
	assert.equal(frame.inert, true);

	frame.fire("load");
	assert.equal(frame.inert, false);
});

test("the Studio's preview, which isn't view-only, still takes presses", () => {
	const { frame, pressStopped } = mount({ viewOnly: false });
	frame.fire("load");
	assert.equal(frame.inert, false);
	assert.equal(pressStopped(), false);
});
