# What an answer may cost before and around its body, for a call whose caller set a `limit` or a `deadline`: Net::HTTP counts no byte of the
# lines it reads (the status, the headers, the size of each piece and what follows the last one), so a host could send them with no end,
# and none of it is the body `limit` counts. A connection extended with this reads at most MAX_LINES of them between two pieces of a body.
module Outbound::Bounded
  MAX_LINES = 64.kilobytes

  # Over Net::BufferedIO, through which every byte of an answer is read: lines by `readuntil`, the body by the other two.
  module Lines
    def readuntil(terminator, ignore_eof = false, limit: nil)
      left = MAX_LINES - @lines.to_i
      raise Net::ReadLimitExceeded, "no room for another line" unless left.positive?

      super(terminator, ignore_eof, limit: [ limit, left ].compact.min).tap { @lines = @lines.to_i + it.bytesize }
    rescue Net::ReadLimitExceeded
      raise Outbound::TooLarge, "the lines around the answer are larger than #{MAX_LINES} bytes"
    end

    def read(...)
      @lines = 0
      super
    end
  end

  def self.extended(http) = http.send(:on_connect)

  private
    # Net::HTTP's own hook, for each connection it opens: one that dropped is opened again.
    def on_connect = @socket.extend(Lines)
end
