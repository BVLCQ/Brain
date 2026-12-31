# What a system test looks at is the screen, so a flush asks the disk for nothing while one runs: on a machine that four suites share, a
# single one took ten seconds, as long as a test waits for an answer. The flushes and their order are DurableTest's and each writer's own.
module UnflushedDisk
  mattr_accessor :on, default: false

  def sync(io) = UnflushedDisk.on || super

  module Case
    extend ActiveSupport::Concern

    included do
      setup { UnflushedDisk.on = true }
      teardown { UnflushedDisk.on = false }
    end
  end
end
Brain::Updater::Durable.prepend(UnflushedDisk)
