// The site design Studio's preview (`Bonfire.UI.Me.SiteStudioPreviewLive`), also around the ones on `Bonfire.UI.Me.InstanceSetupPagesLive`: reloads the framed guest Home after each save, and keeps the preview's links from navigating away.

// several saves in a row (two swatches clicked quickly) reload once
const RELOAD_DELAY = 250;
// how far down (px) the preview counts as "at the top" when it reloads
const NEAR_TOP = 240;

export default {
	mounted() {
		this.frame = this.el.querySelector("iframe");
		if (!this.frame) return;
		this.onLoad = () => {
			this.guardLinks();
			if (this.scrollAfterLoad !== undefined) this.frame.contentWindow?.scrollTo(0, this.scrollAfterLoad);
			this.scrollAfterLoad = undefined;
		};
		this.frame.addEventListener("load", this.onLoad);
		// the frame starts loading with the page, before this hook mounts: if it's already loaded, guard it now
		const doc = this.frame.contentDocument;
		if (doc?.readyState === "complete" && doc.location.href !== "about:blank") this.guardLinks();

		this.handleEvent("site_studio:reload", () => {
			clearTimeout(this.timer);
			this.timer = setTimeout(() => this.reload(), RELOAD_DELAY);
		});
	},

	reload() {
		// same origin, so the frame can reload itself. The browser would put it back at the same scroll offset, which near the top hides what changed there (an announcement that comes back sat just above the view): near the top it starts from the top, further down it keeps its place
		const win = this.frame.contentWindow;
		if (!win) return void (this.frame.src = this.frame.src);

		this.scrollAfterLoad = win.scrollY > NEAR_TOP ? win.scrollY : 0;
		win.history.scrollRestoration = "manual";
		win.location.reload();
	},

	// the preview is a picture of the page: following a link would leave it, and signing in would take the admin to their own dashboard. With `data-view-only` nothing in it can be pressed or sent, as the members' preview is the admin's own signed-in page, where a button would really like, follow or join; only its sidebar opens and closes
	guardLinks() {
		const doc = this.frame.contentDocument;
		if (!doc) return;

		const viewOnly = "viewOnly" in this.el.dataset;
		const stop = (e) => {
			e.preventDefault();
			e.stopPropagation();
		};

		doc.addEventListener(
			"click",
			(e) => {
				const blocked = viewOnly
					? !e.target.closest('#widgets-drawer, label[for="widgets-drawer"]')
					: e.target.closest("a[href]");
				if (blocked) stop(e);
			},
			true
		);

		if (!viewOnly) return;

		for (const type of ["submit", "input", "change"]) doc.addEventListener(type, (e) => {
			if (!e.target.closest("#widgets-drawer")) stop(e);
		}, true);

		// the page in the frame shows, and connects, before it has loaded, so the template makes the frame `inert` until here. Again when that page goes, as the next one isn't guarded yet
		this.frame.contentWindow.addEventListener("pagehide", () => { this.frame.inert = true; });
		this.frame.inert = false;
	},

	destroyed() {
		clearTimeout(this.timer);
		this.frame?.removeEventListener("load", this.onLoad);
	}
};
