# How memory runs (spec/05): the mode, a provider per slot, a model per operation (H-07), and the typed consent per
# cloud slot (H-06).
class MemorySetup < ApplicationRecord
  MODES = %w[ none embed full ].freeze
  SLOTS = %w[ llm embeddings reranker decider ].freeze
  OPERATIONS = %w[ retain reflect consolidation mental_models default ].freeze

  validates :mode, inclusion: { in: MODES }
  validate :providers_by_slot, :models_by_operation, :consents_by_slot

  private
    def providers_by_slot
      errors.add(:providers, :invalid) unless keyed_by?(providers, SLOTS)
    end

    def models_by_operation
      errors.add(:models, :invalid) unless keyed_by?(models, OPERATIONS)
    end

    def consents_by_slot
      errors.add(:consents, :invalid) unless keyed_by?(consents, SLOTS)
    end

    def keyed_by?(value, keys)
      value.is_a?(Hash) && (value.keys - keys).none?
    end
end
