module EmptyStatesHelper
  # An empty list says what is missing, then teaches the next step (E-19; ui-style.md §4; the owner's pick A of
  # `estados`): where its items come from, or where to go. The step is an element of its own, so the route sweep tells an
  # empty state that teaches from one that only says "nothing" (test/system/route_sweep_test.rb).
  def empty_state(text, next_step, element: :p, **options)
    options[:class] = "text-sm text-muted" unless options.key?(:class)
    options[:data] = { empty: true, **options[:data].to_h }

    content_tag element, safe_join([ text, tag.span(next_step, data: { next_step: true }) ], " "), **options
  end
end
