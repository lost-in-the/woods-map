# Lifecycle outcomes

[Lifecycle board](../../boards/B6-Lifecycle.html) · Map `10fbba9` · Woods `01caeaba` (local checkout with edits)
· testbed `97a1b39` (Rails 7.2 variant, Rails 7.2.3 and Ruby 3.3.13).

The mounted testbed had its retired console initializer disabled.
The User model had synthetic destroy callbacks named `report_commit` and `report_rollback`.
After `woods:extract`, generation 3 showed the two possible outcomes with no preceding application callback.
These screenshots show the extracted callback declarations. No transaction ran during capture.

Chromium, dark theme, 940 CSS pixels high, device scale factor 1, fonts loaded before capture.
The container flow uses Fit width where available to show both paths.
At narrow widths use Full size to read the labels or use the steps table.

| Width | Lanes | Container flow | Incomplete contrast checks (lanes / container flow) |
| --- | --- | --- | --- |
| 1440 | [Lanes](lanes-1440.png) | [Container flow](dynamic-1440.png) | 12 / 15 |
| 960 | [Lanes](lanes-960.png) | [Container flow](dynamic-960.png) | 13 / 16 |
| 640 | [Lanes](lanes-640.png) | [Container flow](dynamic-640.png) | 14 / 17 |
| 390 | [Lanes](lanes-390.png) | [Container flow](dynamic-390.png) | 23 / 19 |

Axe-core 4.14.1 reported zero violations across all eight captures for WCAG 2.0 A/AA, 2.1 AA and best practice.
The last column counts nodes that axe could not assess. These results do not certify contrast.
