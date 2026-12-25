# frozen_string_literal: true

require 'minitest/autorun'
load File.expand_path('../loomlint', __dir__)

module DraftHelpers
  include Loomlint

  ROOT = File.expand_path('..', __dir__)

  def draft(text)
    TextDraft.parse(text)
  end

  def cloth(text)
    Cloth.new(draft(text))
  end

  # A draft from rows like "#..#", one shaft per end and one lift per pick, so that
  # nothing is grouped before the code under test sees it.
  def picture(*rows)
    Draft.new(threading: (1..rows[0].size).map { |i| [i] },
              lift: rows.map { |row| row.each_char.with_index(1).select { |c, _| c == '#' }.map(&:last) })
  end

  # The cloth as rows of # and . again.
  def face(draft)
    draft.rows.map { |row| row.tr('10', '#.') }
  end

  # Random over/under rows, at most `most` threads each way. Plain noise nearly always
  # gives loose threads and little else, so most of these are assembled: threads dealt
  # into one to three stacked layers, each roughly plain weave, in shuffled order.
  def random_rows(rng, most = 9)
    if rng.rand < 0.3
      chance = rng.rand
      ends = rng.rand(1..most)
      return Array.new(rng.rand(1..most)) { Array.new(ends) { rng.rand < chance ? '#' : '.' }.join }
    end
    count = rng.rand(1..[3, most / 2].min)
    ends = deal(rng, count, most)
    picks = deal(rng, count, most)
    picks.map do |layer, p|
      ends.map do |other, e|
        over = layer == other ? (e + p).odd? ^ (rng.rand < 0.06) : other < layer
        over ? '#' : '.'
      end.join
    end
  end

  # [layer, position within the layer] for each thread, at least two to a layer.
  def deal(rng, count, most)
    layers = (0...count).to_a * 2
    layers += Array.new(rng.rand(0..most - layers.size)) { rng.rand(count) }
    seen = Hash.new(-1)
    layers.shuffle(random: rng).map { |layer| [layer, seen[layer] += 1] }
  end

  def assert_input_error(pattern, line = nil)
    error = assert_raises(Error) { yield }
    assert_match pattern, error.message
    line ? assert_equal(line, error.line) : assert_nil(error.line)
  end
end
