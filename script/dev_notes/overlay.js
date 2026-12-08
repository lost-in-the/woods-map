(() => {
  if (window.__woodsDevNotesMounted) return;
  window.__woodsDevNotesMounted = true;

  const PREFIX = "/__dev_notes";
  const host = document.createElement("div");
  host.id = "woods-dev-notes-host";
  host.setAttribute("data-dev-notes-ignore", "true");
  const shadow = host.attachShadow({ mode: "open" });

  const link = document.createElement("link");
  link.rel = "stylesheet";
  link.href = `${PREFIX}/overlay.css`;
  shadow.appendChild(link);

  const root = document.createElement("div");
  root.innerHTML = `
    <div class="hover-box"></div>
    <div class="drag-box"></div>
    <div class="hover-tag"></div>
    <div class="popover" role="dialog" aria-label="Add UI note">
      <div class="meta"></div>
      <div class="partial"></div>
      <textarea placeholder="What should change here? (Ctrl/Cmd+Enter to save)"></textarea>
      <div class="actions">
        <span class="hint">Esc to cancel</span>
        <div>
          <button type="button" class="btn subtle cancel">Cancel</button>
          <button type="button" class="btn subtle primary save">Save note</button>
        </div>
      </div>
    </div>
    <div class="drawer" role="region" aria-label="Saved UI notes">
      <div class="drawer-head">
        <span class="drawer-title">UI Notes</span>
        <div class="drawer-tools">
          <button type="button" class="btn subtle copy-prompt">Copy T3 prompt</button>
          <button type="button" class="btn subtle clear-done">Clear done</button>
          <button type="button" class="btn subtle refresh">↻</button>
        </div>
      </div>
      <div class="prompt-fallback-wrap" hidden>
        <input type="text" class="prompt-fallback" readonly aria-label="T3 prompt to copy">
      </div>
      <div class="drawer-list"></div>
    </div>
    <div class="toast"></div>
    <div class="dock">
      <button type="button" class="btn pin-btn" title="Click element or drag region (Alt+Shift+N)">Pin</button>
      <button type="button" class="btn list-btn" title="View saved notes">Notes <span class="badge">0</span></button>
    </div>
  `;
  shadow.appendChild(root);
  document.documentElement.appendChild(host);

  const $ = (sel) => shadow.querySelector(sel);
  const hoverBox = $(".hover-box");
  const dragBox = $(".drag-box");
  const hoverTag = $(".hover-tag");
  const popover = $(".popover");
  const metaEl = $(".meta");
  const partialEl = $(".partial");
  const textarea = $("textarea");
  const drawer = $(".drawer");
  const drawerList = $(".drawer-list");
  const promptFallbackWrap = $(".prompt-fallback-wrap");
  const promptFallbackInput = $(".prompt-fallback");
  const pinBtn = $(".pin-btn");
  const listBtn = $(".list-btn");
  const badge = $(".badge");
  const toastEl = $(".toast");

  let picking = false;
  let dragStart = null;
  let dragging = false;
  let suppressNextClick = false;
  let pendingAnchor = null;
  let notesFile = "tmp/ui-notes.md";
  let notes = [];
  let toastTimer = null;

  function showToast(msg) {
    toastEl.textContent = msg;
    toastEl.classList.add("show");
    clearTimeout(toastTimer);
    toastTimer = setTimeout(() => toastEl.classList.remove("show"), 2200);
  }

  function isOwnNode(node) {
    return node === host || (node && node.getRootNode && node.getRootNode() === shadow);
  }

  function buildSelector(el) {
    if (!el || el.nodeType !== 1) return "";
    if (el.id && !/^\d/.test(el.id)) return `#${CSS.escape(el.id)}`;
    const parts = [];
    let cur = el;
    for (let depth = 0; cur && cur.nodeType === 1 && depth < 4; depth++) {
      if (cur.id && !/^\d/.test(cur.id)) {
        parts.unshift(`#${CSS.escape(cur.id)}`);
        break;
      }
      let seg = cur.tagName.toLowerCase();
      const testid = cur.getAttribute("data-testid");
      if (testid) {
        parts.unshift(`${seg}[data-testid="${testid}"]`);
        break;
      }
      const classes = Array.from(cur.classList || []).filter((c) => c && !c.startsWith("is-")).slice(0, 2);
      if (classes.length) seg += `.${classes.map((c) => CSS.escape(c)).join(".")}`;
      const parent = cur.parentElement;
      if (parent && parent.children.length > 1) {
        const same = Array.from(parent.children).filter((c) => c.tagName === cur.tagName);
        if (same.length > 1 && classes.length === 0) {
          seg += `:nth-of-type(${same.indexOf(cur) + 1})`;
        }
      }
      parts.unshift(seg);
      cur = parent;
      if (cur === document.body) break;
    }
    return parts.join(" > ");
  }

  function findErbPartials(el) {
    const walker = document.createTreeWalker(document.body, NodeFilter.SHOW_COMMENT);
    const stack = [];
    let node;
    while ((node = walker.nextNode())) {
      if (el.compareDocumentPosition(node) & Node.DOCUMENT_POSITION_FOLLOWING) break;
      const text = (node.nodeValue || "").trim();
      const begin = /^BEGIN\s+(.+)$/.exec(text);
      const end = /^END\s+(.+)$/.exec(text);
      if (begin) stack.push(begin[1].trim().replace(/^.*?\/(app\/views\/)/, "$1"));
      else if (end && stack.length) {
        const name = end[1].trim().replace(/^.*?\/(app\/views\/)/, "$1");
        const idx = stack.lastIndexOf(name);
        if (idx >= 0) stack.splice(idx, 1);
      }
    }
    return stack.slice(-3).reverse().join(" < ");
  }

  function findStimulusControllers(el) {
    const found = [];
    let cur = el;
    while (cur && cur.nodeType === 1) {
      const ctrl = cur.getAttribute("data-controller");
      if (ctrl) {
        for (const name of ctrl.trim().split(/\s+/)) {
          if (name && !found.includes(name)) found.push(name);
        }
      }
      cur = cur.parentElement;
    }
    return found.slice(0, 5).join(", ");
  }

  function readKeyStyles(el) {
    const cs = getComputedStyle(el);
    const out = {};
    const keys = [
      ["display", "display"],
      ["position", "position"],
      ["padding", "padding"],
      ["margin", "margin"],
      ["gap", "gap"],
      ["font-size", "fontSize"]
    ];
    for (const [label, prop] of keys) {
      const val = cs[prop];
      if (!val) continue;
      if ((label === "margin" || label === "padding") && val === "0px") continue;
      if (label === "gap" && (val === "normal" || val === "0px")) continue;
      if (label === "position" && val === "static") continue;
      out[label] = val;
    }
    return out;
  }

  function detectTheme() {
    const tagged = document.querySelector("[data-theme]");
    return (
      (tagged && tagged.dataset.theme) ||
      document.body.dataset.theme ||
      document.documentElement.dataset.theme ||
      (matchMedia("(prefers-color-scheme: light)").matches ? "light" : "dark")
    );
  }

  function captureElement(el, customRect, regionLabel) {
    const rect = customRect || el.getBoundingClientRect();
    const theme = detectTheme();
    const rawText = (el.textContent || "").replace(/\s+/g, " ").trim().slice(0, 120);
    return {
      path: `${location.pathname}${location.search}${location.hash}`,
      viewport: `${window.innerWidth}x${window.innerHeight}`,
      theme,
      selector: buildSelector(el),
      partial: findErbPartials(el),
      stimulus: findStimulusControllers(el),
      region: regionLabel || "",
      rect: {
        x: Math.round(rect.left),
        y: Math.round(rect.top),
        w: Math.round(rect.width),
        h: Math.round(rect.height)
      },
      styles: readKeyStyles(el),
      text: rawText
    };
  }

  function setPicking(next) {
    picking = next;
    pinBtn.classList.toggle("active", picking);
    pinBtn.textContent = picking ? "Picking…" : "Pin";
    document.documentElement.style.cursor = picking ? "crosshair" : "";
    document.documentElement.style.touchAction = picking ? "none" : "";
    if (!picking) {
      hoverBox.style.display = "none";
      hoverTag.style.display = "none";
      dragBox.style.display = "none";
      dragStart = null;
      dragging = false;
    }
  }

  function openPopover(anchor, clientX, clientY) {
    pendingAnchor = anchor;
    metaEl.textContent = anchor.region ? `${anchor.selector} (${anchor.region})` : anchor.selector;
    partialEl.textContent = anchor.partial ? `Partial: ${anchor.partial}` : `${anchor.path} (${anchor.viewport}, ${anchor.theme})`;
    textarea.value = "";
    popover.classList.add("open");
    const w = Math.min(360, window.innerWidth - 24);
    const left = Math.max(12, Math.min(clientX + 12, window.innerWidth - w - 12));
    const top = Math.max(12, Math.min(clientY + 12, window.innerHeight - 250));
    popover.style.left = `${left}px`;
    popover.style.top = `${top}px`;
    textarea.focus();
  }

  function closePopover() {
    popover.classList.remove("open");
    pendingAnchor = null;
  }

  function elementUnder(x, y) {
    const el = document.elementFromPoint(x, y);
    if (!el || isOwnNode(el)) return null;
    return el;
  }

  function showHover(el) {
    if (!el) {
      hoverBox.style.display = "none";
      hoverTag.style.display = "none";
      return;
    }
    const r = el.getBoundingClientRect();
    hoverBox.style.display = "block";
    hoverBox.style.left = `${r.left}px`;
    hoverBox.style.top = `${r.top}px`;
    hoverBox.style.width = `${r.width}px`;
    hoverBox.style.height = `${r.height}px`;
    hoverTag.style.display = "block";
    hoverTag.textContent = `${buildSelector(el)} · ${Math.round(r.width)}×${Math.round(r.height)}`;
    hoverTag.style.left = `${Math.max(8, Math.min(r.left, window.innerWidth - 260))}px`;
    hoverTag.style.top = `${Math.max(8, r.top - 26)}px`;
  }

  async function loadNotes() {
    try {
      const res = await fetch(`${PREFIX}/notes`, { cache: "no-store" });
      if (!res.ok) return;
      const data = await res.json();
      notesFile = data.file || notesFile;
      notes = Array.isArray(data.notes) ? data.notes : [];
      renderDrawer();
    } catch { /* ignore */ }
  }

  function renderDrawer() {
    const openCount = notes.filter((n) => !n.done).length;
    badge.textContent = String(openCount);
    drawerList.innerHTML = "";
    if (!notes.length) {
      const empty = document.createElement("div");
      empty.className = "empty";
      empty.textContent = "No notes yet. Click Pin (or Alt+Shift+N) and click any element.";
      drawerList.appendChild(empty);
      return;
    }
    for (const item of notes) {
      const row = document.createElement("div");
      row.className = `item${item.done ? " done" : ""}`;
      const top = document.createElement("div");
      top.className = "item-top";
      const label = document.createElement("span");
      label.textContent = `${item.done ? "✓" : "○"} #${item.id} ${item.path} (${item.viewport})`;
      const del = document.createElement("button");
      del.type = "button";
      del.className = "item-del";
      del.title = "Delete note";
      del.textContent = "×";
      del.addEventListener("click", () => deleteNote(item.id));
      top.append(label, del);
      const body = document.createElement("div");
      body.className = "item-note";
      body.textContent = item.note;
      row.append(top, body);
      drawerList.appendChild(row);
    }
  }

  async function saveNote() {
    const text = textarea.value.trim();
    if (!text || !pendingAnchor) return;
    const payload = { ...pendingAnchor, note: text };
    try {
      const res = await fetch(`${PREFIX}/notes`, {
        method: "POST",
        headers: { "Content-Type": "application/json", "X-Dev-Notes": "1" },
        body: JSON.stringify(payload)
      });
      if (!res.ok) {
        showToast("Failed to save note");
        return;
      }
      const data = await res.json();
      closePopover();
      await loadNotes();
      showToast(`Saved #${data.note.id} to ui-notes.md`);
    } catch {
      showToast("Could not reach dev notes endpoint");
    }
  }

  async function deleteNote(id) {
    await fetch(`${PREFIX}/notes/${id}`, {
      method: "DELETE",
      headers: { "X-Dev-Notes": "1" }
    });
    await loadNotes();
  }

  async function clearDone() {
    await fetch(`${PREFIX}/notes?scope=done`, {
      method: "DELETE",
      headers: { "X-Dev-Notes": "1" }
    });
    await loadNotes();
    showToast("Cleared completed notes");
  }

  function execCopyFallback(text) {
    const tmp = document.createElement("textarea");
    tmp.value = text;
    tmp.setAttribute("readonly", "");
    tmp.style.position = "fixed";
    tmp.style.top = "-9999px";
    tmp.style.left = "-9999px";
    document.body.appendChild(tmp);
    tmp.focus();
    tmp.select();
    tmp.setSelectionRange(0, text.length);
    let ok = false;
    try {
      ok = document.execCommand("copy");
    } catch {
      ok = false;
    }
    tmp.remove();
    return ok;
  }

  const copyPromptBtn = $(".copy-prompt");
  let copyBtnTimer = null;

  async function copyPrompt() {
    const openCount = notes.filter((n) => !n.done).length;
    const prompt = `Inspect and resolve the ${openCount || "open"} unchecked item(s) in ${notesFile}, then mark each resolved item [x] with a short summary.`;
    let copied = execCopyFallback(prompt);
    if (!copied && navigator.clipboard && typeof navigator.clipboard.writeText === "function") {
      try {
        await Promise.race([
          navigator.clipboard.writeText(prompt),
          new Promise((_, reject) => setTimeout(() => reject(new Error("timeout")), 500))
        ]);
        copied = true;
      } catch {
        copied = false;
      }
    }
    if (copied) {
      promptFallbackWrap.hidden = true;
      copyPromptBtn.textContent = "Copied ✓";
      clearTimeout(copyBtnTimer);
      copyBtnTimer = setTimeout(() => { copyPromptBtn.textContent = "Copy T3 prompt"; }, 1800);
      showToast("Copied T3 prompt");
    } else {
      promptFallbackInput.value = prompt;
      promptFallbackWrap.hidden = false;
      promptFallbackInput.focus();
      promptFallbackInput.select();
      showToast("Press Ctrl/Cmd+C to copy prompt");
    }
  }

  pinBtn.addEventListener("click", () => {
    drawer.classList.remove("open");
    closePopover();
    setPicking(!picking);
  });

  listBtn.addEventListener("click", () => {
    setPicking(false);
    closePopover();
    drawer.classList.toggle("open");
    if (drawer.classList.contains("open")) loadNotes();
  });

  $(".save").addEventListener("click", saveNote);
  $(".cancel").addEventListener("click", closePopover);
  $(".copy-prompt").addEventListener("click", copyPrompt);
  $(".clear-done").addEventListener("click", clearDone);
  $(".refresh").addEventListener("click", loadNotes);

  // Prevent keystrokes inside the Shadow DOM overlay from bubbling up to host-app
  // shortcut listeners (e.g. "/", "?", "j", "k", "e"), which see the retargeted
  // host <div> instead of <textarea>.
  for (const evtName of ["keydown", "keyup", "keypress"]) {
    popover.addEventListener(evtName, (e) => e.stopPropagation());
    drawer.addEventListener(evtName, (e) => e.stopPropagation());
  }

  textarea.addEventListener("keydown", (e) => {
    e.stopPropagation();
    if (e.key === "Escape") {
      e.preventDefault();
      closePopover();
    } else if (e.key === "Enter" && (e.metaKey || e.ctrlKey)) {
      e.preventDefault();
      saveNote();
    }
  });

  window.addEventListener("keydown", (e) => {
    if (e.altKey && e.shiftKey && e.key.toLowerCase() === "n") {
      e.preventDefault();
      e.stopPropagation();
      closePopover();
      setPicking(!picking);
    } else if (e.key === "Escape" && picking) {
      e.preventDefault();
      e.stopPropagation();
      setPicking(false);
    }
  }, true);

  window.addEventListener("pointermove", (e) => {
    if (!picking) return;
    if (dragStart) {
      const dx = Math.abs(e.clientX - dragStart.x);
      const dy = Math.abs(e.clientY - dragStart.y);
      if (dx > 8 || dy > 8) {
        dragging = true;
        hoverBox.style.display = "none";
        hoverTag.style.display = "none";
        const left = Math.min(dragStart.x, e.clientX);
        const top = Math.min(dragStart.y, e.clientY);
        dragBox.style.display = "block";
        dragBox.style.left = `${left}px`;
        dragBox.style.top = `${top}px`;
        dragBox.style.width = `${dx}px`;
        dragBox.style.height = `${dy}px`;
        return;
      }
    }
    showHover(elementUnder(e.clientX, e.clientY));
  }, true);

  window.addEventListener("pointerdown", (e) => {
    if (!picking || isOwnNode(e.target)) return;
    if (e.button !== 0) return;
    e.preventDefault();
    e.stopPropagation();
    dragStart = { x: e.clientX, y: e.clientY };
    dragging = false;
  }, true);

  window.addEventListener("pointerup", (e) => {
    if (!picking || !dragStart) return;
    e.preventDefault();
    e.stopPropagation();
    suppressNextClick = true;
    setTimeout(() => { suppressNextClick = false; }, 400);
    const start = dragStart;
    const wasDragging = dragging;
    setPicking(false);
    if (wasDragging) {
      const left = Math.min(start.x, e.clientX);
      const top = Math.min(start.y, e.clientY);
      const width = Math.abs(e.clientX - start.x);
      const height = Math.abs(e.clientY - start.y);
      const centerEl = elementUnder(left + width / 2, top + height / 2) || document.body;
      const regionRect = { left, top, width, height };
      const anchor = captureElement(centerEl, regionRect, `drag ${Math.round(width)}×${Math.round(height)}`);
      openPopover(anchor, e.clientX, e.clientY);
    } else {
      const el = elementUnder(e.clientX, e.clientY);
      if (el) openPopover(captureElement(el), e.clientX, e.clientY);
    }
  }, true);

  window.addEventListener("click", (e) => {
    if ((picking || suppressNextClick) && !isOwnNode(e.target)) {
      suppressNextClick = false;
      e.preventDefault();
      e.stopPropagation();
    }
  }, true);

  loadNotes();
})();
