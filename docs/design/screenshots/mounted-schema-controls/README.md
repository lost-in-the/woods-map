# Schema diagram controls and ERD focus

Mounted Rails 8.0.0 testbed (`97a1b394`), Ruby 3.4.10 and Chromium 158. Map `a0ac371`, Woods `46e1314`. Native PNGs at device scale factor 1 after fonts and diagrams loaded, with a 900px viewport height before full-page capture.

| Width | Model Schema | Whole-database ERD |
| --- | --- | --- |
| 390 | [Schema](schema-390.png) | [ERD](erd-390.png) |
| 640 | [Schema](schema-640.png) | [ERD](erd-640.png) |
| 960 | [Schema](schema-960.png) | [ERD](erd-960.png) |
| 1440 | [Schema](schema-1440.png) | [ERD](erd-1440.png) |

The Schema captures show User; the ERD captures follow valid focus on `users`. The wrong-group case is covered by a request regression rather than a synthetic screenshot. Axe 4.14.1 reported zero automatic violations for all eight captures and left contrast incomplete. There were no browser script errors. The desktop size controls appear only when the drawing exceeds the available width; these captures do not override that criterion.
