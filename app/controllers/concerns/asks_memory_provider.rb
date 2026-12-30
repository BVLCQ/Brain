# A read that asks the memory provider, which may be anybody's and broken: it is then refused in words, as Memória says it, and never fails
# with the provider's own error. Memória draws none of these frames meanwhile.
module AsksMemoryProvider
  extend ActiveSupport::Concern

  included do
    before_action :refuse_a_broken_provider, only: :show
  end

  private
    def refuse_a_broken_provider
      raise Brain::Error::Validation, t("configurations.memory.broken.text") if Memory::Provider.broken?(Memory.provider)
    end
end
