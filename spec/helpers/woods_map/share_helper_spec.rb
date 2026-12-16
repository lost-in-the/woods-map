# frozen_string_literal: true

RSpec.describe WoodsMap::ShareHelper, type: :helper do
  def set_request(path, query = '', controller_name: 'units', action_name: 'show')
    req = ActionDispatch::TestRequest.create(
      'HTTP_HOST' => 'map.example',
      'PATH_INFO' => path,
      'QUERY_STRING' => query
    )
    controller.request = req
    allow(helper).to receive_messages(request: req, controller_name: controller_name, action_name: action_name)
  end

  let(:repository) do
    instance_double(
      WoodsMap::Repository,
      generation_number: 4,
      generation_facts: { 'generation' => 4, 'git_sha' => 'abcdef1234567890' }
    )
  end

  before do
    allow(helper).to receive(:current_repository).and_return(repository)
  end

  describe '#share_focus_url' do
    it 'keeps admitted view parameters and strips token, return, and arbitrary private parameters' do
      set_request(
        '/woods/units/controller/UsersController/passage',
        'token=secret&action_name=edit&return_to=%2Fprivate&back=%2Fprev&private_note=draft&event=update',
        controller_name: 'units', action_name: 'passage'
      )

      expect(helper.share_focus_url)
        .to eq('http://map.example/woods/units/controller/UsersController/passage?action_name=edit&event=update')
    end

    it 'preserves Impact range pagination parameters cpage and apage while stripping private params' do
      set_request(
        '/woods/impact',
        'from=gen%3A1&to=now&lens=changed&cpage=2&apage=3&return_to=%2Fsecret',
        controller_name: 'impact', action_name: 'show'
      )

      expect(helper.share_focus_url)
        .to eq('http://map.example/woods/impact?apage=3&cpage=2&from=gen%3A1&lens=changed&to=now')
    end

    it 'drops the query string completely when only private or unrecognized parameters are present' do
      set_request('/woods/units/model/User', 'token=secret&return_to=%2Fadmin&utm_source=chat')

      expect(helper.share_focus_url).to eq('http://map.example/woods/units/model/User')
    end
  end

  describe '#share_preview' do
    it 'summarizes exact shared scope, pinned snapshot, reapplication semantics, and exclusions' do
      set_request('/woods/units/model/User/lifecycle', 'event=update&return_to=%2Fback&note=local',
                  controller_name: 'units', action_name: 'lifecycle')
      preview = helper.share_preview

      expect(preview.slice(:url, :scope, :snapshot, :stripped_count)).to eq(
        url: 'http://map.example/woods/units/model/User/lifecycle?event=update',
        scope: 'event=update', snapshot: 'gen 4 · abcdef1', stripped_count: 2
      )
      expect(preview[:snapshot_note]).to include('Reapplied on opening', 'current snapshot')
      expect(preview[:snapshot_note]).not_to include('freezes')
      expect(preview[:excluded]).to include('Private local notes', 'browser Back state', 'auth tokens',
                                            'return parameters')
    end

    it 'explains retained-vs-current semantics only on Trail when the URL requests a generation' do
      set_request('/woods/trail', 'entry=UsersController%23show&gen=4&hops=2',
                  controller_name: 'trails', action_name: 'show')

      preview = helper.share_preview

      expect(preview[:scope]).to include('entry=UsersController#show', 'gen=4', 'hops=2')
      expect(preview[:snapshot_note]).to include('requests gen 4 when retained', 'current snapshot')
      expect(preview[:stripped_count]).to eq(0)
    end

    it 'reports fallback to the current snapshot on Trail when a requested generation is not retained' do
      set_request('/woods/trail', 'entry=UsersController%23show&gen=2',
                  controller_name: 'trails', action_name: 'show')

      preview = helper.share_preview(unretained_generation: 2)

      expect(preview[:snapshot_note]).to include('gen 2 is not retained', 'current gen 4')
    end

    it 'explains that gen on unit History filters commits rather than switching snapshots' do
      set_request('/woods/units/model/User/history', 'gen=2',
                  controller_name: 'units', action_name: 'history')

      preview = helper.share_preview

      expect(preview[:url]).to eq('http://map.example/woods/units/model/User/history?gen=2')
      expect(preview[:snapshot_note]).to include('filters commits', 'does not switch snapshots')
      expect(preview[:snapshot_note]).not_to include('when retained')
    end

    it 'strips ignored gen on ordinary unit Schema and never claims it selects a retained snapshot' do
      set_request('/woods/units/model/User/schema', 'gen=2',
                  controller_name: 'units', action_name: 'schema')

      preview = helper.share_preview

      expect(preview[:url]).to eq('http://map.example/woods/units/model/User/schema')
      expect(preview[:stripped_count]).to eq(1)
      expect(preview[:snapshot_note]).to include('current snapshot')
      expect(preview[:snapshot_note]).not_to include('when retained')
    end

    it 'states when no query parameters are carried' do
      set_request('/woods/units/model/User')

      preview = helper.share_preview

      expect(preview[:scope]).to eq('This page only (no query filters)')
      expect(preview[:stripped_count]).to eq(0)
    end
  end

  describe '#pr_comment' do
    it 'uses the sanitized share_focus_url so private parameters never leak into PR comments' do
      set_request('/woods/units/model/User/schema', 'return_to=%2Fsecret&token=tok',
                  controller_name: 'units', action_name: 'schema')

      comment = helper.pr_comment("erDiagram\n  users", name: 'User schema', url: '/woods/units/model/User/schema.mmd')

      expect(comment.body).to include('](http://map.example/woods/units/model/User/schema)')
      expect(comment.body).not_to include('return_to', 'secret', 'token')
    end
  end
end
