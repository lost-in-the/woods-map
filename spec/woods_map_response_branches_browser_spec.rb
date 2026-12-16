# frozen_string_literal: true

require_relative 'support/browser_page'

RSpec.describe 'Response branch containment in Chromium', type: :request do
  include WoodsMap::BrowserPage

  before do
    skip 'Set WOODS_MAP_BROWSER to run the Chromium DOM/CSS regression' unless ENV['WOODS_MAP_BROWSER']
  end

  [320, 390, 640, 960, 1440].each do |width|
    %w[request trail].each do |view|
      it "keeps supplied response branches inside their section on #{view} at #{width}px" do
        get '/woods/units/controller/UsersController/passage', params: { action_name: 'show' }
        if view == 'trail'
          link = html_response_document.css('a').find { |a| a.text == 'Trace from here' }
          get link['href']
        end
        result = run_page(response.body, width: width, runner: response_containment_runner(width))
        expect(result.fetch('section')).to be(true)
        expect(result.fetch('text')).to include('if @user.activated?', 'then: render 200', 'else: redirect_to 302')
        expect(result.fetch('contained')).to be(true)
      end
    end
  end

  def response_containment_runner(width)
    <<~JS
      document.querySelector('.wm').style.width = '#{width}px'
      await settle()
      const section = document.querySelector('section[aria-label="Response branches of UsersController#show"]')
      const bounds = section.getBoundingClientRect()
      const anchors = [...section.querySelectorAll('a')]
      report({section: !!section, text: section.innerText,
        contained: anchors.length >= 3 && anchors.every(a => {
          const box = a.getBoundingClientRect()
          return box.left >= bounds.left && box.right <= bounds.right
        })})
    JS
  end
end
