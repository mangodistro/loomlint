# frozen_string_literal: true

require_relative 'helper'
require 'tsort'

class TestLayers < Minitest::Test
  include DraftHelpers

  # --- three independent ways to get the answer -----------------------------------

  # "Lies over" as a graph on single threads. Its strongly connected components are the
  # pieces that lift off, top first. Knows nothing about scores or shared shafts.
  def components(draft)
    ends = (0...draft.ends).map { |e| [:end, e] }
    picks = (0...draft.picks).map { |p| [:pick, p] }
    beneath = lambda do |(kind, i), &visit|
      if kind == :end
        picks.each { |_, p| visit.call([:pick, p]) if draft.rows[p][i] == '1' }
      else
        ends.each { |_, e| visit.call([:end, e]) if draft.rows[i][e] == '0' }
      end
    end
    parts = TSort.strongly_connected_components(->(&visit) { (ends + picks).each(&visit) }, beneath).reverse
    parts.map { |part| part.partition { |kind, _| kind == :end }.map { |threads| threads.map(&:last).sort } }
  end

  # The definition itself: is there any proper subset of the threads with nothing outside
  # it lying on top of anything inside it?
  def comes_apart?(draft)
    n = draft.ends
    (1...(1 << (n + draft.picks)) - 1).any? do |set|
      draft.rows.each_with_index.all? do |row, p|
        in_set = set[n + p]
        (0...n).all? { |e| set[e] == in_set || (row[e] == '1') == (set[e] == 1) }
      end
    end
  end

  # The hand method: lift one thread, then everything lying on it, and so on.
  def lifted_with(draft, first_end)
    ends = [first_end]
    picks = []
    loop do
      before = ends.size + picks.size
      picks |= (0...draft.picks).select { |p| ends.any? { |e| draft.rows[p][e] == '0' } }
      ends |= (0...draft.ends).select { |e| picks.any? { |p| draft.rows[p][e] == '1' } }
      return before if ends.size + picks.size == before
    end
  end

  def test_agrees_with_trying_every_subset
    rng = Random.new(20)
    apart = 0
    500.times do
      d = picture(*random_rows(rng, 5))
      expected = comes_apart?(d)
      apart += 1 if expected
      assert_equal !expected, Cloth.new(d).one_piece?, face(d).join("\n")
    end
    assert_operator apart, :>, 100
    assert_operator 500 - apart, :>, 20
  end

  def test_agrees_with_connected_components_layer_by_layer
    rng = Random.new(21)
    seen = Hash.new(0)
    1500.times do
      d = picture(*random_rows(rng))
      expected = components(d)
      woven = expected.select { |ends, picks| ends.any? && picks.any? }
      found = Cloth.new(d)
      assert_equal woven, found.woven.map(&:to_a), face(d).join("\n")
      loose = found.layers.reject(&:woven?)
      assert_equal (expected - woven).flat_map(&:first).sort, loose.flat_map(&:ends).sort
      assert_equal (expected - woven).flat_map(&:last).sort, loose.flat_map(&:picks).sort
      seen[woven.size] += 1
    end
    (0..3).each { |layers| assert_operator seen[layers], :>, 20, "too few cloths with #{layers} layers to mean much" }
  end

  def test_shared_shafts_and_treadles_do_not_change_the_answer
    rng = Random.new(22)
    200.times do
      shafts = rng.rand(1..5)
      treadles = rng.rand(1..5)
      d = Draft.new(threading: Array.new(rng.rand(1..10)) { [rng.rand(1..shafts)] },
                    tieup: Array.new(treadles) { (1..shafts).select { rng.rand < 0.5 } },
                    treadling: Array.new(rng.rand(1..10)) { [rng.rand(1..treadles)] })
      woven = components(d).select { |ends, picks| ends.any? && picks.any? }
      assert_equal woven, Cloth.new(d).woven.map(&:to_a)
    end
  end

  # --- cloth with a known answer --------------------------------------------------

  def test_plain_weave_holds_together
    assert Cloth.new(picture('#.', '.#')).one_piece?
  end

  # Every end over the same number of picks and every pick over the same number of ends
  # is always one piece, which covers all the ordinary twills and satins.
  def test_twills_and_satins_hold_together
    (3..9).each do |size|
      (1...size).each do |ups|
        (1...size).select { |step| step.gcd(size) == 1 }.each do |step|
          rows = (0...size).map { |p| (0...size).map { |e| (e - p * step) % size < ups ? '#' : '.' }.join }
          assert Cloth.new(picture(*rows)).one_piece?, "#{ups}/#{size - ups}, step #{step}"
        end
      end
    end
  end

  # Clapham (1985): if every thread passes both over and under more than a quarter of
  # the threads it crosses, the cloth hangs together.
  def test_claphams_quarter_theorem
    rng = Random.new(23)
    qualified = 0
    3000.times do
      rows = Array.new(6) { Array.new(6) { rng.rand < 0.5 ? '#' : '.' }.join }
      counts = (rows + rows.map(&:chars).transpose.map(&:join)).map { |line| line.count('#') }
      next unless counts.all? { |c| c > 1.5 && 6 - c > 1.5 }

      qualified += 1
      assert Cloth.new(picture(*rows)).one_piece?, rows.join("\n")
    end
    assert_operator qualified, :>, 100
  end

  def test_the_innocent_looking_picture_is_two_layers
    c = cloth(File.read("#{ROOT}/examples/looks-fine.txt"))
    assert_equal 2, c.layers.size
    assert_equal [0, 1, 4, 5], c.layers[0].ends.first(4)
    assert_equal [0, 1, 4, 5], c.layers[0].picks.first(4)
    assert_equal [2, 3, 6, 7], c.layers[1].ends.first(4)
  end

  def test_three_layers_come_out_top_to_bottom
    text = "threading (5 3 1 6 4 2) x4\ntieup 1 2 1+2+3 1+2+4 1+2+3+4+5 1+2+3+4+6\ntreadling 1-6 x4\n"
    c = cloth(text)
    assert_equal([[1, 2], [3, 4], [5, 6]], c.layers.map { |l| l.ends.flat_map { |e| c.draft.threading[e] }.uniq.sort })
    assert_equal([[1, 2], [3, 4], [5, 6]], c.layers.map { |l| l.picks.flat_map { |p| c.draft.treadling[p] }.uniq.sort })
  end

  # Starting the hand method from a thread of the lower layer drags up the whole cloth
  # and looks like "holds together". Starting from the top layer gives the right answer.
  def test_lifting_from_the_wrong_thread_misses_the_second_layer
    d = draft(File.read("#{ROOT}/examples/looks-fine.txt"))
    assert_equal d.ends + d.picks, lifted_with(d, 2)
    assert_equal (d.ends + d.picks) / 2, lifted_with(d, 0)
    assert_equal 2, Cloth.new(d).layers.size
  end

  # --- loose threads --------------------------------------------------------------

  def test_an_end_that_is_never_lifted_lies_underneath
    layers = cloth("threading 1 2 3 1 2 3\ntieup 1 2\ntreadling 1 2 x3\n".sub('1 2 x3', '(1 2) x3')).layers
    assert_equal [[[0, 1, 3, 4], [0, 1, 2, 3, 4, 5]], [[2, 5], []]], layers.map(&:to_a)
    refute layers[1].woven?
  end

  def test_an_empty_shed_leaves_the_pick_on_top
    layers = cloth("threading (1 2) x3\nlift 1 2 0 1 2\n").layers
    assert_equal [[], [2]], layers[0].to_a
    assert layers[1].woven?
  end

  def test_nothing_woven
    layers = cloth("threading 1-3\nlift 1+2+3 1+2+3\n").layers
    assert_equal [[[0, 1, 2], []], [[], [0, 1]]], layers.map(&:to_a)
  end

  # --- the suggested repair ---------------------------------------------------------

  def test_the_suggested_change_really_binds_the_layers
    rng = Random.new(24)
    tried = 0
    1500.times do
      d = picture(*random_rows(rng))
      c = Cloth.new(d)
      next assert_nil(c.binding_change) if c.woven.size < 2

      tried += 1
      text = c.binding_change
      assert_match(/\Alet end \d+ go over pick \d+ \(add shaft \d+ to the lift for pick \d+\)\z/, text)
      e, p, shaft, pick = text.scan(/\d+/).map(&:to_i)
      assert_equal [e, p], [shaft, pick] # one shaft per end here
      lift = d.lift.map(&:dup)
      lift[p - 1] << e
      assert_equal 1, Cloth.new(d.with(lift: lift)).woven.size, face(d).join("\n")
    end
    assert_operator tried, :>, 100
  end

  def test_the_suggestion_names_the_tie_up_square
    assert_equal 'let end 3 go over pick 1 (tie shaft 3 to treadle 1)',
                 cloth(File.read("#{ROOT}/examples/looks-fine.txt")).binding_change
  end

  def test_on_a_sinking_shed_raising_an_end_means_untying_it
    text = File.read("#{ROOT}/examples/tube.txt").sub(/^tieup.*/, 'tieup 2+3+4 4 1+3+4 3') + "shed sinking\n"
    c = cloth(text)
    assert_equal 2, c.woven.size
    assert_equal 'let end 2 go over pick 1 (untie shaft 3 from treadle 1)', c.binding_change
  end

  # --- size -----------------------------------------------------------------------

  # A search that recursed once per thread overflowed the stack here.
  def test_a_thousand_threads_that_are_all_different
    n = 1200
    d = Draft.new(threading: (1..n).map { |i| [i] }, lift: (1..n).map { |p| [p, *(p + 2..n)] })
    assert Cloth.new(d).one_piece?
  end
end
