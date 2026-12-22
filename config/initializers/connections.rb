# The probe of a connection (Connections::Kinds) is defined each time the app is prepared, so `Run.start` knows it
# before anything references its file, and again after a reload in development, when Run comes back empty — as
# Conectar's and Testar agora's live jobs are (config/initializers/harnesses.rb).
Rails.application.config.to_prepare { Connections::Kinds.define }
