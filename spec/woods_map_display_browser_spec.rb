# frozen_string_literal: true

require_relative 'support/browser_page'

# End-to-end Chromium verification of the Display & accessibility menu,
# keyboard shortcuts, live region announcements, and mobile code-anchor scroll.
RSpec.describe 'Display and accessibility preferences in Chromium', type: :request do
  include WoodsMap::BrowserPage

  let(:display_runner) do
    <<~JS
      const body = document.body
      const dialog = document.getElementById("wm-display")
      const status = document.getElementById("wm-display-status")
      const trigger = document.querySelector(".display-toggle")
      trigger.focus()
      trigger.dispatchEvent(new KeyboardEvent("keydown", { key: ",", code: "Comma", bubbles: true }))
      await settle(60)
      const opened = dialog.open
      const pick = (sel) => {
        const el = dialog.querySelector(sel)
        el.checked = true
        el.dispatchEvent(new Event("change", { bubbles: true }))
      }
      ;['input[name="theme"][value="hc"]', 'input[name="cvd"]', 'input[name="underline"]',
        'input[name="text"][value="xl"]', 'input[name="reading"]', 'input[name="motion"][value="reduce"]'].forEach(pick)
      await settle(60)
      const applied = {
        theme: body.dataset.theme, cvd: body.dataset.cvd, underline: body.dataset.underline,
        text: body.dataset.text, reading: body.dataset.reading, motion: body.dataset.motion
      }
      const storedTheme = JSON.parse(localStorage.getItem("woods_map.display") || "{}").theme
      dialog.close()
      await settle(60)
      const focusReturned = document.activeElement === trigger
      trigger.dispatchEvent(new KeyboardEvent("keydown", { key: "<", code: "Comma", shiftKey: true, bubbles: true }))
      await settle(80)
      report({
        opened, applied, storedTheme, focusReturned,
        resetTheme: body.dataset.theme, resetCvd: body.dataset.cvd || null, announcement: status.textContent
      })
    JS
  end

  before do
    skip 'Set WOODS_MAP_BROWSER to run the Chromium DOM/CSS regression' unless ENV['WOODS_MAP_BROWSER']
  end

  it 'opens via comma, applies every preference, persists, resets on Shift+comma, and announces' do
    get '/woods'
    result = run_page(response.body, width: 1280, runner: display_runner)

    expect(result).to include(
      'opened' => true, 'storedTheme' => 'hc', 'focusReturned' => true, 'resetTheme' => 'dark', 'resetCvd' => nil,
      'applied' => { 'theme' => 'hc', 'cvd' => 'on', 'underline' => 'on',
                     'text' => 'xl', 'reading' => 'on', 'motion' => 'reduce' }
    )
    expect(result['announcement']).to include('Display reset to defaults')
  end

  it 'keeps .cvwrap scrollLeft at 0 when deep-linking to a code line on a 390px viewport' do
    get '/woods/units/model/User'
    result = run_page(response.body, width: 390, runner: <<~JS)
      const row = document.querySelector(".cv .row[id]")
      location.hash = row.id
      window.dispatchEvent(new HashChangeEvent("hashchange"))
      await settle(100)
      report({ scrollLeft: document.querySelector(".cvwrap").scrollLeft })
    JS

    expect(result['scrollLeft']).to eq(0)
  end
end
