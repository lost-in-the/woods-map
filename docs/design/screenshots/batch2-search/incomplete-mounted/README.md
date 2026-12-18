# Mounted incomplete search result

On Map `f24dc742d2dbb829ea5207f84fe9e0dc1210e01e`, Rails 8.0 testbed `97a1b394565020411be184ee972ef82627ecb9f8` mounted against a fresh extraction by Woods `46e131460bdab802618cc25f67ec239ff109ab36`. A capture-only Railtie injected an empty, incomplete code-search result for one sentinel query. The shipped controller and view rendered the page unchanged. This demonstrates the presentation, not natural scan-budget exhaustion.

Native Chromium viewport captures, scale 1 and 900 px high: [390](partial-390.png), [640](partial-640.png), [960](partial-960.png), [1440](partial-1440.png). All showed the incomplete heading and fit the viewport. Axe 4.14.1 reported no automatic violations or incomplete checks for these captures; no page errors. See [browser results](pages.json). Manual assistive-technology acceptance is separate.
