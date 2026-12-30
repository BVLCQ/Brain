# A press whose answer never got to the phone (P8-18): Brain did it, the network went, and the page still shows the form. Pressed again it is
# the same press, by the token of the form, which each page draws anew. So what was done answers again, and is not done twice. It is in the
# memory of the process that answers: a restart of Brain forgets it, as it does what a page had to say (Phone::Said).
module Phone::Pressed
  LASTS = 10.minutes
  # The last few of all his phones, and how long the second waits while Brain is still at the first.
  AT_MOST, PATIENCE = 100, 10
  Press = Struct.new(:at, :answer)
  KEPT, ONE_AT_A_TIME = {}, Mutex.new
  private_constant :Press, :KEPT, :ONE_AT_A_TIME

  # Runs the act, whose block answers where it leads or nil when nothing was done. Pressed again, answers where the first led, or `:busy`
  # while Brain is still at it. After a first that did nothing, the second is its own.
  def self.once(device, press, &act)
    key, mine = [ device.id, press ], Press.new(Time.current, Concurrent::IVar.new)
    first = ONE_AT_A_TIME.synchronize { recent[key] ||= mine }
    return carry_out(key, mine, &act) if first.equal?(mine)

    first.answer.wait(PATIENCE)
    return :busy unless first.answer.complete?

    first.answer.value || once(device, press, &act)
  end

  # What a test leaves behind.
  def self.forget = ONE_AT_A_TIME.synchronize { KEPT.clear }

  class << self
    private
      def carry_out(key, press)
        led = yield
      ensure
        ONE_AT_A_TIME.synchronize { KEPT.delete(key) } unless led
        press.answer.set(led)
      end

      def recent
        KEPT.delete_if { |_, press| press.at < LASTS.ago }
        KEPT.shift while KEPT.size > AT_MOST
        KEPT
      end
  end
end
