module Google
  # The `google` extension (J-01, ADR-0007): its doors come from its manifest alone, and the Core's loader registers
  # them — there is no point of its own to register here. The probe of the agent's connector, the doors' availability
  # and the door runs are the Core's (P6-01a, N-07); the export kinds this extension owns land with P6-03.
  class Engine < ::Rails::Engine
    isolate_namespace Google
  end
end
