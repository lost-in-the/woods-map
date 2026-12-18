# frozen_string_literal: true

RSpec.describe 'woods_map/trails/_response_branches', type: :view do
  before do
    assign(:repository, instance_double(WoodsMap::Repository, generation_number: 1))
    view.extend(WoodsMap::TrailOperationsHelper)
  end

  def response_text(operations: [], source: nil)
    render partial: 'woods_map/trails/response_branches',
           locals: { entry: 'UsersController#show', operations: operations, source: source, file: nil }
    Nokogiri::HTML.fragment(rendered).text.squish
  end

  it 'keeps each nested source link on its own operation row' do
    allow(view).to receive(:code_line_link) { |file, line| view.link_to("L#{line}", "/source/#{file}#L#{line}") }
    redirect = { type: 'response', render_method: 'redirect_to', status_code: 302, line: 15 }
    condition = { type: 'conditional', condition: 'ready?', line: 12, then_ops: [redirect] }
    response_text(operations: [{ type: 'conditional', condition: 'outer?', file: 'posts.rb', nested: [condition] }])

    rows = Nokogiri::HTML.fragment(rendered).at_css('.inline-links').inner_html.split(%r{<br\s*/?\s*>})
    condition_row = Nokogiri::HTML.fragment(rows.find { |row| row.include?('ready?') })
    redirect_row = Nokogiri::HTML.fragment(rows.find { |row| row.include?('redirect_to') })
    expect(condition_row.css('a').pluck('href')).to eq(['/source/posts.rb#L12'])
    expect(redirect_row.css('a').pluck('href')).to eq(['/source/posts.rb#L15'])
  end

  %i[nested then_ops else_ops].each do |key|
    it "keeps the missing-outcome notice when the only response in #{key} is unexpanded" do
      operations = [{ type: 'conditional', condition: 'ready?',
                      key => [{ type: 'response', render_method: 'render', status_code: 200, unexpanded: true }] }]
      text = response_text(operations: operations)
      expect(text).to include('Response outcome not established by this flow')
      expect(text).not_to include('render 200')
    end

    it "does not search below a hidden unexpanded wrapper in #{key}" do
      hidden = { type: 'conditional', condition: 'hidden?', unexpanded: true,
                 then_ops: [{ type: 'response', render_method: 'redirect_to', status_code: 302 }] }
      text = response_text(operations: [{ type: 'conditional', condition: 'ready?', key => [hidden] }])
      expect(text).to include('Response outcome not established by this flow')
      expect(text).not_to include('redirect_to 302')
    end
  end

  it 'still detects a visible response beside a hidden response' do
    operations = [{ type: 'conditional', condition: 'ready?', then_ops: [
      { type: 'response', render_method: 'render', status_code: 500, unexpanded: true },
      { type: 'response', render_method: 'render', status_code: 200 }
    ] }]
    text = response_text(operations: operations)
    expect(text).to include('then: render 200')
    expect(text).not_to include('render 500', 'Response outcome not established')
  end

  [nil, '', 'future_source'].each do |source|
    it "does not claim assembly for unrecognized provenance #{source.inspect}" do
      text = response_text(source: source)
      expect(text).to include('Flow provenance unknown')
      expect(text).not_to include('Assembled flow', 'Precomputed flow')
    end
  end

  { 'assembled' => 'Assembled flow', 'precomputed' => 'Precomputed flow' }.each do |source, label|
    it "keeps the explicit #{source} provenance label" do
      expect(response_text(source: source)).to include(label)
    end
  end
end
