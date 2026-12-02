# frozen_string_literal: true

module Admin
  module EventsHelper
    # Backtrace frames with installation paths shortened, each paired with whether it is application code.
    def stack_frames(backtrace)
      root = "#{Rails.root}#{File::SEPARATOR}"
      vendor = "#{Rails.root.join('vendor')}#{File::SEPARATOR}"
      backtrace.map do |frame|
        app = frame.start_with?(root) && !frame.start_with?(vendor)
        [stack_frame_prefixes.reduce(frame) { |shortened, prefix| shortened.delete_prefix(prefix) }, app]
      end
    end

    private

    def stack_frame_prefixes
      @stack_frame_prefixes ||= [
        "#{Rails.root}#{File::SEPARATOR}", *Gem.path.flat_map { |path| ["#{path}/gems/", "#{path}/bundler/gems/"] },
        "#{RbConfig::CONFIG['rubylibdir']}/"
      ]
    end
  end
end
