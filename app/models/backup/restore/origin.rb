# Where the Brain a restore puts in place comes from (FromCopy, FromKept): judged whole before anything is made, then written
# into a new data folder.
class Backup::Restore::Origin
  class << self
    # The migrations this version knows, by their files' names. A Brain with any other was written by a newer version, or by
    # none of Brain's. Rails' own list refuses to load on a computer whose clock is behind.
    def known_schema
      ActiveRecord::Base.connection_pool.migrations_paths.flat_map { Rails.root.join(it).glob("*_*.rb") }.to_set { it.basename.to_s.to_i }
    end

    def schema_of(database)
      Backup::Source.open(database) { it.execute("SELECT version FROM schema_migrations").flatten }.to_set(&:to_i)
    end
  end

  # Twice its size beside itself, for what a migration rewrites.
  DATABASE_ROOM = 3

  # The history of the database it brings, counted before a migration.
  attr_reader :history

  # The last look at the new folder's database, migrated: this version's schema and no less history than it came with.
  def arrived?(database)
    Backup::Copy.check_database(database)
    now = Backup::Copy.history(database)
    self.class.schema_of(database) == self.class.known_schema && now["count"] >= history["count"] && now["last"] >= history["last"]
  end

  private
    def refuse(reason, detail = nil) = raise(Backup::Restore::Refused.new(reason, detail))

    def judge_database(database)
      Backup::Copy.check_database(database)
      newer = self.class.schema_of(database) - self.class.known_schema
      refuse :newer, "it has migrations this version does not: #{newer.sort.join(", ")}" if newer.any?

      @history = Backup::Copy.history(database)
    end

    def local(moment) = moment.in_time_zone(Current.zone).strftime("%d/%m/%Y %H:%M")
end
