module Hindsight
  # What answers at an address of the owner's (P5-14, spec/05 §1b), before Brain sends it anything of his. In order, each only once the one
  # before passed:
  #
  # - its version, asked with no key: a key goes only to what showed itself a Hindsight, or asked for one. One behind a proxy that lets only
  #   `/v1` through says it at `/v1/version` (the same handler in Hindsight 1.3.0, api/http.py), which is asked second;
  # - its version is one this provider speaks to: 1.3, or a later one of the same 1;
  # - its knowledge banks are on, where it says so beside its version: without them there is no place for his documents of reference;
  # - the bank's own page, with no key and then with his: whether it asks for one, and takes this one;
  # - the two banks Brain would keep there: one with documents that are not Brain's is somebody else's.
  #
  # A server whose settings API is off (`bank_config_api`) is as good: a bank is made with the settings Brain wants, which that does not
  # close, and none is changed after.
  #
  # A redirect is an answer like any other, and no Hindsight's: it is not followed. Hindsight answers 404 for a bank it does not have.
  # That one with a key answers 401 or 403 without it is a guess, as is that the key is a bearer (docs/plan/checklists/P5-14.md).
  class Examination
    SPOKEN = /\A1\.(\d{1,4})(?:\.|\z)/
    OLDEST_MINOR = 3
    ASKS_FOR_KEY = [ 401, 403 ].freeze

    def initialize(client, banks:, keyed:, ours:, trial:)
      @client, @banks, @keyed, @ours, @trial = client, banks, keyed, ours, trial
      @with_key = false
    end

    def result
      state = catch(:state) { examine }
      Brain::Extensions::MemoryProvider::ServerExamination.new(state:, version: @version, open: @open)
    rescue Client::Insecure
      Brain::Extensions::MemoryProvider::ServerExamination.new(state: "insecure", version: nil, open: false)
    rescue Client::Unavailable
      Brain::Extensions::MemoryProvider::ServerExamination.new(state: "unanswered", version: @version, open: false)
    end

    private
      def examine
        ask_version
        ask_for_the_key
        look_in_the_banks unless @ours
        "ready"
      end

      def ask_version
        answer = version_at("/version") || version_at("/v1/version") || throw(:state, "stranger")

        @version = Client.version_in(answer)
        throw :state, "version" unless SPOKEN.match(@version)&.then { it[1].to_i >= OLDEST_MINOR }
        throw :state, "no_knowledge" if answer["features"].is_a?(Hash) && answer["features"]["knowledge_banks"] == false
      end

      def version_at(path)
        code, answer = ask { @client.peek(path, **it) }
        answer if code == 200 && answer.is_a?(Hash) && Client.version_in(answer).present?
      end

      # The server in force is asked with its key from the start, by the Core, so only a trial can tell that one asks for none.
      def ask_for_the_key
        @open = @trial && ASKS_FOR_KEY.exclude?(@client.peek_at_stats(@banks.first, trial: true).first)
        @with_key = @keyed
        code, = ask { @client.peek_at_stats(@banks.first, **it) }
        throw :state, "stranger" unless code.in?([ 200, 404 ])
      end

      def look_in_the_banks
        listings = [ ask { @client.peek_at_documents(@banks.first, **it) }, ask { @client.peek_at_knowledge(@banks.last, **it) } ]
        listings.each do |code, answer|
          next if code == 404

          throw :state, "stranger" unless code == 200 && answer.is_a?(Hash) && answer["total"].is_a?(Integer)
          throw :state, "occupied" if answer["total"].positive?
        end
      end

      # The key goes once the server asked for one, and with every call after.
      def ask(&)
        code, answer = yield({ trial: @trial, keyed: @with_key })
        return [ code, answer ] if ASKS_FOR_KEY.exclude?(code)

        throw :state, "key_missing" unless @keyed
        throw :state, "key_refused" if @with_key || !@trial

        @with_key = true
        ask(&)
      end
  end
end
