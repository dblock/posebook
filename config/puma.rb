# frozen_string_literal: true

# Warm the application before Puma accepts connections, so a deployment only goes live once the first page is fast.
# Set WARMUP=false to skip it, or WARMUP_SECONDS to change the 20 second budget.
if ENV['RAILS_ENV'] == 'production' && ENV['WARMUP'] != 'false'
  require_relative 'environment'
  result = BootWarmup.call(budget: Float(ENV.fetch('WARMUP_SECONDS', BootWarmup::DEFAULT_BUDGET)))
  Rails.logger.info "Boot warm-up requested #{result.requested} pages, #{result.failed} failed, " \
                    "in #{result.seconds} seconds."
end

threads_count = Integer(ENV.fetch('RAILS_MAX_THREADS', 3))
threads threads_count, threads_count
port ENV.fetch('PORT', 3000)
plugin :tmp_restart
pidfile ENV['PIDFILE'] if ENV['PIDFILE']
