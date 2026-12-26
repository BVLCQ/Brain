# The setup's draft (Setup::Draft.define) is a kind of live job defined each time the app is prepared, as the inbox's dump is.
Rails.application.config.to_prepare { Setup::Draft.define }
