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
    lines.filter_map do |line|
      Harness::AllowRule.judge(line)
    rescue Harness::Refused
      nil
    end
  end

  # The rules, whole: `rules` are judged before anything is written, and a list Brain already gave back (read) is
  # written as it came. The `agents` folder is Brain's own, so it is closed to 0700 however it was found.
  def write(rules)
    rules = Array(rules).map { Harness::AllowRule.judge(it) }.uniq
    raise Harness::Refused.new(:rules_too_many) if rules.size > RULES_MAX

    @home.write(path, rules.empty? ? "" : "#{rules.join("\n")}\n", was: @home.read(path), mode: 0o600)
    @home.close_folder(self.class.folder(@home))
    rules
  end

  def add(rule)
    write(read + [ Harness::AllowRule.judge(rule) ])
  end

  def remove(rule)
    write(read - [ rule.to_s ])
  end

  # The `agents` folder goes with the token, the last file of Brain's in it (Harness::TokenFile#remove).
  def delete
    @home.delete(path, was: @home.read(path))
  end

  private
    def lines
      content = @home.read(path).to_s
      content.valid_encoding? ? content.lines.map(&:chomp) : []
    end
end
