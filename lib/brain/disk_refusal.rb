module Brain
  # Whether an error is the disk refusing to write, whoever wrapped it: a file's write, SQLite's own ("database or disk is
  # full", "disk I/O error"), or the search index's. It is matched by a `rescue`. One that Brain has refused already, in
  # words that know more (nothing was stored), is not one.
  module DiskRefusal
    ERRORS = [ Errno::ENOSPC, Errno::EDQUOT, SQLite3::FullException, SQLite3::IOException ].freeze

    def self.===(error)
      error.is_a?(Exception) && !error.is_a?(Brain::Error) && (ERRORS.any? { it === error } || self === error.cause)
    end

    # Whether what the command was writing may be on the disk all the same: an event it recorded is there (a batch keeps
    # what it had done before), or SQLite could not say whether the last write arrived ("disk I/O error").
    def self.maybe_recorded?(error)
      torn?(error) || Event.exists?(id: Current.recorded_event_ids)
    rescue StandardError
      true
    end

    def self.torn?(error)
      error.is_a?(SQLite3::IOException) || (error.cause.present? && torn?(error.cause))
    end
    private_class_method :torn?
  end
end
