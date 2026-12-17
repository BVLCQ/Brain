module FornoMeio
  # A native local extension whose Engine raises inside its own body, once Rails has already seen the class (test only).
  class Engine < ::Rails::Engine
    isolate_namespace FornoMeio

    raise ArgumentError, "a estufa quebrou no meio"
  end
end
