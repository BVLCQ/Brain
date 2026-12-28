# Taking an approved payload to his calendar (Doors::Calendar::Sending), and making a folder on his Drive (Doors::Folder::Sending), are
# kinds of live job defined each time the app is prepared.
Rails.application.config.to_prepare { [ Doors::Calendar::Sending, Doors::Folder::Sending, Doors::OnePager::Sending, Doors::Copy::Sending ].each(&:define) }
