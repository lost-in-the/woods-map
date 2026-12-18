# frozen_string_literal: true

RSpec.describe 'Response branch journey', type: :request do
  def visit(path, params = {})
    get path, params: params
    expect(response).to have_http_status(:ok)
    html_response_document
  end

  it 'keeps the retained condition and response alternatives from Request flow into Trail and Lifecycle' do
    page = visit('/woods/units/controller/UsersController/passage', action_name: 'show')
    trail = page.css('a').find { |link| link.text == 'Trace from here' }
    expect(trail).not_to be_nil
    pages = [page, visit(trail['href']),
             visit('/woods/units/controller/UsersController/lifecycle', action_name: 'show')]
    pages.each do |html|
      text = html.text.squish
      expect(text).to include('if @user.activated?', 'then: render 200', 'else: redirect_to 302')
      expect(text).to include('Precomputed flow', 'not proof that a branch ran')
      expect(html.css('a').pluck('href').join(' '))
        .to include('UsersController#L13', 'UsersController#L14', 'UsersController#L16')
    end
  end

  it 'does not turn the retained build-only flow into an outcome or model event' do
    page = visit('/woods/units/controller/MicropostsController/passage', action_name: 'create')
    trail = page.css('a').find { |link| link.text == 'Trace from here' }
    pages = [page, visit(trail['href']),
             visit('/woods/units/controller/MicropostsController/lifecycle', action_name: 'create')]
    pages.each do |html|
      text = html.text.squish
      expect(text).to include('Response outcome not established by this flow')
      expect(text).not_to include('save implies', 'Micropost@create', 'then: render', 'else: redirect_to')
    end
  end

  it 'labels fresh assembly separately from the retained response alternatives' do
    allow(WoodsMap::Repository).to receive(:open).and_wrap_original do |open, *args, &block|
      open.call(*args) do |repo|
        allow(repo).to receive(:flow).and_return(source: 'assembled', steps: [])
        block.call(repo)
      end
    end
    page = visit('/woods/units/controller/UsersController/passage', action_name: 'show')
    branches = page.at_css('section[aria-label="Response branches of UsersController#show"]')
    expect(branches.text).to include('Assembled flow', 'Response outcome not established')
    expect(branches.text).not_to include('Precomputed flow', '@user.activated?', 'redirect_to')
  end

  it 'keeps build-only flow free of inferred model events and jobs' do
    WoodsMap::Repository.open(FIXTURE_INDEX) do |repo|
      flow = WoodsMap::LifecycleBuilder.new(repo, 'MicropostsController#create')
      expect(flow.steps.map(&:type)).not_to include('model_event', 'job')
      expect(flow.sources.values).to eq(['precomputed'])
    end
  end
end
