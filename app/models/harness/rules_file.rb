# Where a connected agent's allow rules live (D-09, spec/07 §4): a file only the owner reads (0600, in the 0700 `agents`
# folder beside the CLI's own config and the agent's token, Harness::TokenFile), one rule a line, one file per harness.
# Each rule was granted by the owner's "liberar sempre" on a `permissao` question born from a recorded denial, and is
# judged again (Harness::AllowRule) on the way in and on the way out: a file changed by hand grants nothing it should not.
# A restricted run (Harness::Restriction) puts them in the agent's allow-list. Desconectar removes the file, and
# another config folder or other scopes leave it: the agent is the same (Harness::Permissible).
class Harness::RulesFile
  LINE_MAX = Harness::AllowRule::MAX_LENGTH
  # How many rules one agent may hold: an allow-list of thousands is a file nobody reads.
  RULES_MAX = 200

  def self.folder(home)
    Harness::TokenFile.folder(home)
  end

  def initialize(slug:, home:)
    raise Harness::Refused.new(:unknown_agent) unless slug.to_s.length <= Harness::TokenFile::SLUG_MAX && Harness::TokenFile::SLUG.match?(slug.to_s)

    @slug, @home = slug.to_s, home
  end

  def path
    File.join(self.class.folder(@home), "#{@slug}.rules")
  end

  # The rules the agent holds, each judged; an empty list when there is no file. A line that is not a rule Brain would
  # grant is left out, never run with.
  def read
    judged(path)
  end

  # Those it runs with, and those a restore set aside: what a restore can bring back.
  def held = read | aside

  # The rules, whole: `rules` are judged before anything is written, and a list Brain already gave back (read) is
  # written as it came. The `agents` folder is Brain's own, so it is closed to 0700 however it was found.
  def write(rules)
    rules = Array(rules).map { Harness::AllowRule.judge(it) }.uniq
    raise Harness::Refused.new(:rules_too_many) if rules.size > RULES_MAX

    @home.write(path, rules.empty? ? "" : "#{rules.join("\n")}\n", was: @home.read(path), mode: 0o600)
    @home.close_folder(self.class.folder(@home))
    rules
  end

  # Granted here, it is this Brain's: what a restore set aside of it goes, so one taken out by hand later does not come back.
  def add(rule)
    write(read + [ Harness::AllowRule.judge(rule) ]).tap { set_aside(aside - [ rule.to_s ]) }
  end

  def remove(rule)
    set_aside(aside - [ rule.to_s ])
    write(read - [ rule.to_s ])
  end

  # The `agents` folder goes with the token, the last file of Brain's in it (Harness::TokenFile#remove).
  def delete = @home.delete(path, was: @home.read(path))

  # What a restore set aside goes too, or it would come back with the Brain that granted it.
  def delete_aside = @home.delete(aside_path, was: @home.read(aside_path))

  # Whether a rule may wait there: a file nobody can read may hold one.
  def aside?
    aside.any?
  rescue Harness::Refused
    true
  end

  # After a restore (Backup::Restore::Beside): of the rules Brain knows of (`known`; nil for all), those not `granted` in the Brain
  # that is live are set aside, in a file nothing runs with, and one that was set aside and is granted comes back.
  def follow(granted:, known:)
    held = self.held
    off = (known ? held & (known | aside) : held) - granted
    # Aside before it leaves the file, and out of there only once it is back: a cut in between loses none.
    set_aside(aside | off)
    write(held - off) unless read == held - off
    set_aside(off)
  end

  private
    def aside_path = "#{path}-aside"
    def aside = judged(aside_path)

    def set_aside(rules)
      @home.write(aside_path, rules.map { "#{it}\n" }.join, was: @home.read(aside_path), mode: 0o600) unless rules == aside
    end

    def judged(path)
      content = @home.read(path).to_s
      (content.valid_encoding? ? content.lines.map(&:chomp) : []).filter_map do |line|
        Harness::AllowRule.judge(line)
      rescue Harness::Refused
        nil
      end
    end
end
