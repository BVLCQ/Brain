# A secret the owner pasted (ADR-0004): an LLM key, the GitHub token, the key of an extension's own host (Extension::Network). Encrypted at rest with
# Active Record encryption, and write-only for every face: no screen, JSON, inspect or log line shows the value.
# Screens say "definida" or "ausente", and jobs pass the credential's id, never its value.
class Credential < ApplicationRecord
  KEY = /\A[a-z0-9]+(?:[_.-]+[a-z0-9]+)*\z/

  encrypts :value

  self.filter_attributes += %w[ value ]

  validates :key, presence: true, uniqueness: true, format: { with: KEY, allow_blank: true }
  validates :value, presence: true

  # Which of these keys are set, read without decrypting a value: what a screen needs to say "definida" or "ausente".
  def self.defined_among(keys)
    where(key: keys).pluck(:key).to_set
  end

  # The keys of an extension's own hosts (Extension::Network), `extension.<name>.<host>`: `_` in a name is a letter like the others.
  scope :of_extension, ->(name) { where("substr(key, 1, ?) = ?", "extension.#{name}.".length, "extension.#{name}.") }

  # Rows as another Brain of his stored them, encrypted: what a restore puts back (Backup::Restore::Closing).
  def self.insert_stored(rows)
    rows.each do |key, value|
      connection.execute(sanitize_sql([ "INSERT INTO credentials (key, value, created_at, updated_at) VALUES (?, ?, ?, ?)", key, value, Time.current, Time.current ]))
    end
  end

  def serializable_hash(...)
    super.except("value")
  end
end
