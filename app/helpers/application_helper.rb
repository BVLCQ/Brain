module ApplicationHelper
  # What the installed app is called on this computer now: the switch from Brain 2 changes it (B-10, P9-03c).
  def app_name = Brain::AppName.at(Health::Checks.machine.data_dir)
end
