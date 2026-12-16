# A secret the owner pasted (ADR-0004): an LLM key, the GitHub token, the team hub token. Encrypted at rest with
# Active Record encryption, and write-only for every face: no screen, JSON, inspect or log line shows the value.
# Screens say "definida" or "ausente", and jobs pass the credential's id, never its value.
class Credential < ApplicationRecord
  KEY = /\A[a-z0-9]+(?:[_.-][a-z0-9]+)*\z/

  encrypts :value

  self.filter_attributes += %w[ value ]

  validates :key, presence: true, uniqueness: true, format: { with: KEY, allow_blank: true }
  validates :value, presence: true

  # Which of these keys are set, read without decrypting a value: what a screen needs to say "definida" or "ausente".
  def self.defined_among(keys)
    where(key: keys).pluck(:key).to_set
  end

  def serializable_hash(...)
    super.except("value")
  end
end
