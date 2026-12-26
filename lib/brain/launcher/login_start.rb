# frozen_string_literal: true

require_relative "instance"
require_relative "service"

module Brain
  module Launcher
    # "Iniciar o Brain com o sistema" (spec/08 §2 step 5, P8-04f): whether the login service opens Brain when the owner logs
    # in. Off or on, the Brain that is running goes on. The choice is a file of the data folder (Instance#login_choice), which
    # script/install and the launcher read with no database, so neither turns on again what he turned off.
    #
    # The file and the system can disagree (one of the two refused, or Brain was killed in between). What the screen shows is
    # what the system will do, and asking again settles both.
    class LoginStart
      def initialize(instance, runner:)
        @instance = instance
        @service = Service.new(instance, runner:, up: -> { false })
      end

      # What the next login does, as the system says it, or the choice when the system does not say.
      def on?
        opens = @service.opens_at_login?
        opens.nil? ? choice != :off : opens
      end

      # Whether both the system and the file already say so.
      def settled?(on) = choice == (on ? :on : :off) && on? == on

      # He turned it off and the system opens Brain all the same.
      def refused_off? = choice == :off && on?

      # Whether there is a login service of this Brain's to change, and a service manager that answers.
      def changeable? = elsewhere.nil?

      # Why there is no switch here: the service is another folder's (:other), whose it is cannot be read (:unreadable), or
      # there is none (:none). nil when there is one.
      def elsewhere
        whose = @instance.login_service
        return whose unless whose == :ours

        :none if @service.manager.nil?
      end

      # true once the system took the change and it is written down; false when either refused, and then the file says what it
      # said. The service is never off while the file does not say so, so a cut in the middle leaves nothing that launchd
      # refuses to load for the icon.
      def change(on)
        return false unless changeable?

        on ? turn_on : turn_off
      rescue SystemCallError
        false
      end

      private
        def choice = @instance.login_choice

        def turn_off
          before = choice
          write(false)
          return true if @service.open_at_login(false)

          write(true) if before == :on
          false
        end

        def turn_on
          before = on?
          return false unless @service.open_at_login(true)

          write(true)
          true
        rescue SystemCallError
          @service.open_at_login(false) unless before
          false
        end

        # Whole or not at all, and the owner's alone, as everything the installer writes.
        def write(on)
          draft = @instance.login_start_path.sub_ext(".#{Process.pid}.partial")
          File.write(draft, on ? "on\n" : "off\n", perm: 0o600)
          File.rename(draft, @instance.login_start_path)
        ensure
          File.delete(draft) if draft && File.exist?(draft)
        end
    end
  end
end
