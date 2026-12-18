# frozen_string_literal: true

RSpec.describe 'Impact table controls', type: :request do
  it 'keeps the explanation inline and the bulk control after the affected table' do
    get '/woods/impact', params: { focus: 'User', depth: 2 }
    doc = response.parsed_body
    section = doc.at_css('section[aria-labelledby="aff"]')
    expect(section.at_css('header button')).to be_nil
    expect(section.at_css('header + p').text).to include('Open a row to see how it was reached')
    expect(section.at_css('.tblwrap + p button[data-action="rows#expandAll"]')['aria-describedby']).to eq('aff')
  end

  it 'keeps focus notes available in a closed disclosure' do
    get '/woods/impact', params: { focus: 'User', depth: 2 }
    notes = response.parsed_body.at_css('table[aria-label="Focus units"] td[data-h="notes"] details')
    expect(notes['open']).to be_nil
    expect(notes.at_css('summary').text).to match(/\d+ notes?/)
    expect(notes.at_css('div').text).not_to be_empty
  end
end
