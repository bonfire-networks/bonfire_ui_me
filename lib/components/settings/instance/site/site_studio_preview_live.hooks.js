// The site design Studio's preview (`Bonfire.UI.Me.SiteStudioPreviewLive`): reloads the framed guest Home after each save, and keeps the preview's links from navigating away.

// several saves in a row (two swatches clicked quickly) reload once
const RELOAD_DELAY = 250;
// how far down (px) the preview counts as "at the top" when it reloads
const NEAR_TOP = 240;

export default {
	mounted() {
		this.frame = this.el.querySelector("#site_preview");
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

	// the preview is a picture of the homepage: following a link would leave it, and signing in would take the admin to their own dashboard
	guardLinks() {
		const doc = this.frame.contentDocument;
		if (!doc) return;

		doc.addEventListener(
			"click",
			(e) => {
				if (!e.target.closest("a[href]")) return;
				e.preventDefault();
				e.stopPropagation();
			},
			true
		);
	},

	destroyed() {
		clearTimeout(this.timer);
		this.frame?.removeEventListener("load", this.onLoad);
	}
};
