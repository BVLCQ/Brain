# "Ver a demo" (P-17, spec/08 §4, ADR-0031): a separate, throwaway Brain with the bakery's data, in a process, a folder,
# a port and a session of its own, deleted when it closes. Here the owner's Brain starts its supervisor (bin/brain-demo), reads
# what it says and asks it to close; it never signals a process and never deletes a folder itself.
#
# Nothing of a demo is written in the owner's data, not even that one was opened: where it stands is read from the demo's own
# folder (Brain::Demo::Folder), so it is no Run and records no event. Opening and closing are the owner's, in person.
class Demo
  # Where the demos' folders are made, and where what one left is looked for.
  class_attribute :base, default: -> { Dir.tmpdir }
  # The installed release, or a checkout with its assets built: a demo runs in production mode.
  class_attribute :availability, default: -> { !Rails.configuration.x.preview && Rails.public_path.join("assets").directory? }

  # Starts bin/brain-demo in a group of its own, with only the environment named and, for a supervisor, its folder's lock. One that is `held` reads the
  # end of a pipe this process keeps open and never writes in, so it is told when this process ends, however it does.
  class_attribute :spawner, default: ->(argv, env:, log: File::NULL, lock: nil, held: false) {
    input, kept = IO.pipe if held
    begin
      program = Process.detach(Process.spawn(env, *argv, chdir: Rails.root.to_s, unsetenv_others: true, close_others: true, pgroup: true,
        in: input || File::NULL, out: [ log.to_s, File::WRONLY | File::CREAT | File::APPEND, 0o600 ], err: [ :child, :out ], **(lock ? { Brain::Demo::Leash::LOCK_FD => lock } : {})))
      Thread.new(kept) { |pipe| program.join && pipe.close } if held
      program
    ensure
      input&.close
      kept&.close unless program
    end
  }

  class << self
    # Whether this very Brain is the demo.
    def inside? = Rails.configuration.x.demo

    # What reaches past the demo's folder, the owner's files, programs and accounts, asks this first.
    def refuse_inside
      raise Brain::Error::Validation.new(I18n.t("demo.refusals.inside"), field: "base") if inside?
    end

    # The folder of the package this demo previews (`brain extensions preview`), or nil.
    def previewed = (own&.previewed if inside?)

    def available? = !inside? && availability.call

    # Whether Boas-vindas speaks of the demo at all: not in the demo, nor in the preview, which is the bakery already.
    def offered? = !for_show?

    # Whether this very Brain holds the bakery for show, in the demo or the preview: it takes nobody's own records.
    def for_show? = inside? || Rails.configuration.x.preview

    # The demo there is: the one that runs, or else what is left of one that died, which has something to tell. In the demo, itself.
    def current
      return own if inside?

      found = all
      found.find(&:running?) || found.find(&:held?) || found.find(&:state)
    end

    # The demo that runs, or a new one: pressed twice, or from two tabs, it opens one. With `package`, a draft's (Extension::Draft), it is the
    # preview of that: another demo that runs is not it, and is his to close. What is a stranger's ends with this Brain, however that ends.
    def open(package: nil)
      refuse_unless_owner
      raise Brain::Error::Validation.new(I18n.t("demo.refusals.unavailable"), field: "base") unless available?

      one_at_a_time do
        running = all.find(&:running?)
        raise Brain::Error::Validation.new(I18n.t("demo.refusals.another"), field: "base") if running && package && running.previewed_digest != package.digest

        running || start(package)
      end
    end

    # Deletes what demos cut short left, in a process of its own (bin/brain-demo). Brain asks it at each start.
    def sweep
      spawner.call([ *program, "sweep", base.call.to_s, key ], env: Brain::Demo::Environment.passed) if !inside? && all.any?
    end

    def refuse_unless_owner
      raise Brain::Error::ForbiddenPresence, I18n.t("demo.refusals.in_person") unless Current.voice == "owner"
    end

    # Held on the data folder itself, which leaves no file in it, across a look and what it decides.
    def one_at_a_time
      Pathname(Health::Checks.machine.data_dir).open do |folder|
        folder.flock(File::LOCK_EX)
        yield
      end
    end

    private
      def all = Brain::Demo::Folder.all(base: base.call, key:).map { new(it) }
      def key = Brain::Demo::Folder.key(Health::Checks.machine.data_dir)
      # The folder this Brain, the demo, was made in: its data is inside. Any other Brain told it is one has none.
      def own = Brain::Demo::Folder.new(Health::Checks.machine.data_dir.realpath.dirname).then { new(it) if it.proven? }

      def program = [ RbConfig.ruby, Rails.root.join("bin/brain-demo").to_s ]

      def start(package)
        folder, lock = Brain::Demo::Folder.create(base: base.call, key:)
        lay_out(package, folder.package.join(package.name)) if package
        spawner.call([ *program, package ? "preview" : "supervise", folder.path.to_s ], env: Brain::Demo::Environment.supervisor(folder), log: folder.log, lock:, held: package.present?)
        new(folder)
      rescue SystemCallError => error
        Rails.error.report(error, handled: true)
        raise Brain::Error::Validation.new(I18n.t("demo.refusals.no_room"), field: "base")
      ensure
        lock&.close
      end

      # The texts that were judged, never the draft's folder again.
      def lay_out(package, into)
        package.files.each do |path, text|
          into.join(path).dirname.mkpath(mode: 0o700)
          File.write(into.join(path), text, mode: File::WRONLY | File::CREAT | File::EXCL, perm: 0o600)
        end
      end
  end

  def initialize(folder)
    @folder = folder
  end

  delegate :held?, :previewed, :ends_with_brain?, to: :@folder

  # Whose preview it is, and of which files; nil in a demo of the bakery alone.
  def previewed_name = previewed&.basename&.to_s
  def previewed_digest = previewed&.then { Extension::Shelf.digest_at(it) }

  # `preparing`, `ready` or `closing` while a process of it lives. Once none does, whatever ended it (a full disk, kill -9, the
  # computer) and whether or not it could say so: `failed` when it never got ready, `ended` when it was ready and died, and nil
  # when it was closing or its folder is gone, since there is nothing to tell.
  def state
    last = said.fetch("state", "preparing")
    if @folder.asked_to_close? then ("closing" if held?)
    elsif held? then last
    else last == "ready" ? "ended" : "failed"
    end
  end

  def running? = state.in?(%w[ preparing ready ])
  def ready? = state == "ready"

  # What it is doing, or what it failed on: a key of Brain::Demo::Supervisor::STEPS, or `server`; nil before its first step.
  def step = said["step"]
  def ends_at = said["ends_at"]&.then { Current.zone.at(it) }

  # The link that opens the demo signed in, good once (LaunchCode, in the demo's own folder), at the name the owner reached this
  # Brain by: another name of this machine is another site to the browser, which would keep the demo's cookie from it. Pressed
  # twice before the first one is used, it is the same link: a second code would take the place of the first, and any code
  # offered uses up the one that is there.
  def link(host: "127.0.0.1")
    self.class.refuse_unless_owner
    self.class.refuse_inside
    return unless ready?

    door = Door.new(data_dir: @folder.data, launch_code_path: @folder.data.join(LaunchCode::FILE_NAME), base_url: "http://#{host}:#{said.fetch("port")}")
    handoff = Brain::Launcher::Handoff.new(door)
    handoff.link(self.class.one_at_a_time { waiting_code || handoff.mint })
  end

  # Its supervisor stops it and deletes its folder (Brain::Demo::Supervisor#call); one that has none left is swept.
  def close
    self.class.refuse_unless_owner
    held? ? @folder.ask_to_close : self.class.sweep
  end

  # What the launcher's handoff asks of an instance.
  Door = Data.define(:data_dir, :launch_code_path, :base_url)
  private_constant :Door

  private
    def said = @folder.status

    def waiting_code
      @folder.data.join(LaunchCode::FILE_NAME).read.presence
    rescue Errno::ENOENT
      nil
    end
end
