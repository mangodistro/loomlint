# frozen_string_literal: true

require_relative 'helper'

class TestTextDraft < Minitest::Test
  include DraftHelpers

  def threading(text)
    draft("threading #{text}\nlift 1\n").threading.map { |shafts| shafts.empty? ? '0' : shafts.join('+') }.join(' ')
  end

  def test_sequences
    {
      '1 2 3 4' => '1 2 3 4',
      '1, 2, 3' => '1 2 3',
      '1-4' => '1 2 3 4',
      '4-1' => '4 3 2 1',
      '3-3' => '3',
      '1-4 x2' => '1 2 3 4 1 2 3 4',
      '1-2x2' => '1 2 1 2',
      '1–3 ×2' => '1 2 3 1 2 3',
      '4 x3' => '4 4 4',
      '(1-4 3-2) x2 1' => '1 2 3 4 3 2 1 2 3 4 3 2 1',
      '1 2 (3 4) x2' => '1 2 3 4 3 4',
      '1-2 x2 3-4 x2' => '1 2 1 2 3 4 3 4',
      '((1 2) x2 3) x2' => '1 2 1 2 3 1 2 1 2 3',
      '1+3 2' => '1+3 2',
      '3+1+3' => '1+3',
      '0 1' => '0 1'
    }.each { |text, expected| assert_equal expected, threading(text), text }
  end

  # "1 2 3 4 x8" reads as eight rounds of 1 2 3 4 to a person and as eight 4s to a
  # parser. Neither guess is safe, so it has to be spelled out.
  def test_a_repeat_that_could_mean_two_things_is_refused
    ['1 2 3 4 x8', '1-4 3-2 x8', '(1 2) 3 x8', '1 x2 3 4 x2'].each do |text|
      assert_input_error(/could repeat one item or all of them/, 1) { threading(text) }
    end
  end

  def test_malformed_sequences
    { '(1 2' => /'\(' without/, '1 2)' => /'\)' without/, 'x4' => /nothing for 'x4'/, '1 x0' => /nothing for 'x0'/,
      '1 x2 x2' => /nothing for 'x2'/, '1-' => /can't read '1-'/, '0-3' => /can't read '0-3'/, 'two' => /can't read 'two'/,
      '1.5' => /can't read '1.5'/, '' => /is empty/, '()' => /is empty/, '1-4 x9999' => /over the limit/,
      '99999999' => /over the limit/, '((1-9 x99) x99) x99' => /over the limit/ }.each do |text, message|
      assert_input_error(message, 1) { threading(text) }
    end
  end

  def test_layout_of_the_file
    d = draft("# a comment\n\n  # another\ntitle: Sample  # why not\nTHREADING: 1-4   # straight\n  4-1\n\ntie-up 1 2\ntreadling 1 2\n")
    assert_equal 'Sample', d.title
    assert_equal [1, 2, 3, 4, 4, 3, 2, 1], d.threading.flatten
    assert_equal [[1], [2]], d.tieup
  end

  def test_treadling_as_threading
    ['as threading', 'as threaded', 'as writ', 'As Threading'].each do |text|
      d = draft("threading (1-4 3-2) x2\ntieup 1+2 2+3 3+4 4+1\ntreadling #{text}\n")
      assert_equal d.threading, d.treadling
    end
  end

  def test_without_a_tie_up_each_treadle_lifts_its_own_shaft
    d = draft("threading 1-3\ntreadling 3 1\n")
    assert_equal [[1], [2], [3]], d.tieup
    assert_equal [[3], [1]], d.lift
  end

  def test_several_treadles_at_once_lift_all_their_shafts
    assert_equal [[1, 2, 3], []], draft("threading 1-3\ntieup 1+2 2+3\ntreadling 1+2 0\n").lift
  end

  def test_missing_and_conflicting_lines
    assert_input_error(/no 'threading' line/) { draft('') }
    assert_input_error(/no 'treadling' line/) { draft("threading 1\n") }
    assert_input_error(/treadle 5 is used, but the tie-up only has 4/, 3) { draft("threading 1-4\ntieup 1-4\ntreadling 1-5\n") }
    assert_input_error(/'treadling' can't be used with it/, 3) { draft("threading 1\nlift 1\ntreadling 1\n") }
    assert_input_error(/given twice \(first on line 1\)/, 3) { draft("threading 1\nlift 1\nthreading 2\n") }
    assert_input_error(/unknown keyword 'treading'/, 2) { draft("title x\ntreading 1\n") }
    assert_input_error(/either 'rising' or 'sinking'/, 1) { draft("shed up\nthreading 1\nlift 1\n") }
  end

  # --- colors -----------------------------------------------------------------------

  def test_color_orders_repeat_to_fit
    d = draft("threading 1 x7\nlift 1 x5\nwarp K2 w\nweft (B R2) x2\n")
    assert_equal %w[K K W K K W K], d.warp
    assert_equal %w[B R R B R], d.weft
  end

  def test_one_color_order_can_follow_the_other
    d = draft("threading 1 x4\nlift 1 x3\nwarp G R\nweft as warp\n")
    assert_equal %w[G R G], d.weft
    assert_input_error(/needs a 'weft' line to copy/, 3) { draft("threading 1\nlift 1\nwarp as weft\nweft as warp\n") }
  end

  def test_named_colors
    d = draft("threading 1\nlift 1\nwarp flax2 Sky\ncolor flax #c8b48a\ncolour SKY #8bf  # short form\n")
    assert_equal [200, 180, 138], d.palette['FLAX']
    assert_equal [136, 187, 255], d.palette['SKY']
  end

  def test_bad_colors
    assert_input_error(/no color called 'Q'/, 3) { draft("threading 1\nlift 1\nwarp Q4\n") }
    assert_input_error(/expected a color and a count/, 3) { draft("threading 1\nlift 1\nwarp 4K\n") }
    assert_input_error(/could repeat one item/, 3) { draft("threading 1\nlift 1\nwarp K4 W4 x2\n") }
    assert_input_error(/expected something like/, 1) { draft("color S c8553d\n") }
    assert_input_error(/x is for repeats/, 1) { draft("color x #000\n") }
  end

  # --- pictures ---------------------------------------------------------------------

  def test_a_picture_becomes_the_smallest_draft_that_weaves_it
    d = draft("cloth\n#..#..\n.##.##\n#..#..\n")
    assert_equal ['#..#..', '.##.##', '#..#..'], face(d)
    assert_equal [1, 2, 2, 1, 2, 2], d.threading.flatten
    assert_equal [1, 2, 1], d.treadling.flatten
    assert_equal [[1], [2]], d.tieup
  end

  def test_random_pictures_survive
    rng = Random.new(30)
    300.times do
      rows = random_rows(rng)
      d = draft("cloth\n#{rows.join("\n")}\n")
      assert_equal rows, face(d)
      assert_equal rows.uniq.size, d.tieup.size
      assert_equal rows.map(&:chars).transpose.uniq.size, d.shafts
    end
  end

  def test_a_picture_can_repeat
    assert_equal ['#.#.#.', '.#.#.#'] * 2, face(draft("cloth 3x2\n#.\n.#\n"))
  end

  def test_other_ways_to_draw_the_squares
    assert_equal ['#.#', '.#.'], face(draft("cloth\n  X0█\n  -1·\n"))
  end

  def test_the_picture_ends_at_a_blank_line
    d = draft("cloth\n#.\n.#\n\nwarp R\ntitle After\n")
    assert_equal [%w[R R], 'After'], [d.warp, d.title]
  end

  def test_bad_pictures
    assert_input_error(/this row is 3 wide, the first is 2/, 3) { draft("cloth\n#.\n#..\n") }
    assert_input_error(/'w' in the picture/, 4) { draft("cloth\n#.\n.#\nwarp K\n") }
    assert_input_error(/no picture/, 1) { draft("cloth\n\n#.\n") }
    assert_input_error(/something like 'cloth 4x6'/, 1) { draft("cloth 4\n#.\n") }
    assert_input_error(/something like 'cloth 4x6'/, 1) { draft("cloth 0x2\n#.\n") }
    assert_input_error(/over the limit/, 1) { draft("cloth 9999x1\n#.\n") }
    assert_input_error(/'threading' can't be used with it/, 1) { draft("threading 1\ncloth\n#.\n") }
  end

  # --- writing ----------------------------------------------------------------------

  def test_dump_is_as_short_as_a_person_would_write_it
    text = "title Houndstooth\nthreading 1-4 x8\ntieup 1+2 2+3 3+4 1+4\ntreadling (1-4 3 2) x4\nwarp K4 W4\nweft K4 W4\n"
    assert_equal text, TextDraft.dump(draft(text))
    assert_equal "threading 4-1 2 2 1\nlift 1 0 1+2\ncolor S #102030\nwarp S\nweft W\n",
                 TextDraft.dump(draft("threading 4 3 2 1 2 2 1\nlift 1 0 1+2\nwarp S\ncolor S #102030\n"))
  end

  # "# " starts a comment, so a title from elsewhere can't be copied as it stands.
  def test_a_title_with_a_hash_keeps_its_end
    d = Draft.new(threading: [[1]], lift: [[1]], title: 'Draft # 12, for A # B')
    assert_equal 'Draft #12, for A #B', TextDraft.parse(TextDraft.dump(d)).title
  end

  def test_dump_round_trips
    rng = Random.new(31)
    200.times do
      shafts = rng.rand(1..6)
      set = -> { (1..shafts).select { rng.rand < 0.4 } }
      structure = if rng.rand < 0.5 then { lift: Array.new(rng.rand(1..60)) { set.call } }
                  else { tieup: Array.new(3) { set.call }, treadling: Array.new(rng.rand(1..60)) { (1..3).select { rng.rand < 0.4 } } }
                  end
      d = Draft.new(threading: Array.new(rng.rand(1..60)) { rng.rand < 0.9 ? [rng.rand(1..shafts)] : set.call },
                    rising: rng.rand < 0.5, title: ('T' if rng.rand < 0.5), palette: COLORS.merge('INK' => [1, 2, 3]),
                    warp: Array.new(rng.rand(1..5)) { %w[K W INK].sample(random: rng) }, weft: %w[R INK], **structure)
      text = TextDraft.dump(d)
      back = TextDraft.parse(text)
      %i[title threading tieup treadling lift rising warp weft rows].each do |field|
        d.send(field).nil? ? assert_nil(back.send(field)) : assert_equal(d.send(field), back.send(field), "#{field}\n#{text}")
      end
      (d.warp + d.weft).uniq.each { |color| assert_equal d.palette[color], back.palette[color] }
    end
  end
end
