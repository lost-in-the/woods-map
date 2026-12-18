# Mounted Landscape focus clearance

Rails 8.0 testbed `97a1b394`, Woods `46e1314`, Chromium with device scale factor 1. Before the fix, the Runtime title subtitle expanded the document body to 791px at a 640px viewport. After wrapping the subtitle, body width and PNG width matched the viewport at all four sizes. The focused Explain button was not covered; at 390px it cleared the bottom navigation. The diagram still scrolls inside its own frame.

[390](landscape-focus-390.png) · [640](landscape-focus-640.png) · [960](landscape-focus-960.png) · [1440](landscape-focus-1440.png)

No page errors or automatic axe 4.14.1 violations. Contrast and `aria-prohibited-attr` were incomplete in the automated scan.
