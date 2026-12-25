# frozen_string_literal: true

require_relative 'helper'

class TestWif < Minitest::Test
  include DraftHelpers

  TWILL = <<~WIF
    ; written by hand for this test
    [WIF]
    Version=1.1
    Source Program=none
    Date=May 1, 2001

    [Text]
    Title=Little twill

    [WEAVING]
    Shafts=4
    Treadles=4
    Rising Shed=true      ; jack loom

    [WARP]
    Threads=6
    Color=1

    [WEFT]
    Threads=4
    Color=2,90,90,90

    [COLOR PALETTE]
    Entries=3
    Range=0,999

    [COLOR TABLE]
    1=0,0,0
    2=999,999,999
    3=999,500,0

    [THREADING]
    6=2
    1=1
    2=2
    3=3
    4=4 ; the last shaft
    5=1

    [TIEUP]
    1=1,2
    2=2,3
    3=3,4
    4=1,4

    [TREADLING]
    1=1
    2=2
    3=3
    4=4

    [WARP COLORS]
    3=3
  WIF

  def test_reads_a_draft
    d = Wif.parse(TWILL)
    assert_equal 'Little twill', d.title
    assert_equal [1, 2, 3, 4, 1, 2], d.threading.flatten
    assert_equal ['##..##', '.##..#', '..##..', '#..##.'], face(d)
    assert_equal %w[1 1 3 1 1 1], d.warp
    assert_equal %w[2 2 2 2], d.weft
    assert_equal({ '1' => [0, 0, 0], '2' => [255, 255, 255], '3' => [255, 128, 0] }, d.palette)
    assert_empty d.notes
  end

  def test_a_blank_title_is_no_title
    assert_nil Wif.parse(TWILL.sub('Title=Little twill', 'Title= ')).title
    assert_nil draft("title\nthreading 1\nlift 1\n").title
  end

  def test_color_range_need_not_start_at_zero
    d = Wif.parse(TWILL.sub('Range=0,999', 'Range=100,200').sub('1=0,0,0', '1=100,150,200'))
    assert_equal [0, 128, 255], d.palette['1']
  end

  def test_names_ignore_case_and_lines_may_end_either_way
    shouted = TWILL.gsub(/^\[(.*?)\]|^[A-Za-z ]+(?==)/) { |name| name.swapcase }
    refute_equal TWILL, shouted
    assert_equal face(Wif.parse(TWILL)), face(Wif.parse(shouted))
    assert_equal face(Wif.parse(TWILL)), face(Wif.parse(TWILL.gsub("\n", "\r\n")))
  end

  # A sinking shed lowers the shafts it names, so the same numbers show the other face.
  def test_a_sinking_shed_turns_the_cloth_over
    flipped = face(Wif.parse(TWILL)).map { |row| row.tr('#.', '.#') }
    assert_equal flipped, face(Wif.parse(TWILL.sub('Rising Shed=true', 'Rising Shed=0')))
    assert_equal face(Wif.parse(TWILL)), face(Wif.parse(TWILL.sub(/^Rising Shed.*\n/, '')))
  end

  def test_missing_rows_are_threads_that_do_nothing
    d = Wif.parse(TWILL.sub("3=3\n4=4 ; the last shaft\n", "4=4\n"))
    assert_equal [[1], [2], [], [4], [1], [2]], d.threading
  end

  def test_an_end_on_two_shafts_rises_with_either
    d = Wif.parse(TWILL.sub("\n1=1\n2=2\n3=3\n4=4 ;", "\n1=1,3\n2=2\n3=3\n4=4 ;"))
    assert_equal [1, 3], d.threading[0]
    assert_equal %w[# # # #], face(d).map { |row| row[0] }
  end

  def test_lift_plan_is_used_only_without_a_tie_up
    plan = "\n[LIFTPLAN]\n1=1\n2=2\n3=3\n4=0\n"
    assert_equal ['##..##', '.##..#', '..##..', '#..##.'], face(Wif.parse(TWILL + plan))
    d = Wif.parse(TWILL.sub(/^\[TIEUP\].*?(?=^\[TREADLING)/m, '') + plan)
    assert_nil d.tieup
    assert_equal ['#...#.', '.#...#', '..#...', '......'], face(d)
  end

  def test_private_sections_are_skipped_whole
    assert_equal face(Wif.parse(TWILL)), face(Wif.parse("[PRIVATE SOMEAPP THREADING]\n1=4\nnot even a key\n" + TWILL + "[PRIVATE X Y]\n1=9\n"))
  end

  def test_rows_past_the_end_are_ignored_and_reported
    d = Wif.parse(TWILL.sub('Threads=6', 'Threads=4'))
    assert_equal 4, d.ends
    assert_equal ['[THREADING] has 2 more rows than the 4 it should; ignored'], d.notes
  end

  def test_thread_counts_can_be_worked_out
    assert_equal [6, 4], Wif.parse(TWILL.gsub(/^Threads=.*\n/, '')).then { |d| [d.ends, d.picks] }
  end

  def test_threads_the_color_list_leaves_out
    d = Wif.parse(TWILL.sub('Color=2,90,90,90', '') + "[WEFT COLORS]\n2=3\n")
    assert_equal ['uncolored weft', '3', 'uncolored weft', 'uncolored weft'], d.weft
    assert_equal [COLORS['W'], [255, 128, 0]], d.weft.first(2).map { |c| d.palette[c] }
  end

  def test_drafts_without_colors_get_dark_warp_and_light_weft
    d = Wif.parse(TWILL.gsub(/^\[COLOR.*?(?=^\[)/m, ''))
    assert_equal [['K'], ['W']], [d.warp.uniq, d.weft.uniq]
  end

  def test_errors
    assert_input_error(/no \[THREADING\] section/) { Wif.parse("[WIF]\nVersion=1.1\n") }
    assert_input_error(/needs \[TIEUP\] and \[TREADLING\], or \[LIFTPLAN\]/) { Wif.parse(TWILL.sub('[TIEUP]', '[OTHER]')) }
    assert_input_error(/expected a whole number, found 'four'/, TWILL.lines.index("4=4 ; the last shaft\n") + 1) { Wif.parse(TWILL.sub('4=4 ;', '4=four ;')) }
    assert_input_error(/found '-1'/, TWILL.lines.index("5=1\n") + 1) { Wif.parse(TWILL.sub("5=1\n", "5=-1\n")) }
    assert_input_error(/\[WARP\] has 0 threads|no threads/) { Wif.parse(TWILL.sub('Threads=6', 'Threads=0')) }
    assert_input_error(/the limit is 10000/) { Wif.parse(TWILL.sub('Threads=6', 'Threads=999999')) }
    assert_input_error(/\A100001 shafts or treadles is over the limit of 10000\z/) { Wif.parse(TWILL.sub("5=1\n", "5=100001\n")) }
    assert_input_error(/\[TIEUP\] would need 100001 rows/) { Wif.parse(TWILL.sub('Treadles=4', 'Treadles=100001')) }
    assert_input_error(/\[TIEUP\] would need 99999999999 rows/) { Wif.parse(TWILL.sub("4=1,4\n", "99999999999=1,4\n")) }
  end

  def test_what_is_written_has_what_the_format_requires
    text = Wif.dump(draft(File.read("#{ROOT}/examples/houndstooth.txt")), date: 'June 1, 2026')
    sections = text.scan(/^\[(.*)\]/).flatten
    assert_equal %w[WIF CONTENTS], sections.first(2)
    assert_equal sections.drop(2), text[/\[CONTENTS\]\n(.*?)\n\n/m, 1].lines.map { |l| l[/\A(.*)=1/, 1] }
    ['Version=1.1', 'Source Program=loomlint', 'Date=June 1, 2026', 'Shafts=4', 'Treadles=4', 'Rising Shed=1', 'Threads=32',
     'Entries=2', 'Range=0,255', 'Title=Houndstooth'].each { |line| assert_includes text.lines.map(&:chomp), line }
    assert_includes sections, 'LIFTPLAN'
  end

  # Two entries for one color can mean two shuttles, which the edge check depends on.
  def test_colors_that_look_alike_stay_apart
    white = COLORS['W'].join(',')
    text = TWILL.sub('Range=0,999', 'Range=0,255').sub('2=999,999,999', "2=#{white}").sub('3=999,500,0', "3=#{white}")
    d = Wif.parse(text + "[WEFT COLORS]\n1=2\n2=3\n3=2\n4=3\n")
    assert_equal [[0, 2], [1, 3]], Cloth.new(d).shuttles.values
    [Wif.parse(Wif.dump(d)), TextDraft.parse(TextDraft.dump(d))].each do |back|
      assert_equal [[0, 2], [1, 3]], Cloth.new(back).shuttles.values
      assert_equal [COLORS['W']], back.weft.map { |c| back.palette[c] }.uniq
    end
  end

  def test_round_trip
    rng = Random.new(40)
    150.times do
      shafts = rng.rand(1..6)
      set = -> { (1..shafts).select { rng.rand < 0.4 } }
      structure = if rng.rand < 0.5 then { lift: [[1]] + Array.new(rng.rand(1..30)) { set.call } }
                  else { tieup: [[1]] + Array.new(3) { set.call }, treadling: Array.new(rng.rand(1..30)) { [rng.rand(1..4)] } }
                  end
      d = Draft.new(threading: Array.new(rng.rand(1..30)) { [rng.rand(1..shafts)] }, rising: rng.rand < 0.5,
                    warp: %w[K W R].sample(2, random: rng), weft: %w[B K].shuffle(random: rng), **structure)
      back = Wif.parse(Wif.dump(d))
      %i[threading tieup treadling lift rising rows].each { |f| d.send(f).nil? ? assert_nil(back.send(f)) : assert_equal(d.send(f), back.send(f), f) }
      assert_equal d.warp.map { |c| d.palette[c] }, back.warp.map { |c| back.palette[c] }
      assert_equal d.weft.map { |c| d.palette[c] }, back.weft.map { |c| back.palette[c] }
      assert_empty back.notes
      # and from there to text and back again
      assert_equal d.rows, TextDraft.parse(TextDraft.dump(back)).rows
    end
  end
end
