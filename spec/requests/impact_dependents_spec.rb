# frozen_string_literal: true

# The impact page's focus row counts typed dependents from the generation's
# graph; a hub note counts graph_analysis dependents per identifier. The two
# differ, so each says which it is.
RSpec.describe 'Impact dependents', type: :request do
  it 'labels the typed count and the identifier-level hub count apart' do
    get '/woods/impact', params: { focus: 'User', depth: 2 }
    section = html_response_document.at_css('#chg').ancestors('section').first
    row = section.at_css('table[aria-label="Focus units"] tbody tr')
    expect(row.at_css('td[data-h="recorded dependents"]').text.strip).to eq('6 typed units')
    note_body = row.at_css('td[data-h="notes"] details > div')
    expect(note_body.text.strip).to eq('key unit, 19 dependents by identifier, in a cycle')
    expect(section.at_css('thead abbr[title*="typed units"]').text).to eq('recorded dependents')
  end
end
