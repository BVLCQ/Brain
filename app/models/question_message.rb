# One message in a question's dialog thread (D-09), signed by its side: the agent or the owner. Written only through
# Question#reply, which records the event. The body is untrusted text, escaped where it is shown (E-22).
class QuestionMessage < ApplicationRecord
  AUTHORS = %w[ agent owner ].freeze

  belongs_to :question

  validates :author, inclusion: { in: AUTHORS }
  validates :body, presence: true
end
