# Impact paths

Open [1440](1440.png), [960](960.png), [640](640.png) or [390](390.png).
All four Chromium captures are 940 CSS pixels tall at device scale 1.

The Changed tab shows one path from User to UsersController at depth 3.
Independent traversal of the extracted graph found one direct path, one two-hop path and three three-hop paths.

- Map `0385e62`, Woods `01caeaba` with local changes, Rails 7.2 testbed snapshot `97a1b39`.
- Ruby 3.3.13, Rails 7.2.3, local gem mounts, retired console initializer disabled.
- Fresh `woods:extract` with 332 units, generation 2, no Git enrichment or injected data.
- axe-core 4.14.1 reported zero violations at all four widths for WCAG 2.0 A/AA, 2.1 AA and best practices.
- Automated contrast results were incomplete. The caption, count label and value measured at least 6.65:1
  against their computed backgrounds at every width. Other page text was not manually audited.
