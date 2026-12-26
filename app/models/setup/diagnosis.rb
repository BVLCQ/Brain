# What "Copiar diagnóstico" copies when a job of the setup failed (B-06, Q-68 A): Brain's version and the system, the job's
# steps with how each ended and how long it took, the words of the one that failed, and the installer's last run, as the
# support bundle reads it (Health::SupportBundle). He pastes it wherever he asks for help, so nothing personal is in it.
#
# Brain's own words (labels, states) are written as they are. What came from elsewhere, a message or the installer's file, goes
# through `clean`: every key Brain keeps, by its value, and anything shaped like one; addresses and e-mails; the home folder, as
# `~`, and anybody else's; and the user's name on this computer and the owner's.
class Setup::Diagnosis
  # What reads as a secret, whoever wrote it: a key named beside its value, a Bearer, a known prefix, or a long run of letters and digits.
  SECRETS = [
    /\bBearer\s+\S+/i,
    /[\w-]*(?:key|token|secret|senha|chave|passw(?:or)?d)["']?\s*[=:]\s*\S+/i,
    /\b(?:sk|pk|rk|gh[a-z]|github_pat|glpat|xox[a-z]|hf|gsk|bdk|AKIA|AIza)[-_]?[\w-]{8,}/,
    %r{(?=[\w+/=-]*\d)(?=[\w+/=-]*[A-Za-z])[\w+/=-]{24,}}
  ].freeze
  ADDRESS = %r{\b[a-z][a-z0-9+.-]*://\S+}i
  EMAIL = /[^\s@<>"']+@[^\s@<>"']+/
  HOMES = %r{(?:/(?:Users|home)/|\b[A-Z]:\\Users\\)[^/\\\s"':,;]+}i

  def initialize(run, machine: Health::Checks.machine)
    @run, @machine = run, machine
  end

  def to_s
    [ system, *job, *installer ].join("\n")
  end

  private
    def system
      I18n.t("setup.diagnosis.system", version: Brain::Constants::VERSION, system: clean(@machine.system_name),
        architecture: RbConfig::CONFIG["host_cpu"])
    end

    def job
      steps = @run.steps.to_a
      [ I18n.t("setup.diagnosis.job", title: @run.title, attempt: @run.attempts), *steps.map { "- #{line(it)}" } ]
    end

    def line(step)
      [ step.label, step.state, seconds(step), (clean(step.message) if step.failed? && step.message.present?) ].compact.join(" · ")
    end

    def seconds(step)
      "#{(step.finished_at - step.started_at).round} s" if step.started_at && step.finished_at
    end

    def installer
      if (status = Health::SupportBundle.new(report: nil, machine: @machine).install_status)
        [ I18n.t("setup.diagnosis.installer"), *status.lines(chomp: true).map { "- #{clean(it)}" } ]
      end
    end

    # What nobody sees goes first (Brain::Invisible), so it cannot cut a key in two: colours whole, then each character, a break of
    # line as a space. Then the keys, by their value, before any other rule cuts one.
    def clean(text)
      text = text.to_s.scrub("").tr("\u0085\u2028\u2029\v\f", " ").gsub(/\e\[[0-9;?]*[ -\/]*[@-~]/, "").gsub(Brain::Invisible::HIDDEN, "").squish
      text = replace(text, keys, "key")
      homes.each { text = text.gsub(it, "~") }
      text = text.gsub(HOMES, "~").gsub(ADDRESS, hidden("address")).gsub(EMAIL, hidden("email"))
      SECRETS.each { |shape| text = text.gsub(shape, hidden("key")) }
      names.each { |name| text = text.gsub(/(?<![[:alnum:]])#{Regexp.escape(name)}(?![[:alnum:]])/i, hidden("name")) }
      text
    end

    def replace(text, values, what)
      values.reduce(text) { |rest, value| rest.gsub(value, hidden(what)) }
    end

    def hidden(what)
      I18n.t(what, scope: "setup.diagnosis.hidden")
    end

    def keys
      @keys ||= Credential.all.filter_map { value_of(it) }.sort_by { -it.size }
    end

    # A key this Brain can no longer decrypt (its master key changed) cannot be in what it writes either.
    def value_of(credential)
      credential.value.presence
    rescue ActiveRecord::Encryption::Errors::Base
      nil
    end

    def homes
      @homes ||= [ Dir.home, Memory::Runtime.machine.home.to_s ].uniq.reject { it.in?(%w[ / ]) }.sort_by { -it.size }
    end

    def names
      @names ||= [ Etc.getpwuid&.name, *homes.map { File.basename(it) }, Person.owner&.name, *Profile.pluck(:name) ]
        .compact_blank.uniq.select { it.size > 1 }.sort_by { -it.size }
    end
end
