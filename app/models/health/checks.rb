# Saúde's checks (B-07, spec/08 §6), the port of Brain 2's `doctor`: one finding per check, with its level (ok, aviso or
# erro) and its cause in plain words, never a path or a command (L-07). Configurações › Saúde lists them (P2-11), and
# P8-07 brings the rest of the checks and their fixes.
module Health::Checks
  Finding = Data.define(:check, :level, :cause)

  extend self

  def all
    [ originals ]
  end

  # P-05: the originals' folder is for looking, not for editing, so a file renamed or moved there by hand is a broken
  # original.
  def originals
    missing = Original.with_missing_file

    if missing.empty?
      finding :originals, "ok"
    else
      finding :originals, "erro", :missing, count: missing.size,
        originals: missing.map { "#{it.code} (#{it.file.filename})" }.to_sentence
    end
  end

  private
    def finding(check, level, cause = level, **details)
      Finding.new(check: check.to_s, level:, cause: I18n.t(cause, scope: [ :health, :checks, check ], **details))
    end
end
