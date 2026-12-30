# Importing a Brain 2 from the app (Brain2::Import.define), and the switch from it with its way back (Brain2::Switch.define), are kinds of
# live job defined each time the app is prepared.
Rails.application.config.to_prepare do
  Brain2::Import.define
  Brain2::Switch.define
end
