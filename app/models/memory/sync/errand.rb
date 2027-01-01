# Whom a sync or a rebuild works for (P5-14): the server it began with, and the job he may cancel, if there is one. A server that is not
# Brain's goes by the name of Brain's bank there, which no two of his choices share; this computer's has none.
#
# Once he moved the memory, or canceled the job, the errand is over: Outbound lets no call of it go (Outbound::Policy), whatever the provider
# was about to send, and nothing it learns is written on the account of the server there is now.
class Memory::Sync::Errand
  # Where a job keeps the server it was started for. With none, this computer's.
  TAG = "server"

  class << self
    def here = MemorySetup.current.server_bank

    # What a new job of the banks is started with.
    def arguments = { TAG => here }.compact

    def of(run) = new(server: run.arguments[TAG], run:)

    # Why a job of the banks is neither started nor taken up again, or nil: the server it was for is not the one there is.
    def strayed(arguments) = (I18n.t("memory.sync.strayed") if arguments.to_h.stringify_keys[TAG] != here)

    # Whether the one at work in this thread is over.
    def over? = !!ActiveSupport::IsolatedExecutionState[:brain_memory_errand]&.over?
  end

  def initialize(server: self.class.here, run: nil)
    @server, @run = server, run
  end

  def at_work
    outer = ActiveSupport::IsolatedExecutionState[:brain_memory_errand]
    ActiveSupport::IsolatedExecutionState[:brain_memory_errand] = self
    yield
  ensure
    ActiveSupport::IsolatedExecutionState[:brain_memory_errand] = outer
  end

  # Whether it is for a server that is not Brain's.
  def elsewhere? = @server.present?

  def over? = moved? || canceled?

  # Asked of the database each time: he moves it from another thread, or another process.
  def moved? = ActiveRecord::Base.uncached { self.class.here } != @server

  def canceled? = @run.present? && Run.uncached { Run.exists?(id: @run.id, status: Run::STATUSES[:canceled]) }
end
