# The memory server's update (P5-10g, spec/05 §1): the job behind Atualizar, in four steps. First the archive: the
# memory bank is exported and its archive kept in the data folder, the knowledge bank's listing beside it, and only then
# is the pinned image pulled and the server recreated on it; last both banks are checked document by document. Every
# step finds its own work done, so a run a restart interrupted continues at its step.
#
# A failure after the recreate takes the way back inside the step that failed: the previous image is started again, the
# memory bank is restored from the archive, into a fresh bank through an anchor (the server never restores onto a bank
# that exists), and the knowledge bank from Brain's own record. The step still fails, in words that say what came back.
#
# The bank is never deleted on the strength of a file nobody checked (the driver's D1): before the delete, the previous
# image is up and healthy, and the archive on disk is whole, its length the size the server announced and its end
# records those of a ZIP. A run that fails keeps its archives and says where they are (Q-49 A: nothing is emptied by
# itself). Nothing on the server changes before step 2, so a failure in step 1 costs the time only.
#
# Every call goes through the memory contract (Brain::Extensions::MemoryProvider): the server's own shape, the
# operation, the download and the anchor, stays in the extension.
class Memory::Update
  # Under the data folder: a folder a run, by its id, with the archive and the knowledge listing (0600, written whole
  # then renamed). Kept until the next update that succeeds (spec/05 §1).
  ARCHIVES = "memory-archives"
  ARCHIVE = "memory.zip"
  LISTING = "knowledge.json"

  # The scratch bank a restore's operation is recorded against, named for the run.
  ANCHOR = "brain-restauro-"

  # The most an archive may be while it streams. The restore posts it whole, as the server takes an upload, so the
  # ceiling is what one request may carry: a bank of text documents is a few kilobytes a document.
  ARCHIVE_LIMIT = 256.megabytes

  # How long the server may take on an operation (an export, an import), read every POLL seconds.
  OPERATION_WAIT = 900

  # The states of an operation that go on.
  UNFINISHED = %w[ pending processing ].freeze

  # The records a ZIP ends by: the end-of-central-directory record, and the headers of the central directory it names.
  ZIP_END = "PK\x05\x06".b
  ZIP_ENTRY = "PK\x01\x02".b
  ZIP_COMMENT_MAX = 65_535
  ZIP_MOST = 65_535

  Unavailable = Brain::Extensions::MemoryProvider::Unavailable

  # The server answered, and the banks are not what they were before: the way back.
  class Mismatch < StandardError; end

  def initialize(run, runtime: Memory::Runtime.new)
    @run = run
    @runtime = runtime
    @provider = Memory.provider&.attributes&.fetch(:provider)&.constantize
  end

  # Whether a file is a whole ZIP, read from its own end records and with no gem (the one ZIP gem in the lock is a test
  # group's, absent from the Brain the owner runs): the end-of-central-directory record is found at the end of the file
  # and ends it, the central directory runs up to it and lists as many entries as the record says, and it is the only
  # volume. An archive of more than 65 535 entries (ZIP64) reads as not whole, and the update stops before anything
  # changes.
  def self.whole_zip?(path)
    size = path.size
    return false if size < 22

    File.open(path, "rb") do |file|
      file.seek(-[ size, 22 + ZIP_COMMENT_MAX ].min, IO::SEEK_END)
      tail = file.read
      record = tail.rindex(ZIP_END) or return false
      # A signature at the very end with less than a record after it is a cut archive, not a record: false, in words.
      return false unless tail.bytesize >= record + 22

      disk, directory_disk, here, total, directory_size, directory_at, comment = tail[record + 4, 18]&.unpack("v4V2v")
      return false unless disk.zero? && directory_disk.zero? && here == total
      return false unless size - tail.bytesize + record + 22 + comment == size
      return false unless total < ZIP_MOST && directory_size < 0xFFFFFFFF && directory_at < 0xFFFFFFFF

      file.pos = directory_at
      directory = file.read(directory_size)
      return false unless directory&.bytesize == directory_size && directory_at + directory_size == size - tail.bytesize + record

      entries, at = 0, 0
      while at < directory_size
        return false unless directory[at, 4] == ZIP_ENTRY && at + 46 <= directory_size

        name, extra, entry_comment = directory[at + 28, 6].unpack("v3")
        at += 46 + name + extra + entry_comment
        entries += 1
      end
      at == directory_size && entries == total
    end
  rescue SystemCallError
    false
  end

  # --- 1. The archive
  #
  # Asks the server what it holds before anything changes, queues the export and waits for it, streams the archive into
  # the data folder written whole then renamed and checks it where it landed, and keeps the knowledge bank's listing
  # beside it: its texts are Brain's own, and the server's copy is a cache. A server that is not the one written down, or an empty bank where
  # Brain counts documents, has no copy to give (#406). First the archives of the updates that
  # succeeded before the last one go, and the anchors runs that are over left; a failed run's archives never do. A
  # failure here changes nothing on the server.
  def export
    refuse_presence!
    raise Run::Failure, I18n.t("memory.runtime.failures.memory_off") unless @provider
    if (stray = @runtime.stray)
      raise Run::Failure, export_failed(I18n.t(stray, scope: "runs.kinds.memory_update.causes"))
    end

    sweep_archives
    forget_dead_anchors

    listing = @provider.knowledge_listing("knowledge")
    before = { "memory" => @provider.bank_documents("memory").size, "knowledge" => listing.map { it["document_id"] }.size }
    if before["memory"].zero? && Memory::Document.told.exists?(bank: "memory")
      raise Run::Failure, export_failed(I18n.t("runs.kinds.memory_update.causes.empty_copy"))
    end

    operation = await("memory", @provider.transfer_export("memory"))
    raise Run::Failure, export_failed(operation_cause(operation)) unless operation["status"] == "completed"

    byte_size = operation.dig("result_metadata", "byte_size")&.to_i
    write(archive_path) { |into| @provider.transfer_download(operation.dig("result_metadata", "download_url"), into:, limit: ARCHIVE_LIMIT) }
    check_archive!(byte_size)
    write(listing_path) { |file| file.write(JSON.pretty_generate(bank: "knowledge", documents: listing)) }

    @run.record_update("before" => before, "image_before" => @runtime.state.image, "byte_size" => byte_size,
      "sha256" => Digest::SHA256.file(archive_path).hexdigest, "folder" => folder.to_s)
    I18n.t("runs.kinds.memory_update.results.export", memory: before["memory"], knowledge: before["knowledge"])
  rescue Unavailable, Outbound::TooLarge => error
    raise Run::Failure, export_failed(error.is_a?(Outbound::TooLarge) ? I18n.t("runs.kinds.memory_update.causes.archive_too_large") : error.message)
  end

  # --- 2. The image
  #
  # Pulls the image this Brain pins, by name: never `current_image`, the one the server already runs (spec/05 §1).
  def pull
    @runtime.pull_image(image: Memory::Runtime::Compose::PINNED_IMAGE)
    nil
  end

  # --- 3. The server
  #
  # Recreates the server on the pin; the runtime records the image it ran as the way back. From here a failure takes
  # the way back inside the step.
  def server
    restore_on_failure("server") { @runtime.start_server(recreate: true, image: Memory::Runtime::Compose::PINNED_IMAGE) }
    nil
  end

  # --- 4. The verify
  #
  # Health, then both banks document by document: every id Brain keeps is on the server, and the counts are those from
  # before. Equal, the update is done; otherwise the way back.
  def verify
    restore_on_failure("verify") do
      @runtime.check("health")
      memory, knowledge = @provider.bank_documents("memory"), knowledge_ids

      if missing_from(memory, "memory").empty? && missing_from(knowledge, "knowledge").empty? &&
          memory.size == journal.fetch("before", {}).fetch("memory", memory.size) &&
          knowledge.size == journal.fetch("before", {}).fetch("knowledge", knowledge.size)
        I18n.t("runs.kinds.memory_update.results.verify", memory: memory.size, knowledge: knowledge.size)
      else
        raise Mismatch
      end
    end
  end

  private
    # (§5) An unattended run or an agent alone is refused before anything is exported, as the starter refuses it: the
    # policy refuses the start, and a retry or a resume in another voice finds this.
    def refuse_presence!
      if Current.presence == "unattended"
        raise Brain::Error::ForbiddenPresence, I18n.t("events.refusals.unattended", action: "memory_updated")
      elsif !Current.owner_voice?
        raise Brain::Error::GateRequired, I18n.t("memory.update.owner_required")
      end
    end

    # The archives of the updates that succeeded before the last successful one go (spec/05 §1): a failed run's never
    # do, the last successful update's stays, and a folder no run of this kind can be blamed for is never touched.
    def sweep_archives
      last = Run.where(kind: "memory_update", status: Run::STATUSES[:succeeded]).maximum(:id)
      return if last.nil? || !folder.dirname.exist?

      folder.dirname.children.each do |path|
        id = Integer(path.basename.to_s, exception: false)
        next unless id && id < last && Run.where(id:, kind: "memory_update", status: Run::STATUSES[:succeeded]).exists?

        FileUtils.rm_rf(path)
      end
    end

    # An anchor a run that is over left (its restore was cut short), by the run's name; a run still under way keeps its own.
    def forget_dead_anchors
      Run.where(kind: "memory_update").where.not(id: @run.id).where.not(status: Run::STATUSES.values_at(:queued, :running))
        .pluck(:id).each { delete_bank!("#{ANCHOR}#{it}") }
    end

    # Reads the operation every POLL seconds until it is no longer pending or processing, and answers it; one still
    # unfinished at the deadline comes back as it is, and the caller words it.
    def await(recorded_on, operation_id)
      operation = nil
      (OPERATION_WAIT / Memory::Runtime::POLL).times do
        operation = @provider.transfer_operation(recorded_on, operation_id)
        break unless UNFINISHED.include?(operation["status"])

        @runtime.machine.pause(Memory::Runtime::POLL)
      end
      operation
    end

    # Why an operation did not end as wanted, in words: the server's own when it failed, a plain sentence otherwise.
    def operation_cause(operation)
      if UNFINISHED.include?(operation["status"])
        I18n.t("runs.kinds.memory_update.causes.operation_unfinished")
      else
        operation["error_message"].presence&.then { without_period(it) } || I18n.t("runs.kinds.memory_update.causes.operation_failed")
      end
    end

    # (D2) The archive is checked where it landed: its length is the size the server announced, and it opens as a ZIP. A
    # mismatch fails the step here, where nothing on the server has changed.
    def check_archive!(byte_size)
      unless byte_size&.positive? && archive_path.size == byte_size && self.class.whole_zip?(archive_path)
        raise Run::Failure, export_failed(not_whole)
      end
    end

    # (§3.2) Runs a step of the way forward, and when anything in it fails, takes the way back inside the step, so the
    # journal shows the failure where it happened: the step fails with the words of what came back.
    def restore_on_failure(step)
      yield
    rescue StandardError => failure
      take_the_way_back(step, cause: cause_of(failure))
    end

    # The previous image up and healthy first, and nothing else if it did not come up (Q-49 A: the words say where the
    # archives are, and nothing is emptied by itself); then the memory bank from the archive and the knowledge bank from
    # Brain's record; then the step's words. A failure of the restore itself keeps the archives and says so, naming the
    # embeddings provider the restore recomputes the vectors with (the server re-embeds as it imports).
    def take_the_way_back(step, cause:)
      previous = journal["image_before"].presence

      begin
        @runtime.start_server(rollback: true, **({ image: previous } if previous))
        @runtime.check("health")
      rescue StandardError => not_up
        raise Run::Failure, words(:restore_failed, step: place(step), cause: cause_of(not_up))
      end

      begin
        memory = restore_memory_bank_from_archive!
        knowledge = restore_knowledge_unless_whole
      rescue StandardError => failed
        raise Run::Failure, words(:restore_failed, step: place(step), cause: cause_of(failed))
      end
      raise Run::Failure, words(:rolled_back, step: place(step), memory:, knowledge:)
    end

    # (§3.2, F1) The memory bank, back from the archive into a fresh bank: the server refuses a restore onto a bank that
    # exists, so the bank is deleted, the import is posted against an anchor the run owns and read on the anchor until it
    # ends, and the documents are recounted by id against the count before. The anchor goes after.
    def restore_memory_bank_from_archive!
      anchor = "#{ANCHOR}#{@run.id}"
      @provider.create_anchor(anchor)
      delete_bank!("memory")
      operation = await(anchor, @provider.transfer_restore(anchor, archive_path.binread, target_bank: "memory"))
      raise Run::Failure, operation_cause(operation) unless operation["status"] == "completed"

      restored = @provider.bank_documents("memory")
      raise Mismatch unless missing_from(restored, "memory").empty? && restored.size == journal.fetch("before")["memory"]

      settle_bank
      delete_bank!(anchor)
      restored.size
    end

    # The bank comes back with the settings it had as it was exported, and he may have left full mode since: the LLM reads by his yes of
    # now (Memory::Reading). The memory is back all the same if the server refuses them; the sync settles them before it sends anything.
    def settle_bank
      Memory::Reading.new(provider: @provider).settle
    rescue Brain::Extensions::MemoryProvider::Unavailable => error
      Rails.error.report(error, handled: true, context: { memory_update: true })
    end

    # (D3) The one place a bank is deleted from the memory server: a later reader must not find a second. The memory bank
    # only after the two proofs (D1); an anchor is Brain's own scratch bank, deleted with none.
    def delete_bank!(bank)
      prove_restore_safe! if bank.to_s == "memory"
      @provider.delete_bank(bank)
    end

    # (D1) Two things, in this order, before the memory bank is deleted: the previous image is up and healthy (the
    # rollback came back and the health check answers; if not, nothing else runs and the bank stays), and the archive on
    # disk is whole (its length is the size the server announced, and it opens as a ZIP). A file that fails either is
    # never restored from nor deleted against: the words say the archive is not whole and where it is.
    def prove_restore_safe!
      @runtime.check("health")
      unless journal["byte_size"]&.positive? && archive_path.size == journal["byte_size"] && self.class.whole_zip?(archive_path)
        raise Run::Failure, not_whole
      end
    end

    # (§3.2, F2) The knowledge bank: Brain's record is the source and the server's copy a cache of verbatim texts, so
    # when it is gone or differs every document is sent again (Memory::Sync), and its count is read back.
    def restore_knowledge_unless_whole
      held = knowledge_ids
      whole = missing_from(held, "knowledge").empty? && held.size == journal.fetch("before")["knowledge"]
      Memory::Sync.new.restore_knowledge unless whole
      knowledge_ids.size
    end

    # The ids Brain keeps in a bank, as the server names them.
    def brain_ids(bank)
      Memory::Corpus.new.documents.select { it.bank == bank }.map(&:id)
    end

    # The ids Brain keeps in a bank that the server's listing does not hold.
    def missing_from(server_ids, bank)
      brain_ids(bank) - server_ids
    end

    def knowledge_ids
      @provider.knowledge_listing("knowledge").map { it["document_id"] }
    end

    # The cause in words: a failure's own (Brain's words, or the server's message), an unexpected error's a plain sentence.
    # A cause is a sentence's middle: the words around it close the sentence, so a cause that came closed loses its
    # period (the server's refusals and the runtime's failures come closed; "…(HTTP 503).." was the review's finding).
    def without_period(message) = message.to_s.chomp(".")

    def cause_of(failure)
      case failure
      when Mismatch then I18n.t("runs.kinds.memory_update.causes.mismatch")
      when Run::Failure, Unavailable, Outbound::TooLarge then without_period(failure.message)
      else I18n.t("runs.kinds.memory_update.causes.unexpected")
      end
    end

    # Writes a file whole, then renamed into place, as the runtime's state is written (pitfall 11): a draft beside it,
    # in binary mode (the archive's bytes are not text), synced, renamed, the folder synced after. A write cut short
    # is never taken for the file.
    def write(path)
      path.dirname.mkpath
      draft = path.sub_ext(".#{SecureRandom.hex(8)}.part")
      File.open(draft, File::WRONLY | File::CREAT | File::EXCL, 0o600) do |file|
        file.binmode
        yield file
        file.fsync
      end
      File.rename(draft, path)
      File.open(path.dirname, &:fsync)
    ensure
      FileUtils.rm_f(draft) if draft
    end

    def export_failed(cause) = I18n.t("runs.kinds.memory_update.failures.export_failed", cause:)
    def not_whole = I18n.t("runs.kinds.memory_update.failures.archive_not_whole", where: "#{ARCHIVES}/#{@run.id}/#{ARCHIVE}")
    def place(step) = I18n.t("runs.kinds.memory_update.places.#{step}")

    # The restore's words: the embeddings the import recomputes the vectors with, the vendor the owner chose for the
    # slot (the same name the Provedores card shows).
    def words(key, **)
      I18n.t("runs.kinds.memory_update.failures.#{key}", embeddings: MemorySetup.current.vendor("embeddings")&.name, **)
    end

    def journal
      @run.arguments["update"] || {}
    end

    def folder
      @runtime.machine.data_dir.join(ARCHIVES, @run.id.to_s)
    end

    def archive_path
      folder.join(ARCHIVE)
    end

    def listing_path
      folder.join(LISTING)
    end
end
