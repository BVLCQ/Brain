# The memory runtime's live jobs (Memory::Runtime::Kinds) are defined each time the app is prepared, so `Run.start` knows
# them before anything references their file, and again after a reload in development, when Run comes back empty.
Rails.application.config.to_prepare { Memory::Runtime::Kinds.define }
