# frozen_string_literal: true

RSpec.describe 'Units filter state', type: :request do
  it 'explains an unavailable type without hiding the all-types discovery results' do
    get '/woods/units', params: { type: 'unknown_type' }
    document = html_response_document
    expect(response).to have_http_status(:ok)
    expect(document.css('.banner').text).to include('Requested type unavailable', 'unknown_type',
                                                    'Showing all indexed types')
    expect(document.at_css('table[aria-label="Indexed units"]').text).to include('User')
  end

  it 'does not show an unavailable warning for a valid published type' do
    get '/woods/units', params: { type: 'model' }
    expect(response).to have_http_status(:ok)
    expect(html_response_document.at_css('h1').text).to eq('Model units')
    expect(html_response_document.text).not_to include('Requested type unavailable')
  end
end
