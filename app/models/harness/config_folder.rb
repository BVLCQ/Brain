# The config folder a registration may name (spec/07 §6, Brain 2 2.68.0): the agent's own settings folder for a
# separate login, such as Claude Code's `CLAUDE_CONFIG_DIR`. Empty means the agent's default account. The owner types
# it, so it is judged before anything uses it:
#
# - `~` stands for the home; anything else must be an absolute path;
# - it must be a folder that exists, whose real path is inside the home and is not the home itself, so a link that
#   leads out of the home is refused;
# - it is neither Brain's data folder nor the folder Brain keeps its CLI's config and the agents' tokens in, nor inside
#   or around either.
#
# What it returns is the real path, the one every run, probe and registration then uses.
module Harness::ConfigFolder
  MAX_LENGTH, UNPRINTABLE = LocalFolder::MAX_LENGTH, LocalFolder::UNPRINTABLE

  extend self

  # `data_dir` is Brain's data folder (Brain::Launcher::Instance#data_dir). It is required, so the check against it is
  # never skipped.
  def judge(text, home:, data_dir:)
    raise ArgumentError, "Brain's data folder is required" if data_dir.to_s.empty?

    path = LocalFolder.address(text, home: home.root) { refuse :config_folder_invalid }
    if path.nil?
      ""
    else
      real = LocalFolder.real(path)
      refuse :config_folder_missing unless real && File.directory?(real)
      refuse :config_folder_outside_home unless home.inside?(real)
      refuse :config_folder_brain if [ data_dir, Harness::TokenFile.folder(home) ].any? { overlaps?(real, it) }

      real
    end
  end

  private
    # Whether one folder is the other or holds it. A folder Brain has not made yet is judged by its path.
    def overlaps?(real, other)
      other = File.exist?(other.to_s) ? File.realpath(other.to_s) : File.expand_path(other.to_s)
      real == other || real.start_with?("#{other}/") || other.start_with?("#{real}/")
    end

    def refuse(reason)
      raise Harness::Refused.new(reason)
    end
end
