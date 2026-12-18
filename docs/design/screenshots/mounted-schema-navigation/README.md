# Mounted Schema navigation

Rails 8.0.0 testbed `97a1b394`, Ruby 3.4.10, Chromium 158, Woods `46e1314`, Map code `ce051b3`. Native full-page PNGs at device scale 1 with a 900px viewport height.

- User Schema: [390](schema-390.png), [640](schema-640.png), [960](schema-960.png), [1440](schema-1440.png)
- Linked table Schema: [390](table-390.png), [640](table-640.png), [960](table-960.png), [1440](table-1440.png)
- Linked Post Schema: [390](related-390.png), [640](related-640.png), [960](related-960.png), [1440](related-1440.png)

Both destinations came from the mounted User Schema and returned to the origin with grouping and columns preserved. The related model returned to the Posts association row. Axe 4.14.1 reported no automatic violations; contrast was incomplete. No browser script errors were recorded.
