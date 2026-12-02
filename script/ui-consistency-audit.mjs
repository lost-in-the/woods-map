#!/usr/bin/env node
// Systemic UI spacing, header-divider, and link-treatment consistency audit.
//
// Usage:
//   TMPDIR=/tmp node script/ui-consistency-audit.mjs --base http://127.0.0.1:4680
//
// Checks every main Woods Map route across desktop, tablet, and phone widths for:
//   1. Horizontal gutter alignment of direct children inside `.main`
//   2. Workspace page-header breathing room & bottom divider (`.ident`, `.ws-head`)
//   3. Inter-section divider & rhythm (`.main .sec + .sec`)
//   4. Visible link affordance (no "stealth" links indistinguishable from plain text)
//   5. Document horizontal overflow & clipped numeric table cells

import { execFileSync } from "node:child_process";
import { createRequire } from "node:module";

const ROUTES = [
  "/woods/",
  "/woods/units",
  "/woods/units/model/PrintRun",
  "/woods/units/model/PrintRun/schema",
  "/woods/units/model/PrintRun/lifecycle",
  "/woods/units/controller/PrintRunsController/routes",
  "/woods/units/controller/PrintRunsController/passage",
  "/woods/units/controller/PrintRunsController/lifecycle",
  "/woods/landscape",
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
  for (let i = 0; i < argv.length; i++) {
    if (argv[i] === "--base" && argv[i + 1]) base = argv[++i].replace(/\/+$/, "");
  }
  return { base };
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

  // 1. Horizontal overflow
  if (docEl.scrollWidth > window.innerWidth + 1) {
    issues.push({ rule: "overflow", detail: `scrollWidth ${docEl.scrollWidth} > viewport ${window.innerWidth}` });
  }

  // 2. Header boundary & breathing room (workspace .ident)
  const ident = pageMain?.querySelector(":scope > .ident");
  if (ident && layoutMode !== "reading") {
    const s = getComputedStyle(ident);
    const pt = parseFloat(s.paddingTop);
    const pb = parseFloat(s.paddingBottom);
    const bb = parseFloat(s.borderBottomWidth);
    const nextEl = ident.nextElementSibling;
    const hasTabsAfter = nextEl && nextEl.classList.contains("tabs");
    if (pt < 12) issues.push({ rule: "header-padding", detail: `.ident padding-top ${pt}px < 12px` });
    if (!hasTabsAfter) {
      if (pb < 12) issues.push({ rule: "header-padding", detail: `tabless .ident padding-bottom ${pb}px < 12px` });
      if (bb < 1) issues.push({ rule: "header-divider", detail: "tabless .ident missing bottom border divider" });
    }
  }

  // 3. Horizontal gutter alignment of direct visible block children inside .main
  const main = document.querySelector(".main");
  if (main && layoutMode !== "reading") {
    const mainRect = main.getBoundingClientRect();
    const skip = (el) => {
      const cls = el.classList;
      return cls.contains("status") || cls.contains("cv") || cls.contains("cvwrap") || cls.contains("view-toolbar") ||
        cls.contains("ws-dock") || cls.contains("units-list") || el.tagName === "TEMPLATE" || el.hidden;
    };
    const kids = [...main.children].filter((el) => {
      if (skip(el)) return false;
      const r = el.getBoundingClientRect();
      return r.width > 40 && r.height > 8;
    });
    if (kids.length >= 2) {
      const leftInsets = kids.map((el) => ({
        tag: `${el.tagName.toLowerCase()}${el.className ? "." + String(el.className).trim().split(/\s+/).slice(0, 2).join(".") : ""}`,
        left: Math.round(el.getBoundingClientRect().left - mainRect.left),
        right: Math.round(mainRect.right - el.getBoundingClientRect().right)
      }));
      const secInset = leftInsets.find((k) => k.tag.includes(".sec")) || leftInsets[0];
      for (const k of leftInsets) {
        if (Math.abs(k.left - secInset.left) > 3 || Math.abs(k.right - secInset.right) > 3) {
          issues.push({
            rule: "gutter-mismatch",
            detail: `${k.tag} inset (L:${k.left}px R:${k.right}px) != reference ${secInset.tag} (L:${secInset.left}px R:${secInset.right}px)`
          });
        }
      }
    }
  }

  // 4. Inter-section divider consistency (.main .sec + .sec)
  const secs = [...document.querySelectorAll(".main > .sec")].filter((s) => s.getBoundingClientRect().height > 0);
  for (let i = 1; i < secs.length; i++) {
    const prev = secs[i - 1];
    if (prev.nextElementSibling !== secs[i]) continue;
    const cs = getComputedStyle(secs[i]);
    if (parseFloat(cs.borderTopWidth) < 1) {
      issues.push({ rule: "section-divider", detail: `consecutive .sec #${i + 1} missing top divider` });
    }
  }

  // 5. Stealth link check inside .main (no clickable link indistinguishable from plain text)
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

  // 6. Clipped numeric cells (# or .num)
  for (const td of document.querySelectorAll(".tbl td")) {
    const text = td.textContent.trim();
    if (!/^\d+$/.test(text)) continue;
    if (td.scrollWidth > td.clientWidth + 1) {
      issues.push({ rule: "clipped-number", detail: `numeric cell "${text}" clipped (${td.scrollWidth}px > ${td.clientWidth}px)` });
    }
  }

  return issues;
}

async function main() {
  const { base } = parseArgs(process.argv.slice(2));
  const pw = loadPlaywright();
  const browser = await pw.chromium.launch({ executablePath: process.env.WOODS_MAP_BROWSER || "/usr/bin/chromium" });
  let totalIssues = 0;

  for (const vp of WIDTHS) {
    const context = await browser.newContext({ viewport: { width: vp.width, height: vp.height }, colorScheme: "dark" });
    const page = await context.newPage();
    for (const route of ROUTES) {
      const res = await page.goto(base + route, { waitUntil: "networkidle" });
      if (!res || res.status() >= 400) {
        console.log(`[FAIL] ${vp.name.padEnd(7)} ${route} -> HTTP ${res?.status()}`);
        totalIssues++;
        continue;
      }
      const issues = await page.evaluate(auditPage);
      if (issues.length > 0) {
        totalIssues += issues.length;
        console.log(`[WARN] ${vp.name.padEnd(7)} ${route}`);
        for (const issue of issues) console.log(`       - ${issue.rule}: ${issue.detail}`);
      }
    }
    await context.close();
  }

  await browser.close();
  console.log(`\nAudited ${ROUTES.length * WIDTHS.length} route×viewport checks: ${totalIssues} consistency issue(s) found.`);
  process.exit(totalIssues > 0 ? 1 : 0);
}

main().catch((err) => { console.error(err); process.exit(2); });
