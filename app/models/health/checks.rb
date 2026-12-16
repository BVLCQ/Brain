# Saúde's checks (B-07, spec/08 §6), the port of Brain 2's `doctor`: one finding per check, with its level (ok, aviso or
# erro) and its cause in plain words, never a path or a command (L-07). Configurações › Saúde lists them (P2-11), and
# P8-07 brings the rest of the checks and their fixes.
module Health::Checks
  # `label` names an extension's check, from its own locale; the Core's are named in Saúde's own.
  Finding = Data.define(:check, :level, :cause, :label) do
    def initialize(label: nil, **)
      super
    end
  end

  extend self

  # The Core's checks, then those of the extensions that are on (spec/11 §3, P2-12).
  def all
    [ originals, *extensions ]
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

  # Each extension's check answers a HealthFinding; one that fails is itself an error on Saúde, never a broken page.
  def extensions
    Brain::Extensions.slots(:health_check).map do |entry|
      check, label = "#{entry.extension}.#{entry.key}", I18n.t(entry.attributes[:label])

      begin
        answer = entry.attributes[:with].constantize.call
        Finding.new(check:, level: answer.level, cause: answer.cause, label:)
      rescue StandardError => error
        Rails.error.report(error, handled: true, context: { extension: entry.extension, health_check: entry.key })
        Finding.new(check:, level: "erro", cause: I18n.t("health.checks.extension.failed", extension: entry.extension), label:)
      end
    end
  end

  private
    def finding(check, level, cause = level, **details)
      Finding.new(check: check.to_s, level:, cause: I18n.t(cause, scope: "health.checks.#{check}", **details))
    end
end
