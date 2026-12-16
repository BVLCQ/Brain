# frozen_string_literal: true

require "fileutils"
require "securerandom"

module Brain
  module Launcher
    # Hands the browser the one-time code that opens the owner's session (spec/01 §8), and keeps it out of everyone
    # else's sight (spec/08 §2 and §3):
    #
    # - the code is minted into `<data>/launch-code`, the owner's alone (0600), the file the app's LaunchCode redeems;
    # - it is never printed or logged, and never put on a command line where the platform allows it. On macOS the session
    #   link reaches the browser inside a script read from osascript's stdin; under WSL2 through a page in the data
    #   folder, 0600, that sends the browser on to the link, so the opener's command line carries only that page's path.
    #   On Linux it goes on xdg-open's command line (Opener#show_on_linux says why);
    # - a code no browser redeemed is deleted, with its page, once the wait is over (`reap_later`).
    class Handoff
      PAGE_PREFIX = "launch-"

      def initialize(instance)
        @instance = instance
      end

      def mint
        SecureRandom.alphanumeric(43).tap { |code| write_owner_only(@instance.launch_code_path, code) }
      end

      # `to: :update` lands on Atualização, after the session is made (the only page the link may name).
      def link(code, to: nil) = "#{@instance.base_url}/session/new?code=#{code}#{"&to=#{to}" if to}"

      # A page that sends the browser on to the session link, for the openers that take a path on their command line.
      def page(code, to: nil)
        @instance.data_dir.join("#{PAGE_PREFIX}#{SecureRandom.hex(8)}.html").tap do |path|
          write_owner_only(path, <<~HTML)
            <!DOCTYPE html>
            <meta charset="utf-8">
            <meta name="referrer" content="no-referrer">
            <meta http-equiv="refresh" content="0;url=#{link(code, to:)}">
            <title>#{Instance::NAME}</title>
          HTML
        end
      end

      # Deletes the code when it is still this one, and then the page, so a page that is gone means the code is settled.
      # The code is read first and only moved aside when it is this one, so a newer launch's code is not touched at all;
      # the moved file is read again, because a newer launch may have replaced the code in between, and a code that is
      # not this one goes back by a link (which fails when an even newer one has taken the place) before the page goes.
      def void(code, page: nil)
        settle(code)
      ensure
        FileUtils.rm_f(page) if page
      end

      def redeemed?(code)
        !@instance.launch_code_path.file? || @instance.launch_code_path.read != code
      rescue SystemCallError
        true
      end

      # Waits in the background for the browser to redeem the code, then voids what is left, so the launcher returns at
      # once and nothing redeemable outlives `wait` seconds.
      def reap_later(code, page: nil, wait:)
        pid = fork do
          Process.setsid
          $stdin.reopen(File::NULL)
          $stdout.reopen(File::NULL, "w")
          $stderr.reopen(File::NULL, "w")
          deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + wait
          sleep 0.5 until redeemed?(code) || Process.clock_gettime(Process::CLOCK_MONOTONIC) >= deadline
          # The browser has read the page by the time it redeemed the code; a beat more lets it follow the redirect.
          sleep 1 if page && redeemed?(code)
          void(code, page:)
          exit!(0)
        end
        Process.detach(pid)
      end

      private
        def settle(code)
          path = @instance.launch_code_path
          # A newer launch minting between this read and the rename sits aside for the microseconds until the link
          # puts it back; closing that would take a lock, and the page still goes only after the code is settled.
          return unless path.read == code
          aside = path.sub_ext(".#{SecureRandom.hex(8)}.void")
          begin
            File.rename(path, aside)
            File.link(aside, path) unless aside.read == code
          ensure
            FileUtils.rm_f(aside) if aside
          end
        rescue SystemCallError
          nil
        end

        def write_owner_only(path, content)
          draft = path.sub_ext(".#{SecureRandom.hex(8)}.partial")
          File.open(draft, File::WRONLY | File::CREAT | File::EXCL, 0o600) { it.write(content) }
          File.rename(draft, path)
        end
    end
  end
end
