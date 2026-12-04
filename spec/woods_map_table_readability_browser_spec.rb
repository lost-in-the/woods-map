# frozen_string_literal: true

require_relative 'support/browser_page'

RSpec.describe 'ERD, Impact and Passage table readability in Chromium', type: :request do
  include WoodsMap::BrowserPage

  before do
    skip 'Set WOODS_MAP_BROWSER to run the Chromium DOM/CSS regression' unless ENV['WOODS_MAP_BROWSER']
  end

  [1440, 960, 640, 390].each do |width|
    it "keeps Passage action headings within their padded cells at #{width}px" do
      get '/woods/units/controller/UsersController/passage'
      report = run_page(response.body, width: width, runner: <<~JS)
        await document.fonts.ready
        #{table_measurements}
        const matrix = document.querySelector('table.matrix')
        report({ overlap, contained, fixed: getComputedStyle(matrix).tableLayout === 'fixed' })
      JS
      expect(report).to eq('overlap' => [], 'contained' => true, 'fixed' => true)
    end

    it "keeps ERD headers separated and tables contained at #{width}px" do
      get '/woods/erd'
      report = run_page(response.body, width: width, runner: erd_runner)
      expect(report).to eq('overlap' => [], 'tablePresent' => true, 'contained' => true,
                           'hintsAbsent' => true)
    end

    it "reserves readable notes and nonoverlapping headers in Impact at #{width}px" do
      get '/woods/impact', params: { focus: 'User', depth: 2 }
      report = run_page(response.body, width: width, runner: impact_runner)
      expect(report).to eq('overlap' => [], 'notesFit' => true, 'contained' => true)
    end
  end

  # @return [String] measure header ink against each cell's content box
  def table_measurements
    <<~JS
      const overlap = [...document.querySelectorAll("table th")].filter((cell) => {
        if (cell.colSpan > 1 || cell.classList.contains("tg")) return false
        const range = document.createRange()
        range.selectNodeContents(cell)
        const ink = range.getBoundingClientRect(), box = cell.getBoundingClientRect()
        return ink.right > box.right - parseFloat(getComputedStyle(cell).paddingRight) + 1
      }).map((cell) => cell.textContent.trim())
      const contained = document.documentElement.scrollWidth <= document.documentElement.clientWidth
    JS
  end

  # @return [String] ERD table keeps headers separated, contains long names, and avoids hint clutter
  def erd_runner
    <<~JS
      #{table_measurements}
      const table = document.querySelector('table[aria-label="Tables in this group"]')
      const cells = table ? [table.querySelector('td[data-h="table"]'), table.querySelector('td[data-h="model"]')] : []
      let longContained = false
      if (table && cells[0]) {
        const link = cells[0].querySelector('a')
        if (link) {
          const probe = "PublishedIdentifierWithoutBreaks".repeat(4)
          link.textContent = probe
          longContained = link.textContent === probe &&
            document.documentElement.scrollWidth <= document.documentElement.clientWidth
        }
      }
      report({
        overlap,
        tablePresent: !!table && cells.every((cell) => !!cell && cell.textContent.trim().length > 0),
        contained: contained && longContained,
        hintsAbsent: table ? table.querySelectorAll('.table-value-hint').length === 0 : false
      })
    JS
  end

  # @return [String] the Notes column fits a whole word and a compact multi-line sentence
  def impact_runner
    <<~JS
      #{table_measurements}
      const notes = document.querySelector('table[aria-label="Focus units"] td[data-h="notes"]')
      const style = getComputedStyle(notes)
      const canvas = document.createElement("canvas"), context = canvas.getContext("2d")
      context.font = style.font
      const available = notes.clientWidth - parseFloat(style.paddingLeft) - parseFloat(style.paddingRight)
      const longest = notes.textContent.trim().split(/\\s+/).reduce((a, b) => a.length > b.length ? a : b)
      const notesFit = available >= context.measureText(longest).width &&
        notes.scrollWidth <= notes.clientWidth + 1 && notes.clientHeight <= parseFloat(style.lineHeight) * 4 +
          parseFloat(style.paddingTop) + parseFloat(style.paddingBottom)
      report({ overlap, notesFit, contained })
    JS
  end
end
