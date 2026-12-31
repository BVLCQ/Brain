# frozen_string_literal: true

require_relative "../launcher/service_files"
require_relative "service_files"

module Brain
  module Updater
    # What an update does to the files that start Brain (spec/08 §5): the version it brings is asked for its own text of each, through its
    # `bin/service-files`, and what is on the machine is judged by what the version that runs writes. This updater is the version that
    # leaves, so it never knows what the new one changes.
    #
    # Answers what ServiceFiles#prepare takes: `changed`, the files to replace, each with its place and both texts; and `left`, those that
    # stay, each with why, in the words of ServiceFiles. `starts` is the file that counts here, the service manager's where it has one.
    module ServicePlan
      module_function

      # `ask` runs the new release's program with the words given, and answers a Launcher::Runner::Result.
      def for(instance:, environment:, ask:)
        places = places(instance)
        plan = { "starts" => places.keys.first, "changed" => {}, "left" => {} }
        mine = Launcher::ServiceFiles.of(instance, environment) or return plan.merge("left" => places.transform_values { "unread" })

        places.each do |role, path|
          text = answer(instance, role, ask.call(role, *mine.words))
          live = ServiceFiles.read(path)
          if text.nil? then plan["left"][role] = "unsaid"
          elsif live == text then next
          elsif live.nil? || !mine.wrote?(role, live) then plan["left"][role] = "other" if text != mine.text(role)
          elsif ServiceFiles.closed?(path) then plan["left"][role] = "closed"
          else plan["changed"][role] = { "path" => path.to_s, "old" => live, "new" => text }
          end
        end
        plan
      end

      # Only a file that is there and is this Brain's: another folder's service is never touched, and none is made where there was none.
      def places(instance)
        { "service" => (instance.service_file if instance.login_service == :ours), "environment" => (instance.service_env_path if File.exist?(instance.service_env_path)) }.compact
      end

      # Its text, when this Brain, which may have to stop that version and come back, can still tell from it whose the service is.
      def answer(instance, role, result)
        text = result.out.b
        return unless result.ok? && text.bytesize.between?(1, ServiceFiles::LIMIT)

        named = role == "service" ? instance.names_data_dir?(text) : text[/^BRAIN_DATA_DIR=(.+)$/n, 1]&.then { instance.same_data_dir?(it) }
        text if named
      end
    end
  end
end
