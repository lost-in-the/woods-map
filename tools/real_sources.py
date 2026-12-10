"""Replace the indexed (annotated) source with the real file text, so line numbers match the repo.
Whole-file units get the whole file. A snippet gets {"code", "start"} with its real start line."""
import json, os, re, sys

def real_sources(sources, units, repo):
    out = {}
    for uid, code in sources.items():
        f = (units.get(uid) or {}).get("file")
        p = os.path.join(repo, f) if f else None
        if not p or not os.path.isfile(p):
            out[uid] = code; continue
        real = open(p, encoding="utf-8", errors="replace").read()
        squash = lambda t: re.sub(r"\s+|#[^\n]*", "", t)
        if "File type:" in code[:600] or len(code) >= len(real) * 0.9 or (squash(real) and len(squash(code)) >= len(squash(real)) * 0.8):
            out[uid] = real[:20000]; continue
        # snippet: find its first line of real code in the file
        lines = [l for l in code.split("\n") if l.strip() and not l.lstrip().startswith("#")]
        rl = real.split("\n")
        start = next((i + 1 for i, l in enumerate(rl) if lines and l.strip() == lines[0].strip()), None)
        if start:
            n = len(code.split("\n"))
            out[uid] = {"code": "\n".join(rl[start - 1:start - 1 + n + 5])[:20000], "start": start}
        else:
            out[uid] = code
    return out

if __name__ == "__main__":
    data_dir, repo = sys.argv[1:3]
    D = json.load(open(os.path.join(data_dir, "data.json")))
    S = json.load(open(os.path.join(data_dir, "source.json")))
    R = real_sources(S, D["units"], repo)
    kinds = {"whole": sum(isinstance(v, str) and v != S[k] for k, v in R.items()), "snippet": sum(isinstance(v, dict) for v in R.values())}
    json.dump(R, open(os.path.join(data_dir, "source.json"), "w"), separators=(",", ":"))
    print(kinds, len(R))
