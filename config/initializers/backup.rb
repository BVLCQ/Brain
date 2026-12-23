# The backup's live job (Backup.define) is a kind defined each time the app is prepared, so `Run.start` knows it before
# anything else loads the file, and again after a reload in development.
Rails.application.config.to_prepare { Backup.define }
