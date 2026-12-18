# What the agent reads, and from when (G-03, spec/07 §7, `brain_sources.list`; Brain 2's `watch list` and `watch since`):
# the sources on Fontes that are on, of an extension that is on, each with where its read starts, worked out here so the
# agent never computes a date, and the read tools it may use there. The others are named apart, with why, so a receipt
# can say what was left out. The owner reads Fontes on Configurações.
class Sources::ReadingsController < ApplicationController
  include JsonOnly

  command "sources.list", on: :show, kind: :read, ui: false, example: {}

  def show
    @now = Time.current
    sources = Source.order(:kind, :key).to_a
    on = sources.map(&:extension).uniq.select { Brain::Extensions.on?(it) }
    @read, @left_out = sources.partition { it.enabled && on.include?(it.extension) }
  end
end
