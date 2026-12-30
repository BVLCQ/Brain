# The name "Brain" in the switch from Brain 2 and in the way back (B-10, P9-03c; spec/09 §4, ADR-0036 items 17 to 22): in the switch Brain 2's own icons
# leave their place, kept with the journal (Brain2::Aside), the app takes the name (Brain::AppName), its icon and the window's address follow
# (Brain::Launcher), and the command `brain` opens this Brain. The way back undoes each.
#
# What each thing is, is judged from the disk at that moment, so either job may be taken up at any point. Nothing that is not provably this Brain 2's or this
# Brain's is moved, written over or deleted: it is left and said. While somebody else's icon is called "Brain", this app goes on as "Brain 3", so
# he never has two that he cannot tell apart, and there is always one of ours that opens.
class Brain2::Names
  # What there is to do now: Brain 2's icons that go or come, whether the app changes its name, and what is done with the command (`take`, `make` or
  # `give`, or nil). `left` is what stays as it is, each `[ reason, name ]`, by a key of `brain2_switch.names.left`.
  Found = Data.define(:icons, :app, :command, :left) do
    def initialize(icons: [], app: false, command: nil, left: []) = super
    def any? = icons.any? || app || !command.nil?
    def names = icons.map { Brain2::Names.called(it) }
  end

  class << self
    def called(path) = File.basename(path).sub(/\.(?:app|desktop)\z/, "")
    # One thing that was left, in his words.
    def words(reason, name = nil) = I18n.t(reason, scope: "brain2_switch.names.left", name: name && "“#{name}”")
  end

  def initialize(folder, computer: Brain2::Computer.new)
    @folder, @computer, @instance = folder, computer, computer.instance
  end

  # What the switch would do now, with nothing written. Brain 2's icons are out of the way by then, unless they are to `stay`.
  def outward(stay: false)
    return Found.new(left: [ [ :not_ours, nil ] ]) unless @instance.command_owner == :ours

    icons = @computer.icons
    theirs = icons.select { brain2s?(it) }
    others, command, done = icons - theirs, short_command, named? && settled?
    held = !done && holds_name?(others)
    Found.new(icons: theirs.map { it["path"] }, app: !done && !held && !(stay && holds_name?(theirs)), command: (command unless command == :command_taken),
      left: [ ([ :icon_held, nil ] if held), ([ :app_waits, nil ] if stay && !done && holds_name?(theirs)), ([ :command_taken, nil ] if command == :command_taken) ].compact)
  end

  # Does it, as far as he read of before his yes (`read_of`, a Found as the job's arguments have it): the rest waits for his next one. Answers what was left.
  def pass(aside, read_of:)
    late, icons = outward.icons.partition { read_of["icons"].to_a.exclude?(it) }
    left = late.map { [ :icon_unnamed, self.class.called(it) ] }
    left += icons.reject { aside.take_icon(it, @computer) }.map { [ :icon_stays, self.class.called(it) ] }
    # Judged again: one that did not go may be the one that has the name.
    now = outward(stay: true)
    if now.app && read_of["app"]
      aside.named
      left += follow
    end
    left += [ (take_command(aside, now.command) if now.command.to_s == read_of["command"].to_s) ].compact
    left + now.left
  end

  # What the way back would do now.
  def homeward(aside)
    icons = aside.icons.keys.index_with { icon_back(aside, it) }
    command = command_back(aside)
    left = icons.select { |_, what| what.in?(%i[ icon_occupied icon_lost ]) }.map { |path, what| [ what, self.class.called(path) ] }
    Found.new(icons: icons.select { |_, what| what == :give }.keys, app: aside.names?, command: (command if command.in?(%i[ give drop ])), left: [ *left, ([ command, nil ] if command == :command_occupied) ].compact)
  end

  # Puts them back, this Brain's own first: its icon may be in the place of Brain 2's. What did not go back stays in the journal.
  def give_back(aside)
    aside.names_returning
    left = follow
    left += [ give_command(aside) ].compact
    left + aside.icons.keys.filter_map { |path| give_icon(aside, path) }
  end

  private
    def named? = @instance.name == Brain::AppName::SWITCHED
    # The shortcut in Windows is not asked about on every page: the icon's next click settles it (bin/brain).
    def settled? = @instance.wsl? || icon.settled?
    def icon = Brain::Launcher::Icon.new(@instance, runner: @computer.runner)

    # The icon, and the program of the window's address, whose name the browser asks him about. Neither is made where there was none. Windows may refuse one
    # that is asked for by a service: the icon's next click does it then.
    def follow
      done = icon.follow
      Brain::Launcher::StartLink.new(@instance, runner: @computer.runner).then { it.register if it.address }
      done && !done.installed? ? [ [ :icon_unmade, nil ] ] : []
    rescue Brain::Launcher::Icon::Error, SystemCallError
      [ [ :icon_unmade, nil ] ]
    end

    # An icon with the name that is not this Brain's. Under WSL2 the one in Windows is judged as it is written (Icon).
    def holds_name?(icons) = icons.any? { it["name"].casecmp?(Brain::AppName::SWITCHED) && !it["ours"] }

    def brain2s?(icon) = icon["text"].present? && Brain2::Import.asking { it.icon?(@folder, icon["text"]) }

    # On the way back the extension may be off, and then nobody can say.
    def back_already?(path)
      Brain2::Import.importer && @computer.icons.any? { it["path"] == path && brain2s?(it) }
    end

    # What `brain`, typed, is to become, or nil when it opens this Brain already.
    def short_command
      path = @instance.short_command_path
      case @instance.command_owner(path)
      when :ours then nil
      when :other, :unreadable then :command_taken
      else
        if path.symlink? then program_of_brain2?(path) ? :take : :command_taken
        elsif path.exist? || @computer.elsewhere?(path) then :command_taken
        else :make unless Brain2::Aside.current&.then { it.open? && !it.unread? && it.made_command? }
        end
      end
    end

    def program_of_brain2?(path) = Brain2::Import.asking { |importer| importer.program?(@folder, path.to_s) { |address| @computer.real(address) } }

    # Both commands are the same small script, by the installer's hand.
    def take_command(aside, act)
      return if act.nil?

      path, before = @instance.short_command_path, aside.command
      link = @computer.link(path) if act == :take
      # A link that an earlier way back could not put in its place is still the one to give back.
      kept = link ? { "link" => link } : before.to_h.slice("link").presence || { "made" => false }
      aside.keep_command(kept)
      @computer.put_script(path, @instance.command_path.binread, was: link)
      aside.keep_command({ "made" => true }) if kept.key?("made")
      nil
    rescue Brain2::Computer::Refused, SystemCallError
      aside.keep_command(before)
      [ :command_stays, nil ]
    end

    # What becomes of the command on the way back: `give` (Brain 2's link returns), `drop` (the one made here goes), `back` when there is nothing to do.
    def command_back(aside)
      path, kept = @instance.short_command_path, aside.command
      owner = @instance.command_owner(path)

      if kept.nil? then nil
      elsif kept["link"].nil? then owner == :ours ? :drop : :back
      elsif @computer.link(path) == kept["link"] then :back
      else owner == :ours || !(path.symlink? || path.exist?) ? :give : :command_occupied
      end
    end

    def give_command(aside)
      path, act = @instance.short_command_path, command_back(aside)
      case act
      when :command_occupied then return [ act, nil ]
      when :give then @computer.put_link(path, aside.command["link"])
      when :drop then @computer.home.delete(path.to_s, was: path.binread)
      end
      aside.keep_command(nil) if act
      nil
    rescue Brain2::Computer::Refused, Harness::Refused
      [ :command_kept, nil ]
    end

    def icon_back(aside, path)
      if !aside.icon_here?(path) then @computer.there?(path) ? :back : :icon_lost
      elsif !@computer.there?(path) || ours_in?(path) then :give
      else back_already?(path) ? :back : :icon_occupied
      end
    end

    # This Brain's own, in the place Brain 2's had: it leaves first.
    def ours_in?(path) = @computer.icons.any? { it["path"] == path && it["ours"] }

    def give_icon(aside, path)
      case (act = icon_back(aside, path))
      when :icon_occupied then [ act, self.class.called(path) ]
      when :give then [ :icon_kept, self.class.called(path) ] unless aside.give_icon(path, @computer)
      else
        aside.forget_icon(path)
        [ act, self.class.called(path) ] if act == :icon_lost
      end
    end
end
