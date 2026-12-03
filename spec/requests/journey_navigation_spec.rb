# frozen_string_literal: true

require_relative '../support/code_navigation_index'
require_relative '../support/trail_index'

RSpec.describe 'Journey and LSP-like navigation across views', type: :request do
  describe 'Code View, Outline, Marginalia, and Effective lens' do
    include CodeNavigationIndex

    it 'links callers in the code margin directly to their call lines' do
      get '/woods/units/job/NotifyJob?lens=written'
      expect(response).to have_http_status(:ok)
      margin = html_response_document.at_css('#L2 .mg')
      expect(margin.text.squish).to start_with('called from 2: Comment, Post')
      expect(margin.css('a').pluck('href')).to eq(['/woods/units/model/Comment#L4', '/woods/units/model/Post#L6'])
    end

    it 'links callbacks in the Code tab Outline rail to their definition lines' do
      get '/woods/units/model/Post?lens=written'
      expect(response).to have_http_status(:ok)
      callback_link = html_response_document.css('nav.rail li a').find { |a| a.text.include?('set_slug') }
      expect(callback_link&.[]('href')).to eq('#L13')
    end
  end

  describe 'fixture-backed views across architecture, lifecycle, ERD, routes, impact, and graph' do
    it 'links association targets in marginalia and schema table in effective fold' do
      get '/woods/units/model/Micropost?lens=effective'
      expect(response).to have_http_status(:ok)
      doc = html_response_document
      expect(doc.css('.cv .mg a').pluck('href')).to include('/woods/units/model/User')
      expect(doc.css('.cv .fold a').pluck('href')).to include('/woods/units/database_table/table:microposts')
    end

    it 'links foreign key target tables to ERD focus' do
      get '/woods/erd'
      expect(response).to have_http_status(:ok)
      fk_links = html_response_document.css('table[aria-label="Tables in this group"] tbody td a').pluck('href')
      expect(fk_links).to include(a_string_including('focus=users'))
    end

    it 'links Routes rail actions to Passage and offers Trace from here on Passage' do
      get '/woods/units/controller/UsersController/routes'
      expect(html_response_document.css('nav.rail a').pluck('href'))
        .to include(a_string_including('/woods/units/controller/UsersController/passage'))

      get '/woods/units/controller/UsersController/passage'
      expect(html_response_document.css('a.btn').map(&:text)).to include('Trace from here')
    end

    it 'offers Trace from here on Model Lifecycle and lists controller actions in the Trail chooser' do
      get '/woods/units/model/User/lifecycle'
      trail_link = html_response_document.css('a.btn').find { |a| a.text == 'Trace from here' }
      expect(trail_link&.[]('href')).to include('/woods/trail?', 'User%40')

      get '/woods/trail'
      expect(html_response_document.css('h2').map(&:text)).to include(a_string_starting_with('Controller actions'))
      expect(html_response_document.css('a').pluck('href')).to include(a_string_including('UsersController%23'))
    end

    it 'offers clickable hubs on Impact pre-change picker' do
      get '/woods/impact'
      expect(response).to have_http_status(:ok)
      hub_links = html_response_document.css('table[aria-label="Impact hubs"] tbody a').pluck('href')
      expect(hub_links).to include(a_string_including('/woods/impact?depth=2&focus='))
    end

    it 'offers an Open code link on the Graph explorer and omits empty docks' do
      get '/woods/units/model/User/graph'
      open_code = html_response_document.at_css('a[data-graph-target="openCode"]')
      expect([open_code&.[]('href'), open_code&.text]).to eq(['/woods/units/model/User', 'Open code: User'])
      expect(html_response_document.at_css('.ws-dock')).to be_nil
    end

    it 'adds direct unit links, expandable details, and graph jumps on Landscape Structure rows' do
      get '/woods/landscape/components'
      expect(response).to have_http_status(:ok)
      row_hrefs = html_response_document.css('table[aria-label="Code structure groups"] tbody a').pluck('href')
      expect(row_hrefs).to include(a_string_including('/woods/graph?'))
    end
  end

  describe 'Trail chooser, walkthrough syntax highlighting, and History bridge' do
    include TrailIndex

    it 'includes job entries in the Trail chooser' do
      get '/woods/trail'
      expect(response).to have_http_status(:ok)
      expect(html_response_document.css('a').pluck('href'))
        .to include('/woods/trail?entry=NotifySubscribersJob%23perform')
    end

    it 'syntax-highlights Trail walkthrough source and links to the feature History timeline' do
      get '/woods/trail', params: { pin: %w[job:NotifySubscribersJob mailer:MailingListMailer], gen: 1 }
      expect(response).to have_http_status(:ok)
      doc = html_response_document
      expect(doc.css('[aria-labelledby=trail-walkthrough] pre.codeview .k').map(&:text)).to include('class')
      expect(doc.at_css('[aria-labelledby=trail-walkthrough] summary').text).to include('NotifySubscribersJob')
      history_link = doc.css('[aria-labelledby=trail-cochange] a.goto').first
      expect(history_link&.[]('href')).to include('/woods/history?')
    end
  end
end
