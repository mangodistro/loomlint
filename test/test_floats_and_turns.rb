# frozen_string_literal: true

require_relative 'helper'

class TestFloatsAndTurns < Minitest::Test
  include DraftHelpers

  # Every float the slow way: walk along each thread and look at what it crosses.
  def walk(draft, layer)
    found = Hash.new(0)
    count = lambda do |kind, threads, others|
      threads.each do |t|
        length = 0
        others.each_with_index do |o, i|
          over = kind == :warp ? draft.rows[o][t] == '1' : draft.rows[t][o] == '0'
          length += 1
          following = others[i + 1]
          same = following && (kind == :warp ? draft.rows[following][t] == '1' : draft.rows[t][following] == '0') == over
          next if same

          found[[kind, length, over]] += 1
          length = 0
        end
      end
    end
    count.call(:warp, layer.ends, layer.picks)
    count.call(:weft, layer.picks, layer.ends)
    found
  end

  def test_floats_agree_with_walking_every_thread
    rng = Random.new(50)
    400.times do
      c = Cloth.new(picture(*random_rows(rng)))
      c.woven.each do |layer|
        found = Hash.new(0)
        c.floats(layer).each { |f| found[[f.kind, f.length, f.over]] += f.alike }
        assert_equal walk(c.draft, layer), found
      end
    end
  end

  def test_threads_that_do_the_same_are_counted_together
    c = cloth("threading 1-4 x5\ntieup 1+2 2+3 3+4 4+1\ntreadling 1-4 x3\n")
    longest = c.floats(c.layers[0]).select { |f| f.kind == :warp }.max_by(&:length)
    assert_equal [2, 0, [1, 2], false, 5], [longest.length, longest.thread, longest.across, longest.over, longest.alike]
  end

  # In the full picture a top-layer end lies over three picks running. Two of those
  # belong to the other layer; in its own cloth the thread never floats at all.
  def test_floats_are_measured_inside_a_layer
    c = cloth(File.read("#{ROOT}/examples/tube.txt"))
    assert_equal 3, c.draft.cols[0].scan(/1+/).map(&:size).max
    assert_equal [1], c.layers.flat_map { |layer| c.floats(layer) }.map(&:length).uniq
  end

  # --- the edges --------------------------------------------------------------------

  def misses(cloth, start)
    cloth.shuttles.values.map { |picks| cloth.turns(picks, start) }.map { |t| [t.missed, t.turned] }
  end

  def test_plain_weave_catches_at_every_turn
    c = cloth("threading (1 2) x6\ntreadling (1 2) x5\n")
    assert_equal [[[0, 0], [4, 5]]], misses(c, 0)
    assert_equal [[[0, 0], [5, 4]]], misses(c, 1)
  end

  # A straight 2/2 twill catches at every turn or at none, depending only on the side
  # the shuttle starts from.
  def test_a_straight_twill_is_all_or_nothing
    c = cloth("threading 1-4 x6\ntieup 1+2 2+3 3+4 4+1\ntreadling 1-4 x6\n")
    assert_equal [[[11, 12], [11, 12]]], misses(c, 0)
    assert_equal [[[0, 0], [12, 11]]], misses(c, 1)
  end

  # A loose thread outside the cloth is not its edge.
  def test_the_edge_is_the_outermost_woven_end
    c = cloth("threading 5 (1-4) x6 5\ntieup 1+2 2+3 3+4 4+1\ntreadling 1-4 x6\n")
    assert_equal [[[11, 12], [11, 12]]], misses(c, 0)
    assert_equal [[[0, 0], [12, 11]]], misses(c, 1)
  end

  def test_a_1_3_twill_misses_half_the_time_from_either_side
    c = cloth("threading 1-4 x4\ntieup 1-4\ntreadling 1-4 x4 1\n")
    assert_equal [[[4, 4], [8, 8]]], misses(c, 0)
    assert_equal [[[4, 4], [8, 8]]], misses(c, 1)
  end

  def test_reading_the_cloth_from_the_other_side_swaps_the_edges
    rng = Random.new(51)
    200.times do
      rows = random_rows(rng)
      a = Cloth.new(picture(*rows))
      b = Cloth.new(picture(*rows.map(&:reverse)))
      picks = (0...a.draft.picks).to_a
      there = a.turns(picks, 0)
      back = b.turns(picks, 1)
      assert_equal [there.turned, there.missed], [back.turned.reverse, back.missed.reverse]
      assert_equal there.joins.values.flatten.sort, back.joins.values.flatten.map { |edge| 1 - edge }.sort
    end
  end

  # --- which layers the weft joins ----------------------------------------------------

  def joins(treadling, weft: 'W')
    text = "threading (1 3 2 4) x4\ntieup 1 2 1+2+3 1+2+4\ntreadling #{treadling}\nweft #{weft}\n"
    c = cloth(text)
    assert_equal 2, c.woven.size
    found = Hash.new { |h, k| h[k] = [] }
    c.shuttles.each_value { |picks| c.turns(picks, 0).joins.each { |pair, edges| found[pair] |= edges } }
    found
  end

  def test_alternating_layers_makes_a_tube
    assert_equal({ [0, 1] => [1, 0] }, joins('(1 3 2 4) x4'))
  end

  def test_top_bottom_bottom_top_folds_at_one_edge
    assert_equal({ [0, 1] => [1] }, joins('(1 3 4 2) x4'))
  end

  def test_two_picks_a_layer_folds_at_the_other
    assert_equal({ [0, 1] => [0] }, joins('(1 2 3 4) x4'))
  end

  def test_a_shuttle_for_each_layer_leaves_them_apart
    assert_empty joins('(1 3 2 4) x4', weft: 'R B')
  end

  def test_three_layers_fold_like_a_letter
    c = cloth("threading (5 3 1 6 4 2) x4\ntieup 1 2 1+2+3 1+2+4 1+2+3+4+5 1+2+3+4+6\ntreadling (1 3 5 6 4 2) x3\n")
    assert_equal({ [0, 1] => [1], [1, 2] => [0] }, c.turns((0...18).to_a, 0).joins)
  end
end
