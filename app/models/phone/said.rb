# What the page after a write says to the phone that made it: "feito", with its Desfazer, or why not (ADR-0035's amendment). At the computer
# that is the flash, which rides in the session, and a phone's door has none. So it waits here, in the memory of the process that
# answers, by the device: the next page of that phone takes it, once, and a minute later it is gone. Two acts before a page came are both said, and
# two pages at once never say the same one. Nothing of it is written on the disk or sent in a cookie.
module Phone::Said
  LASTS = 1.minute
  # The last few: a phone that acts and never opens a page keeps no list.
  AT_MOST = 5
  KEPT, ONE_AT_A_TIME = ActiveSupport::Cache::MemoryStore.new(size: 1.megabyte), Mutex.new
  private_constant :KEPT, :ONE_AT_A_TIME

  def self.keep(device, words)
    ONE_AT_A_TIME.synchronize { KEPT.write(device.id, [ *KEPT.read(device.id), words ].last(AT_MOST), expires_in: LASTS) } if words.any?
  end

  # What waited, the oldest first.
  def self.take(device)
    ONE_AT_A_TIME.synchronize { Array(KEPT.read(device.id)).tap { KEPT.delete(device.id) } }
  end
end
