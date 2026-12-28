# frozen_string_literal: true

require "active_support/time"

module Brain
  # The machine's own time zone (B-14): the TZ variable's, else the system's, else the clock's offset, else UTC. Current
  # reads it again for each request and job, and config/application.rb gives it to Solid Queue at boot, so the hours of
  # config/recurring.yml and the days the pages show are one zone's.
  module MachineZone
    extend self

    def zone
      ActiveSupport::TimeZone[name_from_env] || ActiveSupport::TimeZone[name_from_localtime] ||
        zone_from_offset || ActiveSupport::TimeZone["UTC"]
    end

    private
      def name_from_env
        ENV["TZ"].to_s.delete_prefix(":")
      end

      def name_from_localtime
        File.readlink("/etc/localtime")[%r{zoneinfo/(.+)\z}, 1].to_s
      rescue SystemCallError
        ""
      end

      # The first of Rails' zones with no offset is Casablanca, whose rules are its own: a clock at zero is UTC's.
      def zone_from_offset
        offset = Time.now.utc_offset
        ActiveSupport::TimeZone[offset] unless offset.zero?
      end
  end
end
