# The inbox's dump (InboxDump.define) is a kind of live job defined each time the app is prepared, so `Run.start` knows
# it before anything references its file, and again after a reload in development, when Run comes back empty.
Rails.application.config.to_prepare { InboxDump.define }
