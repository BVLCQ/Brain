# frozen_string_literal: true

require "socket"
require_relative "constants"

module Brain
  # The phone's port (ADR-0035 item 2): a second listener of the same Puma, on 127.0.0.1 alone. A request is a phone's when that
  # listener accepted it, asked of the socket itself: no header decides, since the client writes every one of them.
  #
  # The number is the first of CANDIDATES nobody has; with none, Brain starts without the port, and Saúde says so. They stand apart
  # from the ports the installer gives the Brains of one computer, and from the memory's. config/puma.rb brings this in as a plugin, and
  # not as one more `port` line: `rails server` passes PORT as the user's own, which makes Puma drop every bind the file names.
  module PhonePort
    HOST = "127.0.0.1"
    CANDIDATES = 10
    # The largest body the listener takes, in bytes. Puma refuses a longer one with 413 before it is read, so nothing is kept of it.
    BODY_LIMIT = 64 * 1024
    # The most connections the listener holds open at a time, slow, idle and live ones together: far under the 256 files launchd gives
    # a process, so what comes by the phone's side never leaves the computer's without one (item 13).
    CONNECTIONS = 32
    # How long, in seconds, a stop waits for the address to go. The queue ends in five after it, and the shortest wait for the whole stop is
    # twenty (Brain::Launcher::Service#stop_recorded, script/install); launchd is told twenty-five, and systemd waits ninety.
    REST = 10

    class << self
      # The port Puma listens on for the phone, or nil.
      attr_accessor :number

      # Those it listens on for the computer.
      attr_writer :computer
      def computer = @computer || []

      # An installed Brain has the port; a demo and the preview never do, and a checkout only with a number of its own.
      def wanted?(env = ENV)
        return false if env["BRAIN_DEMO"] == "1" || env["BRAIN_PREVIEW"] == "1"

        !env["BRAIN_PHONE_PORT"].to_s.empty? || (env["RAILS_ENV"] == "production" && !env["BRAIN_DATA_DIR"].to_s.empty?)
      end

      # The first number to try, or nil when the one it was told is no port.
      def first(env = ENV)
        said = env["BRAIN_PHONE_PORT"].to_s
        said.empty? ? Constants::PHONE_PORT : Integer(said, 10, exception: false)&.then { it if it.between?(1, 65_535) }
      end

      def candidates(first) = (first..[ first + CANDIDATES - 1, 65_535 ].min)

      # Whether the phone's listener accepted this request. A request no server accepted (a test's, a command another command
      # dispatches) has no socket, and is the computer's. A socket that can no longer say is refused as a phone's.
      def accepted?(env)
        return false unless number && (socket = env["puma.socket"])

        socket.to_io.local_address.ip_port == number
      rescue IOError, SystemCallError
        true
      end

      # A listening socket on the first free candidate, or nil. A listener on every address (0.0.0.0) does not stop a bind to this
      # one, so each candidate is called first: what answers has it.
      def listen(first:, besides: [])
        candidates(first).each do |port|
          next if besides.include?(port) || answers?(port)

          return TCPServer.new(HOST, port).tap { it.listen(1024) }
        rescue SystemCallError
          next
        end
        nil
      end

      private
        def answers?(port)
          Socket.tcp(HOST, port, connect_timeout: 1) { true }
        rescue SystemCallError
          false
        end
    end

    # Runs as Puma's launcher starts, before it opens its listeners, and adds this one to them, already open: between the look for a
    # free number and Puma's use of it, nobody takes it. `rails server` has loaded the whole app by then, so what needs the number waits
    # for `after_booted`. A restart in place inherits the socket it had.
    #
    # Puma lets its listeners go as it begins to stop, before it says that it stopped. `@held` is the same socket once more, which keeps the
    # port Brain's until the process ends: nobody has it while the address still leads there. A phone that comes meanwhile waits, and is
    # told no as the process ends.
    class Plugin
      def initialize(_loader = nil) = nil

      def config(_dsl) = nil

      def start(launcher)
        launcher.events.after_booted { settle }
        # Puma answers nobody any more. It is asked before the queue's plugin ends its processes.
        launcher.events.after_stopped { rest(launcher.log_writer) }
        first = PhonePort.first or return launcher.log_writer.log("* The phone has no port: the number it was given is none")
        taken = launcher.options[:binds].map { URI.parse(it).port }
        PhonePort.computer = taken
        inherited = launcher.binder.inherited_fds

        if (port = PhonePort.candidates(first).find { !taken.include?(it) && inherited.key?(url(it)) })
          listener = inherited[url(port)].then { it.is_a?(Integer) ? TCPServer.for_fd(it) : it }
        else
          listener = PhonePort.listen(first:, besides: taken) or return launcher.log_writer.log("* No port is free for the phone, from #{first} on")
          port = listener.local_address.ip_port
        end
        @held = listener.dup
        inherited[url(port)] = listener.extend(FewConnections)
        launcher.options[:binds] += [ url(port) ]
        PhonePort.number = port
        Puma::Server.prepend(SmallBodies)
      end

      private
        def url(port) = "tcp://#{HOST}:#{port}"

        # On a thread of its own, since the extension asks another program. Until it is done the door answers nothing to an address
        # that is not this port's.
        def settle
          return unless defined?(::Rails) && ::Rails.application&.initialized?

          in_the_app { ::Phone::Way.settle }
        end

        def rest(log)
          return unless defined?(::Rails) && ::Rails.application&.initialized?

          in_the_app { ::Phone::Way.rest }.join(REST) or log.log("* The phone's address may still be on: its extension did not answer in #{REST} seconds")
        end

        def in_the_app(&asked) = Thread.new { ::Rails.application.reloader.wrap { ::Rails.error.handle(&asked) } }
    end

    # With all its connections open, the listener takes no other: the rest wait in the system's own queue, where they cost Brain no
    # file, until one closes (Puma drops one that says nothing for thirty seconds). So a page that asks for many things at once is slower
    # and whole. Puma asks for every listener from one thread, and reads `WaitReadable` as nobody there; the short sleep keeps that
    # thread from spinning, and is the most the computer's port waits for it.
    module FewConnections
      def accept_nonblock(...)
        @held = (@held || []).reject(&:closed?)
        if @held.size >= CONNECTIONS
          sleep 0.01
          raise IO::EAGAINWaitReadable, "the phone's side has all its connections"
        end
        super.tap { @held << it }
      end
    end

    # What the phone's listener takes from someone it does not know yet (ADR-0035 item 13).
    module SmallBodies
      private
        def new_client(io, listener)
          super.tap { it.http_content_length_limit = BODY_LIMIT if listener.to_io.local_address.ip_port == PhonePort.number }
        end
    end
  end
end
