# Finding a document in Brain (P-26, P-31; the owner's pick B of `documentos-navegar`): every original there is, by words over its title,
# its file's name, its code, its people, its projects and its kind, and by filters that add up: any one of what is chosen inside a filter,
# and every filter at once. An original with two people counts under both and is one row.
#
# It reads one line of each original and answers all from memory: the list, the total and what each option of the open filter would give.
# No index of the database finds a piece of a word whatever its accents, and the search's own (Search) reads the text inside the documents,
# which this field does not (the pick). What it costs with 20,000 originals is in docs/plan/checklists/P3-17.md.
class Original::Finder
  # An original of nobody, or of no project. No slug and no code has a `_`.
  NONE = "_sem"
  DAYS = %w[ 30 90 ].freeze
  # What writing puts around a word, and is no part of it: "obra, caio-demo", "(obra)". A `%`, a `+` or a dash may be what he looks for.
  AROUND = /[\p{Ps}\p{Pe}\p{Pi}\p{Pf},.;:!?'"]+/
  # Between one original's words and the next one's: Folding takes it for no space, and it is put out of what they hold.
  BETWEEN = "\u001E"

  # The day is the one the row shows, as `2026-12-10`; the people are their slugs and the projects their codes.
  Entry = Struct.new(:id, :code, :kind, :day, :people, :projects, :named) do
    def month = day[0, 7]
    def year = day[0, 4]
    def number = code[/\d+\z/].to_i
  end
  Option = Data.define(:value, :name, :count, :picked)

  delegate :query, :open, to: :choice

  def initialize(params = {})
    @asked = Choice.of(params)
  end

  # What the address chose, of what there is: a filter by what Brain does not know is none, and somebody merged is who he is in now.
  def choice
    @choice ||= @asked.keeping { |filter, values| known(filter, values) }
  end

  def total = found.size

  def rows
    @rows ||= Original::Listing.new.of(found.first(choice.rows).map(&:id))
  end

  def left = [ total - choice.rows, 0 ].max

  # Each option of the filter that is open, with how many of the documents that the words and the other filters leave are its own.
  def options
    @options ||= open ? options_of(open) : []
  end

  # What is chosen in each filter, in words.
  def picked
    @picked ||= choice.picked.reject { |_, values| values.empty? }.to_h { |filter, values| [ filter, values.index_with { name_of(filter, it) } ] }
  end

  # Whether he typed a month by its name, which no document is found by: a month is chosen in the period's filter.
  def month_typed? = choice[:period].empty? && terms.intersect?(I18n.t("extension_snapshots.months").map { fold(it) })

  # All that a page of it shows, read before the page is drawn.
  def load
    [ total, rows, options, picked ]
    self
  end

  def name_of(filter, value)
    if value == NONE
      I18n.t(filter, scope: "documents.originals.none")
    else
      case filter
      when :kind then I18n.t(value, scope: "documents.originals.kinds")
      when :person then people.fetch(value).name
      when :project then projects[value] || value
      when :period then period_name(value)
      end
    end
  end

  private
    def options_of(filter)
      within = passing(except: filter)
      counts = within.flat_map { values_of(it, filter) }.tally
      counts.merge!(DAYS.index_with { |days| within.count { in_period?(it, days) } }) if filter == :period

      offered(filter).map { Option.new(value: it, name: name_of(filter, it), count: counts.fetch(it, 0), picked: choice[filter].include?(it)) }
    end

    def found
      @found ||= passing.sort_by { [ it.day, it.number ] }.reverse
    end

    def passing(except: nil)
      filters = choice.picked.reject { |filter, values| filter == except || values.empty? }
      with_words.select { |entry| filters.all? { |filter, values| values.any? { has?(entry, filter, it) } } }
    end

    def has?(entry, filter, value)
      filter == :period ? in_period?(entry, value) : values_of(entry, filter).include?(value)
    end

    def values_of(entry, filter)
      case filter
      when :kind then [ entry.kind ]
      when :person then entry.people.presence || [ NONE ]
      when :project then entry.projects.presence || [ NONE ]
      when :period then [ entry.year, entry.month ]
      end
    end

    # The last days end today: what is dated ahead is found by its month.
    def in_period?(entry, value)
      (@last_days ||= DAYS.index_with { (today - it.to_i).iso8601..today.iso8601 })[value]&.cover?(entry.day) || value == entry.year || value == entry.month
    end

    def today = @today ||= Current.today

    # What each filter offers: what some original has, whatever else is chosen, so that no option leaves from under his hand. Those with
    # more documents come first, and nobody's last. The months are the chosen year's.
    def offered(filter)
      there = entries.flat_map { values_of(it, filter) }.tally

      case filter
      when :kind then Original::Classifiable::KINDS & (there.keys | choice[:kind])
      when :period then DAYS + periods(there.keys | choice[:period].grep_v(/\A\d\d\z/))
      else (there.keys | choice[filter]).sort_by { [ it == NONE ? 1 : 0, -there.fetch(it, 0), Folding.fold(name_of(filter, it)), it ] }
      end
    end

    def periods(all)
      year = choice[:period].first.to_s[/\A\d{4}/]
      years, months = all.partition { it.length == 4 }

      (years | [ year ].compact).sort.reverse + months.select { year && it.start_with?(year) }.sort.reverse
    end

    def known(filter, values)
      case filter
      when :kind then values & Original::Classifiable::KINDS
      when :person then values.filter_map { it == NONE ? it : survivors[it] }.uniq
      when :project then values.map { it == NONE ? it : Codes.parse(it) }.uniq.select { project?(it) }
      when :period then values.select { DAYS.include?(it) || it.match?(/\A\d{4}(-(0[1-9]|1[0-2]))?\z/) }
      end
    end

    # One that left the plan is still one that its documents name.
    def project?(code)
      code == NONE || projects.key?(code) || entries.any? { it.projects.include?(code) }
    end

    def period_name(value)
      if DAYS.include?(value)
        I18n.t("documents.originals.last_days", count: value.to_i)
      elsif value.length == 4
        value
      else
        Extension::Snapshot::Month.words(Date.strptime(value, "%Y-%m")).upcase_first
      end
    end

    def with_words
      @with_words ||= terms.reduce(entries) { |left, term| holding(left, term) }
    end

    # A code as somebody types it (`src-42`) is that document's or that project's, before it is a piece of a longer one.
    def holding(left, term)
      code = Codes.parse(term)&.downcase
      whole = /(?<![\p{L}\p{N}])(?:#{Regexp.union([ code, term ])})(?![\p{L}\p{N}])/ if code
      exact = code ? left.select { words[it.id].match?(whole) } : []

      exact.presence || left.select { words[it.id].include?(term) }
    end

    # A sign alone, the dash or the dot between two parts of a title, asks for nothing, unless it is all that was typed. One around a word
    # is left out, and a title that has it there is found by the word.
    def terms
      typed = fold(query).split
      typed.select { it.match?(/[[:alnum:]]/) }.map { it.sub(/\A#{AROUND}/, "").sub(/#{AROUND}\z/, "") }.presence || typed
    end

    # The words of every original. The titles and the files' names are folded in one go, and each person, project and kind once: one original
    # at a time takes five times as long.
    def words
      @words ||= begin
        titles = fold(entries.map(&:named).join(" #{BETWEEN} ")).split(BETWEEN, -1)
        others = Hash.new { |all, (filter, value)| all[[ filter, value ]] = fold(words_of(filter, value)) }

        entries.zip(titles).to_h do |entry, title|
          links = [ [ :kind, entry.kind ], *entry.people.map { [ :person, it ] }, *entry.projects.map { [ :project, it ] } ]
          [ entry.id, [ entry.code.downcase, title, *links.map { others[it] } ].join(" ") ]
        end
      end
    end

    def words_of(filter, value)
      case filter
      when :kind then "#{I18n.t(value, scope: "documents.kinds")} #{name_of(:kind, value)}"
      when :person then people.fetch(value).words
      when :project then "#{value} #{projects[value]}"
      end
    end

    # Without the marks nobody sees, which a name copied from a page brings along.
    def fold(text) = Folding.fold(text.scrub(" ").gsub(/\p{Cf}/, ""))

    def entries
      @entries ||= begin
        codes = Hash.new { |known, json| known[json] = json ? Array(JSON.parse(json)).uniq : [] }

        lines.map do |id, code, kind, artifact, occurred_on, captured_at, projects, named|
          Entry.new(id:, code:, kind:, day: occurred_on || day_of(captured_at), people: people_of.fetch(artifact, []), projects: codes[projects], named:)
        end
      end
    end

    # As the database has them: made into dates and times, 20,000 lines would take four times as long.
    def lines
      Original.connection.select_rows(Original.left_joins(:artifact, file_attachment: :blob).select("originals.id", "originals.code", "originals.kind",
        "artifacts.id", "artifacts.occurred_on", "CASE WHEN artifacts.occurred_on IS NULL THEN originals.captured_at END",
        "artifacts.project_codes", "REPLACE(COALESCE(artifacts.title, '') || ' ' || COALESCE(active_storage_blobs.filename, ''), CHAR(30), ' ')").to_sql)
    end

    # The day it arrived, in the owner's zone.
    def day_of(captured_at)
      Original.type_for_attribute(:captured_at).deserialize(captured_at).in_time_zone(Current.zone).to_date.iso8601
    end

    Named = Data.define(:name, :words)

    # Everybody, by slug, with each name they answer to.
    def people
      @people ||= begin
        aliases = PersonAlias.pluck(:person_id, :name).group_by(&:first)
        Person.pluck(:id, :slug, :name).to_h { |id, slug, name| [ slug, Named.new(name:, words: [ name, slug, *aliases[id]&.map(&:last) ].join(" ")) ] }
      end
    end

    def projects
      @projects ||= Project.pluck(:code, :title).to_h
    end

    # The people of each artifact.
    def people_of
      @people_of ||= ArtifactPerson.joins(:person).pluck(:artifact_id, "people.slug").each_with_object({}) { |(artifact, slug), all| (all[artifact] ||= []) << slug }
    end

    def survivors
      @survivors ||= Person.where(slug: @asked[:person]).to_h { [ it.slug, it.survivor.slug ] }
    end
end
