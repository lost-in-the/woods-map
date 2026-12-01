#!/usr/bin/env python3
"""Repeatable Woods Map interaction-state screenshot & DOM/a11y audit capture.

Usage:
  python3 script/ui-audit-capture.py \
    --base http://127.0.0.1:4680 \
    --token-file /tmp/woods-map-tailscale-token \
    --out /tmp/wm-panel/audit-sol
"""
import argparse
import base64
import json
import os
import socket
import struct
import subprocess
import tempfile
import time
import urllib.request


def parse_args():
    p = argparse.ArgumentParser(description="Capture Woods Map pages, interaction states, and DOM audit telemetry.")
    p.add_argument("--base", default="http://127.0.0.1:4680", help="Running Woods Map base URL")
    p.add_argument("--token-file", default="", help="Path to bearer/query token file if auth is enabled")
    p.add_argument("--out", default="/tmp/wm-panel/audit-sol", help="Output directory for PNGs and audit-manifest.json")
    p.add_argument("--browser", default=os.environ.get("WOODS_MAP_BROWSER", "/usr/bin/chromium"))
    p.add_argument("--port", type=int, default=9255, help="Chromium DevTools debugging port")
    return p.parse_args()


def main():
    args = parse_args()
    os.makedirs(args.out, exist_ok=True)
    token = open(args.token_file).read().strip() if args.token_file and os.path.exists(args.token_file) else ""
    profile = tempfile.mkdtemp(prefix="wm-audit-", dir="/tmp")

    proc = subprocess.Popen(
        [
            args.browser,
            "--headless=new",
            "--no-sandbox",
            "--disable-gpu",
            "--disable-dev-shm-usage",
            f"--remote-debugging-port={args.port}",
            f"--user-data-dir={profile}",
            "about:blank",
        ],
        env={**os.environ, "TMPDIR": "/tmp"},
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
    )

    try:
        tabs = None
        for _ in range(80):
            try:
                tabs = json.loads(urllib.request.urlopen(f"http://127.0.0.1:{args.port}/json").read())
                if tabs:
                    break
            except Exception:
                time.sleep(0.1)
        if not tabs:
            raise RuntimeError("Chromium DevTools did not start")

        def open_ws(ws_url):
            host_port = ws_url.split("ws://")[1].split("/")[0]
            path = "/" + ws_url.split("ws://")[1].split("/", 1)[1]
            host, port = host_port.split(":")
            s = socket.create_connection((host, int(port)))
            s.settimeout(15)
            key = base64.b64encode(os.urandom(16)).decode()
            s.sendall(
                f"GET {path} HTTP/1.1\r\nHost: {host_port}\r\nUpgrade: websocket\r\n"
                f"Connection: Upgrade\r\nSec-WebSocket-Key: {key}\r\nSec-WebSocket-Version: 13\r\n\r\n".encode()
            )
            resp = b""
            while b"\r\n\r\n" not in resp:
                resp += s.recv(4096)
            return s

        state = {"sock": open_ws(tabs[0]["webSocketDebuggerUrl"]), "vp": (1440, 960, 1, False, False)}

        def fresh_tab():
            try:
                state["sock"].close()
            except Exception:
                pass
            req = urllib.request.Request(f"http://127.0.0.1:{args.port}/json/new?about:blank", method="PUT")
            new_tab = json.loads(urllib.request.urlopen(req).read())
            state["sock"] = open_ws(new_tab["webSocketDebuggerUrl"])
            set_vp(*state["vp"])

        def ws_send(msg):
            data = msg.encode()
            mask = os.urandom(4)
            header = bytearray([0x81])
            n = len(data)
            if n < 126:
                header.append(0x80 | n)
            elif n < 65536:
                header.append(0x80 | 126)
                header.extend(struct.pack("!H", n))
            else:
                header.append(0x80 | 127)
                header.extend(struct.pack("!Q", n))
            header.extend(mask)
            state["sock"].sendall(bytes(header) + bytes(b ^ mask[i % 4] for i, b in enumerate(data)))

        def recv_exact(n):
            buf = b""
            while len(buf) < n:
                chunk = state["sock"].recv(n - len(buf))
                if not chunk:
                    raise EOFError
                buf += chunk
            return buf

        def ws_recv():
            fragments = []
            while True:
                h = recv_exact(2)
                fin = (h[0] & 0x80) != 0
                op = h[0] & 0xF
                length = h[1] & 0x7F
                if length == 126:
                    length = struct.unpack("!H", recv_exact(2))[0]
                elif length == 127:
                    length = struct.unpack("!Q", recv_exact(8))[0]
                payload = recv_exact(length)
                if op == 9:
                    mask = os.urandom(4)
                    state["sock"].sendall(bytes([0x8A, 0x80 | len(payload)]) + mask + bytes(b ^ mask[i % 4] for i, b in enumerate(payload)))
                    continue
                if op in (1, 0):
                    fragments.append(payload)
                    if fin:
                        return json.loads(b"".join(fragments).decode())

        cid = [0]

        def cdp(method, params=None):
            cid[0] += 1
            my_id = cid[0]
            ws_send(json.dumps({"id": my_id, "method": method, "params": params or {}}))
            while True:
                msg = ws_recv()
                if msg.get("id") == my_id:
                    return msg.get("result", {})

        def set_vp(w, h, scale=1, mobile=False, touch=False):
            state["vp"] = (w, h, scale, mobile, touch)
            cdp("Emulation.setTouchEmulationEnabled", {"enabled": touch, "maxTouchPoints": 5 if touch else 0})
            cdp(
                "Emulation.setDeviceMetricsOverride",
                {"width": w, "height": h, "deviceScaleFactor": scale, "mobile": mobile},
            )

        def eval_js(expr, gesture=False):
            res = cdp(
                "Runtime.evaluate",
                {"expression": expr, "returnByValue": True, "awaitPromise": True, "userGesture": gesture},
            )
            return res.get("result", {}).get("value")

        TELEMETRY_JS = """(() => {
          const vis = el => {
            if (!el) return false;
            const r = el.getBoundingClientRect();
            return r.width > 0 && r.height > 0 && getComputedStyle(el).visibility !== 'hidden';
          };
          const main = document.querySelector('main') || document.body;
          const buttons = [...document.querySelectorAll('button')].filter(vis);
          const links = [...document.querySelectorAll('a[href]')].filter(vis);
          const inputs = [...document.querySelectorAll('input, select, textarea')].filter(vis);
          const unnamedButtons = buttons.filter(b => !b.textContent.trim() && !b.getAttribute('aria-label') && !b.getAttribute('aria-labelledby')).length;
          const unnamedInputs = inputs.filter(i => {
            if (i.getAttribute('aria-label') || i.getAttribute('aria-labelledby')) return false;
            if (i.id && document.querySelector(`label[for="${CSS.escape(i.id)}"]`)) return false;
            return !i.closest('label');
          }).length;
          const dh = document.querySelector('.dia .dh');
          const hud = document.querySelector('.gcanvas-hud');
          return {
            path: location.pathname + location.search,
            title: document.title,
            theme: document.body.dataset.theme || 'dark',
            viewport: [window.innerWidth, window.innerHeight],
            scrollHeight: document.documentElement.scrollHeight,
            horizontalOverflowPx: Math.max(0, document.documentElement.scrollWidth - window.innerWidth),
            visibleControls: { buttons: buttons.length, links: links.length, inputs: inputs.length, total: buttons.length + links.length + inputs.length },
            structure: {
              sections: main.querySelectorAll('section.sec').length,
              tables: main.querySelectorAll('table').length,
              diagrams: main.querySelectorAll('.dia').length,
              hasSidebarRail: Boolean(document.querySelector('.body > nav.rail') && vis(document.querySelector('.body > nav.rail'))),
              hasWsTabs: Boolean(document.querySelector('.ws-tabs') && vis(document.querySelector('.ws-tabs')))
            },
            a11yQuickCheck: {
              unnamedButtons,
              unnamedInputs,
              h1Count: document.querySelectorAll('h1').length,
              hasMainLandmark: Boolean(document.querySelector('main')),
              hasSkipLink: Boolean(document.querySelector('a.skip-link'))
            },
            diagramHeaderHeight: dh && vis(dh) ? Math.round(dh.getBoundingClientRect().height) : null,
            hasCanvasHud: Boolean(hud && vis(hud))
          };
        })()"""

        manifest = []

        def capture(name, url=None, js=None, wait=0.7, gesture=False):
            for attempt in range(2):
                try:
                    if url:
                        cdp("Page.navigate", {"url": url})
                        time.sleep(wait)
                    if js:
                        eval_js(js, gesture=gesture)
                        time.sleep(0.35)
                    shot = cdp("Page.captureScreenshot", {"format": "png"})
                    out_path = os.path.join(args.out, f"{name}.png")
                    with open(out_path, "wb") as fh:
                        fh.write(base64.b64decode(shot["data"]))
                    metrics = eval_js(TELEMETRY_JS)
                    manifest.append({"name": name, "file": out_path, "metrics": metrics})
                    print(f"OK {name} ({metrics['viewport'][0]}x{metrics['viewport'][1]}) overflow={metrics['horizontalOverflowPx']}px controls={metrics['visibleControls']['total']}", flush=True)
                    return
                except TimeoutError:
                    if attempt == 1:
                        raise
                    fresh_tab()

        base = args.base.rstrip("/")
        set_vp(1440, 960)
        if token:
            cdp("Page.navigate", {"url": f"{base}/woods?token={token}"})
            time.sleep(0.8)

        # Home + search + dialogs
        capture("01-home-default", f"{base}/woods")
        capture("02-home-search-open", None, js="const i=document.querySelector('.home-search input.q'); i.focus(); i.value='f'; i.dispatchEvent(new Event('input',{bubbles:true}));")
        capture("03-home-display-dialog", f"{base}/woods", js="document.querySelector('.activity-rail .display-toggle').click()")
        capture("04-home-keyboard-help", f"{base}/woods", js="document.querySelector('.activity-rail [aria-controls=\"wm-keyboard-help\"]').click()")

        # Units + scroll + filter + search
        capture("05-units-all", f"{base}/woods/units")
        capture("06-units-scrolled-sticky", None, js="window.scrollTo(0, 620)")
        capture("07-units-filtered", f"{base}/woods/units?type=configuration")
        capture("08-units-search-open", f"{base}/woods/units", js="const i=document.querySelector('.bar-search input.q'); i.focus(); i.value='ar'; i.dispatchEvent(new Event('input',{bubbles:true}));")

        # Unit workspace tabs & popovers
        capture("09-unit-code", f"{base}/woods/units/model/PrintRun")
        capture("10-unit-code-details-open", None, js="document.querySelector('.relations-pop > summary').click()")
        capture("11-unit-code-share-open", f"{base}/woods/units/model/PrintRun", js="document.querySelector('.ws-actions .share > summary').click()")
        capture("12-unit-schema", f"{base}/woods/units/database_table/table:bindery_partners/schema", wait=0.9)
        capture("13-unit-lifecycle", f"{base}/woods/units/model/PrintRun/lifecycle", wait=0.9)
        capture("14-unit-passage", f"{base}/woods/units/controller/PrintRunsController/passage", wait=0.9)

        # Graph tab + corner zoom HUD + focus + Mermaid view + Files drawer
        capture("15-unit-graph-default", f"{base}/woods/units/model/PrintRun/graph?depth=1&direction=both", wait=1.3)
        capture("16-unit-graph-mermaid-and-timeline", None, js="document.querySelector('.dia.graph [data-graph-target=\"flowchart\"]').click()", wait=0.5)
        capture("17-graph-page-files-open", f"{base}/woods/graph?centre=PrintRun&type=model", js="document.querySelector('.bar .files-toggle').click()", wait=1.2)

        # Schema ERD, Impact, Landscape, History, Trail
        capture("18-schema-erd", f"{base}/woods/erd", wait=1.0)
        capture("19-impact-chooser", f"{base}/woods/impact")
        capture("20-impact-diff-overview", f"{base}/woods/impact?from=1&to=2", wait=0.9)
        capture("21-impact-diff-risks", f"{base}/woods/impact?from=1&to=2&lens=risks", wait=0.9)
        capture("22-landscape", f"{base}/woods/landscape", wait=0.9)
        capture("23-history-chooser", f"{base}/woods/history")
        capture("24-trail-loaded", f"{base}/woods/trail?entry=PrintRunsController%23create", wait=1.0)

        # Brand Guidelines simulated interactive states (dark, light, hc)
        capture("25-guidelines-states-dark", f"{base}/woods/guidelines", js="document.getElementById('comp-states')?.scrollIntoView({block:'start'})", wait=0.9)
        capture("26-guidelines-states-light", None, js="document.body.dataset.theme='light'; document.getElementById('comp-states')?.scrollIntoView({block:'start'})")
        capture("27-guidelines-states-hc", None, js="document.body.dataset.theme='hc'; document.getElementById('comp-states')?.scrollIntoView({block:'start'})")
        eval_js("document.body.dataset.theme='dark'")

        # Mobile 390px viewports
        set_vp(390, 844, scale=2, mobile=True, touch=True)
        capture("28-mobile-units-390", f"{base}/woods/units")
        capture("29-mobile-graph-390", f"{base}/woods/units/model/PrintRun/graph?depth=1&direction=both", wait=1.2)
        capture("30-mobile-more-menu-390", f"{base}/woods", js="document.querySelector('.bottom-nav .more-nav')?.setAttribute('open', '')")

        manifest_path = os.path.join(args.out, "audit-manifest.json")
        with open(manifest_path, "w") as fh:
            json.dump({"base": base, "captured": len(manifest), "entries": manifest}, fh, indent=2)
        print(f"MANIFEST {manifest_path} ({len(manifest)} captures)")
    finally:
        proc.terminate()
        proc.wait()


if __name__ == "__main__":
    main()
