# Where the files of one record's exports go on this computer (P6-04; ADR-0029 items 13 and 26): the folder he chose for it alone,
# where they have the names C-09 gives them (`brain-goal.md`), or the general one, which every record shares, so there the names
# say which it is (`brain-goal-1.md`).
class Export::Place < Data.define(:kind, :code, :folder, :own)
  # Where the next export of the record goes.
  def self.of(kind, code)
    own = kind.own_folder(code)
    new(kind: kind.key, code:, folder: Export::Folder.at(own || Export::Defaults.current.folder), own: own.present?)
  end

  def own? = own
  def name = Export.file_name(kind, (code unless own))
  def mark = folder.stored&.then { Digest::SHA256.hexdigest(it) }

  # The exports that share these files. The name counts beside the folder: one that was a goal's may be the general one by now.
  def versions = in_folder.where(subject_code: code)

  # Said before the shelf refuses the file as one that is not this record's: the other goal had this folder before.
  def refuse_another_records
    other = in_folder.where.not(subject_code: code).standing if own
    if other && other.digests.keys.any? { folder.path.join("#{name}.#{it}").exist? }
      raise Export::Refused.new(:other_goals, code: other.subject_code)
    end
  end

  def ==(other) = other.is_a?(self.class) && [ kind, code, own, mark ] == [ other.kind, other.code, other.own, other.mark ]

  private
    def in_folder
      Export.where(kind:).where("json_extract(destinations, '$.local.folder') IS ?", mark)
        .where("json_extract(destinations, '$.local.name') IS ?", (name if own))
    end
end
