# Importing a Brain 2 from the app (Brain2::Import.define) is a kind of live job defined each time the app is prepared.
Rails.application.config.to_prepare { Brain2::Import.define }
