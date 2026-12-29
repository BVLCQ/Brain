# What a kept Brain has that today's does not have as it is: what is lost with it (P6-05d, ADR-0025 item 29). It is made for this
# direction alone, and not the restore's comparison turned round, which asks what today's Brain would lose.
#
# Every table of the kept database is read, row by row and column by column, and every file of the folder looked for in its place
# today. A table no list here has is counted all the same. What is not compared is known (`unread`, `strange`, and what the gate
# always names), so nothing is said to be equal that was not found equal. It follows no link and writes nothing.
class Backup::Restore::LettingGo::Comparison
  # What the restore's gate leaves out or judges as openings, by the name each is said under (`restores.gate.together_names`).
  GROUPS = { **Backup::Restore::Plan::TOGETHER.except("keys"),
    "every_key" => %w[ credentials ], "doors" => %w[ door_settings approvals ], "extensions" => %w[ extensions ], "every_source" => %w[ sources ],
    "repositories" => %w[ repositories ], "access" => %w[ access_tokens ], "memory" => %w[ memory_setups ], "preferences" => %w[ preferences ],
    "file_rows" => %w[ active_storage_attachments active_storage_blobs active_storage_variant_records ],
    "work" => %w[ runs run_steps connections_probes doors_attempts memory_documents memory_usages id_sequences ]
  }.flat_map { |group, tables| tables.map { [ it, group ] } }.to_h.freeze
  HISTORY = "events"
  # Never compared: the search index, made again from the records, and what the database says of itself.
  NOT_READ = /\A(?:sqlite_|search_records|schema_migrations\z|ar_internal_metadata\z)/
  # How many of the kept files are read, smallest first, and how many bytes of them, before the rest is said not to be compared: a
  # press waits for this. A count and never a time, so the gate says the same when he answers it.
  READ, READ_FILES = 256.megabytes, 10_000
  ROWS = 500

  # Records gone by table; how many are there with something else in them; the groups with either; the events; the files that are
  # not there, that have another content, and that nobody compared; and whether it has columns this version does not know.
  attr_reader :gone, :changed, :groups, :history, :files_gone, :files_changed, :unread, :strange

  # `counted` are the tables said by how many. `database` is false when it does not read.
  def initialize(proof, counted:)
    @proof, @counted = proof, counted
    @gone, @changed, @groups, @history, @strange = {}, 0, Set.new, 0, false
    @files_gone, @files_changed, @unread = 0, 0, proof.closed.size
    @read = compare_records
    compare_files
  end

  def read? = @read

  # Whether each thing that was compared is in today's Brain as it is, and each that should be was.
  def equal? = read? && !strange && gone.empty? && groups.empty? && [ changed, history, files_gone, files_changed, unread ].all?(&:zero?)

  private
    def compare_records
      Backup::Source.open(@proof.database, as_it_lies: true) do |kept|
        tables = kept.execute("SELECT name FROM sqlite_schema WHERE type = 'table' ORDER BY name").flatten
        tables.grep_v(NOT_READ).each { compare_table(kept, it) }
        (Backup::Restore::LettingGo::Proof::TABLES - tables).empty? # SQLite opens an empty file as a database with nothing in it.
      end
    rescue SQLite3::Exception
      false
    end

    def compare_table(kept, table)
      there, here = [ kept.execute("PRAGMA table_info(#{quoted(table)})"), today("PRAGMA table_info(#{quoted(table)})") ].map { |columns| columns.map { it[1] } }
      return tell(table, kept.get_first_value("SELECT COUNT(*) FROM #{quoted(table)}"), 0) unless here.include?("id") && there.include?("id")

      @strange ||= (there - here).any?
      shared = [ "id", *(there & here & %w[ created_at ]), *(there & here - %w[ id created_at ]) ]
      missing = altered = 0
      # One said by how many is counted as the restore's gate counts it, on both sides: a phone that only asked to come in is none.
      only = "(#{(Backup::Restore::Plan::ONLY[table] if @counted.include?(table)) || "1"})"
      kept.prepare("SELECT #{shared.map { quoted(it) }.join(", ")} FROM #{quoted(table)} WHERE #{only} ORDER BY id") do |rows|
        rows.execute.each_slice(ROWS) do |slice|
          same = today("SELECT #{shared.map { quoted(it) }.join(", ")} FROM #{quoted(table)} WHERE #{only} AND id BETWEEN #{slice.first.first.to_i} AND #{slice.last.first.to_i}").index_by(&:first)
          slice.each do |row|
            now = same[row.first]
            next if now == row

            # After two Brains part, the same number is another record.
            now && (shared[1] != "created_at" || now[1] == row[1]) ? altered += 1 : missing += 1
          end
        end
      end
      tell table, missing, altered
    end

    def tell(table, missing, altered)
      return if (missing + altered).zero?

      if table == HISTORY then @history += missing + altered
      elsif @counted.include?(table)
        @gone[table] = missing if missing.positive?
        @changed += altered
      else @groups << GROUPS.fetch(table, "others")
      end
    end

    def today(sql) = ApplicationRecord.uncached { ApplicationRecord.with_connection { it.select_rows(sql) } }
    def quoted(name) = %("#{name.gsub('"', '""')}")

    # Each file by its place. One of the same size is read, and never said to be equal by its size or its date.
    def compare_files
      room, files = READ, READ_FILES
      @proof.contents.sort_by { |path, _, size| [ size, path ] }.each do |path, kind, size, _, *place|
        next @unread += 1 unless path.start_with?("/files/")
        next @files_gone += 1 unless (now, stat = here[path] || here[folded(path)])
        next @unread += 1 unless kind == "file" && stat.file?
        next @files_changed += 1 unless size == stat.size
        next if place == [ stat.ino, stat.dev ]
        next @unread += 1 if (room -= size).negative? || (files -= 1).negative?

        case same_bytes?(@proof.folder.join(path.delete_prefix("/")), now)
        when nil then @unread += 1
        when false then @files_changed += 1
        end
      end
    end

    # Today's files by their place, and by it as a disk that knows no case or spells an accent in two would give it: what is found
    # that way is still read.
    def here
      @here ||= begin
        root = Backup::Restore.data_dir.to_s
        found = Find.find(File.join(root, "files")).filter_map do |path|
          stat = File.lstat(path)
          [ path.delete_prefix(root).b, [ path, stat ] ] unless stat.directory?
        rescue SystemCallError
          nil
        end.to_h
        found.transform_keys { folded(it) }.merge(found)
      rescue Errno::ENOENT
        {}
      end
    end

    def folded(path)
      text = path.dup.force_encoding(Encoding::UTF_8)
      (text.valid_encoding? ? text.unicode_normalize(:nfc).downcase(:fold) : text).b
    end

    # nil when either cannot be read.
    def same_bytes?(*paths)
      one, other = paths.map { File.open(it, File::RDONLY | File::NOFOLLOW | File::BINARY) }
      FileUtils.compare_stream(one, other)
    rescue SystemCallError
      nil
    ensure
      [ one, other ].each { it&.close }
    end
end
