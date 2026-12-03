# frozen_string_literal: true

require 'rails_helper'
require 'open3'

RSpec.describe 'Posebook agent plugin', :aggregate_failures do # rubocop:disable RSpec/DescribeClass -- Plugin files, not a class.
  def self.plugin_path(path = '')
    Rails.root.join('plugins/posebook', path)
  end

  plugin_path.glob('queries/*.graphql').each do |path|
    it "validates queries/#{path.basename} against the schema" do
      expect(PosebookSchema.validate(path.read).map(&:message)).to eq([])
    end
  end

  plugin_path.glob('skills/*/SKILL.md').each do |path|
    it "names #{path.dirname.basename} after its directory and refers only to plugin files that exist" do
      text = path.read
      expect(text[/\A---\nname: (\S+)\ndescription: \S/, 1]).to eq(path.dirname.basename.to_s)
      expect(text.scan(%r{<plugin>/([\w./-]+)}).flatten.map { it.delete_suffix('.') }.reject { plugin_path(it).exist? })
        .to eq([])
    end
  end

  def plugin_path(...)
    self.class.plugin_path(...)
  end

  it 'lists the plugin in the repository marketplace' do
    marketplace = JSON.parse(plugin_path('../../.claude-plugin/marketplace.json').read)
    expect(marketplace['plugins'].map { it.values_at('name', 'source') }).to eq([%w[posebook ./plugins/posebook]])
    expect(JSON.parse(plugin_path('.claude-plugin/plugin.json').read)['name']).to eq('posebook')
  end

  describe 'scripts/posebook-graphql', :database do
    let(:coordinator) { create_user }
    let(:participant) { create_user(name: 'Avery Model') }
    let(:program) { create_program(name: 'Figure Drawing', time_zone: 'America/New_York') }
    let(:token) { track_record(ApiToken.create!(user: coordinator, name: 'Agent')) }
    let(:server) { Capybara::Server.new(Rails.application).boot }

    before do
      grant_coordinator_access(program, coordinator)
      grant_participant_access(program, participant)
    end

    def graphql(*, stdin: '', **env)
      env = { 'POSEBOOK_URL' => "#{server.base_url}/", 'POSEBOOK_TOKEN' => token.secret,
              'POSEBOOK_TOKEN_FILE' => Rails.root.join('tmp/missing-posebook-token').to_s }.merge(env)
      Open3.capture3(env, plugin_path('scripts/posebook-graphql').to_s, *, stdin_data: stdin)
    end

    it 'tells who is posing from the schedule query' do
      ends_at = Time.utc(2026, 12, 5, 2)
      track_booking(Booking.create!(program:, user: participant, date: Date.new(2026, 12, 4),
                                    time_zone: program.time_zone, starts_at: ends_at - 3.hours, ends_at:))
      out, err, status = graphql(plugin_path('queries/schedule.graphql').to_s,
                                 { endsAfter: '2026-12-03T00:00:00Z', endsBefore: '2026-12-06T00:00:00Z' }.to_json)
      expect([err, status.exitstatus]).to eq(['', 0])
      program_node = JSON.parse(out).dig('data', 'programs', 'nodes').sole
      expect(program_node).to include('name' => 'Figure Drawing', 'timeZone' => 'America/New_York')
      expect(program_node.dig('bookings', 'nodes').map { [it['date'], it.dig('user', 'name')] })
        .to eq([['2026-12-04', 'Avery Model']])
    end

    it 'reads the token from a file and the query from standard input' do
      file = Rails.root.join("tmp/posebook-token-#{SecureRandom.hex(4)}")
      file.write("#{token.secret}\n")
      out, err, status = graphql('-', stdin: '{ viewer { name } }', 'POSEBOOK_TOKEN' => '',
                                      'POSEBOOK_TOKEN_FILE' => file.to_s)
      expect([JSON.parse(out).dig('data', 'viewer', 'name'), err, status.exitstatus]).to eq([coordinator.name, '', 0])
    ensure
      file&.delete
    end

    it 'exits with the errors and never prints the token' do
      results = [graphql('-', 'POSEBOOK_TOKEN' => ''), graphql('-', 'POSEBOOK_TOKEN' => 'posebook_wrong'),
                 graphql('-', stdin: '{ viewer { secret } }'), graphql('-', 'not json')]
      expect(results.map { |_, err, status| [err.lines.last.to_s.strip, status.exitstatus] }).to match(
        [[a_string_starting_with('No Posebook API token'), 2], ['A valid API token is required.', 1],
         ["Field 'secret' doesn't exist on type 'User' (query.viewer.secret)", 1],
         ['VARIABLES_JSON must be a JSON object, such as \'{"program": "figure-drawing"}\'.', 2]]
      )
      expect(results.flatten.grep(String).join).not_to include(token.secret)
    end
  end
end
