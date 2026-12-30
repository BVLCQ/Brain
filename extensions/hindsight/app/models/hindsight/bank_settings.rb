module Hindsight
  # What the memory bank asks of the server in each mode (spec/05 §2), as Brain 2 asked it (`FULL_CONFIG` and `NO_LLM_CONFIG`): `full`
  # has the LLM draw facts by Brain's instructions, observe and consolidate; `embed` keeps chunks and calls no LLM. Brain 2 sent a
  # document's people and codes beside it, in a block its instructions named; Brain's documents carry them in their own text, so the
  # instructions hold the names to that.
  #
  # The custom instructions and the two missions were never sent to the pinned server by Brain: their names are the ones its recorded
  # config answers with (bank_lifecycle.yml), and what it does with them is the owner's check on a real one (P5-13's checklist).
  class BankSettings
    INSTRUCTIONS = "Extraia fatos duráveis deste documento: decisões e quem decidiu, compromissos com dono e prazo, entregas e números, " \
      "objeções e argumentos, mudanças de plano, preferências. Ignore logística de reunião, cumprimentos e ruído de transcrição. " \
      "Use SOMENTE nomes e códigos que estão no documento — nunca invente, nunca troque grafias. Preserve datas, números e citações " \
      "exatamente como estão. Atribua cada fala a quem falou quando o documento o identifica. Escreva cada fato no MESMO idioma do " \
      "documento de origem (pt-BR, es ou en) — nunca traduza."
    RETAIN_MISSION = "Extraia fatos duráveis: decisões e quem decidiu, compromissos com dono e prazo, entregas e resultados, mudanças de " \
      "plano, papéis e preferências observadas das pessoas. Preserve datas, nomes e números exatamente. Ignore logística de reunião, " \
      "cumprimentos e conversa social. Escreva cada fato no MESMO idioma do documento de origem (pt-BR, es ou en) — nunca traduza; " \
      "termos internos e citações ficam como no original."
    OBSERVATIONS_MISSION = "Observações são fatos estáveis sobre pessoas, projetos e o modo de trabalho do dono."

    # `deciding`: the settings that make the bank this mode's. The missions only word it, and a bank made for embed says nothing of
    # consolidation, which without observations has nothing to do.
    MODES = {
      "embed" => { updates: { retain_extraction_mode: "chunks", enable_auto_consolidation: false, enable_observations: false },
        deciding: %i[ retain_extraction_mode enable_observations ] },
      "full" => { updates: { retain_extraction_mode: "custom", retain_custom_instructions: INSTRUCTIONS, enable_auto_consolidation: true,
        enable_observations: true, retain_mission: RETAIN_MISSION, observations_mission: OBSERVATIONS_MISSION },
        deciding: %i[ retain_extraction_mode retain_custom_instructions enable_auto_consolidation enable_observations ] }
    }.freeze

    attr_reader :updates

    def self.for(mode, consolidate: true)
      settings = MODES.fetch(mode)
      settings = settings.merge(updates: settings[:updates].merge(enable_auto_consolidation: false, enable_observations: false)) unless consolidate
      new(**settings)
    end

    def initialize(updates:, deciding:)
      @updates = updates
      @deciding = deciding
    end

    def held_by?(settings) = @deciding.all? { settings[it.to_s] == @updates[it] }
  end
end
