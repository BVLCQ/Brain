# The last run of Saúde's checks (spec/08 §6): every finding with the time it ran, kept in the cache so the page, the
# Visão geral line, `brain health --json` and `brain_health` read one run, and "Checar de novo" or a fix runs them again.
# A run older than MAX_AGE runs again on the next read, and so does one from before the last copy ended or its door or folder
# changed: a copy that misses originals is never "ok" here, not even for a quarter of an hour.
class Health::Report
  CACHE_KEY = "health/report"
  MAX_AGE = 15.minutes

  attr_reader :findings

  class << self
    # A read of the database outside the checks' guards is only this one (`Backup.changed_since?`, with the last run still
    # fresh): a page it cannot read is what the checks then say, each in its own row, never a Saúde that does not open —
    # so it falls through to `run`, which guards each check (issue #112).
    def current
      rows = Rails.cache.read(CACHE_KEY)
      at = rows&.first&.dig(:checked_at)

      if at&.after?(MAX_AGE.ago) && !Backup.changed_since?(at)
        new(rows.map { Health::Checks::Finding.new(**it) })
      else
        run
      end
    rescue ActiveRecord::StatementInvalid => error
      Rails.error.report(error, handled: true, context: { health_report: :current })
      run
    end

    # What a check read is another thing now (Memory::Condition): the next read runs them again.
    def forget = Rails.cache.delete(CACHE_KEY)

    # A read command runs under `while_preventing_writes` for a token (Commandable), and this write still goes through:
    # in production Solid Cache writes its own database, as a shard it connects to with `prevent_writes: false` (memory
    # in development, nothing in test). That is intended: the cache is not the domain, and a token's `brain_health`
    # keeps the run fresh for the next reader.
    def run
      new(Health::Checks.all).tap { Rails.cache.write(CACHE_KEY, it.findings.map(&:to_h)) }
    end
  end

  def initialize(findings)
    @findings = findings
  end

  def [](check)
    findings.find { it.check == check.to_s }
  end

  def problems
    findings.select(&:problem?).sort_by { Health::Checks::LEVELS.index(it.level) }
  end

  def in_order
    findings.reject(&:problem?)
  end

  # Runs one check's fix for whoever speaks now (Health::Fix#run), then the checks again. Answers the new report and the
  # fix's event, or nil when the fix found nothing to change. One that is not safe moves or picks between files of his, so he
  # presses it on its card, which says what it does: nobody runs it for him, with his words or without.
  def fix(check)
    finding = self[check]
    repair = finding&.repair or raise Brain::Error::Validation.new(I18n.t("health.fixes.nothing", check: finding&.title || check), field: "check")
    Health::Fix.refuse_unless_his(check) unless repair.safe?

    event = repair.run(Health::Checks.machine)
    [ self.class.run, event ]
  end

  # "Corrigir tudo o que é seguro": the fixes marked safe of the checks that ask for one, never another. One that is refused
  # leaves the others to go on. Answers the new report, the checks now in order and those that are not.
  def fix_safe
    Autonomy::Policy.authorize("owner_act", action: "health.fix_safe")
    tried = problems.select { it.repair&.safe? }.each { attempt(it.repair) }.map(&:check)
    report = self.class.run

    [ report, *tried.partition { !report[it]&.problem? } ]
  end

  private
    def attempt(repair)
      repair.run(Health::Checks.machine)
    rescue Brain::Error::Validation # reported by the fix
      nil
    end
end
