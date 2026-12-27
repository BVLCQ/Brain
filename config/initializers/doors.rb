# Taking an approved payload to his calendar (Doors::Calendar::Sending) is a kind of live job defined each time the app is
# prepared.
Rails.application.config.to_prepare { Doors::Calendar::Sending.define }
