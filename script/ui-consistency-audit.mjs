#!/usr/bin/env node
// Systemic UI spacing, chrome, component-contract, and layout-diff audit.
//
// Usage:
//   TMPDIR=/tmp node script/ui-consistency-audit.mjs --base http://127.0.0.1:4680
//   TMPDIR=/tmp node script/ui-consistency-audit.mjs --base http://127.0.0.1:4680 --baseline tmp/ui-baseline.json
//   TMPDIR=/tmp node script/ui-consistency-audit.mjs --base http://127.0.0.1:4680 --diff tmp/ui-baseline.json
//
// Enforces component contracts from docs/design/foundations/components.md across
// desktop, tablet, and phone widths:
//   1. Document horizontal overflow & clipped numeric table cells
//   2. Header breathing room, bottom divider, and no double-border above tabs
//   3. Horizontal gutter & content-edge alignment (.main children & .view-toolbar)
//   4. Cross-route tab chrome parity (full-bleed hairline & first-tab text x)
//   5. Inter-section divider rhythm (.main .sec + .sec)
//   6. Visible link affordance (no "stealth" links)
//   7. Empty ghost-box detection (.ws-dock, .view-toolbar, .lg-meta, strips)
//   8. Segmented-control geometry (gap === 0, flush seams, uniform heights)
//   9. Legend band hygiene (no bordered .lg-meta without .lg-note)
//  10. Empty-state hygiene (no orphan table captions/shortcuts; flush panel)
//  11. Collapsible facts strip spacing & non-redundancy before .cvwrap
//  12. Unexpected metadata truncation on phones (.facts-line, titles, subtitles)
//  13. Diagram toolbar uniformity & runtime retired-vocabulary check (incl. Cytoscape)

import { execFileSync } from "node:child_process";
import fs from "node:fs";
import { createRequire } from "node:module";
import path from "node:path";

const ROUTES = [
  "/woods/",
  "/woods/units",
  "/woods/units/model/PrintRun",
  "/woods/units/model/PrintRun/graph",
  "/woods/units/model/PrintRun/history",
  "/woods/units/model/PrintRun/schema",
  "/woods/units/model/PrintRun/lifecycle",
  "/woods/units/controller/PrintRunsController",
  "/woods/units/controller/PrintRunsController/routes",
  "/woods/units/controller/PrintRunsController/passage",
  "/woods/units/controller/PrintRunsController/lifecycle",
  "/woods/landscape",
  "/woods/landscape?group=package",
  "/woods/landscape/hotspots",
  "/woods/landscape/domains",
  "/woods/landscape/containers",
  "/woods/landscape/context",
  "/woods/impact",
  "/woods/impact?from=gen%3A1&to=now",
  "/woods/trail?entry=PrintRunsController%23create",
  "/woods/erd",
  "/woods/search?q=PrintRun",
  "/woods/history"
];

const WIDTHS = [
  { name: "desktop", width: 1440, height: 900 },
  { name: "tablet", width: 834, height: 1194 },
  { name: "phone", width: 390, height: 844 }
];

function parseArgs(argv) {
  let base = "http://127.0.0.1:4680";
  let baseline = null;
  let diff = null;
  for (let i = 0; i < argv.length; i++) {
    if (argv[i] === "--base" && argv[i + 1]) base = argv[++i].replace(/\/+$/, "");
    else if (argv[i] === "--baseline" && argv[i + 1]) baseline = argv[++i];
    else if (argv[i] === "--diff" && argv[i + 1]) diff = argv[++i];
  }
  return { base, baseline, diff };
}

function loadPlaywright() {
  const require = createRequire(import.meta.url);
  const roots = [process.cwd()];
  try {
    roots.push(execFileSync("npm", ["root", "-g"], { encoding: "utf8", stdio: ["ignore", "pipe", "ignore"] }).trim());
  } catch { /* ignore */ }
  for (const name of ["playwright", "playwright-core"]) {
    for (const root of roots) {
      try { return require(require.resolve(name, { paths: [root] })); } catch { /* next */ }
    }
  }
  throw new Error("Could not find playwright or playwright-core");
}

function auditPage() {
  const issues = [];
  const docEl = document.documentElement;
  const pageMain = document.querySelector(".page-main");
  const layoutMode = pageMain?.getAttribute("data-layout") || "workspace";
  const isPhone = window.innerWidth <= 639;
  const isVisible = (el) => {
    if (!el || el.hidden) return false;
    const cs = getComputedStyle(el);
    if (cs.display === "none" || cs.visibility === "hidden") return false;
    const r = el.getBoundingClientRect();
    return r.width > 0 && r.height > 0;
  };
  const pageMainRect = pageMain ? pageMain.getBoundingClientRect() : { left: 0, right: window.innerWidth };

  // 1. Horizontal overflow
  if (docEl.scrollWidth > window.innerWidth + 1) {
    issues.push({ rule: "overflow", detail: `scrollWidth ${docEl.scrollWidth} > viewport ${window.innerWidth}` });
  }

  // 2. Header boundary & breathing room (workspace .ident) + no double border above tabs
  const ident = pageMain?.querySelector(":scope > .ident");
  let canonicalGutter = null;
  if (ident && layoutMode !== "reading") {
    const s = getComputedStyle(ident);
    const pt = parseFloat(s.paddingTop);
    const pb = parseFloat(s.paddingBottom);
    const bb = parseFloat(s.borderBottomWidth);
    const nextEl = ident.nextElementSibling;
    const hasTabsAfter = nextEl && (nextEl.classList.contains("tabs") || nextEl.classList.contains("ws-tabs"));
    canonicalGutter = Math.round(ident.getBoundingClientRect().left - pageMainRect.left + parseFloat(s.paddingLeft));
    if (pt < 8) issues.push({ rule: "header-padding", detail: `.ident padding-top ${pt}px < 8px` });
    if (!hasTabsAfter) {
      if (pb < 12) issues.push({ rule: "header-padding", detail: `tabless .ident padding-bottom ${pb}px < 12px` });
      if (bb < 1) issues.push({ rule: "header-divider", detail: "tabless .ident missing bottom border divider" });
    } else if (bb >= 1) {
      issues.push({ rule: "header-double-divider", detail: `tabbed .ident has redundant bottom border (${bb}px) right above tabs` });
    }
  }

  // 3. Horizontal gutter & content-edge alignment inside .main (including .view-toolbar)
  const main = document.querySelector(".main");
  if (main && layoutMode !== "reading") {
    const mainRect = main.getBoundingClientRect();
    const skip = (el) => {
      const cls = el.classList;
      return cls.contains("status") || cls.contains("cv") || cls.contains("cvwrap") ||
        cls.contains("ws-dock") || cls.contains("units-list") || el.tagName === "TEMPLATE" || el.hidden;
    };
    const kids = [...main.children].filter((el) => {
      if (skip(el)) return false;
      const r = el.getBoundingClientRect();
      return r.width > 40 && r.height > 8;
    });
    if (kids.length >= 2) {
      const leftInsets = kids.map((el) => {
        const cs = getComputedStyle(el);
        const isFramed = parseFloat(cs.borderLeftWidth) > 0;
        const r = el.getBoundingClientRect();
        const contentLeft = Math.round(r.left - mainRect.left + (isFramed ? 0 : parseFloat(cs.paddingLeft)));
        return {
          tag: `${el.tagName.toLowerCase()}${el.className ? "." + String(el.className).trim().split(/\s+/).slice(0, 2).join(".") : ""}`,
          left: Math.round(r.left - mainRect.left),
          contentLeft,
          right: Math.round(mainRect.right - r.right)
        };
      });
      const secInset = leftInsets.find((k) => k.tag.includes(".sec")) || leftInsets[0];
      for (const k of leftInsets) {
        if (Math.abs(k.contentLeft - secInset.contentLeft) > 3 || Math.abs(k.right - secInset.right) > 3) {
          issues.push({
            rule: "gutter-mismatch",
            detail: `${k.tag} inset (contentL:${k.contentLeft}px R:${k.right}px) != reference ${secInset.tag} (contentL:${secInset.contentLeft}px R:${secInset.right}px)`
          });
        }
      }
    }
  }

  // 4. Tab chrome geometry (collected for cross-route parity as well)
  let tabChrome = null;
  const tabsNav = pageMain?.querySelector(":scope > .tabs.page-tabs, :scope > .ws-tabs .tabs.page-tabs");
  if (tabsNav && isVisible(tabsNav) && layoutMode !== "reading") {
    const wsTabs = tabsNav.closest(".ws-tabs");
    const barEl = wsTabs && getComputedStyle(wsTabs).display !== "contents" ? wsTabs : tabsNav;
    const barRect = barEl.getBoundingClientRect();
    const firstTab = tabsNav.querySelector(".tab");
    const firstTabRect = firstTab?.getBoundingClientRect();
    const firstTabPadL = firstTab ? parseFloat(getComputedStyle(firstTab).paddingLeft) : 0;
    // Account for intentional horizontal scroll when an off-screen active tab is auto-revealed on phone.
    const firstTabIsActive = firstTab && (firstTab.getAttribute("aria-current") === "page" || firstTab.getAttribute("aria-selected") === "true");
    const effectiveScrollLeft = firstTabIsActive ? 0 : tabsNav.scrollLeft;
    const firstTabTextLeft = firstTabRect ? Math.round(firstTabRect.left + effectiveScrollLeft - pageMainRect.left + firstTabPadL) : null;
    const barLeft = Math.round(barRect.left - pageMainRect.left);
    const barRight = Math.round(pageMainRect.right - barRect.right);
    if (barLeft > 2 || barRight > 2) {
      issues.push({ rule: "tab-bar-inset", detail: `tab bar not full-bleed (L:${barLeft}px R:${barRight}px)` });
    }
    if (canonicalGutter !== null && firstTabTextLeft !== null && Math.abs(firstTabTextLeft - canonicalGutter) > 2) {
      issues.push({ rule: "tab-text-alignment", detail: `first tab text left (${firstTabTextLeft}px) != .ident gutter (${canonicalGutter}px)` });
    }
    tabChrome = {
      barLeft,
      barRight,
      firstTabTextLeft,
      height: Math.round(barRect.height)
    };
  }

  // 5. Inter-section divider consistency (.main .sec + .sec)
  const secs = [...document.querySelectorAll(".main > .sec")].filter((s) => s.getBoundingClientRect().height > 0);
  for (let i = 1; i < secs.length; i++) {
    const prev = secs[i - 1];
    if (prev.nextElementSibling !== secs[i]) continue;
    const cs = getComputedStyle(secs[i]);
    if (parseFloat(cs.borderTopWidth) < 1) {
      issues.push({ rule: "section-divider", detail: `consecutive .sec #${i + 1} missing top divider` });
    }
  }

  // 6. Stealth link check inside .main
  const stealthLinks = [];
  const exemptSelector = ".btn, .tool, .tab, .type-pill, .start-card, .kpi, .home-type-link, .chip, .status-chip, .seg a, .cv a, .tree a, .rail a";
  for (const a of document.querySelectorAll(".main a[href]")) {
    if (a.matches(exemptSelector) || a.closest(".seg, .cv, .tree, .dia svg")) continue;
    const r = a.getBoundingClientRect();
    if (r.width < 2 || r.height < 2) continue;
    const s = getComputedStyle(a);
    const ps = getComputedStyle(a.parentElement);
    const hasUnderline = s.textDecorationLine.includes("underline");
    const hasBorder = parseFloat(s.borderTopWidth) > 0 || parseFloat(s.borderBottomWidth) > 0;
    const hasDistinctColor = s.color !== ps.color;
    if (!hasUnderline && !hasBorder && !hasDistinctColor) {
      stealthLinks.push(a.textContent.trim().slice(0, 32));
    }
  }
  if (stealthLinks.length > 0) {
    issues.push({ rule: "stealth-link", detail: `${stealthLinks.length} links lack underline/border/distinct color: ${stealthLinks.slice(0, 4).join(", ")}` });
  }

  // 7. Clipped numeric cells
  for (const td of document.querySelectorAll(".tbl td")) {
    const text = td.textContent.trim();
    if (!/^\d+$/.test(text)) continue;
    if (td.scrollWidth > td.clientWidth + 1) {
      issues.push({ rule: "clipped-number", detail: `numeric cell "${text}" clipped (${td.scrollWidth}px > ${td.clientWidth}px)` });
    }
  }

  // 8. Empty ghost boxes (.ws-dock, .view-toolbar, .lg-meta, strips)
  for (const el of document.querySelectorAll(".ws-dock, .view-toolbar, .lg-meta, .unit-facts-strip, .trail-risk-strip")) {
    if (!isVisible(el)) continue;
    const r = el.getBoundingClientRect();
    const visibleKids = [...el.children].filter((c) => isVisible(c));
    if (visibleKids.length === 0 && el.textContent.trim() === "" && r.height > 4) {
      issues.push({ rule: "empty-ghost-box", detail: `.${[...el.classList].join(".")} renders ${Math.round(r.height)}px tall with no visible content` });
    }
  }

  // 9. Segmented-control internal geometry (.seg)
  const segSnapshots = [];
  for (const seg of document.querySelectorAll(".seg")) {
    if (!isVisible(seg)) continue;
    const cs = getComputedStyle(seg);
    const colGap = parseFloat(cs.columnGap || "0") || 0;
    const kids = [...seg.children].filter((c) => isVisible(c));
    if (colGap > 0) {
      issues.push({ rule: "seg-gap", detail: `.${[...seg.classList].join(".")} has column-gap ${colGap}px (expected 0)` });
    }
    let maxSeamGap = 0;
    for (let i = 1; i < kids.length; i++) {
      const prevR = kids[i - 1].getBoundingClientRect();
      const currR = kids[i].getBoundingClientRect();
      if (Math.abs(prevR.top - currR.top) > 4) continue;
      const seam = Math.abs(currR.left - prevR.right);
      if (seam > maxSeamGap) maxSeamGap = seam;
      if (seam > 1.5) {
        issues.push({ rule: "seg-seam-gap", detail: `.${[...seg.classList].join(".")} gap of ${seam.toFixed(1)}px between adjacent buttons` });
      }
      if (Math.abs(prevR.height - currR.height) > 1.5) {
        issues.push({ rule: "seg-height-mismatch", detail: `.${[...seg.classList].join(".")} sibling heights ${prevR.height.toFixed(1)}px vs ${currR.height.toFixed(1)}px` });
      }
    }
    segSnapshots.push({
      cls: [...seg.classList].join("."),
      height: Math.round(seg.getBoundingClientRect().height),
      gap: Math.round(colGap),
      maxSeamGap: Number(maxSeamGap.toFixed(1))
    });
  }

  // 10. Legend band hygiene (no bordered .lg-meta when .lg-note is absent and .lg-items exists)
  const legendSnapshots = [];
  for (const legend of document.querySelectorAll(".legend")) {
    if (!isVisible(legend)) continue;
    const items = legend.querySelector(".lg-items");
    const meta = legend.querySelector(".lg-meta");
    const note = meta?.querySelector(".lg-note");
    const hasItems = isVisible(items);
    const hasMeta = isVisible(meta);
    const hasNote = Boolean(note && note.textContent.trim().length > 0);
    if (hasItems && hasMeta && !hasNote && parseFloat(getComputedStyle(meta).borderTopWidth) > 0) {
      issues.push({ rule: "sparse-legend-footer", detail: "diagram legend renders separate bordered .lg-meta row with no .lg-note" });
    }
    legendSnapshots.push({
      bands: (hasItems ? 1 : 0) + (hasMeta ? 1 : 0),
      hasNote,
      height: Math.round(legend.getBoundingClientRect().height)
    });
  }

  // 11. Empty-state hygiene (no orphan table captions/shortcuts; flush left alignment)
  for (const empty of document.querySelectorAll(".main .sec > .empty-state")) {
    if (!isVisible(empty)) continue;
    const sec = empty.closest(".sec");
    if (!sec.querySelector(".tbl")) {
      const cap = sec.querySelector(":scope > p.cap");
      if (cap && isVisible(cap) && /expand|row|click a group/i.test(cap.textContent)) {
        issues.push({ rule: "empty-state-orphan-caption", detail: `empty section still renders table caption: "${cap.textContent.trim().slice(0, 60)}"` });
      }
    }
    const secRect = sec.getBoundingClientRect();
    const emptyRect = empty.getBoundingClientRect();
    if (Math.abs(emptyRect.left - secRect.left) > 2) {
      issues.push({ rule: "empty-state-alignment", detail: `.empty-state left (${Math.round(emptyRect.left - secRect.left)}px) != .sec left` });
    }
  }
  const hasVisibleTableRows = [...document.querySelectorAll(".main .tbl tbody tr")].some((tr) => isVisible(tr));
  const statusBar = document.querySelector(".main > .status");
  if (!hasVisibleTableRows && statusBar && /\bexpand all\b/i.test(statusBar.textContent)) {
    issues.push({ rule: "empty-state-orphan-shortcuts", detail: "status bar advertises row/expand shortcuts on a page with no table rows" });
  }

  // 12. Collapsible unit-facts strip vertical rhythm
  const strip = document.querySelector(".unit-facts-strip");
  if (strip && isVisible(strip)) {
    const next = strip.nextElementSibling;
    if (next && isVisible(next)) {
      const gap = Math.round(next.getBoundingClientRect().top - strip.getBoundingClientRect().bottom);
      if (gap < 8) {
        issues.push({ rule: "strip-vertical-rhythm", detail: `.unit-facts-strip gap to next sibling is ${gap}px (< 8px)` });
      }
    }
  }

  // 13. Unexpected metadata truncation on phone
  if (isPhone) {
    for (const el of document.querySelectorAll(".ws-head .facts-line, .ident .t1, .ident .sub, .sec > header .t2")) {
      if (!isVisible(el)) continue;
      const cs = getComputedStyle(el);
      if (cs.overflowX === "hidden" && el.scrollWidth > el.clientWidth + 1) {
        issues.push({ rule: "unexpected-truncation", detail: `${el.className || el.tagName} clipped on phone (${el.scrollWidth}px > ${el.clientWidth}px): "${el.textContent.trim().slice(0, 48)}"` });
      }
    }
  }

  // 14. Diagram toolbar uniformity & runtime retired-vocabulary scan (incl. Cytoscape)
  const toolbarSnapshots = [];
  for (const dh of document.querySelectorAll(".dia > .dh")) {
    if (!isVisible(dh)) continue;
    const tools = dh.querySelector(".tools");
    if (!tools || !isVisible(tools)) continue;
    const controls = [...tools.querySelectorAll(":scope > .tool, :scope > .dia-export > summary, :scope > .dia-fit-seg")].filter((c) => isVisible(c));
    const heights = controls.map((c) => Math.round(c.getBoundingClientRect().height));
    const labels = controls.map((c) => c.textContent.replace(/\s+/g, " ").trim());
    if (heights.length >= 2) {
      const span = Math.max(...heights) - Math.min(...heights);
      if (span > 2) {
        issues.push({ rule: "diagram-toolbar-height", detail: `diagram toolbar control heights vary by ${span}px (${heights.join(", ")})` });
      }
    }
    for (const lbl of labels) {
      if (/^[a-z]/.test(lbl)) {
        issues.push({ rule: "diagram-toolbar-casing", detail: `diagram toolbar control uses lowercase lead: "${lbl}"` });
      }
    }
    toolbarSnapshots.push({
      title: dh.querySelector("b")?.textContent.trim() || "",
      labels,
      heights
    });
  }

  const retiredPattern = /\b(widely used|fan-in|blast radius|C4 dynamic)\b|\(no namespace\)/i;
  const clone = document.body.cloneNode(true);
  clone.querySelectorAll("script, style, template, code, pre, kbd, .cv, .difft, .iv").forEach((n) => n.remove());
  const visibleText = clone.textContent.replace(/\s+/g, " ");
  const domMatch = visibleText.match(retiredPattern);
  if (domMatch) {
    issues.push({ rule: "retired-copy", detail: `visible DOM contains retired term "${domMatch[0]}"` });
  }
  for (const canvas of document.querySelectorAll("[data-node-labels]")) {
    const cyMatch = (canvas.dataset.nodeLabels || "").match(retiredPattern);
    if (cyMatch) {
      issues.push({ rule: "retired-copy-canvas", detail: `Cytoscape node label contains retired term "${cyMatch[0]}"` });
    }
  }

  const factsLine = document.querySelector(".ws-head .facts-line");
  const snapshot = {
    canonicalGutter,
    tabChrome,
    factsLineTruncated: factsLine ? (getComputedStyle(factsLine).overflowX === "hidden" && factsLine.scrollWidth > factsLine.clientWidth + 1) : false,
    segs: segSnapshots,
    legends: legendSnapshots,
    toolbars: toolbarSnapshots
  };

  return { issues, snapshot };
}

function diffSnapshots(baseline, current) {
  const diffs = [];
  for (const [key, curr] of Object.entries(current)) {
    const base = baseline[key];
    if (!base) continue;
    if (base.canonicalGutter !== null && curr.canonicalGutter !== null && Math.abs(curr.canonicalGutter - base.canonicalGutter) > 2) {
      diffs.push({ key, detail: `canonicalGutter shifted ${base.canonicalGutter}px -> ${curr.canonicalGutter}px` });
    }
    if (base.tabChrome && curr.tabChrome && Math.abs((curr.tabChrome.firstTabTextLeft ?? 0) - (base.tabChrome.firstTabTextLeft ?? 0)) > 2) {
      diffs.push({ key, detail: `firstTabTextLeft shifted ${base.tabChrome.firstTabTextLeft}px -> ${curr.tabChrome.firstTabTextLeft}px` });
    }
    if (!base.factsLineTruncated && curr.factsLineTruncated) {
      diffs.push({ key, detail: "facts-line flipped from unwrapped to truncated" });
    }
    if (base.legends.length === curr.legends.length) {
      for (let i = 0; i < curr.legends.length; i++) {
        if (curr.legends[i].bands > base.legends[i].bands && !curr.legends[i].hasNote) {
          diffs.push({ key, detail: `legend #${i + 1} expanded from ${base.legends[i].bands} to ${curr.legends[i].bands} bands without a note` });
        }
      }
    }
  }
  return diffs;
}

async function main() {
  const { base, baseline, diff } = parseArgs(process.argv.slice(2));
  const pw = loadPlaywright();
  const browser = await pw.chromium.launch({ executablePath: process.env.WOODS_MAP_BROWSER || "/usr/bin/chromium" });
  let totalIssues = 0;
  const snapshots = {};

  for (const vp of WIDTHS) {
    const context = await browser.newContext({ viewport: { width: vp.width, height: vp.height }, colorScheme: "dark" });
    const page = await context.newPage();
    const tabRowsForViewport = [];

    for (const route of ROUTES) {
      const res = await page.goto(base + route, { waitUntil: "networkidle" });
      if (!res || res.status() >= 400) {
        console.log(`[FAIL] ${vp.name.padEnd(7)} ${route} -> HTTP ${res?.status()}`);
        totalIssues++;
        continue;
      }
      const { issues, snapshot } = await page.evaluate(auditPage);
      snapshots[`${vp.name}:${route}`] = snapshot;
      if (snapshot.tabChrome) tabRowsForViewport.push({ route, ...snapshot.tabChrome });
      if (issues.length > 0) {
        totalIssues += issues.length;
        console.log(`[WARN] ${vp.name.padEnd(7)} ${route}`);
        for (const issue of issues) console.log(`       - ${issue.rule}: ${issue.detail}`);
      }
    }

    // Cross-route tab chrome parity at this viewport width
    if (tabRowsForViewport.length >= 2) {
      const ref = tabRowsForViewport[0];
      for (const row of tabRowsForViewport.slice(1)) {
        if (Math.abs((row.firstTabTextLeft ?? 0) - (ref.firstTabTextLeft ?? 0)) > 2) {
          totalIssues++;
          console.log(`[WARN] ${vp.name.padEnd(7)} cross-route tab alignment: ${row.route} (${row.firstTabTextLeft}px) != ${ref.route} (${ref.firstTabTextLeft}px)`);
        }
      }
    }

    await context.close();
  }

  await browser.close();

  if (baseline) {
    fs.mkdirSync(path.dirname(baseline), { recursive: true });
    fs.writeFileSync(baseline, JSON.stringify(snapshots, null, 2) + "\n");
    console.log(`Saved layout baseline to ${baseline} (${Object.keys(snapshots).length} route×viewport snapshots).`);
  }

  if (diff) {
    const saved = JSON.parse(fs.readFileSync(diff, "utf8"));
    const regressions = diffSnapshots(saved, snapshots);
    if (regressions.length > 0) {
      totalIssues += regressions.length;
      console.log(`\nLayout baseline diff (${diff}): ${regressions.length} regression(s)`);
      for (const r of regressions) console.log(`  - ${r.key}: ${r.detail}`);
    } else {
      console.log(`\nLayout baseline diff (${diff}): 0 regressions.`);
    }
  }

  console.log(`\nAudited ${ROUTES.length * WIDTHS.length} route×viewport checks: ${totalIssues} consistency issue(s) found.`);
  process.exit(totalIssues > 0 ? 1 : 0);
}

main().catch((err) => { console.error(err); process.exit(2); });
