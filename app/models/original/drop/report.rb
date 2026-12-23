# What a drop, or the undo of a move, tells the owner beyond the toast's one line, kept on the server while the redirect
# goes round: fifty paths do not fit the session's cookie, so the flash carries only this id (P3-12). It is the owner's alone
# (0600) and read once, since it holds the paths of his files; one nobody read goes at the next look at Documentos an hour on.
class Original::Drop::Report
  FOLDER = "relatorios"
  ID = /\A\h{32}\z/
  KEPT_FOR = 1.hour

  class << self
    # Its id; nil when the disk refuses it, and the toast's line still says the counts.
    def keep(lists)
      sweep
      id = SecureRandom.hex(16)
      folder.mkpath
      File.open(folder.join(id), File::WRONLY | File::CREAT | File::EXCL, 0o600) { it.write(JSON.generate(lists)) }
      id
    rescue SystemCallError => error
      Rails.error.report(error, handled: true)
      nil
    end

    # The report, which is then gone. Every look at Documentos passes here, so an unread one is swept too.
    def take(id)
      sweep

      if ID.match?(id.to_s) && (file = folder.join(id)).file?
        JSON.parse(file.read).tap { file.delete }
      end
    rescue SystemCallError, JSON::ParserError
      nil
    end

    private
      def folder
        Original::Shelf.workroom.join(FOLDER)
      end

      def sweep
        folder.glob("*").each { it.delete if it.mtime < KEPT_FOR.ago }
      rescue SystemCallError
        nil
      end
  end
end
