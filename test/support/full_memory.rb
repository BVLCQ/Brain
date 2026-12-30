# Memory in full mode on the fake Hindsight, with the mental models on (P5-07), for the sweeps that run every command's
# example: reflect and the mental models are refused in the demo's own mode, embed. Idempotent, so a sweep may ask it
# before each command; `synced:` also syncs the catalog once, as the owner, so a model's page and a refresh have their
# models, and a sync's answer is the same on every run after.
#
# Only the memory server's own address is stubbed: a system test's browser driver and app server are on loopback too.
module FullMemory
  SERVER = %r{\Ahttp://127\.0\.0\.1:8890/}

  def full_memory(synced: false)
    extensions(:hindsight).reload.update!(enabled: true)
    @full_memory_server ||= FakeHindsight.new.tap { stub_request(:any, SERVER).to_rack(it) }
    MemorySetup.current.update!(mode: "full", providers: { "llm" => "anthropic" }, mental_models: true)
    Credential.find_or_create_by!(key: "memory.llm") { it.value = "chave-demo-0530" } # secret-scan: allow

    if synced && !@full_memory_synced
      acting_as(:owner) { Memory::MentalModels.new.sync }
      @full_memory_synced = true
    end
  end
end
