# Sending an export to Drive (Export::Drive.define) is a kind of live job defined each time the app is prepared.
Rails.application.config.to_prepare { Export::Drive.define }
