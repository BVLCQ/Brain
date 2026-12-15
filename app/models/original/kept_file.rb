# An original's attached file, which is never replaced, detached or purged (ADR-0006 §3). Replacing it through a save
# is refused by the record's validation; these calls skip the record and go straight to the attachment.
module Original::KeptFile
  def attach(...)
    record.persisted? && attached? ? refuse : super
  end

  def detach(...) = refuse
  def purge(...) = refuse
  def purge_later(...) = refuse

  private
    def refuse
      raise Brain::Error::Validation.new(I18n.t("originals.refusals.file_kept", code: record.code), field: "file")
    end
end
