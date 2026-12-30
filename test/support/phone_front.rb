require "openssl"
require "socket"

# What stands between a phone's browser and the phone's listener: it ends TLS for one name, with a certificate of its own, and passes the
# bytes on, as the way's proxy does. It leads nowhere while the computer "sleeps" (`silent`: it takes the call and says nothing) or is off,
# and loses Brain's answers when asked (`mute`): the request gets there, and the phone never hears. `nobody` is the proxy with no Brain behind
# it. A page of Brain's may come in drops (`slow`, the seconds of each 2 KB), or stop in the middle and never end (`stuck`).
class PhoneFront
  attr_reader :port
  attr_accessor :silent, :mute, :nobody, :slow, :stuck

  def initialize(name, port: 0)
    @server = TCPServer.new("127.0.0.1", port)
    @port = @server.addr[1]
    @context = context_for(name)
    @open = Queue.new
    Thread.new { loop { @server.accept.then { |socket| Thread.new { serve(socket) } } } }
  end

  def lead_to(door)
    @door = nil
    drop
    @door, @silent, @mute, @nobody, @slow, @stuck = door
  end

  # Every connection ends, the live one among them.
  def drop
    @open.pop.close until @open.empty?
  end

  private
    def serve(socket)
      @open << socket
      return sleep(120) if silent
      return unless @door

      phone = OpenSSL::SSL::SSLSocket.new(socket, @context).tap { it.sync_close = true }
      phone.accept
      brain = TCPSocket.new("127.0.0.1", @door)
      @open << brain
      [ [ phone, brain ], [ brain, phone ] ].map { |from, to| Thread.new { pass(from, to, from_brain: from == brain) } }.each(&:join)
    rescue IOError, SystemCallError, OpenSSL::SSL::SSLError
      nil
    ensure
      [ phone, brain, socket ].compact.each { it.close unless it.closed? }
    end

    def pass(from, to, from_brain:)
      page = false
      loop do
        bytes = from.readpartial(16_384)
        page = bytes.match?(/^content-type: text\/html/i) if from_brain && bytes.start_with?("HTTP/1.1 ")

        if !from_brain && nobody then return from.write("HTTP/1.1 502 Bad Gateway\r\nContent-Length: 0\r\nConnection: close\r\n\r\n")
        elsif page && stuck then to.write(bytes.byteslice(0, bytes.bytesize / 2)) && sleep(120)
        elsif page && slow then bytes.scan(/.{1,2048}/mn) { to.write(it) && sleep(slow) }
        elsif !(from_brain && mute) then to.write(bytes)
        end
      end
    rescue IOError, SystemCallError, OpenSSL::SSL::SSLError
      nil
    ensure
      [ from, to ].each { it.close unless it.closed? }
    end

    def context_for(name)
      key = OpenSSL::PKey::EC.generate("prime256v1")
      certificate = OpenSSL::X509::Certificate.new.tap do |it|
        it.version, it.serial, it.public_key = 2, 1, key
        it.subject = it.issuer = OpenSSL::X509::Name.new([ [ "CN", name ] ])
        it.not_before, it.not_after = Time.now - 86_400, Time.now + 86_400
        it.add_extension OpenSSL::X509::ExtensionFactory.new.create_extension("subjectAltName", "DNS:#{name}")
        it.sign(key, "SHA256")
      end
      OpenSSL::SSL::SSLContext.new.tap { it.cert, it.key = certificate, key }
    end
end
