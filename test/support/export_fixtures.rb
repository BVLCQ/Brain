# Exports of the bakery's first goal, in a folder of this test's own.
module ExportFixtures
  GOAL = "GOAL-91"
  EXTENSIONS = Export::Shelf::EXTENSIONS

  def folder = @folder ||= Export::Folder.default.path

  def chosen_folder
    @chosen ||= Pathname(File.realpath(Dir.mktmpdir("brain-exports-")))
  end

  def after_teardown
    super
  ensure
    if @chosen&.exist?
      @chosen.chmod(0o700)
      @chosen.rmtree
    end
  end

  def place(extension = "md") = folder.join("brain-goal-91.#{extension}")

  # The goal under another title, so each export has bytes of its own.
  def export(title = nil, as: :owner, **options)
    goals(:sem_sustos).update_columns(title:) if title
    acting_as(as) { Export.write(kind: "goal", subject: GOAL, **options) }
  end

  def undo(event, as: :owner) = acting_as(as) { Event.undo_together([ event ]) }.sole
  def exported(export) = export.events.find_by!(action: "export_exported")

  def placed = EXTENSIONS.index_with { place(it).binread if place(it).exist? }
  def kept = folder.join(".previous").glob("*", File::FNM_DOTMATCH).select(&:file?)
  # Everything in the folder and where its bytes are, to say that nothing of it changed.
  def everything = folder.glob("**/*", File::FNM_DOTMATCH).select { it.file? || it.symlink? }.to_h { [ it.to_s, it.symlink? ? it.readlink.to_s : it.binread ] }

  def assert_refused(reason, &)
    error = assert_raises(Export::Refused, &)
    assert_equal reason, error.reason
    assert_no_match(/translation missing|%\{/i, error.message)
    error
  end
end
