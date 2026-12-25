# frozen_string_literal: true

require_relative 'helper'
require 'io/console'
require 'open3'
require 'pty'
require 'rbconfig'
require 'stringio'
require 'tmpdir'

class TestCli < Minitest::Test
  include DraftHelpers

  TOOL = File.expand_path('../loomlint', __dir__)

  def loomlint(*args, input: '', env: {})
    out, err, status = Open3.capture3({ 'COLORTERM' => nil, 'NO_COLOR' => nil }.merge(env), RbConfig.ruby, TOOL, *args, stdin_data: input, chdir: ROOT)
    [out.force_encoding('UTF-8'), err.force_encoding('UTF-8'), status.exitstatus]
  end

  # Run it on a real terminal, 36 columns wide.
  def on_terminal(*args, env: {})
    PTY.open do |ours, theirs|
      theirs.winsize = [50, 36]
      base = { 'TERM' => 'xterm-256color', 'COLORTERM' => nil, 'NO_COLOR' => nil }
      pid = spawn(base.merge(env), RbConfig.ruby, TOOL, *args, in: theirs, out: theirs, err: theirs, chdir: ROOT)
      theirs.close
      text = +''
      begin
        loop { text << ours.readpartial(4096) }
      rescue EOFError, Errno::EIO
        Process.wait(pid)
      end
      text.force_encoding('UTF-8').gsub("\r\n", "\n")
    end
  end

  def report(text, *args)
    out, err, status = loomlint('-q', *args, '-', input: text)
    assert_empty err
    [out, status]
  end

  def test_help_and_version
    out, err, status = loomlint('--help')
    assert_equal ['', 0], [err, status]
    assert_match(/\Ausage: loomlint/, out)
    assert_equal ["loomlint #{VERSION}\n", '', 0], loomlint('--version')
  end

  # The help shows a small draft of every line it describes; each has to work.
  def test_every_line_in_the_help_is_accepted
    help = CLI::HELP
    samples = %w[threading tieup treadling lift warp color].map { |k| [k, help[/^  #{k} (.*?)(?:  |$)/, 1]] }.to_h
    assert_equal 6, samples.values.compact.size
    draft("threading #{samples['threading']}\ntieup #{samples['tieup']}\ntreadling #{samples['treadling']}\nwarp #{samples['warp']}\ncolor #{samples['color']}\n")
    draft("threading #{samples['threading']}\nlift #{samples['lift']}\n")
    assert_equal COLORS.keys, help[/built in: (.*)/, 1].split
  end

  def test_exit_status
    assert_equal 0, loomlint('examples/houndstooth.txt')[2]
    assert_equal 1, loomlint('examples/tube.txt')[2]
    assert_equal 0, loomlint('--expect', '2', 'examples/tube.txt')[2]
    assert_equal 1, loomlint('--expect', '2', 'examples/houndstooth.txt')[2]
    assert_equal 0, loomlint('--max-float', '2', 'examples/houndstooth.txt')[2]
    assert_equal 1, loomlint('--max-float', '1', 'examples/houndstooth.txt')[2]
    assert_equal 1, report("threading 1-3\nlift 1 2 1 2\n")[1]
  end

  def test_usage_errors
    [[], %w[a b], %w[--nope x], %w[-l 0 x], %w[-e none x], %w[-m -3 x], %w[--color pink x], %w[examples/tube.txt -o out.pdf], %w[examples/tube.txt -l 3]].each do |args|
      out, err, status = loomlint(*args)
      assert_equal ['', 2], [out, status], args.inspect
      assert_match(/\Aloomlint: .+\n\z/, err)
    end
  end

  def test_errors_name_the_file_and_line
    Dir.mktmpdir do |dir|
      path = File.join(dir, 'bad.txt')
      File.write(path, "threading 1-4\ntreadling 1-4\nwarp Z\n")
      assert_equal "loomlint: #{path}:3: no color called 'Z' (known: K W N R O Y G B A P T; to add it: color Z #8a9bb0)\n", loomlint(path)[1]
    end
    assert_equal "loomlint: stdin:1: unknown keyword 'hello' (known: title threading tieup treadling lift shed warp weft color cloth)\n", loomlint('-', input: 'hello')[1]
    assert_equal "loomlint: No such file or directory - nowhere.wif\n", loomlint('nowhere.wif')[1]
  end

  def test_the_kind_of_file_is_told_from_its_contents
    wif = Wif.dump(draft("threading 1-4\nlift 1-4\n"))
    assert_match(/4 picks from a lift plan/, report("\n\n; made by hand\n#{wif}")[0])
    assert_match(/4 picks from a lift plan/, report("\uFEFF" + wif.gsub("\n", "\r\n"))[0])
    # a long run of blank lines must not make this slow
    assert_equal 2, loomlint('-', input: "\n" * 5000 + 'x')[2]
  end

  def test_old_files_in_the_windows_encoding
    wif = Wif.dump(draft("title TITLE\nthreading 1-4\nlift 1-4\n"))
    assert_match(/\ACaf\u00e9 owner\u2019s \uFFFD: 4 ends/, report(wif.b.sub('TITLE', "Caf\xE9 owner\x92s \x81".b))[0])
  end

  # A title is printed, and drafts are downloaded from strangers.
  def test_escape_codes_in_a_title_are_not_passed_on
    title = "a\e]0;b\a c\e[31m d\u009b2J e\u007f"
    wif = Wif.dump(draft("title TITLE\nthreading 1-4\nlift 1-4\n"))
    ["title #{title}\nthreading 1-4\nlift 1-4\n", wif.sub('TITLE', title)].each do |text|
      assert_equal 'a]0;b c[31m d2J e: 4 ends on 4 shafts, 4 picks from a lift plan', report(text)[0].lines.first.chomp
    end
  end

  # A crash would exit with status 1, which has to mean "not the cloth you asked for".
  def test_file_names_in_any_encoding
    Dir.mktmpdir do |dir|
      path = File.join(dir, "caf\u00e9.txt")
      File.write(path, "cloth\n#\u00e9\n.#\n")
      %w[C C.UTF-8].each do |locale|
        _, err, status = loomlint(path, env: { 'LC_ALL' => locale })
        assert_equal ["loomlint: #{path}:2: '\u00e9' in the picture", 2], [err[/\A.*?picture/], status]
        _, err, status = loomlint("nowhere-\xE9.txt", env: { 'LC_ALL' => locale })
        assert_equal [1, 2], [err.b.lines.size, status]
      end
    end
  end

  def test_writes_each_format
    Dir.mktmpdir do |dir|
      %w[wif txt svg].each { |type| assert_equal 0, loomlint('-q', 'examples/houndstooth.txt', '-o', "#{dir}/h.#{type}")[2] }
      reports = ['examples/houndstooth.txt', "#{dir}/h.wif", "#{dir}/h.txt"].map { |path| loomlint(path)[0] }
      assert_equal 1, reports.uniq.size
      assert_match(/\A<svg /, File.read("#{dir}/h.svg"))
    end
  end

  def test_nothing_is_written_when_the_draft_is_bad
    Dir.mktmpdir do |dir|
      assert_equal 2, loomlint('-', '-o', "#{dir}/x.svg", input: "threading 1\n")[2]
      assert_empty Dir.children(dir)
    end
  end

  # Whatever comes in, it ends in a report or one line of complaint, never a backtrace.
  def test_damaged_drafts
    rng = Random.new(60)
    drafts = Dir["#{ROOT}/examples/*.{txt,wif}"].sort.map { |path| File.binread(path) }
    junk = ['x8', '(', ')', '-', '+', '0', '99', '#', '# ', '.', '=', '[', ']', ',', ';', ' ', "\n", "\r", "\t", "\0", "\xFF",
            "\xE2\x96", '1-4', '-1', 'cloth', 'as warp', '[TIEUP]', '[LIFTPLAN]'].map(&:b)
    seen = Hash.new(0)
    1500.times do
      text = drafts.sample(random: rng).dup
      rng.rand(1..5).times { text[rng.rand(text.size + 1), rng.rand(4)] = junk.sample(random: rng) }
      out = StringIO.new(+'')
      err = StringIO.new(+'')
      status = CLI.run(%w[-m 3 -], out: out, err: err, input: StringIO.new(text))
      seen[status] += 1
      report, complaint = status == 2 ? [/\A\z/, /\Aloomlint: stdin.*\n\z/] : [/^cloth    /, /\A\z/]
      assert_match report, out.string, text
      assert_match complaint, err.string, text
    end
    [0, 1, 2].each { |status| assert_operator seen[status], :>, 50, seen.inspect }
  end

  def test_the_draft_itself_is_never_overwritten
    Dir.mktmpdir do |dir|
      path = File.join(dir, 'mine.txt')
      File.write(path, "# where I got this\nthreading 1-4\nlift 1-4\n")
      File.symlink(path, "#{dir}/link.txt")
      ['mine.txt', 'link.txt', '../' + File.basename(dir) + '/mine.txt'].each do |name|
        out, err, status = loomlint(path, '-o', File.join(dir, name))
        assert_equal ['', "loomlint: #{path}: -o would write over the draft itself and drop its comments\n", 2], [out, err, status]
      end
      assert_match(/\A# where/, File.read(path))
    end
  end

  def test_color_is_off_in_a_pipe_unless_asked_for
    refute_includes loomlint('examples/houndstooth.txt')[0], "\e["
    assert_includes loomlint('--color', 'always', 'examples/houndstooth.txt')[0], "\e[0;38;5;"
    assert_includes loomlint('--color', 'always', 'examples/houndstooth.txt', env: { 'COLORTERM' => 'truecolor' })[0], "\e[0;38;2;"
  end

  def test_on_a_terminal_it_uses_color_and_fits_the_width
    text = on_terminal('examples/houndstooth.txt', env: { 'COLORTERM' => 'truecolor' })
    assert_includes text, "\e[0;38;2;"
    assert_includes text, "\n(28 of 32 ends fit; -o cloth.svg draws them all)\n"
    drawing = text.lines.take_while { |line| line !~ /ends fit/ }.map { |line| line.chomp.gsub(/\e\[[\d;]*m/, '') }
    assert_equal 36, drawing.map(&:size).max
    assert_includes on_terminal('examples/houndstooth.txt'), "\e[0;38;5;"
  end

  def test_color_can_be_turned_off_on_a_terminal
    refute_includes on_terminal('examples/houndstooth.txt', env: { 'NO_COLOR' => '1' }), "\e["
    refute_includes on_terminal('examples/houndstooth.txt', env: { 'TERM' => 'dumb' }), "\e["
    refute_includes on_terminal('--color', 'never', 'examples/houndstooth.txt'), "\e["
    assert_includes on_terminal('examples/houndstooth.txt', env: { 'NO_COLOR' => '' }), "\e["
  end

  # Loose threads are not layers, so they do not use up a number.
  def test_layer_one_is_the_top_layer_that_is_woven
    out, = loomlint('-l', '1', '-', input: "threading (1 2) x4\nlift 0 1 2 1 2\n")
    assert_match(/\A▄▀▄▀▄▀▄▀  .*\n\n(▀▄){4}  /, out)
  end

  def test_one_layer_can_be_drawn_alone
    assert_match(/\A.*\n.*\n\n((▀▄){8}  .*\n){8}\n/, loomlint('-l', '1', 'examples/tube.txt')[0])
  end

  # --- the report -------------------------------------------------------------------

  def test_loose_threads_are_named
    out, status = report("threading (1 2 3) x4\nlift (1 2 1 2 0) x2\n")
    assert_equal 1, status
    assert_match(/^cloth    one piece, plus loose threads$/, out)
    assert_match(/^ +loose: 2 picks \(5 10\) lie on top of the cloth$/, out)
    assert_match(/^ +loose: 4 ends on shaft 3 lie underneath the cloth$/, out)
    assert_match(/loose: 1 end on shaft 3 lies underneath/, report("threading 1 2 1 2 3\nlift 1 2 1 2\n")[0])
    assert_match(/nothing is woven/, report("threading 1-4\nlift 0 0\n")[0])
  end

  def test_what_kind_of_layers
    base = "threading (1 3 2 4) x4\ntieup 1 2 1+2+3 1+2+4\n"
    assert_match(/this weaves a tube/, report("#{base}treadling (1 3 2 4) x4\n")[0])
    assert_match(/double-width cloth, folded at end 16 if the shuttle starts beside end 1$/, report("#{base}treadling (1 3 4 2) x4\n")[0])
    assert_match(/two separate cloths/, report("#{base}treadling (1 3 2 4) x4\nweft R B\n")[0])
    assert_match(/two separate cloths/, report("#{base}treadling (1 3 2 4) x4\ncolor WW #f3f0e6\nweft W WW\n")[0])
    assert_match(/to bind them into one: let end 2 go over pick 1/, report("#{base}treadling (1 3 2 4) x4\n")[0])
    refute_match(/to bind them/, report("#{base}treadling (1 3 2 4) x4\n", '-e', '2')[0])
    three = "threading (5 3 1 6 4 2) x4\ntieup 1 2 1+2+3 1+2+4 1+2+3+4+5 1+2+3+4+6\ntreadling (1 3 5 6 4 2) x3\n"
    out, status = report(three, '-e', '3')
    assert_equal 0, status
    assert_match(/^ +top .*\n +layer 2 .*\n +bottom .*\n +layers 1 and 2 are joined by the weft at one edge\n +layers 2 and 3 are joined/, out)
  end

  def test_edges_say_which_side_to_start_from
    twill = "threading 1-4 x4\ntieup 1+2 2+3 3+4 4+1\ntreadling 1-4 x4\n"
    assert_match(/^edges    start the shuttle beside end 16 and every turn catches the edge \(from end 1, none do\)$/, report(twill)[0])
    other = twill.sub('treadling 1-4 x4', 'treadling 4 (1-4) x4')
    assert_match(/^edges    start the shuttle beside end 1 and every turn catches the edge \(from end 16, none do\)$/, report(other)[0])
    assert_match(/every turn catches the edge, whichever side the shuttle starts$/, report("threading (1 2) x4\ntreadling (1 2) x4\n")[0])
    assert_match(/use floating selvedges: 8 of 16 turns miss the edge whichever side/, report("threading 1-4 x4\ntreadling 1-4 x4 1\n")[0])
  end

  def test_edges_when_shuttles_differ
    out, = report("threading 1-4 x4\ntieup 1+2 2+3 3+4 4+1\ntreadling 1-4 x6\nweft K4 W3 K1\n")
    assert_match(/^edges    K: .*\n         W: /, out)
  end

  def test_heddles_and_notes
    out, = report("threading 1 2 3 4 4 3 2 1 1\ntieup 1+2 2+3 3+4 4+1+6\ntreadling 1 2 3 4 4 3 2 1\n")
    assert_match(/^heddles  3 2 2 2 0 0 on shafts 1 to 6$/, out)
    assert_match(/^heddles  2 1 on shafts 1 to 2$/, report("threading 1 1+2\nlift 1\n")[0])
    assert_match(/^heddles  0 on each shaft$/, report("threading 0\nlift 0\n")[0])
    assert_match(/^notes    picks 4 and 5 are in the same shed$/, out)
    assert_match(/ends 4 and 5 are side by side and move together \(and 1 more pair\)$/, out)
    assert_match(/nothing is threaded on shaft 6, but the draft lifts it$/, out)
    # one shuttle after another in the same shed is a way to blend two yarns
    refute_match(/same shed/, report("threading (1 2) x2\nlift 1 1 2 2\nweft R B\n")[0])
    assert_match(/picks 1 and 2 are in the same shed \(and 1 more pair\)/, report("threading (1 2) x2\nlift 1 1 2 2\n")[0])
  end

  def test_floats_over_the_limit_are_listed
    out, status = report("threading 1-6 x2\ntieup 1+2+3+4 5+6 1+3+5 2+4+6\ntreadling 1-4 x3\n", '-m', '3')
    assert_equal 1, status
    assert_match(/over the limit of 3:\n +weft 4: pick 1 under ends 1-4 \(and 2 picks like it\)\n/, out)
  end
end
