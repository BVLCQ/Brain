# How the server that is not Brain's stands (P5-14), by what the watch saw last (`Memory::OtherServer.watch`) and by Brain's own account
# of what it sent: nothing is asked of the server, so a page or Saúde never waits for one that is away.
class Memory::OtherServer::Standing
  def initialize(note: Memory::Runtime.new.state.watch, setup: MemorySetup.current)
    @note, @setup = note, setup
  end

  # What it answered when that was not good, a key of `memory.other_server.troubles`, or nil.
  def problem = @note["other"].presence_in(Memory::OtherServer::ANSWERS)

  def since = @note["since"]&.then { Time.zone.parse(it.to_s) }

  def filling? = problem.nil? && waiting.positive?

  # How many documents it does not have as they are now, of how many. Read when it is asked for: every text is built for it.
  def waiting = @waiting ||= sync.missing.values.sum

  def total = @total ||= corpus.documents.size

  def sent = total - waiting

  def to_s = (I18n.t(problem, scope: "memory.other_server.troubles", host: @setup.server_host) if problem)

  private
    def corpus = @corpus ||= Memory::Corpus.new
    def sync = Memory::Sync.new(corpus:)
end
