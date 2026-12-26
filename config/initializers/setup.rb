# The setup's check of the computer (Setup::MachineCheck) is defined each time the app is prepared, as the other live jobs are
# (config/initializers/connections.rb).
Rails.application.config.to_prepare { Setup::MachineCheck.define }
