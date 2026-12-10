#!/usr/bin/env python3
"""Turn a Woods published index (two generations) into compact JSON for the
Woods Map prototype.

Usage: export.py <woods_dir> <flows.json> <git_repo> <out_dir>

Writes:
  data.json    units, areas, layers, edges, flows, changes (gen-3 view)
  source.json  source code by unit id, plus before/after for changed units
"""
import json, os, re, sys, glob, subprocess, difflib, collections

WOODS, FLOWS, REPO, OUT = sys.argv[1:5]
# Optional fifth argument: an app config (name, about, areas). Without it, Canopy's built-in settings apply.
CFG = json.load(open(sys.argv[5])) if len(sys.argv) > 5 else {}
GEN_FROM, GEN_TO = CFG.get("gen_from", "gen-1"), CFG.get("gen_to", "gen-3")

SKIP_TYPES = {"rails_source", "gem_source", "configuration", "config_file", "engine",
              "doc", "i18n", "route_file", "test_support", "factory", "middleware"}
PLUMBING = {"ApplicationRecord", "ApplicationController", "ApplicationJob", "ApplicationMailer",
            "ApplicationPolicy", "ApplicationComponent", "ApplicationSerializer", "Current",
            "ApplicationCable::Channel", "ApplicationCable::Connection", "Api::BaseController",
            "TestbedSchema", "Testbed::Dataset", "WoodsTestbed::Slug", "BehavioralProfile",
            "DemoSessionsController"}

# Layers, top (where requests enter) to bottom (where data rests).
LAYERS = [
    ("entry", "Ways in", "Routes, GraphQL, channels, schedules and rake tasks"),
    ("web", "Controllers and views", "Handle a request and render a page or JSON"),
    ("logic", "Logic", "Use cases, policies, concerns and plain Ruby"),
    ("async", "Jobs and mail", "Work that runs later, and email"),
    ("model", "Models", "Domain objects and their rules"),
    ("data", "Tables", "Database tables, views and migrations"),
]
LAYER_OF = {
    "route": "entry", "graphql_query": "entry", "graphql_mutation": "entry", "graphql_type": "entry",
    "graphql_resolver": "entry", "action_cable_channel": "entry", "rake_task": "entry", "scheduled_job": "entry",
    "controller": "web", "view_template": "web", "component": "web", "view_component": "web",
    "serializer": "web", "decorator": "web",
    "service": "logic", "poro": "logic", "policy": "logic", "pundit_policy": "logic", "concern": "logic",
    "validator": "logic", "manager": "logic", "lib": "logic", "state_machine": "logic", "event": "logic",
    "caching": "logic",
    "job": "async", "mailer": "async",
    "model": "model",
    "database_table": "data", "database_view": "data", "migration": "data",
}
KIND_LABEL = {
    "route": "Route", "graphql_query": "GraphQL query", "graphql_mutation": "GraphQL mutation",
    "graphql_type": "GraphQL type", "graphql_resolver": "GraphQL resolver", "action_cable_channel": "Channel",
    "rake_task": "Rake task", "scheduled_job": "Schedule", "controller": "Controller",
    "view_template": "View", "component": "Component", "view_component": "Component",
    "serializer": "Serializer", "decorator": "Decorator", "service": "Use case", "poro": "Ruby class",
    "policy": "Policy", "pundit_policy": "Policy", "concern": "Concern", "validator": "Validator",
    "manager": "Manager", "lib": "Library", "state_machine": "State machine", "event": "Event",
    "caching": "Cache use", "job": "Job", "mailer": "Mailer", "model": "Model",
    "database_table": "Table", "database_view": "DB view", "migration": "Migration",
    "test_mapping": "Test",
}
# Edge kinds collapse into six families a person can hold in mind.
FAMILY = {}
for v in "belongs_to has_many has_one foreign_key table table_name migrates delegation state_machine".split():
    FAMILY[v] = "data"
for v in ("route_dispatch drawn_in link_to form_action redirect_to render view_render helper_method "
          "includes_helper view_source policy_evaluation engine_route draw").split():
    FAMILY[v] = "request"
for v in "job_enqueue scheduled subscribed_by published_by task_invoke state_machine_callback".split():
    FAMILY[v] = "async"
for v in "inheritance include decoration".split():
    FAMILY[v] = "structure"
for v in "code_reference reference type_reference documents field_resolver behavioral_profile".split():
    FAMILY[v] = "reference"
for v in "test_coverage exercises_route factory_for".split():
    FAMILY[v] = "tests"
VIA_WORDS = {
    "belongs_to": "belongs to", "has_many": "has many", "has_one": "has one", "foreign_key": "foreign key to",
    "table": "stored in", "table_name": "uses table", "migrates": "migrates", "delegation": "delegates to",
    "route_dispatch": "dispatches to", "drawn_in": "drawn in", "link_to": "links to", "form_action": "form posts to",
    "redirect_to": "redirects to", "render": "renders", "view_render": "renders", "helper_method": "helper from",
    "policy_evaluation": "checks policy", "job_enqueue": "enqueues", "scheduled": "runs on schedule",
    "subscribed_by": "subscribed by", "published_by": "published by", "task_invoke": "runs task",
    "inheritance": "inherits from", "include": "includes", "decoration": "decorates",
    "code_reference": "mentions", "reference": "mentions", "type_reference": "uses type",
    "test_coverage": "tested by", "exercises_route": "exercises route", "state_machine": "state machine",
    "state_machine_callback": "state callback", "documents": "documents", "field_resolver": "resolves field",
    "engine_route": "mounts", "draw": "draws", "includes_helper": "includes helper", "view_source": "view source",
    "factory_for": "factory for", "behavioral_profile": "profile", "loads": "loads", "shows": "shows", "belongs_to_poly": "can belong to",
}

# Areas: a namespace where there is one; otherwise guessed from the name.
NAMESPACE_AREAS = {"Billing": "Billing", "Payouts": "Payouts", "Syndication": "Syndication",
                   "Newsletter": "Newsletter", "Support": "Support", "Api": "Syndication",
                   "Canopy": "Payouts"}
GUESS = [
    (r"(Article|article|Revision|Review|Collection|Comment|Tag|Publication|Publish|Editorial|WordCount|Engagement|popular_articles|Slug)", "Publishing"),
    (r"(Subscriber)", "Newsletter"),
    (r"(Organization|Membership|Author|CurrentTenant|RequiresAuthor|DemoSession|Dashboard|Contributor)", "Accounts"),
    (r"(Webhook|ActivityEvent|RecordActivity|Auditable|Archivable)", "Activity"),
    (r"(Statement|Payout|payout|Transfer|Royalty|Money)", "Payouts"),
    (r"(Invoice|Subscription|Billing|billing|Payment|Renew)", "Billing"),
    (r"(License|Partner|Usage|syndication)", "Syndication"),
    (r"(Ticket|support)", "Support"),
    (r"(Campaign|newsletter)", "Newsletter"),
]
AREA_ORDER = ["Publishing", "Accounts", "Newsletter", "Billing", "Payouts", "Syndication", "Support", "Activity", "Shared"]
AREA_NOTE = {
    "Publishing": "Articles, revisions, review and collections",
    "Accounts": "Organizations, members and authors",
    "Newsletter": "Subscribers and campaigns",
    "Billing": "Plans, invoices and payments",
    "Payouts": "Paying contributors",
    "Syndication": "Licensing articles to partners",
    "Support": "Help tickets",
    "Activity": "Activity log and webhooks",
    "Shared": "Base classes and app-wide plumbing",
}


if CFG.get("areas"):
    # Areas by the first part of a name: Cards::CommentsController and table:cards both start with "card".
    ROOT_AREA = {r.lower(): a["name"] for a in CFG["areas"] for r in a["roots"]}
    AREA_ORDER = [a["name"] for a in CFG["areas"]] + ["Shared"]
    AREA_NOTE = {a["name"]: a["note"] for a in CFG["areas"]}
    AREA_NOTE.setdefault("Shared", "Base classes, framework extensions and app-wide plumbing")
    NAMESPACE_AREAS, GUESS = {}, []
    PLUMBING |= set(CFG.get("plumbing", []))
else:
    ROOT_AREA = {}


ACCESS_NS = {"public", "api", "internal", "v1", "v2"}


def root_of(uid, t):
    if t == "database_table":
        name = uid.split(":", 1)[-1].split(".")[-1]
        return name.split("_")[0].rstrip("s").lower()
    parts = uid.split("::")
    # Public::BoardsController and Api::CardsController belong with boards and cards, not an area named "public"
    if len(parts) > 1 and parts[0].lower() in ACCESS_NS:
        parts = parts[1:]
    first = re.sub(r"(Controller|Helper|Mailer|Job|Scoped)$", "", parts[0]).lower()
    if first in ROOT_AREA:
        return first
    return re.sub(r"ies$", "y", first).rstrip("s")


def load_gen(gen):
    root = os.path.join(WOODS, "payloads", gen)
    graph = json.load(open(os.path.join(root, "dependency_graph.json")))
    units = {}
    for f in glob.glob(os.path.join(root, "*", "*.json")):
        if os.path.basename(f).startswith("_"):
            continue
        try:
            u = json.load(open(f))
        except Exception:
            continue
        if isinstance(u, dict) and "identifier" in u and "type" in u:
            units[u["identifier"]] = u
    return graph, units


g3, u3 = load_gen(GEN_TO)
g1, u1 = load_gen(GEN_FROM)


def keep(uid, node):
    t = node["type"]
    return t not in SKIP_TYPES and t in LAYER_OF


nodes = {k: v for k, v in g3["nodes"].items() if keep(k, v)}
tests = {k for k, v in g3["nodes"].items() if v["type"] == "test_mapping"}


def label_for(uid, t):
    if t == "database_table":
        return re.sub(r"^primary\.", "", uid.replace("table:", ""))
    if t == "scheduled_job":
        return uid.replace("scheduled:", "")
    return uid


def area_guess(uid, t, unit):
    if ROOT_AREA:
        if uid in PLUMBING:
            return "Shared", False
        r = root_of(uid, t)
        for key in (r, r + "s", r.rstrip("s")):
            if key in ROOT_AREA:
                return ROOT_AREA[key], False  # placed by the app's own area list
        return None, True
    ns = uid.split("::")[0] if "::" in uid else None
    if ns in NAMESPACE_AREAS:
        return NAMESPACE_AREAS[ns], False
    if uid in PLUMBING:
        return "Shared", False
    for pat, area in GUESS:
        if re.search(pat, uid):
            return area, True
    return None, True


# Edges among kept units, with family.
edges = []
seen = set()
for src, outs in g3["edges"].items():
    for e in outs:
        tgt, via = e["target"], e["via"]
        fam = FAMILY.get(via, "reference")
        if src in nodes and tgt in nodes and src != tgt:
            key = (src, tgt, via)
            if key not in seen:
                seen.add(key)
                edges.append([src, tgt, via, fam])
        elif fam == "tests" and src in tests and tgt in nodes:
            edges.append([src, tgt, via, fam])
# The index maps only top-level test files; add nested ones by Rails naming
# (test/models/webhook/delivery_test.rb covers Webhook::Delivery).
import glob as _glob
_have = {(e[0], e[1]) for e in edges if e[3] == "tests"}
for _root in ("test", "spec"):
    for _f in _glob.glob(os.path.join(REPO, _root, "**", "*_test.rb" if _root == "test" else "*_spec.rb"), recursive=True):
        _rel = os.path.relpath(_f, REPO)
        _parts = _rel.split(os.sep)[2:] if len(_rel.split(os.sep)) > 2 else []
        if not _parts: continue
        _name = "::".join("".join(w.capitalize() for w in x.split("_")) for x in [*_parts[:-1], re.sub(r"_(test|spec)\.rb$", "", _parts[-1])])
        if _name in nodes and (_rel, _name) not in _have:
            _have.add((_rel, _name)); edges.append([_rel, _name, "test_coverage", "tests"])
# The graph can miss an association the model itself declares (belongs_to :creator, class_name: "User"):
# add those from the model's own list, so "Board belongs to User" shows wherever Board's links do.
for src in nodes:
    for a in ((u3.get(src) or {}).get("metadata") or {}).get("associations") or []:
        tgt, via = a.get("target"), a.get("type")
        if tgt in nodes and tgt != src and via and (src, tgt, via) not in seen:
            seen.add((src, tgt, via))
            edges.append([src, tgt, via, FAMILY.get(via, "reference")])

# Controllers reach models through instance variables, often set in a concern's before_action
# (CardScoped's set_card sets @card). The graph does not link those, so "what uses Card" missed
# most of its controllers. Read each controller and concern for @var assignments, map the name
# to a model, and pass a concern's loads on to every controller that includes it.
_models = {}
for uid, n in sorted(nodes.items(), key=lambda kv: kv[0].count("::")):  # top-level names win
    if n["type"] == "model":
        _models.setdefault(re.sub(r"(?<!^)(?=[A-Z])", "_", uid.split("::")[-1]).lower(), uid)
def _model_of_var(v):
    for cand in (v, re.sub(r"ies$", "y", v), re.sub(r"s$", "", v)):
        if cand in _models:
            return _models[cand]
_loads = collections.defaultdict(set)
for uid, n in nodes.items():
    path = n.get("file_path") or (u3.get(uid) or {}).get("file_path") or ""
    if not path.startswith("app/controllers/"):
        continue
    try:
        src_text = open(os.path.join(REPO, path), errors="replace").read()
    except OSError:
        continue
    for v in re.findall(r"@(\w+)\s*(?:\|\|)?=(?!=)", src_text):
        m = _model_of_var(v)
        if m and m != uid:
            _loads[uid].add(m)
for src, tgt, via, fam in list(edges):
    if via == "include" and tgt in _loads:
        _loads[src] |= _loads[tgt]
for src, ms in _loads.items():
    for m in ms:
        if (src, m, "loads") not in seen:
            seen.add((src, m, "loads"))
            edges.append([src, m, "loads", "data"])

# A controller renders its views; the graph stores that edge from the view, which read as
# "cards/show renders CardsController". Turn it round.
edges[:] = [[t, s_, v, f] if v == "view_render" else [s_, t, v, f] for s_, t, v, f in edges]
seen |= {(e[0], e[1], e[2]) for e in edges}

def _read(uid):
    n = nodes.get(uid) or {}
    path = n.get("file_path") or (u3.get(uid) or {}).get("file_path") or ""
    try:
        return open(os.path.join(REPO, path), errors="replace").read() if path else ""
    except OSError:
        return ""

_MEMBERS = {}


# Short rules: a predicate (name ending in ?) whose body is one line, and scope bodies.
# Lets a reader see what admin? or can_change? actually checks without opening the file.
_RULE = re.compile(r"^([ \t]*)def\s+((?:self\.)?\w+\?)(\([^)]*\))?\s*\n\s*([^\n]+?)\s*\n\1end\b", re.M)
_SCOPE = re.compile(r"^[ \t]*scope\s+:(\w+),\s*->\s*(?:\(([^)]*)\)\s*)?\{\s*(.+?)\s*\}\s*$", re.M)


def short_rules(uid):
    text = _read(uid)
    rules = []
    for m in _RULE.finditer(text):
        body = m.group(4)
        if len(body) <= 140:
            rules.append([m.group(2) + (m.group(3) or ""), body, text[:m.start()].count("\n") + 1])
    scopes = [[m.group(1) + (f"({m.group(2)})" if m.group(2) else ""), m.group(3)[:140]] for m in _SCOPE.finditer(text)]
    return rules, scopes


_VALIDATES = re.compile(r"^[ \t]*(validates?\b[^\n]*)$", re.M)
_CONST = re.compile(r"^[ \t]*([A-Z][A-Z0-9_]*)\s*=\s*(.+)$", re.M)


def save_checks(uid):
    """What the model checks before saving: validates lines, and custom validate methods with their bodies."""
    text = _read(uid); lines = text.split("\n"); out = []
    for m in _VALIDATES.finditer(text):
        decl = m.group(1).strip(); ln = text[:m.start()].count("\n") + 1
        body = ""
        mm = re.match(r"validate\s+:(\w+)", decl)
        if mm:
            d = re.search(r"^([ \t]*)def\s+" + mm.group(1) + r"\b[^\n]*\n(.*?)^\1end\b", text, re.M | re.S)
            if d:
                b = [l for l in d.group(2).split("\n") if l.strip()]
                ind = min((len(l) - len(l.lstrip()) for l in b), default=0)
                b = [l[ind:] for l in b]
                body = "\n".join(b[:12]) + ("\n…" if len(b) > 12 else "")
        out.append([decl[:200], body, ln])
    return out


def fixed_values(uid):
    """Constants with their values, so a reader sees a threshold or an allow-list without opening the file."""
    text = _read(uid); out = []
    for m in _CONST.finditer(text):
        val = m.group(2).strip(); ln = text[:m.start()].count("\n") + 1
        if re.match(r"%[wi]\[\s*$", val):  # multi-line word list: gather it
            rest = text[m.end():]; end = rest.find("]")
            words = rest[:end].split() if end >= 0 else []
            val = val[:2] + "[ " + " ".join(words) + " ]" + rest[end + 1:].split("\n")[0].strip()
        val = re.sub(r"\.freeze$", "", val)
        out.append([m.group(1), val[:160] + ("…" if len(val) > 160 else ""), ln])
    return out[:20]


def _members(model):
    """What `card.x` can be: a column, an association or a method of the model or its modules."""
    if model not in _MEMBERS:
        meta = (u3.get(model) or {}).get("metadata") or {}
        got = {c.get("name") for c in meta.get("columns") or []} | {a.get("name") for a in meta.get("associations") or []}
        got |= {"id", "to_param", "present?", "blank?", "persisted?", "new_record?", "errors", "model_name", "cache_key", "each", "map", "any?", "none?", "size", "count", "first", "last"}
        incl = [t for s_, t, v, f in edges if s_ == model and v == "include"]
        for owner in [model] + incl:
            got |= set(re.findall(r"def (?:self\.)?(\w+[!?]?)", _read(owner)))
            got |= set(re.findall(r"(?:has_many|has_one|belongs_to|scope|has_rich_text|has_one_attached|has_many_attached|delegate)\s+:(\w+)", _read(owner)))
        _MEMBERS[model] = got
    return _MEMBERS[model]

# Views show models: a template that reads card.title, @card or json.(card, ...) shows Card.
# Without this, a model's page could not say which screens and JSON responses display it.
_VIEW_VAR = re.compile(r"(?<![\w.:@])@?([a-z_]\w*)\.([a-z_]\w*)")
_HTML_TAGS = {"div", "span", "p", "a", "button", "li", "ul", "ol", "svg", "img", "input", "label", "section", "header", "footer",
              "nav", "form", "h1", "h2", "h3", "h4", "strong", "em", "time", "template", "details", "summary", "dialog", "figure",
              "picture", "source", "table", "tr", "td", "th", "article", "aside", "main", "hr", "br", "small", "code", "pre", "meta", "link", "attributes"}
_JSON_VAR = re.compile(r"json\.\w*!?\s*\(?\s*@?([a-z_]\w*)\b")
_IVAR = re.compile(r"@([a-z_]\w*)")
for uid, n in nodes.items():
    if n["type"] != "view_template":
        continue
    text = _read(uid)
    vs = {v for v, meth in _VIEW_VAR.findall(text) if not (v == "tag" and meth in _HTML_TAGS) and _model_of_var(v)
          and meth in _members(_model_of_var(v))}
    for v in vs | set(_JSON_VAR.findall(text)) | set(_IVAR.findall(text)):
        m = _model_of_var(v)
        if m and (uid, m, "shows") not in seen:
            seen.add((uid, m, "shows"))
            edges.append([uid, m, "shows", "request"])

# Polymorphic links: Event belongs_to :eventable, and Card has_many :events, as: :eventable
# (through the Eventable module). The graph links Event to the module, not to Card, so
# "what uses Card" missed events, mentions and reactions. Read the has_many ... as: lines.
_incl = collections.defaultdict(list)
for s_, t, v, f in edges:
    if v == "include":
        _incl[s_].append(t)
for uid, n in nodes.items():
    if n["type"] != "model":
        continue
    for owner in [uid] + _incl[uid]:
        for m in re.finditer(r"has_(?:many|one)\s+:(\w+)([^\n]*)", _read(owner)):
            if not re.search(r"\bas:\s*:\w+", m.group(2)):
                continue
            cn = re.search(r"class_name:\s*[\"']([\w:]+)", m.group(2))
            tgt = cn.group(1) if cn else _model_of_var(m.group(1))
            if tgt in nodes and tgt != uid and (tgt, uid, "belongs_to_poly") not in seen:
                seen.add((tgt, uid, "belongs_to_poly"))
                edges.append([tgt, uid, "belongs_to_poly", "data"])

# Areas: routes follow their controller, tables and views follow their model or controller.
area = {}
area_inferred = {}
for uid, n in nodes.items():
    a, inferred = area_guess(uid, n["type"], u3.get(uid))
    if a:
        area[uid], area_inferred[uid] = a, inferred
for _ in range(3):
    for src, tgt, via, fam in edges:
        if fam == "tests":
            continue
        if src not in area and tgt in area and via in ("route_dispatch", "table", "migrates", "view_render", "render", "scheduled", "task_invoke"):
            area[src], area_inferred[src] = area[tgt], True
        if tgt not in area and src in area and via in ("table", "table_name", "view_render", "render"):
            area[tgt], area_inferred[tgt] = area[src], True
for uid in nodes:
    if uid not in area:
        area[uid], area_inferred[uid] = "Shared", True

# A view in a folder named for an area (cards/..., mailers/notification_mailer/...) belongs to it.
def view_area(uid):
    for seg in uid.split("/")[:-1]:
        seg = re.sub(r"_mailer$", "", seg)
        if seg in ("mailers", "layouts", "shared", "application") or seg in ACCESS_NS:
            continue
        r = re.sub(r"ies$", "y", seg)
        r = r[:-1] if r.endswith("s") else r
        for key in (r, seg):
            if key in ROOT_AREA:
                return ROOT_AREA[key]
        return None
    return None
if ROOT_AREA:
    for uid, n in nodes.items():
        if n["type"] == "view_template" and not uid.startswith("layouts/"):
            a = view_area(uid)
            if a:
                area[uid], area_inferred[uid] = a, False

# A view reached from two or more areas (layouts, shared partials) belongs to none of them.
render_src = collections.defaultdict(set)
for src, tgt, via, fam in edges:
    if via in ("view_render", "render"):
        render_src[tgt].add(src)
for _ in range(4):
    moved = False
    for uid, n in nodes.items():
        if n["type"] != "view_template" or not area_inferred.get(uid, True) or area[uid] == "Shared":
            continue
        froms = {area[s] for s in render_src[uid] if s in area} - {"Shared"}
        if uid.startswith("layouts/") or len(froms) >= 2 or (render_src[uid] and not froms):
            area[uid], moved = "Shared", True
    if not moved:
        break

# Framework patches (core extensions, initializer modules) that much of the app names are plumbing.
in_all = collections.Counter(tgt for src, tgt, via, fam in edges)
for uid, n in nodes.items():
    fp = n.get("file_path") or (u3.get(uid) or {}).get("file_path") or ""
    if n["type"] in ("lib", "concern") and re.search(r"(_ext/|config/initializers/)", fp) and in_all[uid] >= 15:
        PLUMBING.add(uid)

# Modules mixed into a large share of the app (auth concerns, framework patches) are plumbing.
inc_in = collections.Counter(tgt for src, tgt, via, fam in edges if via == "include")
for uid, n in inc_in.items():
    if n >= 30:
        PLUMBING.add(uid)

# Importance: PageRank over the app-only graph, without plumbing or structural/test edges.
app_ids = [u for u in nodes if u not in PLUMBING]
idx = {u: i for i, u in enumerate(app_ids)}
outn = collections.defaultdict(set)
for src, tgt, via, fam in edges:
    if fam in ("structure", "tests") or src not in idx or tgt not in idx:
        continue
    outn[src].add(tgt)
    outn[tgt].add(src)  # undirected: being central either way matters to a reader
N = len(app_ids)
pr = [1.0 / N] * N
for _ in range(60):
    nxt = [0.15 / N] * N
    for u in app_ids:
        nb = outn[u]
        if nb:
            share = 0.85 * pr[idx[u]] / len(nb)
            for v in nb:
                nxt[idx[v]] += share
        else:
            for i in range(N):
                nxt[i] += 0.85 * pr[idx[u]] / N
    pr = nxt
mx = max(pr)
importance = {u: round(pr[idx[u]] / mx, 3) for u in app_ids}
for u in PLUMBING:
    if u in nodes:
        importance[u] = 0.0
for u, n in nodes.items():
    if n["type"] == "migration":
        importance[u] = round(importance.get(u, 0) * 0.15, 3)  # touches every table; teaches little
    if n["type"] == "route" and re.match(r"(GET|POST|PUT|PATCH|DELETE|ANY) /(rails|cable)", u):
        PLUMBING.add(u)
        importance[u] = 0.0


_BLOCKS = {}


def _block_body(path, line):
    """The code inside a one-line block, read from the app's own file: '{ cards.touch_all }'."""
    key = (path, line)
    if key in _BLOCKS:
        return _BLOCKS[key]
    body = None
    try:
        lines = open(os.path.join(REPO, path), errors="replace").read().split("\n")
        src = lines[line - 1]
        m = re.search(r"(?:->|lambda|proc)?\s*\{\s*(?:\|[^|]*\|\s*)?(.*?)\s*\}\s*(?:,.*)?$", src)
        if m and m.group(1):
            body = m.group(1)
        elif re.search(r"\bdo\b(\s*\|[^|]*\|)?\s*$", src):
            nxt = [l.strip() for l in lines[line:line + 6] if l.strip() and not l.strip().startswith("#")]
            if nxt and nxt[0] != "end":
                body = nxt[0] + (" …" if len(nxt) > 1 and nxt[1] != "end" else "")
    except (OSError, IndexError):
        pass
    if body and len(body) > 60:
        body = body[:57].rstrip() + "…"
    _BLOCKS[key] = body
    return body


def block_name(name):
    """#<Proc app/x/y.rb:5> -> 'cards.touch_all (block, y.rb:5)', or 'a block at y.rb:5' when the code can't be read."""
    m = re.match(r"#<(lambda|Proc) (\S+?):(\d+)>", str(name))
    if not m:
        return str(name)
    where = f"{m.group(2).split('/')[-1]}:{m.group(3)}"
    body = _block_body(m.group(2), int(m.group(3))) if re.match(r"(app|lib|config)/", m.group(2)) else None
    return f"{body} (block, {where})" if body else f"a block at {where}"


def app_callbacks(m):
    out = []
    for c in m.get("callbacks", []) or []:
        if c.get("origin") != "app":
            continue
        se = c.get("side_effects") or {}
        effects = []
        for k, word in (("columns_written", "writes"), ("jobs_enqueued", "enqueues"),
                        ("mailers_triggered", "emails via"), ("services_called", "calls")):
            if se.get(k):
                effects.append(f"{word} {', '.join(se[k])}")
        cond = c.get("conditions") or {}
        def clean(v):  # drop Ruby object names that say nothing (a lambda condition shows as its class)
            vs = [x for x in (v if isinstance(v, list) else [v]) if x and not re.match(r"^#?<?[A-Z][\w:]*(Conditionals|Proc|Value)\b", str(x))]
            return ", ".join(str(x) for x in vs)
        cond_s = " ".join(f"{k}: {clean(v)}" for k, v in cond.items() if clean(v))
        name = block_name(c.get("filter"))
        out.append({"event": c["type"], "name": name, "if": cond_s, "effects": effects})
    return out


def framework_callback_count(m):
    return sum(1 for c in (m.get("callbacks") or []) if c.get("origin") != "app")


def summarize(uid, unit, t):
    """Kind-specific facts, the 'moldable' part of the unit page."""
    if not unit:
        return {}
    m = unit.get("metadata") or {}
    s = {}
    if t == "model":
        s["table"] = m.get("table_name")
        s["columns"] = [[c.get("name"), c.get("type")] for c in (m.get("columns") or [])]
        s["associations"] = [[a["type"], a["name"], a.get("target")] + ([a["through"]] if a.get("through") else []) for a in (m.get("associations") or [])]
        s["callbacks"] = app_callbacks(m)
        s["framework_callbacks"] = framework_callback_count(m)
        s["scopes"] = [sc.get("name") if isinstance(sc, dict) else sc for sc in (m.get("scopes") or [])]
        s["validations"] = [
            f"{v.get('type', '')} {', '.join(v.get('attributes', []) or [])}".strip() if isinstance(v, dict) else str(v)
            for v in (m.get("validations") or [])]
        s["concerns"] = [c.get("name") if isinstance(c, dict) else c for c in (m.get("inlined_concerns") or [])]
        s["parent"] = m.get("parent_class")
        s["enums"] = list((m.get("enums") or {}).keys()) if isinstance(m.get("enums"), dict) else []
        # The model's own methods and the ones its concerns bring in: name, kind, public or not, where defined
        s["methods"] = [[x.get("name"), x.get("kind"), x.get("visibility"), x.get("owner") or x.get("file_unit"), x.get("file_line") or x.get("line")]
                        for x in (m.get("methods") or []) if isinstance(x, dict) and x.get("name")]
    elif t == "controller":
        routes = m.get("routes") or {}
        filters = m.get("filters") or []
        acts = []
        for a in m.get("actions") or []:
            r = (routes.get(a) or [{}])[0]
            acts.append({"name": a, "verb": r.get("verb"), "path": r.get("path"),
                         "filters": [block_name(f["filter"]) for f in filters if f.get("origin") == "app" and a in (f.get("applies_to") or [])]})
        s["actions"] = acts
        s["filters"] = [{"kind": f["kind"], "name": block_name(f["filter"]), "owner": f.get("owner"),
                         "only": f.get("applies_to")} for f in filters if f.get("origin") == "app"]
        s["framework_filters"] = sum(1 for f in filters if f.get("origin") != "app")
        s["parent"] = m.get("parent_class")
        s["concerns"] = m.get("included_concerns") or []
    elif t == "job":
        s["queue"] = m.get("queue")
        s["params"] = [p.get("name") for p in (m.get("perform_params") or [])]
        eff = (m.get("method_effects") or {}).get("perform") or {}
        s["effects"] = {k: eff.get(k) for k in ("jobs_enqueued", "mail_sent", "services_called", "columns_written", "events_published") if eff.get(k)}
        s["retry"] = m.get("retry_on") or []
    elif t == "mailer":
        s["actions"] = m.get("actions") or []
        s["templates"] = m.get("templates") or {}
    elif t == "service":
        s["entry"] = m.get("entry_points") or []
        s["effects"] = {}
        me = m.get("method_effects") or {}
        if isinstance(me, dict):
            for meth, eff in me.items():
                if isinstance(eff, dict):
                    for k in ("jobs_enqueued", "mail_sent", "services_called", "columns_written", "events_published"):
                        if eff.get(k):
                            s["effects"].setdefault(k, []).extend(eff[k])
    elif t == "route":
        s["verb"], s["path"] = m.get("http_method"), m.get("path")
        s["to"] = f"{m.get('controller')}#{m.get('action')}"
        s["name"] = m.get("route_name")
    elif t in ("database_table", "database_view"):
        s["columns"] = [[c.get("name"), c.get("type")] for c in (m.get("columns") or [])]
        s["models"] = m.get("models") or []
        s["indexes"] = [i.get("name") for i in (m.get("indexes") or [])]
    elif t == "concern":
        s["scope"] = m.get("concern_scope")
        s["methods"] = m.get("public_methods") or []
        s["callbacks"] = m.get("callbacks_defined") or []
        s["scopes"] = m.get("scopes_defined") or []
    if t in ("concern", "model"):
        s["rules"], s["scope_bodies"] = short_rules(uid)
        s["checks"] = save_checks(uid)
    if ((nodes.get(uid) or {}).get("file_path") or (u3.get(uid) or {}).get("file_path") or "").endswith(".rb"):
        s["consts"] = fixed_values(uid)
    git = m.get("git") or {}
    if git:
        s["git"] = {"last": git.get("last_modified"), "commits": git.get("commit_count"),
                    "recent": [[c["sha"], c["message"]] for c in (git.get("recent_commits") or [])[:8]]}
    return s


def purpose(uid, t, s):
    """One factual line a reader can scan. Built from facts, never guessed."""
    if t == "model":
        assoc = [a[2] for a in s.get("associations", []) if a[0] == "belongs_to"]
        bits = [f"{len(s.get('columns', []))} columns"]
        if assoc:
            bits.append("belongs to " + ", ".join(assoc[:3]) + (f" and {len(assoc) - 3} more" if len(assoc) > 3 else ""))
        if s.get("callbacks"):
            bits.append(f"{len(s['callbacks'])} app callbacks")
        return " · ".join(bits)
    if t == "controller":
        acts = s.get("actions", [])
        return f"{len(acts)} actions" + (": " + ", ".join(a["name"] for a in acts[:4]) + ("…" if len(acts) > 4 else "") if acts else "")
    if t == "route":
        return f"→ {s.get('to')}"
    if t == "job":
        bits = [f"queue {s.get('queue')}"] if s.get("queue") else []
        e = s.get("effects", {})
        if e.get("mail_sent"):
            bits.append("sends " + ", ".join(e["mail_sent"]))
        if e.get("jobs_enqueued"):
            bits.append("enqueues " + ", ".join(e["jobs_enqueued"]))
        return " · ".join(bits)
    if t == "mailer":
        return "emails: " + ", ".join(s.get("actions", []))
    if t == "service":
        e = s.get("effects", {})
        bits = []
        if e.get("jobs_enqueued"):
            bits.append("enqueues " + ", ".join(sorted(set(e["jobs_enqueued"]))))
        if e.get("events_published"):
            bits.append("publishes " + ", ".join(sorted(set(e["events_published"]))))
        return " · ".join(bits)
    if t in ("database_table", "database_view"):
        return f"{len(s.get('columns', []))} columns" + (" · " + ", ".join(s.get("models")) if s.get("models") else "")
    if t == "concern":
        return f"{s.get('scope') or ''} concern".strip()
    return ""


def beacons(t, s):
    """Rails declarations that signal behaviour, as short badges."""
    b = []
    if t == "model":
        for a in s.get("associations", [])[:0]:
            pass
        for c in s.get("callbacks", []):
            b.append(c["event"])
        if s.get("scopes"):
            b.append(f"{len(s['scopes'])} scopes")
        if s.get("concerns"):
            b.append("includes " + ", ".join(s["concerns"][:2]))
    elif t == "controller":
        for f in s.get("filters", []):
            b.append(f"{f['kind']}_action {f['name']}")
    elif t == "job":
        e = s.get("effects", {})
        if e.get("mail_sent"):
            b.append("deliver_later")
        if e.get("jobs_enqueued"):
            b.append("perform_later")
    elif t == "service":
        e = s.get("effects", {})
        if e.get("jobs_enqueued"):
            b.append("perform_later")
    return list(dict.fromkeys(b))[:4]


units_out = {}
sources = {}
for uid, n in nodes.items():
    t = n["type"]
    unit = u3.get(uid)
    s = summarize(uid, unit, t)
    units_out[uid] = {
        "id": uid, "kind": t, "kindLabel": KIND_LABEL.get(t, t), "label": label_for(uid, t),
        "layer": LAYER_OF[t], "area": area[uid], "areaGuessed": area_inferred.get(uid, True),
        "file": n.get("file_path") or (unit or {}).get("file_path"),
        "importance": importance.get(uid, 0.0), "plumbing": uid in PLUMBING,
        "purpose": purpose(uid, t, s), "beacons": beacons(t, s), "facts": s,
    }
    if unit and unit.get("source_code"):
        sources[uid] = unit["source_code"][:20000]

# Routes that reach no action: `resource :role` draws seven routes, but Users::RolesController only
# defines update and there are no templates for the rest, so six of them would fail. Mark them.
_dispatch = {}
for s_, t, v, f in edges:
    if v == "route_dispatch":
        _dispatch.setdefault(s_, t)
_inc = collections.defaultdict(list)
for s_, t, v, f in edges:
    if v in ("include", "inheritance", "extend"):
        _inc[s_].append(t)
_no_action_routes = 0
for uid, u in units_out.items():
    if u["kind"] != "route":
        continue
    to = (u["facts"] or {}).get("to") or ""
    cu = _dispatch.get(uid)
    if "#" not in to or not cu or cu not in units_out:
        continue
    cpath, act = to.split("#", 1)
    texts, todo, seen_c = [], [cu], set()
    while todo and len(seen_c) < 20:
        c = todo.pop()
        if c in seen_c:
            continue
        seen_c.add(c)
        texts.append(_read(c))
        todo += [x for x in _inc.get(c, []) if x != "ApplicationController" and not x.startswith("Action")]
    defined = set(re.findall(r"def (\w+)", "\n".join(texts)))
    templ = glob.glob(os.path.join(REPO, "app/views", cpath, act + ".*"))
    if act not in defined and not templ and texts[0]:
        u["facts"]["noAction"] = True
        u["beacons"] = ["no action behind it"] + [x for x in (u.get("beacons") or []) if x != "no action behind it"]
        _no_action_routes += 1
print("routes with no action:", _no_action_routes, file=sys.stderr)

# ---------- Flows: turn the assembler's steps into a readable line of stops ----------
flows_raw = json.load(open(FLOWS))

MODEL_BY_VAR = {}
for uid, u in units_out.items():
    if u["kind"] == "model":
        base = uid.split("::")[-1]
        MODEL_BY_VAR[re.sub(r"(?<!^)(?=[A-Z])", "_", base).lower()] = uid
WRITE_METHODS = {"update!": "update", "update": "update", "save!": "save", "save": "save",
                 "create!": "create", "create": "create", "destroy!": "destroy", "destroy": "destroy",
                 "update_columns": None, "touch": None}
EVENT_CALLBACKS = {
    "update": ["before_validation", "after_validation", "before_save", "around_save", "before_update", "after_update", "after_save", "after_commit", "after_update_commit", "after_save_commit"],
    "save": ["before_validation", "after_validation", "before_save", "after_save", "after_commit", "after_save_commit"],
    "create": ["before_validation", "after_validation", "before_save", "before_create", "after_create", "after_save", "after_commit", "after_create_commit", "after_save_commit"],
    "destroy": ["before_destroy", "after_destroy", "after_commit", "after_destroy_commit"],
}


def model_for_target(target):
    if not target:
        return None
    t = target.split(".")[-1].lstrip("@")
    if t in units_out and units_out[t]["kind"] == "model":
        return t
    if t in MODEL_BY_VAR:
        return MODEL_BY_VAR[t]
    # association chains like organization.activity_events → ActivityEvent
    sing = re.sub(r"ies$", "y", t)
    sing = re.sub(r"s$", "", sing)
    return MODEL_BY_VAR.get(sing)


def target_unit(op):
    tgt = op.get("target") or ""
    if op.get("mailer_action"):
        return op["mailer_action"].split("#")[0], op["mailer_action"]
    base = tgt.replace(".new", "").split(".")[0]
    if base in units_out:
        return base, None
    return None, None


def op_text(op):
    return block_name(_op_text(op))


def _op_text(op):
    t = op.get("type")
    if t == "call":
        tgt = op.get("target")
        return f"{tgt}.{op.get('method')}" if tgt else op.get("method")
    if t == "async":
        return f"{op.get('target')}.{op.get('method')}"
    if t == "response":
        return f"{op.get('render_method')} ({op.get('status_code')})"
    if t == "dynamic_dispatch":
        return f"{op.get('target')}.{op.get('method')}(…)"
    if t == "transaction":
        return "transaction"
    if t == "conditional":
        return f"{op.get('kind')} {op.get('condition')}"
    return t or "?"


# ---------- Following methods: read the body of a method the trace stops at ----------
# The flow assembler stops at private methods, concern methods and model methods. To keep the trace going,
# read the method's own code (in the class, its included modules, or its parents) and list its lines,
# opening calls to the same class inline and calls to other classes as stops of their own.
ANCESTORS = collections.defaultdict(list)
for _s, _t, _via, _fam in edges:
    if _via in ("include", "inheritance", "extend"):
        ANCESTORS[_s].append(_t)
_FILE_CACHE = {}


_READ_REV = [None]


def _lines_of(path):
    if path not in _FILE_CACHE:
        if _READ_REV[0] and path:
            r = subprocess.run(["git", "-C", REPO, "show", f"{_READ_REV[0]}:{path}"], capture_output=True, text=True, errors="replace")
            _FILE_CACHE[path] = r.stdout.split("\n") if r.returncode == 0 else []
            return _FILE_CACHE[path]
        try:
            _FILE_CACHE[path] = open(os.path.join(REPO, path), errors="replace").read().split("\n")
        except (OSError, TypeError):
            _FILE_CACHE[path] = []
    return _FILE_CACHE[path]


def _search_owners(owner):
    seen, order = set(), [owner]
    i = 0
    while i < len(order) and len(order) < 60:
        for a in ANCESTORS.get(order[i], []):
            if a not in seen and a not in order:
                order.append(a)
        seen.add(order[i])
        i += 1
    return order



def _assoc_target(model, name):
    for a in ((u3.get(model) or {}).get("metadata") or {}).get("associations") or []:
        if a.get("name") == name and a.get("target"):
            return a["target"]
    return None


_STATEFUL = re.compile(r"\b(update!?|update_columns?|destroy!?|delete|toggle!|increment!|decrement!|save!?)\b")


def consequences(reader, model):
    """Where `reader` hands work to another model that can then change `model` on its own:
    reader calls x.y.meth (x, y resolved through associations), and meth's body calls model#m,
    where m changes the record. Returns [(other model, meth, m, that line)]."""
    out, src = [], _read(reader)
    def resolve(base, name):
        return _assoc_target(base, name) or (_model_of_var(name) if name not in {"self"} else None)
    for m_ in re.finditer(r"(?<![\w.:@])(\w+)\.(\w+)\.([a-z_]\w*[!?]?)", src):
        m1 = resolve(reader, m_.group(1))
        m2 = m1 and _assoc_target(m1, m_.group(2))
        if not m2 or m2 in (model, reader):
            continue
        d = find_def(m2, m_.group(3))
        if not d:
            continue
        for _, line in d[3]:
            for c in re.finditer(r"(?<![\w.:@])(\w+)\.([a-z_]\w*[!?]?)", line):
                if resolve(m2, c.group(1)) != model:
                    continue
                d2 = find_def(model, c.group(2))
                if d2 and any(_STATEFUL.search(t) for _, t in d2[3]):
                    out.append((m2, m_.group(3), c.group(2), line.strip()))
    return list(dict.fromkeys(out))

def find_def(owner, meth):
    """(owner that defines it, file, def line, [(line no, text)]) for owner#meth, or None."""
    if not meth or not re.fullmatch(r"\w+[!?=]?", meth):
        return None
    for o in _search_owners(owner):
        path = (units_out.get(o) or {}).get("file") or (nodes.get(o) or {}).get("file_path")
        if not path or not path.startswith("app/"):
            continue
        lines = _lines_of(path)
        for i, l in enumerate(lines):
            m = re.match(rf"(\s*)def {re.escape(meth)}(?=[\s(;=]|$)(.*)", l)
            if not m:
                continue
            ind, rest = len(m.group(1)), m.group(2)
            one = re.match(r"(?:\([^)]*\))?\s*=\s*(.+)", rest)
            if one:
                return o, path, i + 1, [(i + 1, one.group(1))]
            body = []
            for j in range(i + 1, min(len(lines), i + 80)):
                lj = lines[j]
                if lj.strip() == "end" and len(lj) - len(lj.lstrip()) <= ind:
                    break
                body.append((j + 1, lj))
            return o, path, i + 1, body
    return None


_SKIP_LINE = re.compile(r"^(end|else|elsif\b.*|rescue\b.*|ensure|begin|\}|\)|do|then)$")
_CONST_CALL = re.compile(r"\b([A-Z][A-Za-z0-9_]*(?:::[A-Z][A-Za-z0-9_]*)*)(?:\.new\b(?:\([^()]*\))?)?\.([a-z_]\w*[!?]?)")
_VAR_CALL = re.compile(r"(?<![\w.:])(@?[a-z_]\w*)\.([a-z_]\w*[!?]?)")
_BARE_CALL = re.compile(r"^(?:[\w@.\[\]:]+\s*(?:=|\|\|=)\s*)?(?:return\s+)?(?:self\.)?([a-z_]\w*[!?]?)(?=\s|\(|$)")
_RUBY_WORDS = {"if", "unless", "return", "raise", "yield", "case", "when", "while", "until", "super", "puts", "redirect_to",
               "render", "head", "respond_to", "format", "params", "cookies", "session", "request", "self", "not", "and", "or",
               "true", "false", "nil", "private", "protected", "new", "tap", "then", "do", "end", "loop", "sleep", "lambda", "proc"}
MAX_FOLLOW_DEPTH = 3
MAX_BODY_LINES = 14


MAX_HOPS = 5
MAX_EXTRA_STOPS = 30


def _statements(body):
    """Join lines that continue one statement (open brackets, trailing commas, leading dots) into one."""
    out, cur, bal, last = [], None, 0, ""
    for ln, raw in body:
        s = raw.strip()
        if cur and (bal > 0 or last.endswith((",", "\\", "&&", "||", "(", "[", "{", "=")) or s.startswith((".", "&.", "&&", "||"))):
            cur[2] += 1
        else:
            if cur:
                out.append(cur)
            cur = [ln, s, 0]
            bal = 0
        last = s
        code = re.sub(r"\"[^\"]*\"|'[^']*'", "", s)
        bal += code.count("(") + code.count("[") + code.count("{") - code.count(")") - code.count("]") - code.count("}")
        bal = max(bal, 0)
    if cur:
        out.append(cur)
    return out


def follow_method(owner, meth, depth, visited, extra, how="call", cond=None, hops=0, parent=None):
    """Lines of owner#meth for the trace. Calls into other classes become stops appended to `extra`."""
    key = f"{owner}#{meth}"
    if key in visited or depth > MAX_FOLLOW_DEPTH:
        return None
    found = find_def(owner, meth)
    if not found:
        return None
    visited.add(key)
    definer, path, dline, body = found
    out = []
    stmts = [x for x in _statements(body) if x[1] and not x[1].startswith("#")]
    for ln, s, cont in stmts:
        if s.startswith("rescue"):
            what = re.sub(r"\s*=>\s*\w+$", "", s[6:].strip())
            names = [w.split("::")[-1] for w in re.split(r",\s*", what) if w]
            out.append({"text": "If it fails" + (f" with {', '.join(names[:3])}{' or others' if len(names) > 3 else ''}:" if names else ":"), "line": ln, "label": True})
            continue
        if s.startswith("elsif "):
            out.append({"text": "Otherwise, if " + s[6:].strip() + ":", "line": ln, "label": True})
            continue
        if s == "else":
            out.append({"text": "Otherwise:", "line": ln, "label": True})
            continue
        if _SKIP_LINE.match(s):
            continue
        if len(out) >= MAX_BODY_LINES:
            out.append({"text": f"… and {len(stmts) - len(out)} more lines", "line": None, "more": True})
            break
        if cont and not s.endswith((" do", "|")):
            s = s.rstrip(",(\\[{ ") + " …"
        step = {"text": s if len(s) <= 110 else s[:107] + "…", "line": ln}
        job = re.search(r"\b([A-Z][\w:]*)\.(?:set\([^)]*\)\.)?perform_(later|now|all_later)\b", s)
        mail = re.search(r"\b([A-Z][\w:]*Mailer)\.(?:with\([^)]*\)\.)?(\w+)", s) if "deliver" in s else None
        if job and job.group(1) in units_out:
            j = job.group(1)
            step["unit"], step["go"] = j, "async"
            stop = {"unit": j, "label": f"{j}#perform", "kind": units_out[j]["kind"], "how": "async", "cond": cond,
                    "file": units_out[j]["file"], "ops": [], "fw": 0, "followed": True, "from": parent}
            if len(extra) < MAX_EXTRA_STOPS and hops < MAX_HOPS:
                extra.append(stop)
                stop["ops"] = follow_method(j, "perform", 1, visited, extra, "async", hops=hops + 1, parent=stop["label"]) or []
        elif mail and mail.group(1) in units_out:
            step["unit"], step["go"] = mail.group(1), "mail"
            if f"{mail.group(1)}#{mail.group(2)}" not in visited:
                visited.add(f"{mail.group(1)}#{mail.group(2)}")
                extra.append({"unit": mail.group(1), "label": f"{mail.group(1)}#{mail.group(2)}", "kind": "mailer", "how": "mail",
                              "cond": cond, "file": units_out[mail.group(1)]["file"], "ops": [], "fw": 0, "followed": True, "from": parent})
        else:
            hit = None
            for m in _CONST_CALL.finditer(s):
                c, cm = m.group(1), m.group(2)
                if c in units_out and c != owner and not units_out[c]["plumbing"]:
                    hit = (c, "call" if ".new" in m.group(0) and cm == "new" else cm)
                    break
            if not hit:
                for m in _VAR_CALL.finditer(s):
                    v, vm = m.group(1), m.group(2)
                    if v in ("self", "params", "request", "cookies", "session", "response", "format"):
                        continue
                    mdl = model_for_target(v)
                    if mdl and mdl != owner and find_def(mdl, vm):
                        hit = (mdl, vm)
                        break
            if hit:
                c, cm = hit
                step["unit"] = c
                if find_def(c, cm) and f"{c}#{cm}" not in visited and len(extra) < MAX_EXTRA_STOPS and hops < MAX_HOPS:
                    stop = {"unit": c, "label": f"{c}#{cm}", "kind": "model" if units_out[c]["kind"] == "model" else units_out[c]["kind"],
                            "how": "call", "cond": cond, "file": units_out[c]["file"], "ops": [], "fw": 0, "followed": True, "from": parent}
                    pos = len(extra)
                    extra.append(stop)
                    fd = find_def(c, cm)
                    stop["line"], stop["defFile"] = fd[2], fd[1]
                    stop["ops"] = follow_method(c, cm, 1, visited, extra, hops=hops + 1, parent=stop["label"]) or []
            else:
                b = _BARE_CALL.match(s)
                if b and b.group(1) not in _RUBY_WORDS and b.group(1) != meth:
                    sub = follow_method(owner, b.group(1), depth + 1, visited, extra, cond=cond, hops=hops, parent=parent)
                    if sub:
                        fd = find_def(owner, b.group(1))
                        step["sub"] = sub
                        step["via"] = {"name": b.group(1), "owner": fd[0] if fd[0] in units_out else None,
                                       "file": fd[1], "line": fd[2]}
        out.append(step)
    return out


def build_flow(entry, f):
    steps = f.get("steps") or []
    by_unit = {}
    for s in steps:
        by_unit.setdefault(s["unit"].split("#")[0], s)
        by_unit.setdefault(s["unit"], s)
    visited = set()

    def stops_for(step, how, cond=None, parent=None):
        uid = step["unit"].split("#")[0]
        key = step["unit"]
        if key in visited:
            return []
        visited.add(key)
        out = []
        ctrl = units_out.get(uid, {})
        filters_app = {x["name"]: x.get("owner") for x in ctrl.get("facts", {}).get("filters", [])} if ctrl.get("kind") == "controller" else {}
        stop = {"unit": uid if uid in units_out else None, "label": step["unit"], "kind": step["type"],
                "how": how, "cond": cond, "file": step.get("file_path"), "ops": [], "fw": 0, "from": parent}
        children = []

        def walk(ops, cond_here=None, in_tx=False):
            for op in ops:
                t = op.get("type")
                if t == "transaction":
                    stop["ops"].append({"text": "transaction begins", "line": op.get("line"), "tx": True})
                    walk(op.get("nested") or [], cond_here, True)
                    stop["ops"].append({"text": "transaction ends", "tx": True})
                    continue
                if t == "conditional":
                    walk(op.get("then_ops") or [], f"if {op.get('condition')}", in_tx)
                    walk(op.get("else_ops") or [], f"unless {op.get('condition')}", in_tx)
                    continue
                meth = op.get("method")
                # Filters before the action.
                if stop["kind"] == "controller" and t == "call" and not op.get("target"):
                    if block_name(meth) in filters_app:
                        owner = filters_app[block_name(meth)]
                        children.append(("filter", {"unit": None, "label": block_name(meth), "kind": "filter", "how": "filter",
                                                    "owner": owner, "appWide": owner in PLUMBING or owner == "ApplicationController" or owner not in nodes,
                                                    "cond": None, "file": op.get("file"), "line": op.get("line"), "ops": [], "fw": 0}))
                        continue
                    if op.get("file") is None:
                        stop["fw"] += 1
                        continue
                tu, mail_action = target_unit(op)
                if t == "async" or (meth == "deliver_later"):
                    sub = by_unit.get(mail_action) or by_unit.get(op.get("target")) or by_unit.get(tu)
                    kind = "mail" if meth == "deliver_later" else "async"
                    stop["ops"].append({"text": op_text(op), "line": op.get("line"), "cond": cond_here, "go": kind})
                    if sub:
                        children.append(("branch", (sub, kind, cond_here)))
                    continue
                # Model writes: stitch in the app callbacks they fire.
                if meth in WRITE_METHODS and WRITE_METHODS[meth]:
                    mdl = model_for_target(op.get("target"))
                    stop["ops"].append({"text": op_text(op), "line": op.get("line"), "cond": cond_here})
                    if mdl:
                        evs = EVENT_CALLBACKS[WRITE_METHODS[meth]]
                        ev = WRITE_METHODS[meth]
                        def fires(c):  # after_commit ... on: update does not fire on create
                            m = re.search(r"\bon: ([\w, ]+)", c.get("if") or "")
                            return not m or ev == "save" or ev in [x.strip() for x in m.group(1).split(",")]
                        cbs = [c for c in units_out[mdl]["facts"].get("callbacks", []) if c["event"] in evs and fires(c)]
                        cbs.sort(key=lambda c: evs.index(c["event"]))  # run order
                        if cbs:
                            extra = []
                            cops = []
                            for c in cbs:
                                cop = {"text": f"{c['event']} {c['name']}" + (f" ({c['if']})" if c['if'] else ""), "effects": c["effects"]}
                                fd = find_def(mdl, c["name"]) if re.fullmatch(r"\w+[!?]?", c["name"] or "") else None
                                sub = follow_method(mdl, c["name"], 1, visited, extra, cond=cond_here, parent=f"{mdl} callbacks on {WRITE_METHODS[meth]}") if fd else None
                                if sub:
                                    cop["sub"] = sub
                                    cop["via"] = {"name": c["name"], "owner": fd[0] if fd[0] in units_out else None, "file": fd[1], "line": fd[2]}
                                cops.append(cop)
                            children.append(("callbacks", {"unit": mdl, "label": f"{mdl} callbacks on {WRITE_METHODS[meth]}",
                                                           "kind": "callbacks", "how": "callbacks", "cond": cond_here,
                                                           "file": units_out[mdl]["file"], "stitched": True,
                                                           "ops": cops, "fw": 0, "from": stop["label"]}))
                            for x in extra:
                                children.append(("callbacks", x))
                    continue
                # A call on a variable named for a model (delivery.deliver in Webhook::DeliveryJob) runs
                # that model's method: show it as its own stop, so the job reaches the model it drives.
                if not tu and op.get("target") and meth and re.fullmatch(r"@?[a-z_]+", op["target"]):
                    mdl = model_for_target(op["target"])
                    if mdl and mdl != uid:
                        mfile = units_out[mdl].get("file") or ""
                        try:
                            msrc = open(os.path.join(REPO, mfile), errors="replace").read().split("\n") if mfile else []
                        except OSError:
                            msrc = []
                        dline = next((i + 1 for i, l in enumerate(msrc) if re.match(rf"\s*def {re.escape(meth)}\b", l)), None)
                        if dline:
                            tu = mdl
                            if f"{mdl}#{meth}" not in visited:
                                mstop = {"unit": mdl, "label": f"{mdl}#{meth}", "kind": "model", "how": "call",
                                         "cond": cond_here, "file": mfile, "line": dline, "ops": [], "fw": 0, "from": stop["label"]}
                                extra = []
                                mstop["ops"] = follow_method(mdl, meth, 1, visited, extra, cond=cond_here, parent=mstop["label"]) or []
                                mstop["followed"] = bool(mstop["ops"])
                                children.append(("callbacks", mstop))
                                for x in extra:
                                    children.append(("callbacks", x))
                gop = {"text": op_text(op), "line": op.get("line"), "cond": cond_here,
                       "unit": tu if tu and tu != uid else None}
                # A call to a method of this class or its modules (sign_in, start_new_session_for): open it inline.
                if not tu and not op.get("target") and meth and t == "call":
                    extra = []
                    fd = find_def(uid, meth)
                    sub = follow_method(uid, meth, 1, visited, extra, cond=cond_here, parent=stop["label"]) if fd else None
                    if sub:
                        gop["sub"] = sub
                        gop["via"] = {"name": meth, "owner": fd[0] if fd[0] in units_out else None, "file": fd[1], "line": fd[2]}
                        for x in extra:
                            children.append(("callbacks", x))
                stop["ops"].append(gop)
                sub = by_unit.get(tu) if tu and tu != uid else None
                if sub and sub["type"] != "model":
                    children.append(("branch", (sub, "call", cond_here)))

        walk(step.get("operations") or [])
        # Filters come before the stop that owns them.
        for kind, ch in children:
            if kind == "filter":
                out.append(ch)
        out.append(stop)
        for kind, ch in children:
            if kind == "callbacks":
                out.append(ch)
            elif kind == "branch":
                sub, how2, c2 = ch
                out.extend(stops_for(sub, how2, c2, stop["label"]))
        return out

    stops = stops_for(steps[0], "entry") if steps else []
    route = f.get("route")
    return {"entry": entry, "route": route, "stops": stops}


flows = {}
for entry, f in flows_raw[GEN_TO].items():
    if "error" in f or not f.get("steps"):
        continue
    fl = build_flow(entry, f)
    if len(fl["stops"]) >= 2 or entry.endswith("#perform"):
        flows[entry] = fl
flows_before = {}
# The before-trace must read code as it was at the base commit, or lines read from the code
# (past where the recorded trace stops) would show today's code and hide the change.
_base = CFG.get("sha_from") or json.load(open(glob.glob(os.path.join(WOODS, "explorer", "impacts", "*", "impact.json"))[0]))["range"]["from"]["git_sha"]
_now_cache = dict(_FILE_CACHE); _FILE_CACHE.clear(); _READ_REV[0] = _base
for entry, f in flows_raw[GEN_FROM].items():
    if "error" in f or not f.get("steps"):
        continue
    flows_before[entry] = build_flow(entry, f)
_FILE_CACHE.clear(); _FILE_CACHE.update(_now_cache); _READ_REV[0] = None


def flow_units(fl):
    return {s["unit"] for s in fl["stops"] if s.get("unit")}

# ---------- Changes: semantic deltas between generations, grouped by commit ----------

def mdl_facts(u, uid):
    if not u:
        return None
    return summarize(uid, u, u["type"])


def plural(n, word):
    return f"{n} {word}" + ("" if n == 1 else "s")


def is_comment(line):
    t = line.strip()
    return not t or t.startswith("#") or t.startswith("<%#") or t.startswith("//")


def code_item(added, removed):
    """One plain line for a code change: what it adds or removes, counting only code, not comments."""
    a = [l for l in added if not is_comment(l)]
    r = [l for l in removed if not is_comment(l)]
    new_defs = [l.strip()[4:].split("(")[0] for l in a if l.strip().startswith("def ")]
    gone_defs = [l.strip()[4:].split("(")[0] for l in r if l.strip().startswith("def ")]
    gone_defs = [g for g in gone_defs if g not in new_defs]
    new_defs = [n for n in new_defs if n not in [l.strip()[4:].split("(")[0] for l in r if l.strip().startswith("def ")]]
    parts = []
    if new_defs:
        parts.append("Adds method " + ", ".join(new_defs[:4]) + ("" if len(new_defs) <= 4 else f" and {len(new_defs) - 4} more"))
    if gone_defs:
        parts.append("removes method " + ", ".join(gone_defs[:4]))
    if parts:
        txt = "; ".join(parts)
        return {"what": "code", "text": txt[0].upper() + txt[1:]}
    if not a and not r:
        return {"what": "code", "text": "Edits comments only"} if (added or removed) else None
    if a and not r:
        return {"what": "code", "text": f"Adds {plural(len(a), 'line')}"}
    if r and not a:
        return {"what": "code", "text": f"Removes {plural(len(r), 'line')}"}
    return {"what": "code", "text": f"Changes {plural(max(len(a), len(r)), 'line')}" + (f" (+{len(a)} −{len(r)})" if len(a) != len(r) else "")}


def delta(uid):
    before, after = u1.get(uid), u3.get(uid)
    t = (after or before)["type"]
    items = []
    if not before:
        items.append({"what": "added", "text": f"New {KIND_LABEL.get(t, t).lower()} {uid}"})
    elif not after:
        items.append({"what": "removed", "text": f"Removed {KIND_LABEL.get(t, t).lower()} {uid}"})
    fb, fa = (mdl_facts(before, uid) or {}), (mdl_facts(after, uid) or {})
    if before and after:
        if t == "model":
            cb_b = {(c["event"], c["name"]) : c for c in fb.get("callbacks", [])}
            cb_a = {(c["event"], c["name"]) : c for c in fa.get("callbacks", [])}
            for k in cb_a.keys() - cb_b.keys():
                c = cb_a[k]
                items.append({"what": "callback", "key": k[1], "text": f"Adds callback {k[0]} {k[1]}" + (f", {c['if']}" if c["if"] else ""), "risk": "hidden"})
            for k in cb_b.keys() - cb_a.keys():
                items.append({"what": "callback", "key": k[1], "text": f"Removes callback {k[0]} {k[1]}", "risk": "hidden"})
            for sc in set(fa.get("scopes", [])) - set(fb.get("scopes", [])):
                items.append({"what": "scope", "key": sc, "text": f"Adds scope {sc}"})
            for a in {tuple(x) for x in fa.get("associations", [])} - {tuple(x) for x in fb.get("associations", [])}:
                items.append({"what": "association", "key": a[1], "text": f"Adds {a[0]} {a[1]}"})
        if t == "controller":
            fl_b = {f["name"]: f for f in fb.get("filters", [])}
            for name, f in {f["name"]: f for f in fa.get("filters", [])}.items():
                if name not in fl_b:
                    items.append({"what": "filter", "key": name, "text": f"Adds {f['kind']}_action {name}" + (" on " + ", ".join(f["only"]) if f.get("only") else ""), "risk": "access"})
            for name in fl_b.keys() - {f["name"] for f in fa.get("filters", [])}:
                items.append({"what": "filter", "key": name, "text": f"Removes filter {name}", "risk": "access"})
        # Edges added / removed (calls, jobs, mail).
        eb = {(e["target"], e["via"]) for e in g1["edges"].get(uid, [])}
        ea = {(e["target"], e["via"]) for e in g3["edges"].get(uid, [])}
        for tgt, via in sorted(ea - eb):
            if via in ("job_enqueue",):
                items.append({"what": "edge", "key": tgt.split("::")[-1], "text": f"Now enqueues {tgt}", "risk": "async"})
        for tgt, via in sorted(eb - ea):
            if via in ("job_enqueue",):
                items.append({"what": "edge", "key": tgt.split("::")[-1], "text": f"No longer enqueues {tgt}", "risk": "async"})
    # Source diff.
    sb = (before or {}).get("source_code") or ""
    sa = (after or {}).get("source_code") or ""
    diff = list(difflib.unified_diff(sb.splitlines(), sa.splitlines(), lineterm="", n=2))
    added = [l[1:] for l in diff if l.startswith("+") and not l.startswith("+++")]
    removed = [l[1:] for l in diff if l.startswith("-") and not l.startswith("---")]
    if before and after and not items:
        ci = code_item(added, removed)
        if ci:
            items.append(ci)
    if after and after["type"] == "job" and not before:
        q = (after.get("metadata") or {}).get("queue")
        if q:
            items[0]["text"] += f" on queue {q}"
    return {"items": items, "diff": diff, "added": len(added), "removed": len(removed)}


impact_path = glob.glob(os.path.join(WOODS, "explorer", "impacts", "*", "impact.json"))[0]
impact = json.load(open(impact_path))
sha_from = CFG.get("sha_from") or impact["range"]["from"]["git_sha"]
sha_to = CFG.get("sha_to") or impact["range"]["to"]["git_sha"]
log = subprocess.run(["git", "-C", REPO, "log", "--reverse", "--format=%H%x09%s%x09%an%x09%aI", f"{sha_from}..{sha_to}"],
                     capture_output=True, text=True).stdout.strip().splitlines()
commits = []
for line in log:
    sha, msg, author, date = line.split("\t")
    files = subprocess.run(["git", "-C", REPO, "show", "--name-only", "--format=", sha], capture_output=True, text=True).stdout.split()
    commits.append({"sha": sha[:7], "message": msg, "author": author, "date": date, "files": files})

changed_ids = [c["identifier"] for c in impact["changed"]]
file_to_units = collections.defaultdict(set)
for uid in changed_ids:
    u = u3.get(uid) or u1.get(uid)
    fp = (u or {}).get("file_path") or ""
    rel = (os.path.relpath(fp, REPO) if fp.startswith(os.path.abspath(REPO) + "/") else fp.split("/canopy/")[-1]) if fp else ""
    file_to_units[rel].add(uid)
    # caching units are keyed by file path
    if uid.startswith("app/"):
        file_to_units[uid].add(uid)

layer_rank = {k: i for i, (k, _, _) in enumerate(LAYERS)}
deltas = {uid: delta(uid) for uid in changed_ids}

# Which flows each changed unit sits on (before or after).
def flows_touching(uid, flowset):
    return sorted(e for e, fl in flowset.items() if uid in flow_units(fl))

# Places that write each model: a new model callback also runs from these.
writers = collections.defaultdict(set)
for e, fl in flows.items():
    for s in fl["stops"]:
        if s["kind"] == "callbacks" and s.get("unit"):
            writers[s["unit"]].add(e)

def fa_filters(uid):
    return (summarize(uid, u3[uid], "controller") or {}).get("filters", [])


def unit_rel(uid):
    u = u3.get(uid) or u1.get(uid)
    fp = (u or {}).get("file_path") or ""
    if uid.startswith("app/"):
        return uid
    return (os.path.relpath(fp, REPO) if fp.startswith(os.path.abspath(REPO) + "/") else fp.split("/canopy/")[-1]) if fp else ""


_cd = {}
def commit_file_diff(sha, rel):
    if (sha, rel) not in _cd:
        out = subprocess.run(["git", "-C", REPO, "show", "--format=", "-U2", sha, "--", rel], capture_output=True, text=True).stdout
        lines = [l for l in out.splitlines() if not l.startswith(("diff --git", "index ", "--- ", "+++ ", "new file", "deleted file", "similarity", "rename "))]
        _cd[(sha, rel)] = lines
    return _cd[(sha, rel)]


# Which commit each whole-range fact belongs to: the latest commit whose own diff names it, else the last one to touch the file.
touching = collections.defaultdict(list)
for c in commits:
    for f in c["files"]:
        touching[f].append(c["sha"])
fact_home = {}
for uid in changed_ids:
    rel = unit_rel(uid)
    shas = touching.get(rel, [])
    for i, it in enumerate(deltas[uid]["items"]):
        home = shas[-1] if shas else None
        key = it.get("key")
        if key and it["what"] not in ("added", "removed"):
            for sha in reversed(shas):
                if any(key in l for l in commit_file_diff(sha, rel) if l[:1] in "+-"):
                    home = sha
                    break
        elif it["what"] == "added" and shas:
            home = shas[0]
        fact_home[(uid, i)] = home


def commit_delta(c, uid):
    rel = unit_rel(uid)
    diff = commit_file_diff(c["sha"], rel) if rel else []
    added = [l[1:] for l in diff if l.startswith("+")]
    removed = [l[1:] for l in diff if l.startswith("-")]
    whole = deltas[uid]
    items = [it for i, it in enumerate(whole["items"]) if it["what"] != "code" and fact_home.get((uid, i)) == c["sha"]]
    ci = code_item(added, removed)
    if ci and not items:
        items.append(ci)
    return {"items": items, "diff": diff, "added": len(added), "removed": len(removed)}


chapters = []
for c in commits:
    uids = set()
    for f in c["files"]:
        uids |= file_to_units.get(f, set())
    uids = [u for u in uids if u in deltas and u in units_out or (u in deltas and u.startswith("app/"))]
    steps = []
    reach = set()
    risks = set()
    # Every code line this commit adds or takes out, so a flow's Compare can mark only this commit's lines.
    c_add, c_rem = set(), set()
    for uid in uids:
        d = commit_delta(c, uid)
        if not d["items"] and not d["diff"]:
            continue
        for l in d["diff"]:
            t = l[1:].strip() if l[:1] in "+-" and not l.startswith(("+++", "---")) else ""
            if t and not t.startswith("#"):
                (c_add if l[0] == "+" else c_rem).add(t)
        u = units_out.get(uid)
        on_flows = flows_touching(uid, flows) if u else []
        fil = [i for i in d["items"] if i.get("what") == "filter"]
        if fil and u and u["kind"] == "controller":
            only = set()
            for f in fa_filters(uid):
                if any(f["name"] in i["text"] for i in fil):
                    only |= set(f.get("only") or [])
            on_flows = sorted(e for e in flows if e.split("#")[0] == uid and e.split("#")[1] in only)
        also = sorted(writers.get(uid, set())) if any(i.get("what") == "callback" for i in d["items"]) else []
        reach |= set(on_flows) | set(also)
        for i in d["items"]:
            if i.get("risk"):
                risks.add(i["risk"])
        steps.append({"unit": uid if u else None, "label": uid, "kind": (u or {}).get("kind") or "caching",
                      "layer": (u or {}).get("layer", "logic"), "items": d["items"], "diff": d["diff"][:80],
                      "added": d["added"], "removed": d["removed"], "flows": on_flows, "alsoRunsFrom": also})
    if not steps:
        continue
    # Story order: where each unit first appears along the longest flow this commit touches.
    longest = max((flows[e] for e in reach if e in flows), key=lambda fl: len(fl["stops"]), default=None)
    order = {}
    if longest:
        for i, st in enumerate(longest["stops"]):
            if st.get("unit"):
                order.setdefault(st["unit"], i)
    steps.sort(key=lambda s: (order.get(s["unit"], 100 + layer_rank.get(s["layer"], 9)), s["label"]))
    # Risk: who can do what, hidden side effects, new outbound effects, then breadth.
    weight = {"access": 3, "hidden": 3, "async": 2}
    mail = any(s["kind"] == "mailer" for s in steps)
    score = sum(weight.get(r, 1) for r in risks) + (2 if mail else 0) + len(reach) * 0.2
    why = []
    if "access" in risks:
        why.append("changes who is allowed to do something")
    if "hidden" in risks:
        evs = {(it["text"].split()[2:3] or [""])[0] for st in steps for it in st["items"] if it.get("what") == "callback" and it.get("text")}
        when = "whenever a record is created" if evs and all("create" in e for e in evs) else "on every matching save"
        why.append("adds a callback that runs by itself " + when)
    if mail:
        why.append("sends email to people outside the app")
    if "async" in risks:
        why.append("adds background work")
    # A new rule on a model that rows saved earlier never met. Validation runs on save, so old rows
    # are not checked; if the rule only runs when the field changes, they never will be. Name any other
    # part in the same commit that applies the rule at runtime (it uses the new constant or the field).
    data_rules = []
    has_migration = any(f.startswith("db/migrate/") for f in c["files"])
    for st in steps:
        if st["kind"] != "model":
            continue
        add = [l[1:] for l in st["diff"] if l.startswith("+") and not l.startswith("+++")]
        rem = "\n".join(l[1:] for l in st["diff"] if l.startswith("-") and not l.startswith("---"))
        known = {x[0] for x in ((units_out.get(st["unit"]) or {}).get("facts") or {}).get("columns", [])}
        found = set(re.findall(r"errors\.add[ (]:(\w+)", "\n".join(add))) | set(re.findall(r"^\s*validates :(\w+)", "\n".join(add), re.M))
        # Only a rule that is new: the same field's check was not just rewritten in place.
        cols = {f for f in found if f in known and not re.search(r"errors\.add[ (]:" + f + r"\b|validates :" + f + r"\b", rem)}
        consts = set(re.findall(r"^\s*([A-Z][A-Z0-9_]+)\s*=", "\n".join(add), re.M))
        for col in sorted(cols):
            only = any(f"will_save_change_to_{col}?" in l or f"{col}_changed?" in l for l in add)
            pat = re.compile(r"\b(" + "|".join([re.escape(col)] + [re.escape(k) for k in consts]) + r")\b")
            readers = sorted({o["unit"] for o in steps if o is not st and o["unit"] and any(pat.search(l) for l in o["diff"] if l.startswith("+"))})
            locked = sorted({cu for cu, ms in _loads.items() if st["unit"] in ms and re.search(r"except\([^)]*:" + re.escape(col) + r"\b", _read(cu))})
            after = [{"reader": r, "via": c[0], "calls": c[1], "then": c[2], "line": c[3]} for r in readers for c in consequences(r, st["unit"])]
            data_rules.append({"model": st["unit"], "field": col, "onlyOnChange": only, "readers": readers, "after": after, "locked": locked, "migration": has_migration})
    if data_rules and not has_migration:
        risks.add("data")
    chapters.append({"commit": c, "steps": [s for s in steps if s["kind"] != "caching"],
                     "minor": [s for s in steps if s["kind"] == "caching"],
                     "flows": sorted(reach), "risk": round(score, 1), "why": why, "dataRules": data_rules,
                     "lines": {"add": sorted(c_add - c_rem)[:800], "rem": sorted(c_rem - c_add)[:800]},
                     "tests": [f for f in c["files"] if f.startswith(("test/", "spec/"))]})
    if data_rules and not has_migration:
        ch_ = chapters[-1]
        ch_["risk"] = round(ch_["risk"] + 3, 1)
        dr = data_rules[0]
        ch_["why"].insert(0, f"adds a rule to {dr['model']} that records saved earlier were never checked against")
chapters.sort(key=lambda ch: -ch["risk"])

def explain_risk(r):
    uid = r["unit"]["identifier"]
    out = {"kind": r["kind"], "unit": uid}
    if r["kind"] == "filter_chain_change":
        fa = (u1.get(uid, {}).get("metadata") or {}).get("filters") or []
        fb = (u3.get(uid, {}).get("metadata") or {}).get("filters") or []
        key = lambda f: (f.get("kind"), f.get("filter"))
        before = {key(f): f for f in fa}
        notes = []
        for f in fb:
            old = before.pop(key(f), None)
            name = block_name(f.get("filter", "?"))
            if "allow_browser" in f.get("filter", ""):
                name = "the browser check"
            owner = f.get("owner") or uid
            if old is None:
                notes.append({"owner": owner, "what": "adds " + name})
            elif (old.get("if"), old.get("unless"), old.get("applies_to")) != (f.get("if"), f.get("unless"), f.get("applies_to")):
                if f.get("if") and not old.get("if") or f.get("unless") and not old.get("unless"):
                    notes.append({"owner": owner, "what": name + " now has a condition"})
                else:
                    notes.append({"owner": owner, "what": name + " now runs on different actions"})
        for (k, n), f in before.items():
            notes.append({"owner": f.get("owner") or uid, "what": "removes " + block_name(n or "?")})
        if notes:
            out["owner"] = notes[0]["owner"]
            out["what"] = "; ".join(sorted({n["what"] for n in notes}))
    return out


# Impact split three ways.
risks_to = [r for r in impact["risks"] if r.get("endpoint") == "to"]
caused = [r for r in risks_to if r["kind"] not in ("cycle", "hub", "bridge")]
existing = collections.Counter(r["kind"] for r in risks_to if r["kind"] in ("cycle", "hub", "bridge"))
affected = [{"id": a["identifier"], "distance": a["distance"]} for a in impact["affected"] if a["identifier"] in units_out]
# A commit that causes one of the flagged risks is read first, and says why. When several commits touch
# the owner, the one whose diff edits a filter line (before_action, allow_browser...) is the cause.
_caused_x = [explain_risk(r) for r in caused]
_FILTER_LINE = re.compile(r"(before|after|around|skip_before|skip_after|skip_around)_action|allow_browser|allow_any_user_agent|rate_limit|protect_from_forgery")
def _diff_text(st):
    return "\n".join(str(x) for x in (st.get("diff") or []))
_cause_of = {}
for i, r in enumerate(_caused_x):
    owner = r.get("owner") or r["unit"]
    cands = [ch for ch in chapters if any(st["unit"] == owner for st in ch["steps"])]
    sharp = [ch for ch in cands if any(st["unit"] == owner and _FILTER_LINE.search(_diff_text(st)) for st in ch["steps"])]
    pick = (sharp or cands or [None])[0]
    if pick is not None:
        _cause_of.setdefault(id(pick), []).append(r)
for ch in chapters:
    hit = _cause_of.get(id(ch), [])
    if hit:
        n = len({r["unit"] for r in hit})
        ch["risk"] = round(ch["risk"] + 4, 1)
        ch["why"].insert(0, f"changes the checks that run before {n} controller{'s' if n > 1 else ''}")
        ch["causes"] = True
chapters.sort(key=lambda ch: -ch["risk"])
for ci, ch in enumerate(chapters):
    for r in _cause_of.get(id(ch), []):
        r["chapter"] = ci

changes = {
    "from": {"gen": int(GEN_FROM.split("-")[1]), "sha": sha_from[:7]}, "to": {"gen": int(GEN_TO.split("-")[1]), "sha": sha_to[:7]},
    "commits": commits, "chapters": chapters,
    "changedCount": len(changed_ids),
    "affected": affected,
    "caused": _caused_x,
    "existing": dict(existing),
    "tests": [t["identifier"] for t in impact["tests"]],
    "flowsBefore": {e: flows_before[e] for e in flows_before if any(e in ch["flows"] for ch in chapters)},
}

# Mark changed units and stations.
changed_set = set(changed_ids)
for uid in units_out:
    # Changed means its own code changed, not only something it inherits from.
    units_out[uid]["changed"] = uid in changed_set and (unit_rel(uid) in touching or uid not in u1)
    units_out[uid]["new"] = uid in changed_set and uid not in u1

data = {
    "app": {"name": CFG.get("name", "Canopy"),
            "about": CFG.get("about", "A multi-tenant publishing app: articles, newsletters, billing and contributor payouts."),
            "generation": int(GEN_TO.split("-")[1]), "units": len(units_out)},
    "layers": [{"id": k, "name": n, "note": d} for k, n, d in LAYERS],
    "areas": [{"id": a, "name": a, "note": AREA_NOTE[a]} for a in AREA_ORDER if any(u["area"] == a for u in units_out.values())],
    "families": [
        {"id": "data", "name": "Data", "note": "associations, tables, foreign keys"},
        {"id": "request", "name": "Request", "note": "routes, renders, links, redirects"},
        {"id": "async", "name": "Background and mail", "note": "jobs, schedules, events"},
        {"id": "structure", "name": "Structure", "note": "inherits, includes"},
        {"id": "reference", "name": "Mentions", "note": "named in the code"},
        {"id": "tests", "name": "Tests", "note": "specs that cover it"},
    ],
    "viaWords": VIA_WORDS,
    "units": units_out, "edges": edges, "flows": flows, "changes": changes,
}
os.makedirs(OUT, exist_ok=True)
json.dump(data, open(os.path.join(OUT, "data.json"), "w"), separators=(",", ":"))
# Woods' copy of each file carries its own header notes, so its line numbers drift from the repo: show the real file instead
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "tools"))
from real_sources import real_sources
sources = real_sources(sources, units_out, REPO)
json.dump(sources, open(os.path.join(OUT, "source.json"), "w"), separators=(",", ":"))
print("units", len(units_out), "edges", len(edges), "flows", len(flows), "chapters", len(chapters))
for ch in chapters:
    print(ch["risk"], ch["commit"]["message"], [(s["label"], [i["text"] for i in s["items"]]) for s in ch["steps"]], ch["flows"][:6], ch["why"])
print(os.path.getsize(os.path.join(OUT, "data.json")), os.path.getsize(os.path.join(OUT, "source.json")))
