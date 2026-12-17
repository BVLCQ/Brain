# Native local extensions in tests (N-06, spec/11 §8): the bakery's fixtures copied into the scratch data folder's
# extensions-dev (test_helper points Brain::NativeExtensions there), a fresh one written when a test requires its code in
# this process (a class is defined once per process, so each such test needs its own name), and a checker that answers
# as the throwaway process would, recording what it was asked.
module NativeFixtures
  FIXTURES = Rails.root.join("test/fixtures/files/native_extensions")
  OK = Brain::NativeExtensions::Check::Result.new(ok: true)

  extend ActiveSupport::Concern

  included do
    setup do
      # The folder's check judges modes (Folder#owned?), so what a test makes has the modes a checkout gives, whatever
      # the umask of the machine running the suite (a CI container may run with 000 or 002). One test runs at a time in
      # each process of the suite, so the process's umask is this test's alone.
      @umask = File.umask(0o022)
      @default_checker = Extension::Natives.checker
      @checks = []
      @check_answers = {}
      Extension::Natives.checker = lambda do |mode, name, release: Rails.root|
        @checks << [ mode, name, release.to_s ]
        @check_answers.fetch([ mode, name ]) { @check_answers.fetch(name, OK) }
      end
    end

    teardown do
      Extension::Natives.checker = @default_checker
      File.umask(@umask) if @umask
    end
  end

  def native_root = Brain::NativeExtensions.root

  def native_state = Brain::NativeExtensions.state

  # A fixture, copied whole, with the modes a checkout gives (no group or world write), the folders above it included.
  def place_native(name, as: name)
    native_root.mkpath
    native_root.chmod(0o755)
    FileUtils.cp_r(FIXTURES.join(name), native_root.join(as))
    settle_modes(native_root.join(as))
  end

  # A native extension written for this test alone: `engine` is the body of its Engine class.
  def write_native(name, engine: "def self.register_points(ext)\nend", top: "", manifest: {})
    dir = native_root.join(name).tap(&:mkpath)
    dir.join("extension.yml").write({ "name" => name, "version" => "1.0.0", "requires_brain" => ">=3.0 <4", "title" => "Forno #{name}" }.merge(manifest).to_yaml)
    dir.join("lib", name).mkpath
    dir.join("lib", name, "engine.rb").write(<<~RUBY)
      #{top}
      module #{name.camelize}
        class Engine < ::Rails::Engine
          #{engine}
        end
      end
    RUBY
    native_root.chmod(0o755)
    settle_modes(dir)
  end

  # The modes a checkout gives: folders 0755, files 0644.
  def settle_modes(dir)
    [ dir, *dir.glob("**/*") ].each { it.chmod(it.directory? ? 0o755 : 0o644) }
    dir
  end

  def fail_check(name, reason, detail = nil, mode: nil)
    result = Brain::NativeExtensions::Check::Result.new(ok: false, reason:, detail:)
    mode ? @check_answers[[ mode, name ]] = result : @check_answers[name] = result
  end

  def developer_mode_on
    acting_as(:owner) { Preference.current.turn_on_developer_mode(typed: "ok") }
  end
end
