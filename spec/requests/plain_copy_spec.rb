# frozen_string_literal: true

# Rendered copy speaks plainly (Pillar 5, jargon scrub): no design or ticket
# codes (W-9, E-9, D-18, B-15, woods#759) and no raw report enums in the text a
# reader sees. A code may stay in an attribute such as title, where it is
# provenance for the curious, not copy.
RSpec.describe 'Plain rendered copy', type: :request do
  let(:pages) do
    %w[/woods /woods/units /woods/units/model/User /woods/units/model/User/schema /woods/units/model/User/lifecycle
       /woods/units/model/User/graph /woods/units/model/User/history /woods/units/controller/UsersController/passage
       /woods/units/job/ApplicationJob/history /woods/impact /woods/impact?focus=User /woods/landscape /woods/graph
       /woods/graph?centre=User&type=model /woods/erd /woods/history /woods/trail /woods/search?q=user
       /woods/guidelines]
  end
  let(:code) do
    /\b(?:[WEBD]-\d+|woods#\d+|retained_payloads|not_computed|snapshot_binding_unavailable|flow_index_unavailable)\b/
  end

  it 'keeps design codes and raw enums out of the text of every main page' do
    leaks = pages.each_with_object({}) do |path, found|
      get path
      document = response.parsed_body
      document.css('script, style, template').each(&:remove)
      hits = document.xpath('//body//text()').map(&:text).grep(code).map(&:strip)
      found[path] = hits if hits.any?
    end
    expect(leaks).to eq({})
  end
end
