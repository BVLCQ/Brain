# frozen_string_literal: true

# Loaded first (`ruby -r`) by the throwaway process that checks a native extension (spec/11 §8 step 2): with no network,
# every way Ruby's socket library opens a connection, or sends a datagram, raises before anything leaves. Native code
# could still reach the system by other means (it is the owner's own, run in developer mode); this keeps an extension
# that calls home at load from doing it in a check, and makes that call fail the check.
require "socket"

module Brain
  module NativeExtensions
    module Offline
      Refused = Class.new(SocketError)

      module Connects
        def connect(*) = raise(Refused, "no network in a native extension's check")
        def connect_nonblock(*, **) = raise(Refused, "no network in a native extension's check")
        def send(*args)
          args.size >= 3 ? raise(Refused, "no network in a native extension's check") : super
        end
      end

      module Opens
        def new(*) = raise(Refused, "no network in a native extension's check")
        def open(*) = raise(Refused, "no network in a native extension's check")
      end

      module Helpers
        def tcp(*) = raise(Refused, "no network in a native extension's check")
        def udp_server_sockets(*) = raise(Refused, "no network in a native extension's check")
      end
    end
  end
end

[ Socket, Addrinfo ].each { it.prepend(Brain::NativeExtensions::Offline::Connects) }
UDPSocket.prepend(Brain::NativeExtensions::Offline::Connects)
[ TCPSocket, TCPServer, UDPSocket ].each { it.singleton_class.prepend(Brain::NativeExtensions::Offline::Opens) }
Socket.singleton_class.prepend(Brain::NativeExtensions::Offline::Helpers)
