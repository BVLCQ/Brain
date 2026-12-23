module Brain
  # Whether an error is the disk refusing to write, whoever wrapped it: a file's write, SQLite's own ("database or disk is
  # full", "disk I/O error"), or the search index's. It is matched by a `rescue`. One that Brain has refused already, in
  # words that know more (nothing was stored), is not one.
  module DiskRefusal
    ERRORS = [ Errno::ENOSPC, Errno::EDQUOT, SQLite3::FullException, SQLite3::IOException ].freeze

    def self.===(error)
      error.is_a?(Exception) && !error.is_a?(Brain::Error) && (ERRORS.any? { it === error } || self === error.cause)
    end
  end
end
