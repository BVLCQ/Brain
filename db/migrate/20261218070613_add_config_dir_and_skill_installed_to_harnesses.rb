# Connecting agents (F-09, spec/07 §6, P4-08): the agent's own config folder a registration may name (empty is the
# agent's default account), and whether Brain installed the agent skill for it, beside the MCP, CLI and hook flags.
class AddConfigDirAndSkillInstalledToHarnesses < ActiveRecord::Migration[8.1]
  def change
    add_column :harnesses, :config_dir, :string, null: false, default: ""
    add_column :harnesses, :skill_installed, :boolean, null: false, default: false
  end
end
