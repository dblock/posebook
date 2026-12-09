# frozen_string_literal: true

require 'rack/mock_request'

# Renders the main public pages once, in the web process, before it accepts traffic, so the first visitor does not
# pay for code, template, connection and JIT warm-up. Requests are anonymous, read-only, and bounded in time; a
# failing page never prevents startup.
class BootWarmup
  STATIC_PATHS = %w[/ /session/new /venues /programs /about /terms /privacy].freeze
  DEFAULT_BUDGET = 20

  Result = Struct.new(:requested, :failed, :seconds)

  def self.call(...) = new(...).call

  def initialize(budget: DEFAULT_BUDGET, host: nil)
    @budget = budget
    @host = host || Array(Rails.configuration.hosts).grep(String).first || 'localhost'
  end

  def call
    started = now
    @deadline = started + @budget
    paths = STATIC_PATHS + data_paths
    failed = 0
    requested = 0
    paths.each do |path|
      break if expired?

      requested += 1
      failed += 1 unless warm(path)
    end
    Result.new(requested, failed, (now - started).round(1))
  end

  private

  def data_paths
    venue = Venue.viewable_by(nil).order_by(_id: :asc).first
    program = Program.viewable_by(nil).order_by(_id: :asc).first
    [venue && venue_paths(venue), program && program_paths(program)].flatten.compact
  rescue StandardError => e
    Rails.logger.warn("Boot warm-up could not find public records: #{e.class}.")
    []
  end

  def venue_paths(venue)
    base = "/venues/#{venue.to_param}"
    [base, "#{base}/programs", "#{base}/photos", photo_path(base, venue)]
  end

  def program_paths(program)
    base = "/programs/#{program.to_param}"
    [base, "#{base}/calendar", photo_path(base, program)]
  end

  def photo_path(base, owner) = owner.primary_photo_id && "#{base}/photos/#{owner.primary_photo_id}?thumbnail=1"

  def warm(path)
    status = request(path)
    Rails.logger.warn("Boot warm-up got #{status} for #{path.split('?').first}.") unless status < 500
    status < 500
  rescue StandardError => e
    Rails.logger.warn("Boot warm-up failed for #{path.split('?').first}: #{e.class}.")
    false
  end

  def request(path)
    env = { 'HTTP_HOST' => @host, 'HTTPS' => 'on', 'HTTP_USER_AGENT' => 'Boot Warm-up' }
    response = nil
    monitoring = defined?(NewRelic::Agent) ? NewRelic::Agent : nil
    run = -> { response = Rack::MockRequest.new(Rails.application).get(path, env) }
    monitoring ? monitoring.disable_all_tracing(&run) : run.call
    response.status
  end

  def expired? = now > @deadline

  def now = Process.clock_gettime(Process::CLOCK_MONOTONIC)
end
