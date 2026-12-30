# frozen_string_literal: true

require_relative 'tmp_env'
require 'fileutils'
require 'minitest/autorun'
require 'open3'
require 'rbconfig'
require 'tmpdir'

class LatexToolsTest < Minitest::Test
  ROOT = File.expand_path('..', __dir__)
  LATEX_ROOT = File.join(ROOT, 'latex')
  TOOLS = File.join(LATEX_ROOT, 'tools')
  TEMPLATES = File.join(LATEX_ROOT, 'templates')

  def run_tool(name, *)
    tool_path = File.join(TOOLS, name)
    Open3.capture3(RbConfig.ruby, tool_path, *)
  end

  def test_latex_indent_version_and_help
    out, _err, status = run_tool('latex_indent', '--version')
    assert status.success?
    assert_match(/latex_indent \d+\.\d+\.\d+/, out)

    out, _err, status = run_tool('latex_indent', '--help')
    assert status.success?
    assert_includes out, 'PART OF THE LATEX STANDARD'
  end

  def test_latex_fix_layout_version_and_help
    out, _err, status = run_tool('latex_fix_layout', '--version')
    assert status.success?
    assert_match(/latex_fix_layout \d+\.\d+\.\d+/, out)

    out, _err, status = run_tool('latex_fix_layout', '--help')
    assert status.success?
    assert_includes out, 'PART OF THE LATEX STANDARD'
  end

  def test_latex_check_conventions_version_and_help
    out, _err, status = run_tool('latex_check_conventions', '--version')
    assert status.success?
    assert_match(/latex_check_conventions \d+\.\d+\.\d+/, out)

    out, _err, status = run_tool('latex_check_conventions', '--help')
    assert status.success?
    assert_includes out, 'PART OF THE LATEX STANDARD'
    assert_includes out, 'Forbidden words'
    assert_includes out, '--chapters'
  end

  def test_forbidden_words_in_prose_are_errors
    Dir.mktmpdir('words-') do |dir|
      path = File.join(dir, 'paper.tex')
      source = <<~'TEX'
        Write the $x$-coordinate.
        \section{Abscissa}
        \caption{The abscissae and ABSCISSAS.}
        At 30\%, the \emph{abscissa} changes.
      TEX
      File.write(path, source)
      out, err, status = run_tool('latex_check_conventions', path)
      assert_equal 1, status.exitstatus
      assert_empty err
      assert_equal [
        "#{path}:2: Forbidden word \"Abscissa\" must not be used. Write $x$-coordinate instead.",
        "#{path}:3: Forbidden word \"abscissae\" must not be used. Write $x$-coordinates instead.",
        "#{path}:3: Forbidden word \"ABSCISSAS\" must not be used. Write $x$-coordinates instead.",
        "#{path}:4: Forbidden word \"abscissa\" must not be used. Write $x$-coordinate instead."
      ], out.lines(chomp: true)
      assert_equal source, File.read(path)
    end
  end

  def test_forbidden_words_ignore_identifiers_comments_and_literal_text
    Dir.mktmpdir('words-') do |dir|
      path = File.join(dir, 'paper.tex')
      File.write(path, <<~'TEX')
        Each point has an $x$-coordinate. % abscissa
        subabscissa abscissal \abscissa \lemref{abscissa} \cite{abscissa}
        \includegraphics{figs/abscissa.pdf}
        \verb|abscissa| \lstinline!abscissa! \mintinline{tex}{abscissa}
        \href{https://example.org/abscissa}{Horizontal position}
        \begin{verbatim}
        The abscissa.
        \end{verbatim}
        \begin{lstlisting}
        abscissae
        \end{lstlisting}
      TEX
      out, err, status = run_tool('latex_check_conventions', path)
      assert status.success?, "#{out}#{err}"
      assert_empty err
    end
  end

  def test_prose_next_to_inline_literals_is_checked
    Dir.mktmpdir('words-') do |dir|
      path = File.join(dir, 'paper.tex')
      File.write(path, <<~'TEX')
        \verb|abscissa| and the abscissa
        \url{https://example.org/%20abscissa} and the abscissae
        \href{https://example.org/abscissa}{Abscissa}
      TEX
      out, _err, status = run_tool('latex_check_conventions', path)
      assert_equal 1, status.exitstatus
      assert_equal 3, out.lines.size
      assert_includes out, ':1: Forbidden word "abscissa"'
      assert_includes out, ':2: Forbidden word "abscissae"'
      assert_includes out, ':3: Forbidden word "Abscissa"'
    end
  end

  def check_tree(files, *args)
    Dir.mktmpdir('manuscript-') do |dir|
      files.each do |path, text|
        target = File.join(dir, path)
        FileUtils.mkdir_p(File.dirname(target))
        File.write(target, text)
      end
      Dir.chdir(dir) { run_tool('latex_check_conventions', *args) }
    end
  end

  def test_manuscript_discovery_and_layout_warnings
    files = {
      'paper.tex' => "\\documentclass{article}\n\\input{prefix}\n",
      'prefix.tex' => '% shared macros',
      'figs/plot.tex' => 'abscissa',
      '.old/draft.tex' => 'abscissa'
    }
    out, err, status = check_tree(files)
    assert status.success?, out
    assert_empty err

    files['proof.tex'] = 'Proof.'
    out, err, status = check_tree(files, 'paper.tex')
    assert status.success?, out
    assert_includes err, 'splitting a paper is discouraged'
    assert_includes err, 'proof.tex'

    files['proof.tex'] = 'The abscissa.'
    out, err, status = check_tree(files)
    assert_equal 1, status.exitstatus
    assert_includes out, 'proof.tex:1: Forbidden word'
    assert_includes err, 'proof.tex'
  end

  def test_missing_prefix_and_nested_section_files
    files = {
      'paper.tex' => "\\documentclass{article}\n\\input{parts/intro}\n% \\include{fake}",
      'parts/intro.tex' => 'Introduction'
    }
    out, err, status = check_tree(files)
    assert status.success?, out
    assert_includes err, 'prefix.tex'
    assert_includes err, 'parts/intro.tex'
    refute_includes err, 'fake'
  end

  def test_two_main_files_share_a_directory
    files = {
      'first.tex' => "\\documentclass{article}\n\\input prefix\n",
      'second.tex' => "\\documentclass{article}\n\\input{prefix.tex}\n",
      'prefix.tex' => '% shared macros'
    }
    out, err, status = check_tree(files)
    assert status.success?, out
    assert_includes err, 'keep one main file per directory'
    refute_includes err, 'load it from the main file'
  end

  def test_chapters_have_separate_directories
    files = {
      'text.tex' => <<~'TEX',
        \documentclass[11pt]{book}
        \input{./prefix.tex}
        \include{intro/chapter}
        \include{geometry/chapter}
      TEX
      'prefix.tex' => '% shared macros',
      'intro/chapter.tex' => '\chapter{Introduction}',
      'geometry/chapter.tex' => '\chapter{Geometry}'
    }
    out, err, status = check_tree(files)
    assert status.success?, out
    assert_empty err

    files['text.tex'] = files['text.tex'].sub('{book}', '{notes}')
    out, err, status = check_tree(files)
    assert status.success?, out
    assert_empty err

    files['intro/chapter.tex'] = '\section{Introduction}'
    files['geometry/chapter.tex'] = '\section{Geometry}'
    out, err, status = check_tree(files, '--chapters')
    assert status.success?, out
    assert_empty err

    files['text.tex'] << "\\include{intro/second}\n"
    files['intro/second.tex'] = '\chapter{Another chapter}'
    out, err, status = check_tree(files, '--chapters')
    assert status.success?, out
    assert_includes err, 'each chapter its own directory'
    assert_includes err, 'intro/second.tex'

    files['text.tex'] << "\\include{flat}\n"
    files['flat.tex'] = '\chapter{The abscissa}'
    out, err, status = check_tree(files, '--chapters')
    assert_equal 1, status.exitstatus
    assert_includes err, 'flat.tex'
    assert_includes out, 'flat.tex:1: Forbidden word'
  end

  def test_embedded_chapters
    files = {
      'text.tex' => "\\documentclass{book}\n\\input{prefix}\n\\chapter{Intro}\n\\include{part/text}\n",
      'prefix.tex' => '% shared macros',
      'part/text.tex' => "\\chapter{Left}\n\\chapter{Right}\n"
    }
    out, err, status = check_tree(files)
    assert status.success?, out
    assert_includes err, 'move each chapter out of the main file'
    assert_includes err, 'Found 2 chapters in this file'
  end

  def test_templates_pass_checks
    example_tex = File.join(TEMPLATES, 'example.tex')
    out, err, status = run_tool('latex_check_conventions', example_tex)
    assert status.success?, "#{out}#{err}"
    assert_includes out, 'No convention violations found.'

    out, err, status = run_tool('latex_indent', '--check', example_tex)
    assert status.success?, "#{out}#{err}"
  end

  def test_convention_checker_detects_violations
    Dir.mktmpdir('check-') do |dir|
      bad_tex = File.join(dir, 'bad.tex')
      File.write(bad_tex, "\\bibliographystyle{plain}\n\\label{raw}\n$$x=1$$\n")
      out, _err, status = run_tool('latex_check_conventions', bad_tex)
      refute status.success?
      assert_includes out, 'direct label/ref command'
      assert_includes out, 'BibTeX command'
      assert_includes out, 'use \\[...\\] instead of $$...$$'
    end
  end

  def test_float_label_placement_after_caption
    Dir.mktmpdir('float-check-') do |dir|
      good_tex = File.join(dir, 'good.tex')
      File.write(good_tex, <<~TEX)
        \\begin{figure}[!htb]
            \\centering
            \\includegraphics{figs/demo.pdf}
            \\caption{A multiline caption with \\lemref{one}
                ending on the next line.}
            \\figlab{demo}
        \\end{figure}
      TEX
      out, err, status = run_tool('latex_check_conventions', good_tex)
      assert status.success?, "#{out}#{err}"
      assert_includes out, 'No convention violations found.'

      bad_tex = File.join(dir, 'bad.tex')
      File.write(bad_tex, <<~TEX)
        \\begin{figure}[!htb]
            \\figlab{demo}%
            %
            \\centering
            \\includegraphics{figs/demo.pdf}
            \\caption{Caption after label.}
        \\end{figure}
      TEX
      out, _err, status = run_tool('latex_check_conventions', bad_tex)
      refute status.success?
      assert_includes out, 'float label must immediately follow \\caption'
    end
  end
end
