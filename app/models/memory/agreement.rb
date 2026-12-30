# The owner's yes to the LLM reading his memory (P5-13, H-01, spec/05 §2), kept in one place that every sender asks (Memory::Reading):
# the rebuild and the renewal write it, each after a gate that showed the cost, and nothing else does. It says which LLM he said yes to
# (the provider, its address and the models that read) and in which job. With another LLM it is no yes: the text goes elsewhere, or
# costs something else. The price itself is not in it, nor the key: the same model by the same provider asks him nothing again.
#
# It covers what the job sent and what he writes after, as the gate says, until a text is kept whole: from there on the bank is not all
# read by the LLM, and changing that has a cost he has not seen. An import of a Brain 2 ends it too (Brain2::Import#bring). Its row stays
# then, ended (`failed`), to say which jobs have had theirs: one of those tried again buys nothing more.
#
# It is a row beside those of the documents, as UNTOLD is: with them it goes away with the server's memory, comes back with it (Memory::Renewal) and
# goes along in a restore, but never from one Brain to another (Memory::Document.take_over). One that ended meanwhile comes back from no saved copy
# (`over?`). An older Brain takes it for a document he removed, and forgets it. His act itself is in the job's event and in the gate's approval.
class Memory::Agreement
  class << self
    # The LLM that reads in the setup in force, or nil in a mode with none.
    def terms(setup = MemorySetup.current)
      if setup.runs?("llm")
        { "provider" => setup.provider_of("llm"), "address" => setup.base_url_of("llm").presence || setup.hosts_of("llm").to_sentence,
          "models" => %w[ retain consolidation ].index_with { setup.models[it].presence || setup.model_of("llm") } }
      end
    end

    # In words: the provider (an address of his own by its host) and the models.
    def named(terms)
      name = terms["provider"] == MemorySetup::Catalog::CUSTOM ? URI(terms["address"]).host : terms["provider"]
      [ name, terms["models"].values.compact.uniq.to_sentence.presence ].compact.join(" · ")
    end

    # What a gate that asks for it says of it, beside the cost: which LLM, that what he writes from then on is read, and paid, too, and, to
    # one who may still bring a Brain 2, that this one ends it.
    def lines(setup = MemorySetup.current)
      if (terms = terms(setup))
        [ Gate::Line.say("memory.agreement.llm", llm: named(terms)),
          setup.leaves_machine?("llm") ? Gate::Line.say("memory.agreement.from_then_on") : Gate::Line.say("memory.agreement.from_then_on_here"),
          (Gate::Line.say("memory.agreement.importing") if Brain2::Import.importer) ].compact
      else
        []
      end
    end

    # The server is not asked to consolidate until what is to leave it left (`consolidating!`).
    def give(run:)
      row = Memory::Document.find_or_initialize_by(Memory::Document::AGREED)
      spent = row.persisted? ? new(row).jobs : []
      row.update!(state: "queued", stored_at: Time.current, signature: JSON.generate("terms" => terms, "jobs" => [ *spent, run ].compact.uniq))
    end

    def withdraw = Memory::Document.where(Memory::Document::AGREED).update_all(state: "failed")

    def current = last&.then { it unless it.ended? }

    # Whether a yes in a saved copy of the rows ended after the copy was made: this Brain's own row says so of the same job, a Brain 2 came
    # after it, or this database took the place of the one it was given in and has no word of it.
    def over?(saved)
      jobs, given = JSON.parse(saved["signature"])["jobs"], Memory::Document.attribute_types["stored_at"].deserialize(saved["stored_at"])
      own = last&.then { it if (jobs - it.jobs).empty? }
      !!own&.ended? || Brain2::Import.since?(given) || (own.nil? && Backup::Restore.since?(given))
    end

    # The account of a Brain that a restore put this one in the place of: its yes ends unless every document of the memory bank here is there,
    # as it is here. What only the restored one has was in no cost he saw.
    def covering(rows)
      return rows unless rows.any? { it["document_id"] == Memory::Document::AGREED[:document_id] && it["state"] != "failed" }

      there = rows.to_h { [ it.values_at("bank", "document_id"), Memory::Reading.text_of(it["signature"]) ] }
      covered = Memory::Corpus.new.documents.all? { |document| document.bank != "memory" || there[[ document.bank, document.id ]] == document.signature }
      covered ? rows : rows.map { it["document_id"] == Memory::Document::AGREED[:document_id] ? it.merge("state" => "failed") : it }
    end

    # Whether the yes of this job was given, and ended.
    def spent?(run) = !!last&.then { it.jobs.include?(run) && (it.ended? || !it.given_in?(run)) }

    def last = Memory::Document.find_by(Memory::Document::AGREED)&.then { new(it) }
  end

  def initialize(row)
    @row = row
    @said = JSON.parse(row.signature)
  end

  def terms = @said["terms"]

  # Whether the LLM that reads now is the one he said yes to.
  def stands? = terms == self.class.terms

  def jobs = @said["jobs"]

  def given_in?(run) = run.present? && jobs.last == run

  def ended? = @row.state == "failed"

  def consolidating? = @row.state == "stored"

  # Only of the yes that was read, while it stands: another process may have ended it since.
  def consolidating! = Memory::Document.where(Memory::Document::AGREED).where(state: "queued", signature: @row.signature).update_all(state: "stored")
end
