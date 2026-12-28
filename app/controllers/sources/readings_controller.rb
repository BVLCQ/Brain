# What the agent reads, and from when (G-03, spec/07 §7, `brain_sources.list`; Brain 2's `watch list` and `watch since`):
# the sources on Fontes that are on, of an extension that is on, each with what the owner said to read there (`target`, null
# when he never said: his words, given as data and never as an order), where its read starts, worked out here so the
# agent never computes a date, and the read tools the agent that asks may use there: the source's own list, else its
# kind's for that agent. A round that reads by his connectors is told those it was handed (AutoSync::Connectors). The others
# are named apart, with why, so a receipt can say what was left out. The owner reads Fontes on Configurações.
class Sources::ReadingsController < ApplicationController
  command "sources.list", on: :show, kind: :read, ui: false, example: {}

  def show
    @now = Time.current
    @agent = Harness.kind_signing_as(Current.actor_name)
    sources = Source.order(:kind, :key).to_a
    on = sources.map(&:extension).uniq.select { Brain::Extensions.on?(it) }
    @in_round = Current.presence == "unattended" && AutoSync::Connectors.on?
    @read, @left_out = sources.partition { it.enabled && on.include?(it.extension) }
  end
end
