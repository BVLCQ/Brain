# What the importer found in the folder he typed, as he reads it before he says yes: the lines of the gate's dialog, and what the
# ticket binds, so a folder that changed since asks again.
class Brain2::Import::Found
  attr_reader :folder

  def initialize(folder:, found:)
    @folder, @found = folder, found
  end

  def to_h = { "folder" => folder, "found" => @found }

  # `alone` when it goes into this very Brain: the gate that puts another in its place says first how to go back (Backup::Restore::ImportPlan).
  def lines(alone: true)
    [ say(:folder, name: @found["name"]), (once if alone), version, *counted(:events, :goals, :projects),
      say(:files, count: @found["files"], mb: (@found["bytes"] / 1.megabyte.to_f).ceil),
      *counted(:sources), (say(:turns_on, extensions: titles) if titles.any?),
      *set_aside, *left_out, (say(:llm) if alone && Memory::Agreement.current), say(:named), say(:never), say(:intact) ].compact
  end

  private
    def once = say(Backup::Restore.availability.call ? :once_installed : :once)

    def version
      if @found["version"].nil? then say(:version_unknown)
      else say(@found["newer"] ? :version_newer : :version, version: Gate::Line.id(@found["version"]))
      end
    end

    # What the plan and the config say that becomes no record, with the sources no extension of this Brain reads.
    def set_aside
      unread = @found["source_kinds"].reject { |_key, kind, _on| kind.in?(Source.kinds) }.map(&:first)
      named "set_aside", { **@found["set_aside"], "source_kind_unknown" => { "count" => unread.size, "names" => unread.first(5) } }
    end

    # What `never` says is not said again.
    def left_out = named("left_out", @found["left_out"].except("derived", "secrets"))

    # Each with how many, and under it the first of them by name.
    def named(kind, things)
      things.reject { |_, them| them["count"].zero? }.flat_map do |reason, them|
        [ say([ kind, reason ].join("."), count: them["count"]), first_of(them["names"], more: them["count"] - them["names"].size) ]
      end
    end

    def first_of(names, more:)
      if more.positive? then say(:names_and_more, names:, count: more).under
      else say(:names, names:).under
      end
    end

    def counted(*what) = what.filter_map { say(it, count: @found[it.to_s]) if @found[it.to_s].positive? }

    # Those that hold records of his and are off: they come on with the import (N-09).
    def titles
      @titles ||= @found["extensions"].reject { Brain::Extensions.on?(it) }.map { Gate::Line.id(Brain::Extensions.registry.manifest(it)&.title || it) }
    end

    def say(key, **values) = Gate::Line.say("imports.found.#{key}", **values)
end
