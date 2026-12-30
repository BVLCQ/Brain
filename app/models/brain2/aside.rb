# What the switch took of Brain 2's out of its place, and where each thing goes back (P9-03a, ADR-0036): a folder of its own for each
# switch, in Brain's data folder and outside the two that a restore moves, with a copy of each file and a journal. It is told by the disk
# and not by the database, so an older copy restored, an update or a cut forgets nothing.
#
# The order is what makes the way back work at any moment: the copy, flushed; the journal that names it; then the system lets go of the
# service; then its file leaves. So whatever left its place is in the journal, and putting back finds each thing in place or puts it there.
# No copy of a routine is ever deleted.
#
# Of his agents it has only Brain 2's own entry in each, and whether Brain has the name `brain` now (P9-03b, Brain::ServerName). An entry is here
# exactly while it is not back in its agent, so a journal that the way back closed may still have some: `owes?`. The same goes for Brain 2's icons, which are
# moved here whole, and for the link that its `brain` command was (P9-03c).
class Brain2::Aside
  PLACE, JOURNAL = "brain2-switch", "journal.json"

  # What a flush of a copy or of the journal is, so a test sees them come before the move.
  class_attribute :disk, default: Brain::Updater::Durable.new

  class << self
    # The last switch's, or nil. One whose journal never came to be took nothing.
    def current = place.glob("[0-9]*/#{JOURNAL}").map { it.dirname.basename.to_s.to_i }.max&.then { new(it) }

    # The one that is open, taken up, or a new one of this Brain 2's folder. One that still has an agent's entry is begun again, so that entry goes on
    # in the only journal that is read.
    def open_for(folder)
      last = current
      return last if last&.open?
      return last.begin_again(folder) if last&.owes?

      number = place.glob("[0-9]*").map { it.basename.to_s.to_i }.max.to_i + 1
      new(number, { "folder" => folder, "began_at" => Time.current.iso8601, "services" => {} }).tap(&:save)
    end

    def place = Health::Checks.machine.data_dir.join(PLACE)
  end

  def initialize(number, data = nil)
    @home = Harness::Home.new(Health::Checks.machine.data_dir)
    @place = Pathname(@home.join(PLACE, number.to_s.rjust(4, "0")))
    @written = @home.read(journal) unless data
    @data = data || JSON.parse(@written.dup.force_encoding(Encoding::UTF_8))
  rescue JSON::ParserError, Harness::Refused
    @data = nil
  end

  # Whether the journal does not read: nothing is taken or put back by one Brain cannot read, and he is told.
  def unread? = @data.nil?
  def folder = @data["folder"]
  def open? = unread? || @data["returned_at"].nil?
  def switched? = open? && !unread? && @data["switched_at"].present?
  def at(moment) = @data["#{moment}_at"]&.then { Time.iso8601(it) }

  def services = @data["services"].keys
  def lines = @data.dig("crontab", "lines").to_a

  # The agents the switch changed, by the file of each, and what is kept of one.
  def agents = @data["agents"].to_h
  def agent(path) = agents[path]
  def keeps_of?(path) = agents[path].to_h.key?("entry")
  def registrations = agents.keys.count { keeps_of?(it) }
  # Those that this switch changed, without the ones that an earlier way back left.
  def changed_agents = agents.reject { |_, kept| kept["owed"] }
  # Whether the switch went through them: from then on a new one connects as `brain`.
  def agents? = open? && !unread? && @data["agents_at"].present?

  # Brain 2's icons, by the place each had and the name it is kept under, and the command `brain`: the link it was, or that this switch made it.
  def icons = @data["icons"].to_h
  def icon_here?(path) = icons.key?(path) && @place.join(icons[path]).exist?
  def command = @data["command"]
  def names? = open? && !unread? && @data["names_at"].present?

  # Whether the way back ended with something still here, and whether a way back has anything to do.
  def owes? = !open? && (registrations.positive? || names_kept.any? || owes_own?)
  # The same of what is this Brain's and the way back takes: the command and the icon that the switch made, and the name of the one he had.
  def owes_own? = !open? && (made_command? || !own_icon.nil?)
  def way_back? = open? || owes?

  # Whether something of Brain 2's is here, and maybe nowhere else, and how much.
  def keeps? = unread? || kept.any?
  def kept = (open? ? { "services" => services.size, "lines" => lines.size } : {}).merge("agents" => registrations, **names_kept).select { |_, count| count.positive? }
  def names_kept = { "icons" => icons.size, "command" => command&.key?("link") ? 1 : 0 }.select { |_, count| count.positive? }

  # What is not in its place now, by name, and how many lines.
  def services_out(computer) = services.reject { File.exist?(computer.path(it)) }
  # What is not in its place, or was on and is not now.
  def services_off(computer)
    @data["services"].reject { |name, kept| File.exist?(computer.path(name)) && (!kept["loaded"] || computer.loaded?(name, kept["label"])) }.keys
  end

  def lines_out(computer) = lines.any? ? missing(lines, computer.crontab) : []

  # A second time takes the file as it is now. Whether it was on is what the first time saw, as the system may have let it go since.
  def take(name, computer)
    path = computer.path(name)
    bytes = computer.home.read(path) or return
    before, label = @data["services"][name], computer.label(name, bytes)
    kept = (before if before && read_copy(before) == bytes) || { "copy" => copy(name, bytes), "sha256" => Digest::SHA256.hexdigest(bytes), "mode" => computer.home.mode(path) }

    @data["services"][name] = kept.merge("label" => label, "loaded" => before&.fetch("loaded") || computer.loaded?(name, label))
    save
    computer.unload(name, label)
    computer.home.delete(path, was: bytes)
  end

  # The crontab goes on without these lines. It is kept whole, to be put back as it was while nobody changed it since.
  def take_lines(gone, computer)
    return if gone.empty?

    was = computer.crontab
    all = lines + missing(gone, lines.join)
    left = was.lines.reject { gone.include?(it) }.join
    @data["crontab"] = { "lines" => all, "left" => Digest::SHA256.hexdigest(left), "copy" => (copy("crontab", was) if missing(all, was).empty?) }
    save
    computer.write_crontab(left, was:)
  end

  # What was kept of one before stays, unless this is newer.
  def keep_agent(path, kept)
    @data["agents"] = agents.merge(path => agents[path].to_h.merge(kept).except("owed"))
    save
  end

  # The icon itself comes here, once the journal says where from, and while the block still says that it is Brain 2's: another may have taken its place since.
  # Answers whether it did; one the system does not let go is not said to be here.
  def take_icon(path, computer)
    number = @place.glob("[0-9]*").map { it.basename.to_s.to_i }.max.to_i + 1
    before, kept = icons, "#{number}-#{File.basename(path)}.kept"
    keep_icons(before.merge(path => kept))
    (yield && computer.move(path, @place.join(kept).to_s)).tap { |went| keep_icons(before.reject { |place, name| place == path && !@place.join(name).exist? }) unless went }
  end

  def give_icon(path, computer) = computer.move(@place.join(icons[path]).to_s, path) && forget_icon(path)
  def forget_icon(path) = keep_icons(icons.except(path))

  # `made` is false until the command is there: from then on, one that is not was taken away by him.
  def keep_command(kept)
    @data["command"] = kept
    @data.compact!
    save
  end

  def made_command? = command.to_h["made"] == true

  # This Brain's own icon, when the switch makes it (`promised`, until it is there, and `made`) or the way back could not give it its name (`waits`).
  def own_icon = @data["own_icon"]

  def keep_own_icon(what)
    @data["own_icon"] = what
    @data.compact!
    save
  end

  # Another switch, in this same journal: the routines are back since the last one, and what still waits to go back stays.
  def begin_again(folder)
    @data = { "folder" => folder, "began_at" => Time.current.iso8601, "services" => {}, "agents" => agents.transform_values { it.merge("owed" => true) },
      "icons" => icons, "command" => (command if command&.key?("link") || made_command?), "own_icon" => (own_icon if own_icon == "made") }.compact
    tap(&:save)
  end

  def agents_passed = close(:agents)
  # The first thing of the way back, so an agent connected from here on gets the name that stays.
  def agents_returning = @data.delete("agents_at") && save

  # The same of the app's name (Brain::AppName).
  def named = close(:names)
  def names_returning = @data.delete("names_at") && save

  def switched = close(:switched)
  # The end of the way back, when it was, and of the agents only those of these files, which are not back.
  def returned(out)
    @data["agents"] = agents.slice(*out)
    @data["returned_at"] ||= Time.current.iso8601
    save
  end

  # Puts each thing in its place, on if it was on. What is there already stays as it is: `differs` names a file that is not the one kept, and `waits`
  # one the system did not turn on now.
  def put_back(computer)
    told = { differs: [], waits: [] }
    @data["services"].each do |name, kept|
      bytes, here = read_copy(kept), computer.home.read(computer.path(name))
      raise Brain2::Computer::Refused.new(:copy_broken, name:) if bytes.nil?

      if here && here != bytes
        told[:differs] << name
      else
        computer.home.write(computer.path(name), bytes, was: nil, mode: kept["mode"], folder_mode: 0o755) if here.nil?
        told[:waits] << name if kept["loaded"] && !computer.load(name, kept["label"])
      end
    end
    put_lines_back(computer)
    told
  end

  def save
    text = JSON.pretty_generate(@data)
    @home.write(journal, text, was: @written)
    flush(journal)
    @written = text.b
  end

  private
    def journal = @place.join(JOURNAL).to_s

    def keep_icons(icons)
      @data["icons"] = icons
      save
    end

    def close(moment)
      @data["#{moment}_at"] = Time.current.iso8601
      save
    end

    # A crontab that comes empty and was left with something was not read, or he took all of it out: neither is written over.
    def put_lines_back(computer)
      now = computer.crontab
      gone = missing(lines, now)
      return if gone.empty?

      raise Brain2::Computer::Refused.new(:crontab_empty) if now.empty? && @data.dig("crontab", "left") != Digest::SHA256.hexdigest("")

      kept = @data.dig("crontab", "copy")
      whole = @home.read(@place.join(kept).to_s)&.force_encoding(now.encoding) if kept && Digest::SHA256.hexdigest(now) == @data.dig("crontab", "left")
      computer.write_crontab(whole || [ now, *gone ].reduce { |text, line| text.empty? || text.end_with?("\n") ? text + line : "#{text}\n#{line}" }, was: now)
    end

    # The lines a text does not have, one for one.
    def missing(wanted, text)
      here = text.lines.map(&:chomp).tally
      wanted.reject { |line| here[line.chomp].to_i.positive?.tap { here[line.chomp] -= 1 if it } }
    end

    def copy(name, bytes)
      "#{@place.glob("*").size}-#{name}".tap do |file|
        @home.write(@place.join(file).to_s, bytes, was: nil)
        flush(@place.join(file))
      end
    end

    # The bytes it was kept with, or nil when the copy is not those any more.
    def read_copy(kept)
      @home.read(@place.join(kept["copy"]).to_s)&.then { it if Digest::SHA256.hexdigest(it) == kept["sha256"] }
    end

    def flush(path) = disk.file(path) && disk.dir(File.dirname(path))
end
