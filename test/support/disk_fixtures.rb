# What comes between two steps of a save on the disk: a hook just before or after a call, as a full disk, another program
# or a crash would come, and a spy on what is flushed, and when.
module DiskFixtures
  # A teardown that fails (a locked database) must not leave a test's fake full disk to the next one.
  def after_teardown
    super
  ensure
    Seam::HOOKS.clear
  end

  # Runs the block once, just before the next call of `method` on `object` (File, IO…), as an editor, another
  # program or a crash would come between two steps.
  def just_before(object, method, &block)
    Seam.on(object, method, &block)
  end

  # The same, once that call has answered.
  def just_after(object, method, &block)
    Seam.on(object, method, after: true, &block)
  end

  # The flushes of the originals' files, noting what reached the disk and in what order, among whatever else a test notes
  # in `log`.
  class DurableSpy < Brain::Updater::Durable
    attr_reader :log

    def initialize(log = [])
      super()
      @log = log
    end

    def file(path)
      log << [ :file, path.to_s ]
      super
    end

    def dir(path)
      log << [ :dir, path.to_s ]
      super
    end
  end

  def with_durable(spy)
    before, Original::Shelf.durable = Original::Shelf.durable, spy
    yield spy
  ensure
    Original::Shelf.durable = before
  end

  # Where an original's file is on the disk.
  def stored(original)
    Pathname(ActiveStorage::Blob.service.path_for(original.file.key))
  end

  # Every file under the originals' folder, Brain's own corner included.
  def stored_files
    Pathname(ActiveStorage::Blob.service.root).glob("**/*", File::FNM_DOTMATCH).select(&:file?).map(&:to_s).sort
  end

  # The hooks `just_before` and `just_after` set: each singleton method is wrapped once, and calls its hook while it has
  # one. A test's hooks go with it.
  module Seam
    HOOKS, WRAPPED = {}, Set.new

    def self.on(object, method, after: false, &block)
      HOOKS[[ object, method, after ]] = block
      return unless WRAPPED.add?([ object, method ])

      object.singleton_class.prepend(Module.new do
        define_method(method) do |*args, **options, &inner|
          HOOKS.delete([ object, method, false ])&.call(*args)
          super(*args, **options, &inner).tap { HOOKS.delete([ object, method, true ])&.call(*args) }
        end
      end)
    end
  end
end
