# How the memory bank's documents were read (P5-13, H-01, spec/05 §2): `embed`, each kept as the text it is, or `full`, by the owner's
# LLM, which draws the facts and consolidates them. The mode is what he chose; this is what the bank holds, which may be behind it: the
# documents are sent again only after his yes to what that costs (Memory::Sync#rebuild).
#
# Brain's record of each document says how it was sent, in its signature: MARK for the LLM's, nothing for the other, as every one sent
# before this was. So it needs no server to be told, and goes with the record when a restore or an import changes the Brain.
#
# A bank is either one or the other: with the LLM's settings on, Hindsight consolidates whatever the bank has, so those settings wait
# for the yes too. Until it, the full mode's bank goes on as embed's, and nothing new costs him anything. Leaving full needs no yes to
# stop: the settings go at once, what is written from there on is kept whole, and what the LLM read stays until he sends it again.
#
# Only a provider that takes the setting (`settle_bank`) has readings; another keeps documents one way, and is behind in nothing.
class Memory::Reading
  WHOLE, BY_LLM = "embed", "full"
  MARK = ":#{BY_LLM}"

  def initialize(mode: Memory.mode, provider: Memory.provider&.attributes&.fetch(:provider)&.constantize)
    @mode = mode
    @provider = provider
  end

  # What a signature kept on Brain's record says of the text alone, and how it was read.
  def self.text_of(signature) = signature.delete_suffix(MARK)

  def self.sign(signature, reading) = reading == BY_LLM ? "#{text_of(signature)}#{MARK}" : text_of(signature)

  # How the mode reads.
  def wanted = readings? && @mode == "full" ? BY_LLM : WHOLE

  # How the next document goes: by the LLM once he said yes to it, which is when every document of the bank is marked so. One that is
  # another Brain's, or that nobody knows, is no yes of his.
  def current
    wanted == BY_LLM && documents.exists? && behind.zero? && !Memory::Document.untold? && documents.of_another.none? ? BY_LLM : WHOLE
  end

  # How many of the bank's documents were read another way than the mode reads.
  def behind
    if readings?
      wanted == BY_LLM ? documents.where.not(BY_LLM_ROWS).count : documents.where(BY_LLM_ROWS).count
    else
      0
    end
  end

  # What the bank holds, in words, while it is not what the mode asks for; nil when it is.
  def standing
    if behind.positive? then I18n.t(wanted, scope: "memory.bank_reading", count: behind)
    elsif current != wanted then I18n.t("memory.bank_reading.first")
    end
  end

  # The same in one sentence, for a notice beside the screen that has the whole of it.
  def in_short = (I18n.t(wanted, scope: "memory.bank_reading.in_short") if standing)

  # The provider's bank with the settings of this reading, made where it is missing. Raises the contract's Unavailable, in words, for one
  # that does not answer, refuses them, or says yes and keeps its own.
  def settle(reading = current, **options)
    @provider.settle_bank(reading, **options) if readings?
  end

  private
    BY_LLM_ROWS = "signature LIKE '%#{MARK}'".freeze
    private_constant :BY_LLM_ROWS

    def readings? = @provider.respond_to?(:settle_bank)

    def documents = Memory::Document.told.where(bank: "memory")
end
