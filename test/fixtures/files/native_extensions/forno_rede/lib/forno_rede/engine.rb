# A native local extension that calls a host as it loads (test only).
require "socket"
TCPSocket.new("127.0.0.1", 9)
