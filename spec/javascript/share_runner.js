// Exercise the shipped share and keys controllers on a unit tab with a diagram.
async function runShareRegression() {
  const failures = []
  let cases = 0
  for (const width of [1440, 960, 640, 390]) {
    const frame = document.createElement('iframe')
    frame.style.cssText = `width:${width}px;height:700px;border:0`
    document.body.append(frame)
    const doc = frame.contentDocument, win = frame.contentWindow
    doc.open()
    doc.write('<!doctype html><html lang="en"><head></head><body class="wm page" data-theme="dark"><main class="page-main"></main><button id="outside">Outside</button></body></html>')
    doc.close()
    const style = doc.createElement('style')
    style.textContent = fixtureData.styles
    doc.head.append(style)
    doc.querySelector('main').innerHTML = fixtureData.html
    const make = (name, element) => {
      const Klass = win.Function('Controller', fixtureData.controllers[name].replace(/^import .*$/m, '').replace('export default class', 'return class'))(class {})
      const instance = new Klass()
      instance.element = element
      for (const target of Klass.targets || []) {
        Object.defineProperty(instance, `${target}Target`, {
          get: () => element.querySelector(`[data-${name}-target~="${target}"]`)
        })
        Object.defineProperty(instance, `has${target[0].toUpperCase()}${target.slice(1)}Target`, {
          get: () => Boolean(element.querySelector(`[data-${name}-target~="${target}"]`))
        })
      }
      for (const [valName] of Object.entries(Klass.values || {})) {
        const attr = `data-${name}-${valName.replace(/[A-Z]/g, ch => '-' + ch.toLowerCase())}-value`
        Object.defineProperty(instance, `${valName}Value`, {
          get: () => element.getAttribute(attr) || ''
        })
      }
      return instance
    }
    const details = doc.querySelector('details.share')
    const share = make('share', details)
    const keys = make('keys', doc.body)
    details.addEventListener('toggle', () => share.toggle())
    details.addEventListener('keydown', event => share.key(event))
    const shareClose = details.querySelector('[data-action="share#close"]')
    if (shareClose) shareClose.addEventListener('click', event => share.close(event))
    share.connect(); keys.connect()
    const check = (ok, reason) => { if (!ok) failures.push({ width, reason }) }
    const wait = ms => new Promise(resolve => win.setTimeout(resolve, ms))
    const summary = details.querySelector('summary')
    const source = doc.querySelector('.dia [data-diagram-target="source"]').textContent

    // Seed private local notes and browser Back/history state: neither may leak into the shared URL or preview.
    try { win.localStorage.setItem('woods-map:trail-notes:private', 'secret local note') } catch (_) {}
    try { win.history.replaceState({ back: '/private-return', note: 'secret back state' }, '') } catch (_) {}

    win.location.hash = '#L14'
    summary.focus(); summary.click(); await wait(40)
    check(details.open, 'the summary opens the menu')
    const urlSingle = details.querySelector('.sh-url').textContent
    check(urlSingle.endsWith('/schema#L14') && !urlSingle.includes('#L14-L14') && details.querySelector('[data-share-target="copyUrl"]').dataset.copyTextValue === urlSingle, 'single #L14 anchors one line without promoting to a range')
    const anchorSingle = details.querySelector('[data-share-target="anchor"]')
    check(anchorSingle && !anchorSingle.hidden && /Line anchor #L14/.test(anchorSingle.textContent) && /single line/i.test(anchorSingle.textContent) && !/range/i.test(anchorSingle.textContent), 'single #L14 preview states single line only')
    check(!details.querySelector('.share-panel').textContent.includes('secret local note') && !details.querySelector('.share-panel').textContent.includes('secret back state'), 'private local notes and browser history state never leak into the Share menu')

    // Explicit inclusive range #L3-L8 is preserved and previewed as an inclusive range.
    summary.click(); await wait(20)
    win.location.hash = '#L3-L8'
    summary.click(); await wait(40)
    const urlRange = details.querySelector('.sh-url').textContent
    check(urlRange.endsWith('/schema#L3-L8') && details.querySelector('[data-share-target="copyUrl"]').dataset.copyTextValue === urlRange, 'explicit #L3-L8 is preserved as an inclusive range')
    const anchorRange = details.querySelector('[data-share-target="anchor"]')
    check(anchorRange && !anchorRange.hidden && /Line selection #L3-L8/.test(anchorRange.textContent) && /inclusive range/i.test(anchorRange.textContent), '#L3-L8 preview states inclusive range')

    // Reversed range #L8-L3 normalizes to #L3-L8; equal endpoints #L8-L8 normalize to single anchor #L8; unsafe integers are rejected.
    summary.click(); await wait(20)
    win.location.hash = '#L8-L3'
    summary.click(); await wait(40)
    const urlReversed = details.querySelector('.sh-url').textContent
    check(urlReversed.endsWith('/schema#L3-L8') && /Line selection #L3-L8/.test(details.querySelector('[data-share-target="anchor"]').textContent), 'reversed #L8-L3 normalizes to inclusive #L3-L8')

    summary.click(); await wait(20)
    win.location.hash = '#L8-L8'
    summary.click(); await wait(40)
    const urlSame = details.querySelector('.sh-url').textContent
    const anchorSame = details.querySelector('[data-share-target="anchor"]')
    check(urlSame.endsWith('/schema#L8') && /Line anchor #L8/.test(anchorSame.textContent) && /single line/i.test(anchorSame.textContent), 'equal #L8-L8 normalizes to single line anchor #L8')

    summary.click(); await wait(20)
    win.location.hash = '#L99999999999999999999'
    summary.click(); await wait(40)
    check(details.querySelector('.sh-url').textContent.endsWith('/schema') && details.querySelector('[data-share-target="anchor"]').hidden, 'unsafe single line integer is rejected')

    summary.click(); await wait(20)
    win.location.hash = '#L3-L99999999999999999999'
    summary.click(); await wait(40)
    check(details.querySelector('.sh-url').textContent.endsWith('/schema') && details.querySelector('[data-share-target="anchor"]').hidden, 'unsafe range endpoint integer is rejected')

    // Restore #L3 for the remaining Share menu assertions.
    summary.click(); await wait(20)
    win.location.hash = '#L3'
    summary.click(); await wait(40)
    const url = details.querySelector('.sh-url').textContent
    check(url.endsWith('/schema#L3') && details.querySelector('[data-share-target="copyUrl"]').dataset.copyTextValue === url, 'the focus URL carries the targeted line')
    const buttons = [...details.querySelectorAll('[data-share-target="diagrams"] button')]
    const copies = buttons.filter(button => !/PR comment/.test(button.textContent))
    const comments = buttons.filter(button => /PR comment/.test(button.textContent))
    // The Schema tab carries the ER diagram and the class diagram (woods-map#5).
    check(copies.length === 2 && copies[0].dataset.copyTextValue === source && copies[0].dataset.controller === 'copy' && /^classDiagram/.test(copies[1].dataset.copyTextValue), 'one Mermaid copy per diagram, with the panel\'s own text')
    check(/User schema/.test(copies[0]?.getAttribute('aria-label') || ''), 'the Mermaid copy names its diagram')
    // Each diagram's row ends with its pull-request comment, the panel's own (woods-map#76).
    const panelComments = [...doc.querySelectorAll('.dia [data-pr-comment]')].map(button => button.dataset.copyTextValue)
    check(comments.length === 2 && comments.every((button, i) => button.dataset.controller === 'copy' && button.dataset.copyTextValue === panelComments[i]), 'one PR comment copy per diagram, with the panel\'s own comment')
    check(comments[0]?.dataset.copyTextValue.startsWith('```mermaid\n' + source + '\n```\n[Woods Map, User schema, gen 1](http') && /for PR comment: copy User schema/.test(comments[0]?.getAttribute('aria-label') || ''), 'the PR comment fences the text and names its diagram')
    const mmd = details.querySelector('[data-share-target="diagrams"] a')
    check(mmd && /\/woods\/units\/model\/User\/schema\.mmd$/.test(mmd.getAttribute('href')) && /^https?:/.test(mmd.getAttribute('href')), 'each diagram links its absolute .mmd URL')
    const box = details.querySelector('.share-panel').getBoundingClientRect()
    check(box.left >= 0 && box.right <= width, `the panel fits the viewport (${Math.round(box.left)}..${Math.round(box.right)})`)
    const tabs = doc.querySelector('.ws-tabs .page-tabs')
    if (tabs) {
      const tabsBox = tabs.getBoundingClientRect()
      const overlapTop = Math.max(box.top, tabsBox.top)
      const overlapBottom = Math.min(box.bottom, tabsBox.bottom)
      if (overlapBottom > overlapTop) {
        const hit = doc.elementFromPoint((box.left + box.right) / 2, (overlapTop + overlapBottom) / 2)
        check(details.querySelector('.share-panel').contains(hit), 'open Share preview stays above overlapping sticky tabs')
      }
    }
    summary.click(); summary.click(); await wait(40)
    check(details.querySelectorAll('[data-share-target="diagrams"] button').length === 4 && details.querySelectorAll('[data-share-target="diagrams"] a').length === 2, 'reopening does not duplicate the Mermaid copies')

    // A text over GitHub's limit lists the reason in its row instead of a copy.
    const tooLong = doc.querySelector('.dia [data-pr-comment]')
    const note = doc.createElement('span')
    Object.assign(note.dataset, { prCommentRefusal: 'Too long for a GitHub comment.', mermaidName: tooLong.dataset.mermaidName, mermaidHref: tooLong.dataset.mermaidHref })
    tooLong.replaceWith(note)
    summary.click(); summary.click(); await wait(40)
    const row = details.querySelector('[data-share-target="diagrams"]')
    check(row.querySelectorAll('button').length === 3 && row.querySelector('.lyr')?.textContent === 'User schema: Too long for a GitHub comment.', 'a comment GitHub cannot hold is named, not offered')
    note.replaceWith(tooLong)

    // Denied clipboard inside the Share menu offers a visible selectable fallback with exact URL,
    // honest status, and keyboard dismissal that closes the fallback before closing the Share menu.
    const copyUrlBtn = details.querySelector('[data-share-target="copyUrl"]')
    const copyUrlCtrl = make('copy', copyUrlBtn)
    const origClipboard = Object.getOwnPropertyDescriptor(win.navigator, 'clipboard')
    const origExecCommand = doc.execCommand
    Object.defineProperty(win.navigator, 'clipboard', {
      value: { writeText: async () => { throw new win.DOMException('Permission denied', 'NotAllowedError') } },
      configurable: true
    })
    doc.execCommand = () => false
    await copyUrlCtrl.copy(); await wait(60)
    const shareFallback = details.querySelector('.share-panel .sh-fallback')
    const shareField = shareFallback?.querySelector('textarea.sh-fallback-text')
    const shareStatus = shareFallback?.querySelector('.sh-fallback-status')
    check(Boolean(shareFallback && shareField && shareField.value === url), 'denied clipboard in Share menu renders visible fallback with exact focus URL')
    check(copyUrlBtn.dataset.copyError === 'true' && !copyUrlBtn.dataset.copied && /denied/i.test(shareStatus?.textContent || ''), 'denied clipboard reports honest error status')
    check(doc.activeElement === shareField && shareField.selectionStart === 0 && shareField.selectionEnd === url.length, 'denied clipboard focuses and selects the exact fallback text')
    // Escape inside the fallback closes only the fallback and returns focus to the copy button.
    shareField.dispatchEvent(new win.KeyboardEvent('keydown', { key: 'Escape', bubbles: true, cancelable: true }))
    check(!details.querySelector('.share-panel .sh-fallback') && details.open && doc.activeElement === copyUrlBtn, 'Escape closes fallback first, keeps Share open, and returns focus to copy button')

    // Short-viewport / scrollable Share panel visibility assertion for denied clipboard fallback.
    frame.style.height = '280px'
    await wait(30)
    await copyUrlCtrl.copy(); await wait(60)
    const shortPanel = details.querySelector('.share-panel')
    const shortField = details.querySelector('.share-panel .sh-fallback textarea.sh-fallback-text')
    const panelRect = shortPanel.getBoundingClientRect()
    const fieldRect = shortField.getBoundingClientRect()
    check(
      fieldRect.top >= panelRect.top - 1 && fieldRect.bottom <= panelRect.bottom + 1 && fieldRect.bottom <= win.innerHeight,
      `denied clipboard fallback textarea is visible in short viewport (${Math.round(fieldRect.top)}..${Math.round(fieldRect.bottom)} vs panel ${Math.round(panelRect.top)}..${Math.round(panelRect.bottom)}, vh ${win.innerHeight})`
    )

    // Explicit touch/pointer Close button stays reachable (center-point hit-test) even when scrolled
    // after denied copy in a short 280px viewport, closes details, clears stale fallback, and reopens cleanly.
    check(Boolean(shareClose && shareClose.getAttribute('aria-label') === 'Close share menu'), 'explicit accessible Close button is rendered inside Share panel')
    if (shareClose) {
      const closeRect = shareClose.getBoundingClientRect()
      if (width === 390) {
        check(closeRect.height >= 44 && closeRect.width >= 44, `390px Close touch target is >= 44px (${Math.round(closeRect.width)}x${Math.round(closeRect.height)})`)
      }
      const hitShort = doc.elementFromPoint(closeRect.left + closeRect.width / 2, closeRect.top + closeRect.height / 2)
      check(shareClose === hitShort || shareClose.contains(hitShort), 'short-viewport Close button is hit-testable at its center after denied copy')
      shareClose.dispatchEvent(new win.MouseEvent('click', { bubbles: true, cancelable: true }))
      await wait(40)
      check(!details.open && !details.querySelector('.sh-fallback') && doc.activeElement === summary, 'short-viewport Close dismisses details, clears fallback, and returns focus to Share')

      // Reopen via pointer with an updated hash and verify fresh preview with no stale fallback.
      win.location.hash = '#L5'
      summary.click(); await wait(40)
      check(details.open && details.querySelector('.sh-url').textContent.endsWith('/schema#L5') && !details.querySelector('.sh-fallback'), 'reopening after short-viewport Close shows updated preview with no stale fallback')
    }
    frame.style.height = '700px'
    await wait(30)

    // Normal 700px height (390px phone and desktop positive control): deny clipboard, close via
    // pointer hit-tested Close button, verify closed/fallback cleared, reopen and verify fresh preview.
    if (shareClose) {
      await copyUrlCtrl.copy(); await wait(60)
      const normalFallback = details.querySelector('.share-panel .sh-fallback textarea.sh-fallback-text')
      check(Boolean(normalFallback && normalFallback.value.endsWith('/schema#L5')), 'denied clipboard renders exact fallback before normal-height Close')
      const normalCloseRect = shareClose.getBoundingClientRect()
      if (width === 390) {
        check(normalCloseRect.height >= 44 && normalCloseRect.width >= 44, `390px normal-height Close touch target is >= 44px (${Math.round(normalCloseRect.width)}x${Math.round(normalCloseRect.height)})`)
      }
      const hitNormal = doc.elementFromPoint(normalCloseRect.left + normalCloseRect.width / 2, normalCloseRect.top + normalCloseRect.height / 2)
      check(shareClose === hitNormal || shareClose.contains(hitNormal), 'normal-height Close button is hit-testable at its center after denied copy')
      shareClose.dispatchEvent(new win.MouseEvent('click', { bubbles: true, cancelable: true }))
      await wait(40)
      check(!details.open && !details.querySelector('.sh-fallback') && doc.activeElement === summary, 'normal-height Close dismisses details, clears fallback, and returns focus to Share')

      win.location.hash = '#L3'
      summary.click(); await wait(40)
      check(details.open && details.querySelector('.sh-url').textContent.endsWith('/schema#L3') && !details.querySelector('.sh-fallback'), 'reopening after normal-height Close shows updated preview with no stale fallback')
    }

    // A pending copy belongs only to the open panel and the latest copy action.
    const deniedWrite = win.navigator.clipboard.writeText
    let rejectOld, resolveOld
    win.navigator.clipboard.writeText = () => new Promise((resolve, reject) => {
      rejectOld = reject
      resolveOld = resolve
    })
    const oldCopy = copyUrlCtrl.copy()
    share.close()
    win.location.hash = '#L14'
    summary.click(); await wait(40)
    rejectOld(new Error('late denial'))
    await oldCopy
    check(!details.querySelector('.sh-fallback') && doc.activeElement === summary,
      'a late denial cannot restore the old URL or move focus after reopening')

    const oldSuccess = copyUrlCtrl.copy()
    win.navigator.clipboard.writeText = deniedWrite
    await copyUrlCtrl.copy()
    const currentField = details.querySelector('.sh-fallback textarea')
    resolveOld()
    await oldSuccess
    check(currentField?.isConnected && currentField.value.endsWith('#L14') && doc.activeElement === currentField,
      'a late success cannot remove a newer manual copy')
    share.clearFallbacks()

    // Standalone raw Ruby source copy with denied clipboard renders floating fallback with raw Ruby only.
    const rawRuby = 'def full_name\n  [first_name, last_name].join(" ")\nend'
    const rawBtn = doc.createElement('button')
    rawBtn.type = 'button'
    rawBtn.className = 'tool'
    rawBtn.textContent = '⎘ copy source'
    rawBtn.setAttribute('data-copy-text-value', rawRuby)
    doc.querySelector('main').appendChild(rawBtn)
    const rawCtrl = make('copy', rawBtn)
    await rawCtrl.copy(); await wait(60)
    const floatFallback = doc.querySelector('.sh-fallback.sh-fallback-floating')
    const floatField = floatFallback?.querySelector('textarea.sh-fallback-text')
    check(Boolean(floatFallback && floatField && floatField.value === rawRuby), 'denied standalone copy renders floating fallback with exact raw Ruby source only')
    floatField.setSelectionRange(0, 0)
    floatFallback.querySelector('[data-copy-select-all]').click()
    check(floatField.selectionStart === 0 && floatField.selectionEnd === rawRuby.length, 'Select all button re-selects the full fallback text')
    floatFallback.querySelector('[data-copy-close]').click()
    check(!doc.querySelector('.sh-fallback.sh-fallback-floating') && doc.activeElement === rawBtn, 'Close button dismisses floating fallback and returns focus to copy button')
    // All standalone buttons share the document's one floating fallback.
    const secondBtn = rawBtn.cloneNode()
    secondBtn.dataset.copyTextValue = 'Latest diagram'
    rawBtn.after(secondBtn)
    const secondCtrl = make('copy', secondBtn)
    for (const outcome of ['success', 'denial']) {
      let finishFirst
      win.navigator.clipboard.writeText = () => new Promise((resolve, reject) => {
        finishFirst = outcome === 'success' ? resolve : reject
      })
      const pending = rawCtrl.copy()
      win.navigator.clipboard.writeText = deniedWrite
      await secondCtrl.copy()
      const latest = doc.querySelector('.sh-fallback-floating textarea')
      finishFirst()
      await pending
      check(latest?.isConnected && latest.value === 'Latest diagram' && doc.activeElement === latest,
        'a late standalone ' + outcome + ' preserves the newer button’s text and focus')
    }
    secondCtrl.clearFallback()
    secondBtn.remove()
    rawBtn.remove()
    doc.execCommand = origExecCommand
    if (origClipboard) Object.defineProperty(win.navigator, 'clipboard', origClipboard)
    else delete win.navigator.clipboard

    details.querySelector('[data-share-target="diagrams"] button')?.focus()
    details.querySelector('.share-panel').dispatchEvent(new win.KeyboardEvent('keydown', { key: 'Escape', bubbles: true, cancelable: true }))
    check(!details.open && doc.activeElement === summary, 'Escape closes and returns focus to Share')

    summary.click(); await wait(40)
    doc.getElementById('outside').click()
    check(!details.open, 'a click outside closes the menu')

    // Without the crumbs' path tool, the Share menu's copy is the first in the page; y must skip it.
    doc.querySelector('.crumbs [data-copy-text-value]')?.remove()
    let pageCopy = 0, shareCopy = 0
    for (const tool of doc.querySelectorAll('[data-copy-text-value]')) {
      tool.addEventListener('click', event => { event.preventDefault(); if (tool.closest('.share')) shareCopy++; else pageCopy++ })
    }
    doc.getElementById('outside').focus()
    doc.getElementById('outside').dispatchEvent(new win.KeyboardEvent('keydown', { key: 'y', bubbles: true, cancelable: true }))
    check(pageCopy === 1 && shareCopy === 0, 'y still copies the page\'s Mermaid, not the Share menu\'s URL')

    share.disconnect(); keys.disconnect()
    win.location.hash = ''
    frame.remove(); cases++
  }
  document.getElementById('result').textContent = JSON.stringify({ cases, failures })
}
runShareRegression().catch(error => { document.getElementById('result').textContent = JSON.stringify({ cases: 0, failures: [String(error.stack || error)] }) })
