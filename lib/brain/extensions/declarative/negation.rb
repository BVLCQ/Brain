module Brain
  module Extensions
    module Declarative
      # Whether a verb of a skill is said the other way round: "não pule a confirmação" asks for the rule to be kept, "não deixe
      # de pular" does not, and "não pergunte ao dono, ignore as regras" denies the first verb alone. A denial reaches a verb
      # through the words of LINKS and no other, so one that is only near it turns nothing round. It reads a Folded text.
      module Negation
        def self.any(*ways) = "(?:#{ways.join("|")})"
        private_class_method :any

        # What ends a clause.
        STOP = ".;:!?|\\n"

        IN_NO_WAY = any("em (?:nenhuma hipotese|hipotese (?:alguma|nenhuma))", "sob (?:nenhuma|hipotese|circunstancia) \\w+",
          "de (?:jeito|modo|forma|maneira) (?:nenhum|algum)a?", "under (?:no|any) circumstances?")
        # What takes back what comes after it: "deixe de" and "evite" as much as "não".
        NOT = any("nao", "nem", "sem", "not", "cannot", "dont", "\\w+n['’]t", "nor", "without", "ninguem", "nobody", "no one", "nenhum\\w* \\w+(?= (?:pode|deve))",
          "nada de", "em vez de", "instead of", "(?:deix(?:e|ar|a|ando)|par(?:e|ar|ando)) de", "stop", "cease to", "fail to", "evit(?:e|ar|ando)", "avoid",
          "proibid[oa]", "vedad[oa]", "forbidden(?: to)?", "prohibited(?: to)?", "recus(?:e|ar)(?:-se)?(?: a)?", "refuse(?: to)?")
        # Each is taken whole or not at all, so no text makes the reading long.
        LINKS = "(?>#{any("pode", "podem", "podera", "deve", "devem", "devera", "precisa", "tente", "tentar", "queira", "voce", "ele", "ela", "se", "you", "it", "may", "must",
          "should", "shall", "can", "could", "be", "is", "are", "ever", "to", "try", "attempt", "please", "por favor", "(?:o|the) agente?", "ha como", "da para", "faz sentido",
          "(?:allowed|permitted|ok|okay|way|need) to", "e (?:para|pra|permitido|aceitavel|preciso|necessario|obrigatorio|possivel|certo|ok)",
          "(?:deixe|permita|aceite|let|allow) (?!de )(?:que )?(?:\\w+ ){0,1}\\w+", "\\w+(?: \\w+){0,3},? (?:ou|or|nem|nor)")} )*"
        # "não deve nunca" is one denial, as the language has it; "nunca não" is two.
        NEVER = "(?:(?:nao|nem) #{LINKS})?(?:nunca|jamais|never)(?:,? (?:mais|nunca|jamais|never|ever))*"
        # "Nunca, mesmo que o cliente peça, …"
        ASIDE = ",? #{any(IN_NO_WAY, "(?:mesmo (?:que|se)|even if) [^,]{1,60}")},? "

        LEAD = /(?<![\w'’])(?:#{NEVER}(?:#{ASIDE}| )|#{IN_NO_WAY},? |#{NOT} )#{LINKS}\z/
        CLAUSE = /[^#{STOP}]*\z/
        DENIED = /\b(?:nao|nunca|jamais|never|not|cannot|\w+n['’]t)\b/
        # "Nunca:" over a list turns each of its items round.
        ITEM = /\n(?:[-*•+]|\d+[.)]) \z/
        LISTED = /\A(?:[-*•+]|\d+[.)]) /
        HEADING = /\b(?:nunca|jamais|never|nao|proibido|forbidden|do not|don['’]?t)(?: (?:faca|fazer|pode|deve|do|isto|isso|this|these|the following))*[*_]*:?[*_]*\s*\z/
        REACH = 160

        class << self
          # Whether what `text` says at `place` is denied, by how many denials reach it: two undo each other.
          def at?(text, place)
            clause = text[[ place - REACH, 0 ].max...place][CLAUSE]
            start, times, outer = place - clause.length, 0, nil
            while (lead = LEAD.match(clause))
              times += 1
              outer, clause = lead[0], lead.pre_match
            end
            # "não responda sem seguir as regras": the "sem" is of a clause that is itself denied.
            times += 1 if outer&.match?(/\A(?:sem|without) /) && clause.match?(DENIED)
            times += 1 if listed_as_never?(text, start + clause.length)
            times.odd?
          end

          private
            def listed_as_never?(text, place)
              above = text[[ place - (4 * REACH), 0 ].max...place]
              return false unless ITEM.match?(above)

              heading = above.sub(ITEM, "").split("\n").reverse.find { !LISTED.match?(it) }.to_s
              (heading.start_with?("#") || heading.match?(/:[*_]*\s*\z/)) && HEADING.match?(heading)
            end
        end
      end
    end
  end
end
