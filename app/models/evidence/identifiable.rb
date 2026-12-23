# Whether two hard signals are one: the same source, or the same card, PR or commit, however it is written and whenever it
# was read again (D-11). A close the owner took back does not come back because the tracker's snapshot has a new time, nor
# because the PR is a link now. In doubt they are one: two cards are told apart by their keys, and a signal that names none
# is told apart only by a source kept under another key.
module Evidence::Identifiable
  extend ActiveSupport::Concern

  CARD = /\b[[:alpha:]][[:alnum:]_]*-\d+\b/
  COMMIT = /\b\h{7,40}\b/
  PR_NUMBER = %r{(?:#|/(?:pulls?|merge_requests)/|\b(?:PR|MR)\s*#?)(\d+)}i
  PR_REPOSITORY = %r{([\w.-]+)(?:#|/(?:-/)?(?:pulls?|merge_requests)/)\d+}i

  def same_signal?(other)
    if original_id && original_id == other.original_id
      true
    elsif kind != other.kind
      false
    elsif (shared = names.keys & other.names.keys).any?
      shared.any? { |type| names[type].same?(other.names[type]) }
    elsif [ original&.key, other.original&.key ].all?(&:present?)
      original.key == other.original.key
    else
      true
    end
  end

  # Whether these texts (a proposal's summary, evidence and source) cite this signal: its original, or what it names.
  def cited_in?(*texts)
    text = texts.compact.join("\n")

    (original && text.scan(CARD).any? { Codes.parse(it) == original.code }) ||
      (names["card"] && text.scan(CARD).any? { names["card"].same?(Card.of(it)) }) ||
      (names["commit"] && text.scan(COMMIT).any? { names["commit"].same?(Commit.of(it)) }) ||
      (names["pr"] && text.scan(PR_NUMBER).flatten.include?(names["pr"].number)) || false
  end

  # What the signal's details name, by kind of name.
  def names
    @names ||= details.stringify_keys.then do |given|
      { "card" => Card.of(given["card"]), "commit" => Commit.of(given["commit"]), "pr" => Pr.of(given["pr"], given["repository"]) }.compact
    end
  end

  Card = Data.define(:key) do
    def self.of(text) = text.present? ? new(key: text.to_s[CARD]&.upcase || Folding.fold(text)) : nil
    def same?(other) = key == other.key
  end

  # A short hash is the start of the long one.
  Commit = Data.define(:hash_text) do
    def self.of(text) = text.present? ? new(hash_text: text.to_s[COMMIT]&.downcase || Folding.fold(text)) : nil
    def same?(other) = hash_text.start_with?(other.hash_text) || other.hash_text.start_with?(hash_text)
  end

  # The number says which, and the repository too when both name one.
  Pr = Data.define(:number, :repository) do
    def self.of(text, repository = nil)
      return if text.blank?

      written = text.to_s[PR_REPOSITORY, 1]
      written = nil if written&.match?(/\A(?:pr|mr|pull)\z/i)
      new(number: text.to_s[PR_NUMBER, 1] || text.to_s[/\d+/] || Folding.fold(text), repository: (written || repository.presence&.split("/")&.last)&.downcase)
    end

    def same?(other) = number == other.number && (repository.nil? || other.repository.nil? || repository == other.repository)
  end
end
