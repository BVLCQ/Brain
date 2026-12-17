require "socket"

# Whether a loopback port is taken (P5-01: the memory server's port). It opens no connection: it binds a socket of its
# own to the port and lets it go, on 127.0.0.1 and on ::1, without SO_REUSEADDR, so a program listening there on any
# address (127.0.0.1, 0.0.0.0, ::1, ::) makes the bind fail and the port reads as taken. TCPServer would set
# SO_REUSEADDR, and on macOS a port the owner listens on would then read as free.
#
# It lives in the gateway because every raw socket the app makes does (test/static/outbound_only_test.rb).
module Outbound::Loopback
  ADDRESSES = { "127.0.0.1" => Socket::AF_INET, "::1" => Socket::AF_INET6 }.freeze

  extend self

  def port_free?(port)
    ADDRESSES.all? { |host, family| bindable?(host, family, port) }
  end

  private
    def bindable?(host, family, port)
      socket = Socket.new(family, Socket::SOCK_STREAM, 0)
      socket.bind(Socket.sockaddr_in(port, host))
      true
    rescue Errno::EADDRINUSE, Errno::EACCES
      false
    rescue Errno::EADDRNOTAVAIL, Errno::EAFNOSUPPORT, Errno::EPROTONOSUPPORT
      # A machine with no IPv6 loopback: nothing can listen there either.
      family == Socket::AF_INET6
    ensure
      socket&.close
    end
end
