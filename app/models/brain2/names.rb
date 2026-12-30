# The name "Brain" in the switch from Brain 2 and in the way back (B-10, P9-03c; spec/09 §4, ADR-0036 items 17 to 25): in the switch Brain 2's own icons
# leave their place, kept with the journal (Brain2::Aside), the app takes the name (Brain::AppName), its icon and the window's address follow
# (Brain::Launcher), and the command `brain` opens this Brain. The way back undoes each.
#
# What each thing is, is judged from the disk at that moment, so either job may be taken up at any point. Nothing that is not provably this Brain 2's or this
# Brain's is moved, written over or deleted: it is left and said. While somebody else's icon is called "Brain", this app goes on as "Brain 3", so
# he never has two that he cannot tell apart; and Brain 2's icon never leaves him with none before he read of it.
class Brain2::Names
  NOW, FIRST = Brain::AppName::SWITCHED, Brain::AppName::FIRST

  # What there is to do now: Brain 2's icons that go or come, whether the app changes its name, what becomes of this Brain's own icon, whose name is `called`,
  # and what is done with the command (`take`, `make` or `give`, or nil). `left` is what stays as it is, each `[ reason, name ]`, by a key of
  # `brain2_switch.names.left`.
  #
  # The icon, in the switch: `rename`, `make` when Brain 2's is the only one he has, or, with nothing to do to it, `window`, `none`, `named` by him, and
  # `unseen` in a Windows that does not answer. In the way back: `rename`, `unseen`, and `drop` or `keep` for one that the switch made.
  Found = Data.define(:icons, :app, :icon, :called, :command, :left) do
    def initialize(icons: [], app: false, icon: nil, called: nil, command: nil, left: []) = super
    def any? = icons.any? || app || !command.nil? || icon.in?(%i[ rename make drop ]) || left.any? { |reason, _| reason.in?(%i[ icon_closed icon_blocked ]) }
    def names = icons.map { Brain2::Names.called(it) }
  end

  class << self
    def called(path) = File.basename(path).sub(/\.(?:app|desktop)\z/, "")
    # One thing that was left, in his words.
    def words(reason, name = nil) = I18n.t(reason, scope: "brain2_switch.names.left", name: name && "“#{name}”")
    # What is so of this Brain's icon, with nothing done to it, or nil.
    def note(found)
      I18n.t(found.icon, scope: "brain2_switch.names.icon", name: found.called && "“#{found.called}”") if found.icon.in?(%i[ window none named unseen ])
    end
  end

  # A page does not wait for Windows (`live`): it goes by what Windows last said.
  def initialize(folder, computer: Brain2::Computer.new, live: true)
    @folder, @computer, @live, @instance = folder, computer, live, computer.instance
  end

  # What the switch would do now, with nothing written. Brain 2's icons are out of the way by then, unless they are to `stay`.
  def outward(stay: false)
    return Found.new(left: [ [ :not_ours, nil ] ]) unless @instance.command_owner == :ours

    icons = @computer.icons
    theirs = icons.select { brain2s?(it) }
    waits = !named? || !settled?(NOW)
    held = waits && holds_name?(icons - theirs)
    stays = waits && stay && holds_name?(theirs)
    # Whether he took the other one out, only Windows knows.
    again = held && @instance.wsl? && !@live
    icon, called, stuck = own_icon(icons, leaving: stay ? [] : theirs.map { it["path"] }, keeps: (held && !again) || stays)
    command = short_command
    Found.new(icons: theirs.map { it["path"] }, app: !named? && (!held || again) && !stays, icon:, called:, command: (command unless command == :command_taken),
      left: [ ([ named? ? :icon_blocked : :icon_held, nil ] if held), ([ :app_waits, nil ] if stays), stuck, ([ :command_taken, nil ] if command == :command_taken) ].compact)
  end

  # Does it, as far as he read of before his yes (`read_of`, a Found as the job's arguments have it): the rest waits for his next one. Answers what was left.
  def pass(aside, read_of:)
    icon.sweep
    left = take_icons(aside, read_of)
    # Judged again: one that did not go may be the one that has the name.
    now = outward(stay: true)
    aside.named if now.app && read_of["app"]
    making = now.icon == :make && read_of["icon"] == "make"
    left += follow(making:) { aside.keep_own_icon("made") } if making || (named? && (read_of["app"] || read_of["icon"] == "rename"))
    # Cut right after it was made, it is there by now.
    aside.keep_own_icon(own_names.present? ? "made" : nil) if aside.own_icon == "promised" && !making
    left += [ (take_command(aside, now.command) if now.command.to_s == read_of["command"].to_s) ].compact
    (left + now.left).uniq
  end

  # What the way back would do now.
  def homeward(aside)
    leaving = leaving_places
    icons = aside.icons.keys.index_with { icon_back(aside, it, leaving:) }
    command = command_back(aside)
    own, called, stuck = own_icon_back(aside, icons.values)
    left = icons.select { |_, what| what.in?(%i[ icon_occupied icon_ours_there icon_lost ]) }.map { |path, what| [ what, self.class.called(path) ] }
    Found.new(icons: icons.select { |_, what| what == :give }.keys, app: aside.names?, icon: own, called:, command: (command if command.in?(%i[ give drop ])),
      left: [ stuck, *left, ([ command, nil ] if command == :command_occupied) ].compact)
  end

  # Puts them back, this Brain's own first: its icon may be in the place of Brain 2's. What did not go back stays in the journal.
  def give_back(aside)
    aside.names_returning
    icon.sweep
    left = follow
    aside.keep_own_icon(left.any? { |reason, _| reason != :icon_clicks } ? "waits" : nil) unless aside.own_icon.in?(%w[ promised made ])
    left += [ give_command(aside) ].compact
    kept = aside.icons.keys
    back = kept.map { |path| give_icon(aside, path) }
    left += back.compact
    left + [ (drop_own_icon(aside, alone: kept.any? && back.all?) if aside.own_icon.in?(%w[ promised made ])) ].compact
  end

  private
    def named? = @instance.name == NOW
    def icon = Brain::Launcher::Icon.new(@instance, runner: @computer.runner)

    # What Windows has, or nil when it does not say: the service may not reach it, and the icon's next click does (bin/brain). Asked once, and again after
    # something changed there.
    def windows = (@windows ||= [ (ask_windows if @instance.wsl?) ]).first

    def ask_windows
      @live ? icon.windows : icon.windows_seen
    rescue Brain::Launcher::Icon::Error, SystemCallError
      nil
    end

    # The names this Brain's own icon goes by, or nil when Windows does not say.
    def own_names = @instance.wsl? ? windows&.ours : icon.there
    def settled?(name) = own_names.then { it.nil? || it.empty? || it == [ name ] }

    # An icon with the name that is not this Brain's, nor the window it opens in.
    def holds_name?(icons)
      icons.any? { it["name"].casecmp?(NOW) && !it["ours"] && !it["window"] } || windows&.others.to_a.include?(NOW)
    end

    def brain2s?(icon) = icon["text"].present? && Brain2::Import.asking { it.icon?(@folder, icon["text"]) }
    def brain2_at?(path) = @computer.icons.any? { it["path"] == path && brain2s?(it) }

    # On the way back the extension may be off, and then nobody can say.
    def back_already?(path) = Brain2::Import.importer && brain2_at?(path)

    # What becomes of this Brain's own in the switch, the name it goes by, and why it stays as it is. `leaving` are Brain 2's, which leave him with this one
    # alone, and `keeps` says that the app has no new name to give it.
    def own_icon(icons, leaving:, keeps:)
      there, his = own_names, icons.find { it["ours"] }
      if there.nil? then :unseen
      elsif there.any? then keeps || there == [ NOW ] ? nil : stuck(NOW, closed: :icon_closed, taken: :icon_blocked, leaving:) || [ :rename, there.first ]
      elsif his then [ :named, his["name"] ]
      elsif @computer.window?(windows) then :window
      else leaving.any? || promised? ? [ :make, keeps ? FIRST : NOW ] : :none
      end
    end

    def promised? = Brain2::Aside.current&.then { it.open? && !it.unread? && it.own_icon == "promised" }

    def stuck(name, closed:, taken:, leaving: [])
      icon.stuck(name, leaving:).first&.then { |_, why| [ nil, nil, [ why == :closed ? closed : taken, nil ] ] }
    end

    # Brain 2's own, those he read of. When it turns out that they are all he has, and he did not read that one of this Brain's is made, they stay.
    def take_icons(aside, read_of)
      now = outward
      late, icons = now.icons.partition { read_of["icons"].to_a.exclude?(it) }
      left = late.map { [ :icon_unnamed, self.class.called(it) ] }
      return left + [ [ :icon_alone, nil ] ] if now.icon == :make && read_of["icon"] != "make" && icons.any?

      aside.keep_own_icon("promised") if now.icon == :make && icons.any?
      stayed = icons.reject { |path| aside.take_icon(path, @computer) { brain2_at?(path) } }
      aside.keep_own_icon(nil) if icons.any? && stayed == icons && aside.own_icon == "promised"
      left + stayed.select { brain2_at?(it) }.map { [ :icon_stays, self.class.called(it) ] }
    end

    # The icon, and the program of the window's address, whose name the browser asks him about. Neither is made where there was none, but for the icon that he
    # read of (`making`), and the block hears of it.
    def follow(making: false)
      @windows = nil
      done = making ? icon.install : icon.follow
      yield if making && done.installed?
      Brain::Launcher::StartLink.new(@instance, runner: @computer.runner).then { it.register if it.address }
      if done&.occupied then [ [ named? ? :icon_blocked : :icon_blocked_back, nil ] ]
      else done.nil? || done.installed? ? [] : [ [ unmoved(making), nil ] ]
      end
    rescue Brain::Launcher::Icon::Error, SystemCallError
      [ [ unmoved(making), nil ] ]
    end

    # Windows may refuse one that is asked for by a service: the icon's next click does it then.
    def unmoved(making)
      if making then :icon_unmade
      elsif @instance.wsl? then :icon_clicks
      else named? ? :icon_closed : :icon_closed_back
      end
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
      if put_command(path, was: link)
        aside.keep_command({ "made" => true }) if kept.key?("made")
        nil
      else
        aside.keep_command(before)
        [ :command_stays, nil ]
      end
    end

    # Whether it is there. A disk that fails once it is in its place did not take it out, and what it was before is not forgotten.
    def put_command(path, was:)
      @computer.put_script(path, @instance.command_path.binread, was:)
      true
    rescue Brain2::Computer::Refused, SystemCallError
      @instance.command_owner(path) == :ours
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
      return [ act, nil ] if act == :command_occupied

      begin
        ours = path.binread if @instance.command_owner(path) == :ours
        case act
        when :give then @computer.put_link(path, aside.command["link"], was: ours)
        when :drop then @computer.home.delete(path.to_s, was: ours)
        end
      rescue Brain2::Computer::Refused, Harness::Refused, SystemCallError
        return [ act == :drop ? :command_undone : :command_kept, nil ] unless command_back(aside) == :back
      end
      aside.keep_command(nil) if act
      nil
    end

    # `leaving` are the places that this Brain's own leaves first.
    def icon_back(aside, path, leaving: [])
      if !aside.icon_here?(path) then @computer.there?(path) ? :back : :icon_lost
      elsif !@computer.there?(path) || leaving.include?(path) then :give
      elsif back_already?(path) then :back
      else @computer.icons.any? { it["path"] == path && it["ours"] } ? :icon_ours_there : :icon_occupied
      end
    end

    # On a Mac the icon's name is its file's, and changing it leaves the place; on Linux the file stays where it is.
    def leaving_places
      return [] unless @instance.macos?

      own = icon
      (own.places - own.stuck(FIRST).map(&:first)).map(&:to_s).select { self.class.called(it) == NOW }
    end

    # The same of this Brain's own on the way back, where one that the switch made goes once Brain 2's is there again. `icons` is what becomes of those.
    def own_icon_back(aside, icons)
      there = own_names
      if aside.own_icon.in?(%w[ promised made ])
        if there.nil? || (there.any? && (icons.empty? || icons.intersect?(%i[ give back ]))) then :drop
        elsif there.any? then :keep
        end
      elsif there.nil? then (:unseen if aside.names?)
      elsif there.any? && there != [ FIRST ] && (aside.open? || aside.own_icon == "waits")
        stuck(FIRST, closed: :icon_closed_back, taken: :icon_blocked_back) || [ :rename, there.first ]
      end
    end

    def give_icon(aside, path)
      case (act = icon_back(aside, path))
      when :icon_occupied, :icon_ours_there then [ act, self.class.called(path) ]
      when :give then [ :icon_kept, self.class.called(path) ] unless aside.give_icon(path, @computer)
      else
        aside.forget_icon(path)
        [ act, self.class.called(path) ] if act == :icon_lost
      end
    end

    # The one that the switch made. While none of Brain 2's is back (`alone`) it stays, and it is his for good when there is nothing left to come back.
    def drop_own_icon(aside, alone:)
      if alone
        aside.keep_own_icon(nil) if aside.icons.empty?
        [ :icon_keeps, nil ] if own_names != []
      else
        icon.remove
        @windows = nil
        gone = own_names == []
        aside.keep_own_icon(gone ? nil : "made")
        [ :icon_undropped, nil ] unless gone
      end
    rescue Brain::Launcher::Icon::Error, SystemCallError
      [ :icon_undropped, nil ]
    end
end
