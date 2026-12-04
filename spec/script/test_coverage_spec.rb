# frozen_string_literal: true

require 'fileutils'
require 'json'
require 'open3'
require 'tmpdir'
require 'yaml'

# rubocop:disable-next RSpec/DescribeClass -- Workflow shell behavior has no Ruby class.
RSpec.describe 'CI coverage collection', :aggregate_failures do
  let(:script) do
    workflow = YAML.safe_load_file('.github/workflows/test.yml')
    workflow.dig('jobs', 'test', 'steps').find { |step| step['name'] == 'Combine Coverage Reports' }.fetch('run')
  end

  def with_reports
    Dir.mktmpdir('posebook-ci-coverage') do |temporary|
      directory = File.realpath(temporary)
      FileUtils.cp('.simplecov', directory)
      FileUtils.mkdir_p("#{directory}/app")
      File.write("#{directory}/app/example.rb", "true\nfalse\n")
      yield directory
    end
  end

  def write_report(directory, worker, lines, command = 'RSpec')
    path = "#{directory}/tmp/test-coverage/posebook-coverage-1-#{worker}"
    FileUtils.mkdir_p(path)
    data = { command => { 'coverage' => { "#{directory}/app/example.rb" => { 'lines' => lines } },
                          'timestamp' => Time.now.to_i } }
    File.write("#{path}/.resultset.json", JSON.generate(data))
  end

  def collect(directory)
    env = { 'BUNDLE_GEMFILE' => File.expand_path('Gemfile') }
    Open3.capture3(env, 'bash', '-e', '-o', 'pipefail', '-c', script, chdir: directory)
  end

  it 'combines the reports of every worker that ran specs' do
    with_reports do |directory|
      write_report(directory, 1, [1, 0], 'RSpec 1')
      write_report(directory, 3, [0, 1], 'RSpec 2')
      _output, error, status = collect(directory)
      expect(status).to be_success, error
      data = JSON.parse(File.read("#{directory}/coverage/.resultset.json"))
      expect(data.values.first.fetch('coverage').values.first.fetch('lines')).to eq([1, 1])
      expect(File).to exist("#{directory}/coverage/lcov.info")
    end
  end

  it 'fails rather than uploading empty coverage when no worker uploaded a report' do
    with_reports do |directory|
      _output, _error, status = collect(directory)
      expect(status).not_to be_success
    end
  end
end
