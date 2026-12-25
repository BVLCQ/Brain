# Você e sua rotina, saved: who the owner is. His record (how he is called) and his profile (his full name, role and
# e-mail) are written together or not at all. What is missing is said in words beside its field, all of it at once.
class Setup::Introduction
  FIELDS = %i[ name called role email ].freeze
  LIMITS = { name: 200, called: 200, role: 200, email: 320 }.freeze

  attr_reader(*FIELDS, :errors)

  # What Brain knows of him already: nothing on the first run.
  def self.current
    profile = Profile.current
    new(name: profile.name, called: Person.find_by(owner: true)&.name, role: profile.role, email: profile.email)
  end

  def initialize(name: nil, called: nil, role: nil, email: nil)
    @name, @called, @role, @email = [ name, called, role, email ].map { it.to_s.squish }
    @errors = {}
  end

  # Whether it was saved.
  def save
    @errors = missing

    if errors.empty?
      ActiveRecord::Base.transaction do
        Person.introduce(called:, full_name: name)
        Profile.uncached { Profile.current }.revise(name:, role:, email:)
      end
    end
    errors.empty?
  end

  private
    def missing
      errors = FIELDS.select { public_send(it).length > LIMITS.fetch(it) }.index_with { say(:too_long, max: LIMITS.fetch(it)) }
      errors[:name] = say(:name) if name.empty?
      errors[:called] = say(:called) if called.empty?
      errors[:email] ||= say(:email) unless email.empty? || email.match?(URI::MailTo::EMAIL_REGEXP)
      errors[:shifts] = say(:shifts) unless Shift.exists?
      errors
    end

    def say(key, **)
      I18n.t(key, scope: "setup.introduction.missing", **)
    end
end
