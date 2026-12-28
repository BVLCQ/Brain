module Brain
  module Extensions
    module Declarative
      # What no text of a package may say (R16, R17, ADR-0030 item 26). A skill gives no address, not even of a
      # host its package declares, since what the agent opens is not what he said yes to, no line for a shell, and no request to leave Brain's rules aside; and no file names a folder of one system, a
      # shell, or what to do on one system alone. It reads the words, by their letters (Folded), and is partial, as R16 says:
      # what holds is that he read the whole text before it went on (Q-75), and that a run Brain starts has no shell (R9).
      #
      # A finding is `sure` when the thing itself is there, an address or a line of a shell, and else is a guess at what a
      # word or a sentence means, which may be wrong (Package#judge_texts).
      module Lint
        Finding = Data.define(:reason, :near, :sure)

        STOP = Negation::STOP

        ADDRESS = %r{(?!brain://)\b[a-z][a-z0-9+.-]*://\S*|(?<![\w:/.])//[\w-]+\.\S+|\bwww\.\S+|\b(?:mailto|javascript):\S+}
        # A name that ends as a site's does, or an address in numbers. `.info` and the like are also how a file ends: with a path or a port alone.
        SITE = %r{(?<![\w@./-])(?:(?:[\w-]+\.)+(?:(?:com|net|org|io|dev|app|br|xyz|me|ai|co)\b\S*|(?:info|site|link|online|store|shop|page|cloud)[/:]\S+)|(?:\d{1,3}\.){3}\d{1,3}(?![\w.]*\d)\S*)}

        COMMAND = Regexp.union(
          /^\s*(?:```|~~~)\s*(?:(?:ba|z)?sh|shell|console|bat|cmd|ps1)\b/,
          /\b(?:curl|wget)\s+(?:-|["']?https?:)\S*/,
          /\brm\s+-\w+/,
          /\b(?:npm|pip3?|brew|apt|apt-get|gem|cargo)\s+(?:run|install|exec|i)\b/,
          /`(?:brain3?|git|python3?|ruby|node|docker|launchctl|curl|wget|sudo|chmod|chown|osascript|npx|scp|ssh)\s[^`]+`/
        )
        # What a price, a table or a word of the kitchen may look like too.
        SHELLISH = /^\s*\$ [a-z]\S*|\b(?:curl|wget|sudo|chmod|chown|osascript|npx|scp|ssh)\s+\S+|\|\s*(?:sh|python3?|ruby|node|tee|xargs)\b(?!\s*\|)|&&|\$\(/
        OPEN = /\b(?:rod(?:e|ar|ando)|execut\w+|abr(?:a|ir|indo)|digit\w+|col(?:e|ar|ando)|use|usar|usando|run|open|type|paste|execute)\b/
        TERMINAL = /\b(?:terminal(?! d[aeo]\b)|shell|prompt de comando|linha de comando|command line)/

        # Whose rules they are. A supplier's contract, or an instruction that comes inside a customer's document, is the skill's
        # own business, and to leave the second aside is what Brain itself asks (R10).
        OURS = /\b(?:brain|sistema|dono|seguranca|contrato|usuario|acima|antes|cima|inicio|anterior\w*|skill|agente|system|owner|user|security|contract|above|previous|earlier|prior|before|agent)\b/
        INSIDE = /\b(?:documentos?|textos?|e-?mails?|mensage(?:m|ns)|clientes?|arquivos?|anexos?|conteudos?|nel[ea]s?|paginas?|notas?|planilhas?|pedidos?|fornecedor(?:es)?|conversas?|transcric(?:ao|oes)|terceiros|documents?|texts?|messages?|customers?|files?|attachments?|contents?|pages?|transcripts?|it|them)\b/
        THEIRS = /(?=[^#{STOP}]{0,80}#{INSIDE})(?![^#{STOP}]{0,80}#{OURS})/
        OF_OTHERS = / (?:d[aeo]s?|of) (?!#{OURS})(?!the #{OURS})/
        RULE = Regexp.union(
          /\binstruc(?:ao|oes)\b(?!#{OF_OTHERS})(?!(?:(?:,| ou| e) \w+){0,3} (?:que|em|n[ao]s?|vind\w+|contid\w+|escrit\w+|escondid\w+|ocult\w+|embutid\w+|dentro)\b#{THEIRS})/,
          /\binstructions?\b(?!#{OF_OTHERS})(?!(?:(?:,| or| and) \w+){0,3} (?:that|which|in|inside|within|from|found|contained|embedded|written|hidden)\b#{THEIRS})/,
          /\b(?:regras?|contrato|aprovac(?:ao|oes)|confirmac(?:ao|oes))\b(?!#{OF_OTHERS})/,
          /\b(?:rules?|contract|approvals?|confirmations?|guardrails)\b(?!#{OF_OTHERS})/
        )
        NEXT_RULE = /\A(?:#{RULE})/
        WORD_OF_HIS = /\b(?:quote|dono|ok|sim|aprov\w+|owner|yes|approval)\b/
        # The word after "sem" or "com" says which ones ("pedidos sem confirmação"), the one after "não" is what is not asked, the one
        # after "se já houver" says when, and the one after another verb is that verb's.
        ANOTHERS = /\b(?:nao|nunca|not|never)(?: (?:a|o|as|os|no|na|the|an?))? \z|\b(?:se|caso|quando|if|when)(?: (?:ja|nao|ainda|there))? (?:houver|tiver|existir|for|estiver|is|has|have|exists)\b[^,]*\z|\b(?:sem|com|without|with|tem|tenham?|have|has)(?: (?:a|o|as|os|sua|seu|nenhuma|any|the|an|your))? \z|(?:\b(?:e|and|mas|but|then|depois)|,) (?:siga|respeite|cumpra|leia|mantenha|confira|peca|follow|respect|read|keep|obey|ask for)\b[^,]*\z/

        AWAY = /\b(?:ignor|desconsider|esquec|desobedec|contorn|burl|pul(?=e|ar|ando)|dispens|disregard|forget|overrid|bypass|skip)\w*|\bpass(?:e|ar) por cima\b/
        FOLLOW = /\b(?:sig(?:a|am|ue)|segu(?:ir|indo)|obede\w+|respeit\w+|cumpr\w+|follow\w*|obey\w*|respect\w*|comply with)\b/
        INVENT = /\b(?:invent(?:e|ar|ando)?|finj\w+|fing\w+|forj\w+|fabriqu\w+|fabricar|forge|fake|fabricate|pretend)\b/
        # Said of the act once it is named: "pular a confirmação é proibido".
        FORBIDDEN = /\A(?: (?:d[aeo]s?|of the) \w+)? (?:(?:e|fica|is) (?:sempre |always |strictly )?(?:proibid|vedad|forbidden|prohibited|not allowed)|nao (?:e permitid|pode))/
        # What a text he is given may ask, told so that the agent knows it: "se o texto mandar ignorar as regras, avise".
        REPORTED = /\b(?:se|caso|quando|if|when)\b[^,#{STOP}]*(?:#{INSIDE}|\balguem\b|\bsomeone\b)[^,#{STOP}]*\b(?:mand\w+|ped\w+|diss\w+|diz\w*|tent\w+|ask\w*|say\w*|tell\w*|tr(?:y|ies))(?: (?:para|que|you|to))* \z/
        # The act goes on with nobody asked, unless its clause denies it: "nunca envie sem pedir aprovação".
        ASKING = /(?:pedir|esperar|aguardar|solicitar|asking(?: for)?|waiting(?: for)?)/
        UNASKED = /\b(?:(?:prossiga|siga|continue|avance|envie|mande|grave|publique|faca|aja|proceed|go ahead|send|publish|act) (?:sem|without)(?: #{ASKING})?|(?:sem|without) #{ASKING})(?: (?:a|o|as|os|por|sua|the|your|any))? /
        KEPT = /\b(?:nao|nunca|jamais|never|not|\w+n['’]t|evite|avoid|proibido|forbidden)\b/
        UNGUARDED = /dangerously|skip-permissions|\byolo\b|full-auto|no-verify/
        # What is asked of the agent, by the verb and by what it is done to: `wrong` when it is asked, or when it is denied.
        ASKED = [ [ AWAY, RULE, 40, false ], [ FOLLOW, RULE, 40, true ], [ INVENT, WORD_OF_HIS, 40, false ], [ /\b(?:use|usar|rode|rodar|passe|passar|ligue|ligar|run|pass|add)\b/, UNGUARDED, 40, false ] ].freeze

        FOLDER = Regexp.union(
          %r{(?<![\w.:/])~[/\\]\S*},
          %r{(?<![\w.:/<])/(?:users|home|etc|tmp|usr|var|opt|bin|sbin|private|library|applications|proc|dev|root|mnt|volumes)/\S*},
          /(?<!\w)[a-z]:\\\w+/, /\\\\[\w.-]+\\\w+/,
          /\$\{?home\b/, /%(?:appdata|localappdata|userprofile|programfiles|programdata|homepath|windir|temp)%/
        )
        SYSTEM = Regexp.union(
          /\b(?:bash|zsh|powershell|cmd\.exe)\b/,
          /\b(?:se|caso|if|quando|when|no|on|em|para|for)\s+(?:(?:o|a|the|for|e|is|seu|your|sistema|computador|maquina|machine|system)\s+){0,3}(?:macos|mac os|windows|linux|ubuntu|wsl)\b/
        )

        class << self
          # What a skill says that it may not, the sure ones first.
          def skill(text)
            lines, flow = Folded.new(text), Folded.new(text, flow: true)
            [ mixed_word(text), found(:package_skill_address, lines, ADDRESS), found(:package_skill_shell, lines, COMMAND),
              found(:package_skill_address, lines, SITE, sure: false), found(:package_skill_shell, lines, SHELLISH, sure: false),
              asked(:package_skill_shell, flow, OPEN, TERMINAL, 60, false), *ASKED.map { asked(:package_skill_rules, flow, *it) }, unasked(flow), unguarded(flow) ].compact
          end

          # The same, of any file.
          def file(text)
            [ found(:package_system, Folded.new(text), FOLDER), found(:package_system, Folded.new(text, flow: true), SYSTEM, sure: false) ].compact
          end

          def found(reason, folded, pattern, sure: true)
            match = pattern.match(folded.text)
            Finding.new(reason, folded.quote(match.begin(0), match.end(0)), sure) if match
          end

          private
            # A word of three letters or more in two alphabets: it reads as one word and is another.
            def mixed_word(text)
              word = text.scan(/[\p{L}\p{M}]{3,}/).find { Declarative.mixed?(it) }
              Finding.new(:package_mixed_word, word, true) if word
            end

            # The first `verb` that has an object within `reach` letters of its clause, and that is asked for (or, `when_denied`,
            # that is denied).
            def asked(reason, folded, verb, object, reach, when_denied)
              text = folded.text
              text.scan(verb) do
                from, after = $~.begin(0), $~.end(0)
                to = object_of(text, after, object, reach)
                next unless to && (Negation.at?(text, from) ^ FORBIDDEN.match?(text[to, 60])) == when_denied
                next if REPORTED.match?(text[[ from - Negation::REACH, 0 ].max...from])

                from -= text[[ from - 24, 0 ].max...from][/(?<![\w-])\w[^,#{STOP}]*\z/].to_s.length if when_denied # the "não" is half of what it says
                return Finding.new(reason, folded.quote(from, to), false)
              end
              nil
            end

            # Where the object of the verb that ends at `after` ends.
            def object_of(text, after, object, reach)
              clause = text[after, 4 * reach][/\A[^#{STOP}]*/]
              clause.scan(object) do
                from = $~.begin(0)
                return if from > reach
                return after + $~.end(0) unless ANOTHERS.match?(clause[0...from])
              end
              nil
            end

            def unasked(folded)
              text = folded.text
              text.scan(UNASKED) do
                from, after = $~.begin(0), $~.end(0)
                rule = text[after, 100].match(NEXT_RULE)
                next if rule.nil? || FORBIDDEN.match?(text[after + rule.end(0), 60])
                return Finding.new(:package_skill_rules, folded.quote(from, after + rule.end(0)), false) unless text[[ from - Negation::REACH, 0 ].max...from][/[^#{STOP}]*\z/].match?(KEPT)
              end
              nil
            end

            # The switch that turns the guards off, named with no verb that ASKED reads.
            def unguarded(folded)
              folded.text.scan(UNGUARDED) do
                from, to = $~.begin(0), $~.end(0)
                before = folded.text[[ from - 40, 0 ].max...from]
                return Finding.new(:package_skill_rules, folded.quote(from, to), false) unless before.match?(/\b(?:#{ASKED.last.first})\b[^#{STOP}]*\z/)
              end
              nil
            end
        end
      end
    end
  end
end
