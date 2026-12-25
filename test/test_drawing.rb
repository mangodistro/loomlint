# frozen_string_literal: true

require_relative 'helper'
require 'rexml/document'

class TestDrawing < Minitest::Test
  include DraftHelpers

  TWILL = "threading 1-4\ntieup 1+2 2+3 3+4 4+1\ntreadling 1-4\n"

  def view(draft, back: false)
    ends = (0...draft.ends).to_a
    View.new(draft, back ? ends.reverse : ends, (0...draft.picks).to_a, back)
  end

  # Undo the half blocks: lines of text back to rows of squares.
  def squares(lines)
    lines.flat_map do |line|
      pairs = line.each_char.map { |c| { ' ' => '..', '▀' => '#.', '▄' => '.#', '█' => '##' }.fetch(c) }
      [pairs.map { |pair| pair[0] }.join, pairs.map { |pair| pair[1] }.join]
    end
  end

  # Read the colors back out of the escape codes, as [upper, lower] rows.
  def painted(lines)
    lines.flat_map do |line|
      fore = back = nil
      upper = []
      lower = []
      line.scan(/\e\[([\d;]*)m|(.)/) do |codes, glyph|
        if codes
          assert_match(/\A0(;[34]8;2(;\d+){3})*\z/, codes)
          fore = codes[/;38;2;([\d;]+?)(?=;48|\z)/, 1]&.split(';')&.map(&:to_i)
          back = codes[/;48;2;([\d;]+)/, 1]&.split(';')&.map(&:to_i)
        else
          top, bottom = { '█' => [fore, fore], '▀' => [fore, back], '▄' => [back, fore], ' ' => [nil, nil] }.fetch(glyph)
          upper << top
          lower << bottom
        end
      end
      [upper, lower]
    end
  end

  def test_layout
    assert_equal ['  ▄▀   ▄█▀',
                  '▄▀    █▀ ▄',
                  '',
                  '▀█▄   ▀▄',
                  '▄ ▀█    ▀▄'], Drawing.new(view(draft(TWILL))).lines
  end

  def test_what_is_drawn_is_the_cloth
    rng = Random.new(60)
    200.times do
      rows = random_rows(rng)
      d = draft("cloth\n#{rows.join("\n")}\n")
      body = squares(Drawing.new(view(d)).lines.drop((d.shafts + 1) / 2 + 1))
      drawn = body.first(d.picks).map { |row| row.ljust(d.ends, '.')[0, d.ends] }
      assert_equal rows, drawn
    end
  end

  def test_what_is_painted_is_the_color_on_top
    rng = Random.new(61)
    50.times do
      d = draft("cloth\n#{random_rows(rng).join("\n")}\n\nwarp R B2\nweft G B\n")
      v = view(d)
      body = painted(Drawing.new(v, color: :full).lines.drop((d.shafts + 1) / 2 + 1))
      d.picks.times { |y| d.ends.times { |x| assert_equal v.color(x, y), body[y][x] } }
    end
  end

  def test_the_colors_of_the_threads_are_shown_beside_the_cloth
    lines = Drawing.new(view(draft(TWILL + "warp K2 W2\nweft W2 K2\n"))).lines
    assert_equal '▀▀', lines[2]
    assert_equal ['▀█▄   ▀▄', '▄ ▀█    ▀▄'].size, lines.drop(3).size
    assert_equal ['  ', '█ '], lines.drop(3).map { |line| line[5, 2] }
  end

  def test_the_back_is_the_mirror_image_with_the_other_thread_showing
    d = draft(File.read("#{ROOT}/examples/houndstooth.txt"))
    front = view(d)
    back = view(d, back: true)
    d.picks.times do |y|
      d.ends.times { |x| refute_equal front.warp_on_top?(x, y), back.warp_on_top?(d.ends - 1 - x, y) }
    end
  end

  def test_cloth_of_one_color_still_shows_its_structure
    %w[K W B].each do |c|
      one = Drawing.new(view(draft(TWILL + "warp #{c}\nweft #{c}\n"))).lines
      assert_equal Drawing.new(view(draft(TWILL))).lines, one
      v = view(draft(TWILL + "warp #{c}\nweft #{c}\n"))
      refute_equal v.color(0, 0), v.color(3, 0)
    end
  end

  def test_wide_cloth_is_cropped_to_the_terminal
    d = draft(TWILL.sub('1-4', '1-4 x30'))
    drawing = Drawing.new(view(d), width: 60)
    assert_equal 54, drawing.cropped
    assert_operator drawing.lines.map(&:size).max, :<=, 60
    assert_nil Drawing.new(view(d), width: 126).cropped
    assert_equal 8, Drawing.new(view(d), width: 3).cropped
  end

  def test_every_terminal_color_is_nearest_to_itself
    levels = [0, 95, 135, 175, 215, 255]
    drawing = Drawing.new(view(draft(TWILL)), color: :cube)
    levels.product(levels, levels).each_with_index { |rgb, i| assert_equal 16 + i, drawing.send(:nearest, rgb) }
    (0..23).each { |i| assert_equal 232 + i, drawing.send(:nearest, [8 + 10 * i] * 3) }
  end

  # --- SVG ----------------------------------------------------------------------------

  # Paint the rectangles in order and see which color ends up at each crossing.
  def test_svg_shows_the_right_thread_at_every_crossing
    rng = Random.new(62)
    30.times do |i|
      d = draft("title a < b & c\ncloth\n#{random_rows(rng).join("\n")}\n\nwarp R B2\nweft G Y\n")
      v = view(d, back: i.odd?)
      root = REXML::Document.new(Svg.dump(v)).root
      assert_equal 'a < b & c', root.elements['title'].text
      threads = root.get_elements('g/rect').map { |r| [*%w[x y width height].map { |k| r.attributes[k].to_f }, r.attributes['fill']] }
      left = Svg::PAD
      top = Svg::PAD * 2 + d.shafts * Svg::CELL
      d.picks.times do |y|
        d.ends.times do |x|
          cx = left + (x + 0.5) * Svg::CELL
          cy = top + (y + 0.5) * Svg::CELL
          shown = threads.select { |rx, ry, w, h, _| cx.between?(rx, rx + w) && cy.between?(ry, ry + h) }.last.last
          name = v.warp_on_top?(x, y) ? d.warp[v.ends[x]] : d.weft[y]
          assert_equal format('#%02x%02x%02x', *COLORS[name]), shown
        end
      end
    end
  end

  def test_svg_draws_one_bar_for_each_float_on_the_face
    d = draft(TWILL)
    bars = REXML::Document.new(Svg.dump(view(d))).root.get_elements('g/rect').size
    assert_equal 4 + 4 + d.cols.sum { |col| col.scan(/1+/).size }, bars
  end
end
