# frozen_string_literal: true

require_relative 'helper'
require 'open3'

# Every ```console block in the README is a transcript: run it and compare.
class TestReadme < Minitest::Test
  include DraftHelpers

  README = File.read(File.expand_path('../README.md', __dir__), encoding: 'UTF-8')

  README.scan(/^```console\n(.*?)^```$/m).flatten.each do |block|
    block.split(/^\$ /).drop(1).each do |step|
      command, expected = step.split("\n", 2)
      define_method("test_#{command}") do
        out, = Open3.capture2e({ 'NO_COLOR' => '1' }, 'bash', '-c', command, chdir: ROOT)
        assert_equal expected, out.force_encoding('UTF-8')
      end
    end
  end

  def test_the_picture_is_what_the_tool_draws
    d = draft(File.read("#{ROOT}/examples/houndstooth.txt"))
    view = View.new(d, (0...d.ends).to_a, (0...d.picks).to_a, false)
    assert_equal Svg.dump(view), File.read("#{ROOT}/examples/houndstooth.svg")
  end

  def test_the_opening_pattern_is_the_example_file
    assert_equal README[/^```\n(.*?)^```$/m, 1], File.read("#{ROOT}/examples/looks-fine.txt")[/^cloth[^\n]*\n(.*)\z/m, 1]
  end
end
